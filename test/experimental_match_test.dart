import 'dart:async';
import 'dart:convert';
import 'dart:io';

// End-to-end tests of the experimental matching screen.
//
// Query embeddings are PRECOMPUTED by the verified desktop DINOv2 run
// (docs/benchmarks/dinov2-smoke-2026-11-28/) for the two cached sample
// photos, keyed by the photos' SHA-256. They are real model outputs, but
// they are not on-device inference and are labeled as such on screen.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/reference_match.dart';
import 'package:workbench/services/dinov2_embedding.dart';
import 'package:workbench/services/model_import.dart';
import 'package:workbench/ui/experimental_match_screen.dart';
import 'package:workbench/ui/theme.dart';

import 'support/fixtures.dart';

final snackPhoto = fixturePath('image-e5685226.jpg');
final bottlePhoto = fixturePath('image-a5a0633c.jpg');

PrecomputedEmbeddingModel precomputed() {
  return PrecomputedEmbeddingModel.fromQueryJson(
    File(fixturePath('refset/query_embeddings.json')).readAsStringSync(),
  );
}

Future<(ReferenceCatalog, EmbeddingStore)> catalogFromAssets() async {
  final catalogText =
      File('assets/reference_catalog.json').readAsStringSync();
  final rows = jsonDecode(catalogText) as List<dynamic>;
  final products = [
    for (final r in rows) ReferenceProduct.fromJson(r as Map<String, Object?>),
  ];
  final embJson = jsonDecode(File('assets/reference_embeddings.json')
      .readAsStringSync()) as Map<String, Object?>;
  final vectors = <String, List<double>>{};
  for (final e
      in (embJson['embeddings'] as Map<String, Object?>).entries) {
    vectors[e.key] = [for (final v in e.value as List) (v as num).toDouble()];
  }
  const modelVersion = Dinov2LiteRTEmbeddingModel.artifactVersion;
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
    EmbeddingStore(modelVersion: modelVersion, vectors: vectors),
  );
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  final jetBrains = FontLoader('JetBrainsMono')
    ..addFont(rootBundle.load('assets/fonts/JetBrainsMono.ttf'));
  await jetBrains.load();
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: hackerTheme(),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
}

final fixtureSkip = skipIfMissing('refset/query_embeddings.json') ??
    skipIfMissing('image-e5685226.jpg') ??
    skipIfMissing('image-a5a0633c.jpg');

