/// Reference matching: schema and state logic for comparing a photo against a
/// bounded, license-clean reference catalog.
///
/// Hard rules encoded here (from user requirements and 2026-11-28 benchmarks):
/// - A nearest neighbor is NEVER shown as a confident match. Visual similarity
///   produces candidates, labeled as candidates.
/// - A scanned barcode is identifier agreement only: it reads encoded digits
///   and resolves them through a database lookup. It does not prove the
///   physical product is genuine - labels can be duplicated or wrong. There is
///   no "verified product" state from either signal.
/// - Similarity scores are raw embedding cosines. They are not probabilities
///   and are never converted to percentages.
/// - The catalog is explicitly bounded; queries outside its coverage are
///   reported as unsupported, never forced into a match. An empty catalog
///   reports "0 references loaded", never another catalog's coverage text.
/// - Model inference is separable: [EmbeddingModel] is the seam. The app ships
///   a LiteRT DINOv2 implementation (native, device-only); host tests use
///   precomputed embeddings from the verified desktop artifact or
///   deterministic fakes. Neither is presented as on-device inference.
library;

import 'dart:math' show sqrt;

/// How the identity lead was obtained. A scanned barcode is independent of
/// the visual signal; a transcription or OCR guess is only a lead.
enum IdentityLeadKind { barcodeScan, barcodeTranscription, ocrText, userStated }

class IdentityLead {
  const IdentityLead({
    required this.kind,
    required this.value,
    this.productId,
  });

  final IdentityLeadKind kind;

  /// The raw value, e.g. the barcode digits or the OCR'd brand string.
  final String value;

  /// The catalog product this lead points at, if resolved.
  final String? productId;

  /// Only a real scan is independent of the visual signal.
  bool get isIndependent => kind == IdentityLeadKind.barcodeScan;
}

class ReferenceProduct {
  const ReferenceProduct({
    required this.id,
    required this.name,
    required this.category,
    required this.attributionUrl,
    required this.imageLicense,
    this.imagePath,
    this.imageUrl,
  });

  final String id;
  final String name;
  final String category;
  final String attributionUrl;
  final String imageLicense;

  /// Bundled asset path for the cached, licensed reference image.
  final String? imagePath;
  final String? imageUrl;

  factory ReferenceProduct.fromJson(Map<String, Object?> json) {
    final code = json['code'] as String;
    return ReferenceProduct(
      id: code,
      name: (json['name'] as String?) ?? 'Unknown product',
      category: (json['cat'] as String?) ?? 'uncategorized',
      attributionUrl: 'https://world.openfoodfacts.org/product/$code',
      imageLicense: 'CC BY-SA (Open Food Facts contributor image)',
      imagePath: 'assets/reference_images/$code.jpg',
      imageUrl: json['img'] as String?,
    );
  }
}

class ReferenceCatalog {
  const ReferenceCatalog({
    required this.products,
    required this.coverageDescription,
    required this.sourceDescription,
    required this.catalogVersion,
    required this.expectedModelVersion,
  });

  final List<ReferenceProduct> products;

  /// Honest scope, e.g. "18 food products (snacks/biscuits only)". Shown in
  /// the UI so the catalog's limits are never implied away.
  final String coverageDescription;
  final String sourceDescription;

  /// Version of this catalog build; must pair with embeddings computed by
  /// [expectedModelVersion]. A mismatch means the numbers would mix two
  /// different model spaces and is reported, never silently used.
  final String catalogVersion;
  final String expectedModelVersion;

  bool get isEmpty => products.isEmpty;

  bool coversCategory(String category) =>
      products.any((p) => p.category == category);
}

/// Reference embeddings plus the model version that produced them.
class EmbeddingStore {
  const EmbeddingStore({required this.modelVersion, required this.vectors});

  final String modelVersion;
  final Map<String, List<double>> vectors;

  /// Throws FormatException unless every vector is non-empty and all share
  /// one dimension. A ragged store must never reach the matcher: cosine
  /// over mismatched lengths would silently compare the wrong numbers.
  void validate() {
    int? dim;
    for (final e in vectors.entries) {
      if (e.value.isEmpty) {
        throw FormatException('Empty embedding for reference ${e.key}');
      }
      dim ??= e.value.length;
      if (e.value.length != dim) {
        throw FormatException(
            'Ragged embedding store: ${e.key} has ${e.value.length} dims, '
            'expected $dim');
      }
    }
  }
}

class VisualCandidate {
  const VisualCandidate({
    required this.product,
    required this.rank,
    required this.similarity,
  });

  final ReferenceProduct product;
  final int rank;

  /// Raw embedding cosine. NOT a probability, NOT a correctness score.
  final double similarity;
}

enum ReferenceMatchState {
  /// No reference catalog is loaded at all (0 references).
  noReferences,

  /// The query's category is outside the catalog's coverage.
  unsupported,

  /// Visual candidates exist. This is the best visual-only state and is
  /// still not an identification.
  candidates,

  /// Visual top candidate disagrees with the identity lead. Both are shown;
  /// neither is suppressed.
  conflictWithLead,

  /// The scanned barcode's product ID agrees with the top visual candidate.
  /// This is identifier agreement, not product authentication: the scan
  /// read digits and resolved them via a database lookup.
  identifierAgreement,

