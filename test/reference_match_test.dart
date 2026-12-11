import 'dart:convert';
import 'dart:io';

// Fixture embeddings only - never presented as native inference.
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/reference_match.dart';

const kModelVersion = 'dinov2-vit-s14-litert-fp16@c0697093';

/// Deterministic fake embeddings - fixtures, never presented as native
/// inference. Basis-vector construction makes cosine relationships exact.
Map<String, List<double>> fakeEmbeddings(List<String> ids) {
  final out = <String, List<double>>{};
  for (var i = 0; i < ids.length; i++) {
    final v = List<double>.filled(ids.length, 0.0);
    v[i] = 1.0;
    out[ids[i]] = v;
  }
  return out;
}

/// Query embedding closest to ids[0], then ids[1], then ids[2].
List<double> fakeQuery(int dim) {
  final v = List<double>.filled(dim, 0.0);
  v[0] = 1.0;
  v[1] = 0.5;
  v[2] = 0.25;
  return v;
}

EmbeddingStore storeFor(Map<String, List<double>> vectors,
        {String version = kModelVersion}) =>
    EmbeddingStore(modelVersion: version, vectors: vectors);

ReferenceCatalog catalogFromManifest() {
  final file = File('test/fixtures/reference_catalog.json');
  final rows = jsonDecode(file.readAsStringSync()) as List<dynamic>;
  return ReferenceCatalog(
    products: [
      for (final r in rows)
        ReferenceProduct.fromJson(r as Map<String, Object?>),
    ],
    coverageDescription:
        '18 food products (snacks/biscuits slice only) - Open Food Facts, CC BY-SA',
    sourceDescription: 'Open Food Facts contributor images',
    catalogVersion: 'off-snapshot-2026-11-28',
    expectedModelVersion: kModelVersion,
  );
}

ReferenceCatalog smallCatalog() {
  const ids = ['4543112882783', '3017620422003', '8410376059373'];
  return ReferenceCatalog(
    products: [
      for (final id in ids)
        ReferenceProduct(
          id: id,
          name: 'Product $id',
          category: 'chocolate+biscuit',
          attributionUrl: 'https://world.openfoodfacts.org/product/$id',
          imageLicense: 'CC BY-SA (Open Food Facts contributor image)',
        ),
    ],
    coverageDescription: 'test catalog',
    sourceDescription: 'test',
    catalogVersion: 'test-v1',
    expectedModelVersion: kModelVersion,
  );
}