void main() {
  // Visible marker: SKIPPED with the missing path, never a silent pass.
  test('fixtures for experimental screen tests present', () {},
      skip: fixtureSkip);
  testWidgets('snack photo ranks Chocobi first with real embeddings',
      (tester) async {
    final screen = ExperimentalMatchScreen(
      embeddingModel: precomputed(),
      embeddingProvenance:
          'PRECOMPUTED desktop DINOv2 (verified artifact), not on-device',
      catalogLoader: catalogFromAssets,
    );
    await _pump(tester, screen);
    final state =
        tester.state(find.byType(ExperimentalMatchScreen)) as dynamic;
    await tester.runAsync(() => state.analyzePhoto(snackPhoto) as Future<void>);
    await tester.pumpAndSettle();

    expect(find.textContaining('#1 Chocobi'), findsOneWidget);
    expect(find.textContaining('CANDIDATES - NOT VERIFIED'), findsOneWidget);
    expect(find.textContaining('not a probability'), findsWidgets);
    expect(find.textContaining('world.openfoodfacts.org'), findsWidgets);
  }, skip: fixtureSkip != null);

  testWidgets('new photo replaces old result - no stale output',
      (tester) async {
    final screen = ExperimentalMatchScreen(
      embeddingModel: precomputed(),
      embeddingProvenance:
          'PRECOMPUTED desktop DINOv2 (verified artifact), not on-device',
      catalogLoader: catalogFromAssets,
    );
    await _pump(tester, screen);
    final state = tester
        .state(find.byType(ExperimentalMatchScreen)) as dynamic;
    await tester.runAsync(() => state.analyzePhoto(snackPhoto) as Future<void>);
    await tester.pumpAndSettle();
    expect(find.textContaining('#1 Chocobi'), findsOneWidget);

    await tester.runAsync(() => state.analyzePhoto(bottlePhoto) as Future<void>);
    await tester.pumpAndSettle();
    // The snack's candidate list is gone; only the bottle's ranking shows.
    expect(find.textContaining('#1 Chocobi'), findsNothing);
    expect(find.textContaining('#1 Gullon'), findsOneWidget);
  }, skip: fixtureSkip != null);

  testWidgets('malformed / unsupported input shows an explicit error',
      (tester) async {
    final screen = ExperimentalMatchScreen(
      embeddingModel: precomputed(),
      embeddingProvenance:
          'PRECOMPUTED desktop DINOv2 (verified artifact), not on-device',
      catalogLoader: catalogFromAssets,
    );
    await _pump(tester, screen);
    final state =
        tester.state(find.byType(ExperimentalMatchScreen)) as dynamic;
    final tmp = File('/tmp/not_an_image.jpg')..writeAsBytesSync([1, 2, 3]);
    await tester.runAsync(() => state.analyzePhoto(tmp.path) as Future<void>);
    await tester.pumpAndSettle();
    expect(find.textContaining('COMPARISON UNAVAILABLE'), findsOneWidget);
  }, skip: fixtureSkip != null);

  testWidgets('unknown photo in precomputed mode is an explicit miss '
      '(fixture coverage only - this does NOT test unknown-brand '
      'rejection), never a guessed embedding', (tester) async {
    final screen = ExperimentalMatchScreen(
      embeddingModel: precomputed(),
      embeddingProvenance:
          'PRECOMPUTED desktop DINOv2 (verified artifact), not on-device',
      catalogLoader: catalogFromAssets,
    );
    await _pump(tester, screen);
    final state =
        tester.state(find.byType(ExperimentalMatchScreen)) as dynamic;
    // A real image the precomputed store has never seen.
    await tester.runAsync(() => state.analyzePhoto(
        'assets/reference_images/4543112882783.jpg') as Future<void>);
    await tester.pumpAndSettle();
    expect(find.textContaining('COMPARISON UNAVAILABLE'), findsOneWidget);
    expect(find.textContaining('No precomputed embedding'), findsOneWidget);
  }, skip: fixtureSkip != null);

  testWidgets('superseded request result is discarded (cancellation)',
      (tester) async {
    // A model whose embed() completes in controlled order.
    final gate = <String, Completer<List<double>>>{};
    final controlled = _ControlledModel(gate);
    final screen = ExperimentalMatchScreen(
      embeddingModel: controlled,
      embeddingProvenance: 'test double',
      catalogLoader: catalogFromAssets,
    );
    await _pump(tester, screen);
    final state =
        tester.state(find.byType(ExperimentalMatchScreen)) as dynamic;

    await tester.runAsync(() async {
      final Future<void> first =
          state.analyzePhoto(snackPhoto) as Future<void>; // blocked
      final Future<void> second =
          state.analyzePhoto(bottlePhoto) as Future<void>; // supersedes
      gate[snackPhoto]!.complete(List<double>.filled(384, 0.1));
      gate[bottlePhoto]!.complete(List<double>.filled(384, 0.2));
      await Future.wait([first, second]);
    });
    await tester.pumpAndSettle();

    // Only the latest (bottle) result may be visible; the snack result,
    // which completed first but was superseded, must be discarded.
    expect(find.textContaining('#1 Chocobi'), findsNothing);
    expect(find.textContaining('#1'), findsOneWidget);
  }, skip: fixtureSkip != null);

  testWidgets('golden: model section, not installed', (tester) async {
    final dir = Directory.systemTemp.createTempSync('modelsec');
    addTearDown(() => dir.deleteSync(recursive: true));
    final screen = ExperimentalMatchScreen(
      embeddingModel: precomputed(),
      embeddingProvenance:
          'PRECOMPUTED desktop DINOv2 (verified artifact), not on-device',
      catalogLoader: catalogFromAssets,
      modelManager: ModelManager(modelPath: '${dir.path}/model.tflite'),
    );
    await _pump(tester, screen);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ExperimentalMatchScreen),
      matchesGoldenFile('goldens/experimental_model_not_installed.png'),
    );
  }, skip: fixtureSkip != null);

  testWidgets('golden: model section, installed + removable', (tester) async {
    final dir = Directory.systemTemp.createTempSync('modelsec');
    addTearDown(() => dir.deleteSync(recursive: true));
    final mgr = ModelManager(modelPath: '${dir.path}/model.tflite')
      ..state = ModelInstallState.installed;
    final screen = ExperimentalMatchScreen(
      embeddingModel: precomputed(),
      embeddingProvenance:
          'PRECOMPUTED desktop DINOv2 (verified artifact), not on-device',
      catalogLoader: catalogFromAssets,
      modelManager: mgr,
    );
    await _pump(tester, screen);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ExperimentalMatchScreen),
      matchesGoldenFile('goldens/experimental_model_installed.png'),
    );
  }, skip: fixtureSkip != null);

  testWidgets('golden: model section, import error state', (tester) async {
    final dir = Directory.systemTemp.createTempSync('modelsec');
    addTearDown(() => dir.deleteSync(recursive: true));
    final mgr = ModelManager(modelPath: '${dir.path}/model.tflite')
      ..state = ModelInstallState.error
      ..errorDetail = 'Wrong file: 3 bytes, expected exactly 44893248 '
          '(the pinned DINOv2 artifact). Nothing was installed.';
    final screen = ExperimentalMatchScreen(
      embeddingModel: precomputed(),
      embeddingProvenance:
          'PRECOMPUTED desktop DINOv2 (verified artifact), not on-device',
      catalogLoader: catalogFromAssets,
      modelManager: mgr,
    );
    await _pump(tester, screen);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ExperimentalMatchScreen),
      matchesGoldenFile('goldens/experimental_model_error.png'),
    );
  }, skip: fixtureSkip != null);

  testWidgets('golden: experimental screen with real computed snack result',
      (tester) async {
    final screen = ExperimentalMatchScreen(
      embeddingModel: precomputed(),
      embeddingProvenance:
          'PRECOMPUTED desktop DINOv2 (verified artifact), not on-device',
      catalogLoader: catalogFromAssets,
    );
    await _pump(tester, screen);
    final state =
        tester.state(find.byType(ExperimentalMatchScreen)) as dynamic;
    await tester.runAsync(() => state.analyzePhoto(snackPhoto) as Future<void>);
    // Precache the reference thumbnails, then settle (real async in tests).
    final ctx = tester.element(find.byType(ExperimentalMatchScreen));
    await tester.runAsync(() async {
      for (final id in ['4543112882783', '8410376059373', '7622300331283']) {
        await precacheImage(
            AssetImage('assets/reference_images/$id.jpg'), ctx);
      }
    });
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ExperimentalMatchScreen),
      matchesGoldenFile('goldens/experimental_match_snack.png'),
    );
  }, skip: fixtureSkip != null);
}

class _ControlledModel implements EmbeddingModel {
  _ControlledModel(this.gates);
  final Map<String, Completer<List<double>>> gates;
  @override
  String get modelVersion => 'test-double';
  @override
  Future<List<double>> embed(String imagePath) {
    final c = Completer<List<double>>();
    gates[imagePath] = c;
    return c.future;
  }
}