  /// Loading the catalog or running inference failed (e.g. no connection,
  /// version mismatch, malformed input).
  unavailable,
}

class ReferenceMatchResult {
  const ReferenceMatchResult({
    required this.state,
    this.candidates = const [],
    this.lead,
    required this.coverageDescription,
    this.note,
  });

  final ReferenceMatchState state;
  final List<VisualCandidate> candidates;
  final IdentityLead? lead;
  final String coverageDescription;
  final String? note;
}

/// The separable inference seam. Production: LiteRT DINOv2 ViT-S/14
/// (45MB fp16, verified artifact pinned in
/// docs/benchmarks/dinov2-smoke-2026-11-28/). Tests: precomputed or fake.
abstract class EmbeddingModel {
  /// Version tag of the embeddings this model produces; must equal the
  /// catalog's expectedModelVersion for results to be shown.
  String get modelVersion;
  Future<List<double>> embed(String imagePath);
}

/// Thrown for malformed, non-image, or oversized inputs.
class EmbeddingInputException implements Exception {
  EmbeddingInputException(this.message);
  final String message;
  @override
  String toString() => 'EmbeddingInputException: $message';
}

/// Stateless matcher over precomputed reference embeddings.
class ReferenceMatcher {
  ReferenceMatcher({required this.catalog, required EmbeddingStore store})
      : _store = store;

  final ReferenceCatalog catalog;
  final EmbeddingStore _store;

  static const int topK = 3;

  /// True when the catalog and the embedding store come from the same model
  /// version. Checked before any similarity is shown.
  bool get versionsAlign =>
      catalog.expectedModelVersion == _store.modelVersion;

  ReferenceMatchResult match(
    List<double> queryEmbedding, {
    IdentityLead? lead,
    String? queryCategory,
  }) {
    if (!versionsAlign) {
      return ReferenceMatchResult(
        state: ReferenceMatchState.unavailable,
        coverageDescription: catalog.coverageDescription,
        note: 'Catalog was built for model "${catalog.expectedModelVersion}" '
            'but embeddings come from "${_store.modelVersion}". '
            'Results were not computed.',
      );
    }
    if (catalog.isEmpty) {
      return const ReferenceMatchResult(
        state: ReferenceMatchState.noReferences,
        coverageDescription: '0 references loaded',
        note: 'No reference catalog is loaded, so no visual comparison ran.',
      );
    }
    if (queryCategory != null && !catalog.coversCategory(queryCategory)) {
      return ReferenceMatchResult(
        state: ReferenceMatchState.unsupported,
        coverageDescription: catalog.coverageDescription,
        note: 'This photo\'s category is outside the loaded catalog. '
            'Any nearest neighbor would be meaningless here.',
      );
    }

    final scored = <(ReferenceProduct, double)>[];
    for (final p in catalog.products) {
      final ref = _store.vectors[p.id];
      // Dimension-mismatched references are unusable, never truncated into
      // a partial dot product.
      if (ref == null || ref.length != queryEmbedding.length) continue;
      scored.add((p, cosine(queryEmbedding, ref)));
    }
    if (scored.isEmpty) {
      return ReferenceMatchResult(
        state: ReferenceMatchState.noReferences,
        coverageDescription: '0 usable references (no embeddings found)',
        note: 'The catalog has no usable reference embeddings (missing or '
            'dimension-mismatched).',
      );
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    final top = scored.take(topK).toList();
    final candidates = [
      for (var i = 0; i < top.length; i++)
        VisualCandidate(product: top[i].$1, rank: i + 1, similarity: top[i].$2),
    ];

    final activeLead = lead;
    if (activeLead != null && activeLead.productId != null) {
      final topId = candidates.first.product.id;
      if (activeLead.productId == topId) {
        if (activeLead.isIndependent) {
          return ReferenceMatchResult(
            state: ReferenceMatchState.identifierAgreement,
            candidates: candidates,
            lead: lead,
            coverageDescription: catalog.coverageDescription,
            note: 'The scanned barcode\'s product ID agrees with the top '
                'visual candidate. A barcode identifies encoded digits via a '
                'database lookup - it does not prove the physical product is '
                'genuine.',
          );
        }
        return ReferenceMatchResult(
          state: ReferenceMatchState.candidates,
          candidates: candidates,
          lead: lead,
          coverageDescription: catalog.coverageDescription,
          note: 'Top visual candidate agrees with the identity lead, but the '
              'lead is not an independent scan, so this stays a candidate.',
        );
      }
      return ReferenceMatchResult(
        state: ReferenceMatchState.conflictWithLead,
        candidates: candidates,
        lead: lead,
        coverageDescription: catalog.coverageDescription,
        note: 'The top visual candidate does not match the identity lead. '
            'Both are shown; neither is suppressed.',
      );
    }

    return ReferenceMatchResult(
      state: ReferenceMatchState.candidates,
      candidates: candidates,
      coverageDescription: catalog.coverageDescription,
    );
  }

  /// Exposed for unit tests; production code goes through [match].
  static double cosine(List<double> a, List<double> b) {
    var dot = 0.0, na = 0.0, nb = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    if (na == 0 || nb == 0) return 0;
    return dot / (sqrt(na) * sqrt(nb));
  }
}