void main() {
  group('ReferenceMatcher states', () {
    test('empty catalog -> noReferences reporting 0 loaded, not coverage text',
        () {
      final m = ReferenceMatcher(
        catalog: const ReferenceCatalog(
          products: [],
          coverageDescription:
              '18 food products (snacks/biscuits slice only)',
          sourceDescription: 'test',
          catalogVersion: 'test-v1',
          expectedModelVersion: kModelVersion,
        ),
        store: storeFor(const {}),
      );
      final r = m.match(fakeQuery(3));
      expect(r.state, ReferenceMatchState.noReferences);
      expect(r.candidates, isEmpty);
      expect(r.coverageDescription, contains('0'));
      expect(r.coverageDescription, isNot(contains('18')));
    });

    test('model/index version mismatch -> unavailable, nothing computed', () {
      final cat = smallCatalog();
      final m = ReferenceMatcher(
        catalog: cat,
        store: storeFor(
          fakeEmbeddings(cat.products.map((p) => p.id).toList()),
          version: 'some-other-model@v0',
        ),
      );
      expect(m.versionsAlign, isFalse);
      final r = m.match(fakeQuery(3), queryCategory: 'chocolate+biscuit');
      expect(r.state, ReferenceMatchState.unavailable);
      expect(r.candidates, isEmpty);
      expect(r.note, contains('some-other-model@v0'));
    });

    test('out-of-coverage category -> unsupported, no candidates forced', () {
      final cat = smallCatalog();
      final m = ReferenceMatcher(
        catalog: cat,
        store: storeFor(
            fakeEmbeddings(cat.products.map((p) => p.id).toList())),
      );
      final r = m.match(fakeQuery(3), queryCategory: 'bottles');
      expect(r.state, ReferenceMatchState.unsupported);
      expect(r.candidates, isEmpty);
    });

    test('no lead -> candidates, ranked, labeled not verified', () {
      final cat = smallCatalog();
      final m = ReferenceMatcher(
        catalog: cat,
        store: storeFor(
            fakeEmbeddings(cat.products.map((p) => p.id).toList())),
      );
      final r = m.match(fakeQuery(3), queryCategory: 'chocolate+biscuit');
      expect(r.state, ReferenceMatchState.candidates);
      expect(r.candidates.length, 3);
      expect(r.candidates.first.product.id, '4543112882783');
      expect(r.candidates.first.similarity,
          greaterThan(r.candidates[1].similarity));
    });

    test('scanned barcode agreeing -> identifierAgreement (not verification)',
        () {
      final cat = smallCatalog();
      final m = ReferenceMatcher(
        catalog: cat,
        store: storeFor(
            fakeEmbeddings(cat.products.map((p) => p.id).toList())),
      );
      final r = m.match(
        fakeQuery(3),
        queryCategory: 'chocolate+biscuit',
        lead: const IdentityLead(
          kind: IdentityLeadKind.barcodeScan,
          value: '4543112882783',
          productId: '4543112882783',
        ),
      );
      expect(r.state, ReferenceMatchState.identifierAgreement);
      expect(r.note, contains('does not prove'));
    });

    test('transcribed barcode agreeing stays candidates, NOT agreement', () {
      final cat = smallCatalog();
      final m = ReferenceMatcher(
        catalog: cat,
        store: storeFor(
            fakeEmbeddings(cat.products.map((p) => p.id).toList())),
      );
      final r = m.match(
        fakeQuery(3),
        queryCategory: 'chocolate+biscuit',
        lead: const IdentityLead(
          kind: IdentityLeadKind.barcodeTranscription,
          value: '4543112882783',
          productId: '4543112882783',
        ),
      );
      expect(r.state, ReferenceMatchState.candidates);
      expect(r.note, contains('not an independent scan'));
    });

    test('lead disagreeing with top candidate -> conflictWithLead, both kept',
        () {
      final cat = smallCatalog();
      final m = ReferenceMatcher(
        catalog: cat,
        store: storeFor(
            fakeEmbeddings(cat.products.map((p) => p.id).toList())),
      );
      final r = m.match(
        fakeQuery(3),
        queryCategory: 'chocolate+biscuit',
        lead: const IdentityLead(
          kind: IdentityLeadKind.barcodeScan,
          value: '3017620422003',
          productId: '3017620422003',
        ),
      );
      expect(r.state, ReferenceMatchState.conflictWithLead);
      expect(r.candidates, isNotEmpty);
      expect(r.lead, isNotNull);
    });

    test('cosine: identical vectors 1.0, orthogonal 0.0', () {
      final a = [1.0, 0.0, 0.0];
      final b = [0.0, 1.0, 0.0];
      expect(ReferenceMatcher.cosine(a, a), closeTo(1.0, 1e-9));
      expect(ReferenceMatcher.cosine(a, b), closeTo(0.0, 1e-9));
    });
  });

  group('Real manifest fixture', () {
    test('catalog loads with attribution and coverage for every product', () {
      final cat = catalogFromManifest();
      expect(cat.products.length, 18);
      for (final p in cat.products) {
        expect(p.attributionUrl,
            startsWith('https://world.openfoodfacts.org/product/'));
        expect(p.imageLicense, contains('CC BY-SA'));
      }
      expect(cat.coverageDescription, contains('18 food products'));
    });
  });
}
