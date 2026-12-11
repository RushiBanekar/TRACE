/// EmbeddingModel implementations for reference matching.
///
/// - [Dinov2LiteRTEmbeddingModel]: native on-device inference via
///   tflite_flutter. Runs ONLY on device (native library); host tests never
///   instantiate it. The pinned artifact (URL + SHA-256 + provenance) lives
///   in docs/benchmarks/dinov2-smoke-2026-11-28/.
/// - [PrecomputedEmbeddingModel]: serves embeddings computed earlier by the
///   verified desktop run, looked up by the photo's SHA-256 so a result is
///   always associated with the exact bytes it came from - a new photo can
///   never reuse a stale embedding. Clearly labeled PRECOMPUTED wherever
///   shown; never presented as on-device inference.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' show sqrt;

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../core/evidence.dart' show sha256Hex;
import '../core/reference_match.dart';

/// Input caps. Anything outside these is rejected before inference, never
/// silently downscaled into a wrong result.
const int kMaxImageBytes = 30 * 1024 * 1024; // 30 MB
const List<String> kAllowedExtensions = ['.jpg', '.jpeg', '.png', '.webp'];

void validateImageInput(String path) {
  final lower = path.toLowerCase();
  if (!kAllowedExtensions.any(lower.endsWith)) {
    throw EmbeddingInputException('Not a supported image file: $path');
  }
  final f = File(path);
  if (!f.existsSync()) {
    throw EmbeddingInputException('File does not exist: $path');
  }
  final len = f.lengthSync();
  if (len == 0) {
    throw EmbeddingInputException('File is empty: $path');
  }
  if (len > kMaxImageBytes) {
    throw EmbeddingInputException(
        'File too large ($len bytes, cap $kMaxImageBytes): $path');
  }
}

/// Native on-device DINOv2 ViT-S/14 (LiteRT fp16) inference.
///
/// Model card I/O: input [1,3,448,448] NCHW RGB float32, ImageNet
/// mean/std; output [1,1024,384] patch tokens (CLS dropped); retrieval
/// embedding = mean of patch tokens, L2-normalized - same recipe as the
/// verified desktop smoke run.
class Dinov2LiteRTEmbeddingModel implements EmbeddingModel {
  Dinov2LiteRTEmbeddingModel({required this.modelFilePath});

  /// Version tag tying this model to the pinned artifact. The bundled
  /// catalog expects exactly this.
  static const String artifactVersion = 'dinov2-vit-s14-litert-fp16@c0697093';

  /// SHA-256 of the pinned, verified desktop artifact
  /// (docs/benchmarks/dinov2-smoke-2026-11-28/). The model NEVER loads if
  /// the on-disk file hashes to anything else - fail closed, not
  /// best-effort.
  static const String expectedSha256 =
      'c0697093316b777de2c79ed895f74c864136840309ecb2aab6f51cbe0c228e7f';

  static const int inputSize = 448;
  static const int patchTokens = 1024;
  static const int embedDim = 384;
  static const List<double> mean = [0.485, 0.456, 0.406];
  static const List<double> std = [0.229, 0.224, 0.225];

  /// Where the model file lives on the device (app documents dir).
  ///
  /// PROVISION ROUTE: the user imports the model from a local file via
  /// ModelManager (lib/services/model_import.dart) - exact size + SHA-256
  /// verification, atomic replace, cancellable, removable, no network
  /// code anywhere. The 45MB model is deliberately NOT bundled as an app
  /// asset (keeps APK/git size sane). If the file is absent or fails the
  /// hash gate, embed() throws and the UI shows the model as UNAVAILABLE.
  /// There is no silent fallback to precomputed playback: production code
  /// cannot construct PrecomputedEmbeddingModel (guarded by
  /// test/dinov2_native_test.dart).
  final String modelFilePath;

  Interpreter? _interpreter;

  @override
  String get modelVersion => artifactVersion;

  /// Throws unless [bytes] hash to exactly the pinned artifact. Public and
  /// static so host tests can verify the gate against the real artifact.
  static void assertArtifactHash(List<int> bytes) {
    final actual = sha256Hex(bytes);
    if (actual != expectedSha256) {
      throw EmbeddingInputException(
          'Model artifact hash mismatch: got ${actual.substring(0, 12)}..., '
          'expected ${expectedSha256.substring(0, 12)}.... '
          'Refusing to load an unverified model.');
    }
  }

  Future<void> _ensureLoaded() async {
    if (_interpreter != null) return;
    final f = File(modelFilePath);
    if (!f.existsSync()) {
      throw EmbeddingInputException(
          'Model file not installed at $modelFilePath');
    }
    final bytes = await f.readAsBytes();
    assertArtifactHash(bytes);
    final it = Interpreter.fromBuffer(bytes,
        options: InterpreterOptions()..threads = 4);
    // Fail closed on any shape surprise: the bundled catalog's embeddings
    // are only comparable to this exact token geometry.
    final inShape = it.getInputTensor(0).shape;
    final outShape = it.getOutputTensor(0).shape;
    const wantIn = [1, 3, inputSize, inputSize];
    const wantOut = [1, patchTokens, embedDim];
    bool eq(List<int> a, List<int> b) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }

