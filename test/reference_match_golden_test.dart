import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/reference_match.dart';
import 'package:workbench/ui/reference_match_section.dart';
import 'package:workbench/ui/theme.dart';

const kModelVersion = 'dinov2-vit-s14-litert-fp16@c0697093';

ReferenceCatalog _manifestCatalog() {
  final rows = jsonDecode(
    File('test/fixtures/reference_catalog.json').readAsStringSync(),
  ) as List<dynamic>;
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
      home: Scaffold(
        backgroundColor: HackerColors.bg,
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: child,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // Deterministic fixture embeddings, not native inference.
  Map<String, List<double>> fakeEmbeddings(ReferenceCatalog cat) {
    final ids = cat.products.map((p) => p.id).toList();
    final out = <String, List<double>>{};
    for (var i = 0; i < ids.length; i++) {
      final v = List<double>.filled(ids.length, 0.0);
      v[i] = 1.0;
      out[ids[i]] = v;
    }
    return out;
  }

  List<double> queryToward(int dim) {
    final v = List<double>.filled(dim, 0.0);
    v[0] = 1.0;
    v[1] = 0.55;
    v[2] = 0.30;
    return v;
  }

  testWidgets('reference match section states', (tester) async {
    final cat = _manifestCatalog();
    final m = ReferenceMatcher(
      catalog: cat,
      store: EmbeddingStore(
          modelVersion: kModelVersion, vectors: fakeEmbeddings(cat)),
    );
    final dim = cat.products.length;

    final scenarios = <String, ReferenceMatchResult>{
      'candidates_transcribed_lead': m.match(
        queryToward(dim),
        queryCategory: cat.products.first.category,
        lead: IdentityLead(
          kind: IdentityLeadKind.barcodeTranscription,
          value: cat.products.first.id,
          productId: cat.products.first.id,
        ),
      ),
      'conflict_with_scanned_lead': m.match(
        queryToward(dim),
        queryCategory: cat.products.first.category,
        lead: IdentityLead(
          kind: IdentityLeadKind.barcodeScan,
          value: cat.products[1].id,
          productId: cat.products[1].id,
        ),
      ),
      'identifier_agreement': m.match(
        queryToward(dim),
        queryCategory: cat.products.first.category,
        lead: IdentityLead(
          kind: IdentityLeadKind.barcodeScan,
          value: cat.products.first.id,
          productId: cat.products.first.id,
        ),
      ),
      'no_references': ReferenceMatcher(
        catalog: const ReferenceCatalog(
          products: [],
          coverageDescription:
              '18 food products (snacks/biscuits slice only)',
          sourceDescription: 'test',
          catalogVersion: 'off-snapshot-2026-11-28',
          expectedModelVersion: kModelVersion,
        ),
        store: const EmbeddingStore(
            modelVersion: kModelVersion, vectors: {}),
      ).match(queryToward(dim)),
      'unavailable': const ReferenceMatchResult(
        state: ReferenceMatchState.unavailable,
        coverageDescription: '18 food products (snacks/biscuits slice only)',
        note: 'No connection; reference data could not be refreshed. '
            'Nothing was matched.',
      ),
    };

    for (final entry in scenarios.entries) {
      await _pump(tester, ReferenceMatchSection(result: entry.value));
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/reference_match_${entry.key}.png'),
      );
    }
  });
}
