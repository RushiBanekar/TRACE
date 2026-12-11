import 'dart:io';

import 'dart:math' show sqrt;

import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/reference_match.dart';
import 'package:workbench/services/dinov2_embedding.dart';
import 'support/fixtures.dart';

void main() {
  group('poolPatchTokens', () {
    test('mean-pools patch tokens and L2-normalizes', () {
      final emb = Dinov2LiteRTEmbeddingModel.poolPatchTokens([
        [1, 0],
        [3, 4],
      ]);
      // mean [2,2], norm 2*sqrt(2) -> [1/sqrt(2), 1/sqrt(2)]
      expect(emb[0], closeTo(1 / sqrt(2), 1e-12));
      expect(emb[1], closeTo(1 / sqrt(2), 1e-12));
    });

    test('rejects zero tokens', () {
      expect(() => Dinov2LiteRTEmbeddingModel.poolPatchTokens([]),
          throwsA(isA<EmbeddingInputException>()));
    });

    test('rejects ragged tokens instead of pooling garbage', () {
      expect(
          () => Dinov2LiteRTEmbeddingModel.poolPatchTokens([
                [1, 2],
                [1],
              ]),
          throwsA(isA<EmbeddingInputException>()));
    });

    test('rejects empty token vectors', () {
      expect(
          () => Dinov2LiteRTEmbeddingModel.poolPatchTokens([[]]),
          throwsA(isA<EmbeddingInputException>()));
    });
  });

  group('model artifact hash gate', () {
    test('rejects bytes that are not the pinned artifact', () {
      expect(() => Dinov2LiteRTEmbeddingModel.assertArtifactHash([1, 2, 3]),
          throwsA(isA<EmbeddingInputException>()));
    });

    test('accepts the pinned verified artifact on disk', () {
      final f = File(fixturePath('dinov2_s_fp16.tflite'));
      Dinov2LiteRTEmbeddingModel.assertArtifactHash(f.readAsBytesSync());
    }, skip: skipIfMissing('dinov2_s_fp16.tflite'));
  });

  test('embed fails closed when the model file is not installed', () async {
    final tmp = File('${Directory.systemTemp.path}/probe.jpg')
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF]);
    final m = Dinov2LiteRTEmbeddingModel(
        modelFilePath: '/nonexistent/model.tflite');
    await expectLater(
        () => m.embed(tmp.path),
        throwsA(predicate((e) =>
            e is EmbeddingInputException &&
            e.toString().contains('not installed'))));
  });

  group('EmbeddingStore.validate', () {
    test('accepts uniform dimensions', () {
      EmbeddingStore(modelVersion: 'm', vectors: {
        'a': [1, 2],
        'b': [3, 4],
      }).validate();
    });

    test('rejects ragged dimensions', () {
      expect(
          () => EmbeddingStore(modelVersion: 'm', vectors: {
                'a': [1, 2],
                'b': [3],
              }).validate(),
          throwsFormatException);
    });

    test('rejects empty vectors', () {
      expect(
          () =>
              EmbeddingStore(modelVersion: 'm', vectors: {'a': []}).validate(),
          throwsFormatException);
    });
  });

  test('matcher excludes dimension-mismatched references', () {
    ReferenceProduct p(String id) => ReferenceProduct(
        id: id,
        name: id,
        category: 'snack',
        attributionUrl: 'https://example.org/$id',
        imageLicense: 'CC BY-SA');
    final catalog = ReferenceCatalog(
      products: [p('ok'), p('stub')],
      coverageDescription: 'test',
      sourceDescription: 'test',
      catalogVersion: 'v1',
      expectedModelVersion: 'm',
    );
    final store = EmbeddingStore(modelVersion: 'm', vectors: {
      'ok': [0.0, 1.0, 0.0, 0.0],
      'stub': [1.0], // wrong dim: must never be scored or ranked
    });
    final matcher = ReferenceMatcher(catalog: catalog, store: store);
    final result = matcher.match([1.0, 0.0, 0.0, 0.0]);
    expect(result.candidates, hasLength(1));
    expect(result.candidates.single.product.id, 'ok');
  });

  group('production isolation', () {
    for (final path in [
      'lib/main.dart',
      'lib/ui/dashboard_screen.dart',
      'lib/ui/forensics_screen.dart',
    ]) {
      test('$path never touches fixtures or the experimental screen', () {
        final src = File(path).readAsStringSync();
        for (final forbidden in [
          'PrecomputedEmbeddingModel',
          'ExperimentalMatch',
          'offFixture',
          'query_embeddings',
        ]) {
          expect(src.contains(forbidden), isFalse,
              reason: '$path must not reference $forbidden - precomputed '
                  'playback and fixtures are test-only, never production');
        }
      });
    }
  });
}