    if (!eq(inShape, wantIn) || !eq(outShape, wantOut)) {
      it.close();
      throw EmbeddingInputException(
          'Model tensor shapes differ from the pinned artifact '
          '(input $inShape vs $wantIn, output $outShape vs $wantOut). '
          'Refusing to run.');
    }
    _interpreter = it;
  }

  /// Frees the native interpreter. Called when a newer model file replaces
  /// the current one, and on dispose.
  Future<void> close() async {
    _interpreter?.close();
    _interpreter = null;
  }

  /// Mean-pool patch tokens and L2-normalize. Validates geometry; throws
  /// on ragged or empty tokens rather than returning a garbage embedding.
  static List<double> poolPatchTokens(List<List<num>> tokens) {
    if (tokens.isEmpty) {
      throw EmbeddingInputException('Model returned zero patch tokens');
    }
    final d = tokens.first.length;
    if (d == 0) {
      throw EmbeddingInputException('Model returned empty token vectors');
    }
    final emb = List<double>.filled(d, 0.0);
    for (final row in tokens) {
      if (row.length != d) {
        throw EmbeddingInputException(
            'Ragged patch tokens (${row.length} vs $d); refusing to pool');
      }
      for (var i = 0; i < d; i++) {
        emb[i] += row[i].toDouble();
      }
    }
    for (var i = 0; i < d; i++) {
      emb[i] /= tokens.length;
    }
    return l2Normalize(emb);
  }

  @override
  Future<List<double>> embed(String imagePath) async {
    validateImageInput(imagePath);
    await _ensureLoaded();
    final bytes = await File(imagePath).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw EmbeddingInputException('Could not decode image: $imagePath');
    }
    // Cubic resize to the artifact's exact input geometry, matching the
    // verified desktop recipe (PIL BICUBIC) as closely as pure Dart
    // allows. Any residual filter difference is a parity question to be
    // measured on device, never assumed away.
    final resized = img.copyResize(decoded,
        width: inputSize,
        height: inputSize,
        interpolation: img.Interpolation.cubic);
    final input = List<double>.filled(1 * 3 * inputSize * inputSize, 0.0)
        .reshape([1, 3, inputSize, inputSize]);
    var i = 0;
    for (final px in resized) {
      input[0][0][i ~/ inputSize][i % inputSize] =
          (px.r / 255.0 - mean[0]) / std[0];
      input[0][1][i ~/ inputSize][i % inputSize] =
          (px.g / 255.0 - mean[1]) / std[1];
      input[0][2][i ~/ inputSize][i % inputSize] =
          (px.b / 255.0 - mean[2]) / std[2];
      i++;
    }
    final output = List<double>.filled(patchTokens * embedDim, 0.0)
        .reshape([1, patchTokens, embedDim]);
    _interpreter!.run(input, output);
    final tokens = <List<num>>[
      for (final row in output[0] as List) [for (final v in row as List) v as num],
    ];
    return poolPatchTokens(tokens);
  }
}

/// Serves embeddings computed by the verified desktop run of the pinned
/// DINOv2 artifact. Query embeddings are looked up by the photo's SHA-256.
class PrecomputedEmbeddingModel implements EmbeddingModel {
  PrecomputedEmbeddingModel._(this._byHash, this._modelVersion);

  final Map<String, List<double>> _byHash;
  final String _modelVersion;

  @override
  String get modelVersion => _modelVersion;

  /// [queryEmbeddingsJson] maps sha256(file bytes) -> {embedding: [...]}.
  /// Produced from the verified artifact by the
  /// docs/benchmarks/refscaffold-2026-11-28 tooling.
  factory PrecomputedEmbeddingModel.fromQueryJson(
    String jsonText, {
    String modelVersion = Dinov2LiteRTEmbeddingModel.artifactVersion,
  }) {
    final raw = jsonDecode(jsonText) as Map<String, Object?>;
    final map = <String, List<double>>{};
    for (final e in raw.entries) {
      final emb = (e.value as Map<String, Object?>)['embedding'] as List;
      map[e.key] = [for (final v in emb) (v as num).toDouble()];
    }
    return PrecomputedEmbeddingModel._(map, modelVersion);
  }

  @override
  Future<List<double>> embed(String imagePath) async {
    validateImageInput(imagePath);
    final bytes = await File(imagePath).readAsBytes();
    final hash = sha256Hex(bytes);
    final e = _byHash[hash];
    if (e == null) {
      throw EmbeddingInputException(
          'No precomputed embedding for this exact photo (sha256 $hash). '
          'Precomputed mode only knows the cached sample inputs.');
    }
    return e;
  }
}

/// L2-normalize helper shared by implementations.
List<double> l2Normalize(List<double> v) {
  var n = 0.0;
  for (final x in v) {
    n += x * x;
  }
  n = sqrt(n);
  if (n == 0) return v;
  return [for (final x in v) x / n];
}

/// Loads the bundled reference catalog + precomputed reference embeddings
/// from assets. Offline; no network.
Future<(ReferenceCatalog, EmbeddingStore)> loadBundledCatalog() async {
  final catalogText =
      await rootBundle.loadString('assets/reference_catalog.json');
  final rows = jsonDecode(catalogText) as List<dynamic>;
  final products = [
    for (final r in rows) ReferenceProduct.fromJson(r as Map<String, Object?>),
  ];
  final embText =
      await rootBundle.loadString('assets/reference_embeddings.json');
  final embJson = jsonDecode(embText) as Map<String, Object?>;
  final vectors = <String, List<double>>{};
  final rawVectors = embJson['embeddings'] as Map<String, Object?>;
  for (final e in rawVectors.entries) {
    vectors[e.key] = [for (final v in e.value as List) (v as num).toDouble()];
  }
  const modelVersion = Dinov2LiteRTEmbeddingModel.artifactVersion;
  final store = EmbeddingStore(modelVersion: modelVersion, vectors: vectors);
  store.validate();
  return (
    ReferenceCatalog(
      products: products,
      coverageDescription:
          '${products.length} food products (snacks/biscuits slice only) - '
          'Open Food Facts, CC BY-SA',
      sourceDescription: 'Open Food Facts contributor images',
      catalogVersion: 'off-snapshot-2026-11-28',
      expectedModelVersion: modelVersion,
    ),
    store,
  );
}
