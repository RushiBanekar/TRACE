import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/evidence.dart';
import 'package:workbench/core/forensics.dart';
import 'package:workbench/core/medicine_research.dart';
import 'package:workbench/core/metadata.dart';
import 'package:workbench/core/product_research.dart';
import 'package:workbench/core/report_summary.dart';
import 'package:workbench/ui/forensics_screen.dart';
import 'package:workbench/ui/theme.dart';

import 'exif_fixture.dart';

ReportField _f(String? v, String src) => ReportField(
    v, v == null ? FieldStatus.notFound : FieldStatus.verified,
    'https://example.org/$src', src);

ProductReport _product({String? barcode, bool madeIn = false}) {
  final p = ProductReport(
    query: 'q',
    barcode: barcode,
    queriedAt: DateTime.utc(2026, 11, 29, 3, 30),
  )
    ..name = _f('Fixture Snack', 'Open Food Facts')
    ..madeIn = _f(madeIn ? 'Japan' : null, 'Open Food Facts');
  return p;
}

void main() {
  final bytes = exifJpegFixture();
  final report = analyzeFileBytes('IMG_2041.jpg', bytes);
  final meta = extractMetadata(bytes);

  group('buildReportSummary', () {
    test('labels alone never become an identity', () {
      final s = buildReportSummary(
          report: report,
          visualLabelsShown: true,
          ocrLineCount: 0,
          metadata: meta);
      final unk = s.unresolved.map((l) => l.text).join('\n');
      expect(unk, contains('Object identity is not established'));
      expect(unk, contains('generic categories'));
      expect(unk, contains('Online research has not run'));
      expect(s.established.map((l) => l.text).join('\n'),
          isNot(contains('Product record')));
    });

    test('verified medicine label is not also reported as no identity', () {
      final m = MedicineReport(
          queriedTokens: const ['x'], queriedAt: DateTime.utc(2026, 11, 29))
        ..identity = MedicineIdentity.verified;
      final s = buildReportSummary(
          report: report,
          visualLabelsShown: false,
          ocrLineCount: 4,
          medicine: m,
          researchRun: true);
      expect(s.established.map((l) => l.text).join('\n'),
          contains('match a US label'));
      expect(s.unresolved.map((l) => l.text).join('\n'),
          isNot(contains('Object identity is not established')));
    });

    test('research in progress is not reported as "has not run"', () {
      final s = buildReportSummary(
          report: report,
          visualLabelsShown: false,
          ocrLineCount: 2,
          researching: true);
      final u = s.unresolved.map((l) => l.text).join('\n');
      expect(u, contains('Online research is running'));
      expect(u, isNot(contains('has not run')));
    });

    test('no metadata: absence is stated as unknown, not as a finding', () {
      final s = buildReportSummary(
          report: report,
          visualLabelsShown: false,
          ocrLineCount: 0,
          metadata: MetadataResult(format: 'JPEG'));
      expect(s.unresolved.map((l) => l.text).join('\n'),
          contains('says nothing about the device or date'));
    });

    test('barcode-matched product is labeled an identifier match', () {
      final s = buildReportSummary(
          report: report,
          visualLabelsShown: true,
          ocrLineCount: 3,
          barcode: '4901360000000',
          product: _product(barcode: '4901360000000'),
          researchRun: true);
      final est = s.established.map((l) => l.text).join('\n');
      expect(est, contains('identifier match, not a visual check'));
      expect(s.unresolved.map((l) => l.text).join('\n'),
          isNot(contains('Object identity is not established')));
    });

    test('text-search product is a candidate, not an identification', () {
      final s = buildReportSummary(
          report: report,
          visualLabelsShown: false,
          ocrLineCount: 3,
          product: _product(),
          researchRun: true);
      expect(s.established.map((l) => l.text).join('\n'),
          contains('candidate to confirm, not an identification'));
    });

    ProductReport withFields({String? made, String? origin}) {
      final p = _product(barcode: '1', madeIn: made != null);
      if (made != null) p.madeIn = _f(made, 'Open Food Facts');
      p.origin = _f(origin, 'Open Food Facts');
      return p;
    }

    test('ingredient origin alone never establishes product origin', () {
      final p = withFields(origin: 'Japan');
      final sm = buildReportSummary(
          report: report,
          visualLabelsShown: false,
          ocrLineCount: 3,
          barcode: '1',
          product: p,
          researchRun: true);
      final e = sm.established.map((l) => l.text).join('\n');
      final u = sm.unresolved.map((l) => l.text).join('\n');
      expect(e, contains('ingredients origin (OFF origins): Japan'));
      expect(e, contains('different'));
      expect(u, contains('Product country of origin is not established'));
    });

    test('packaging origin text is shown literally and does not establish product origin', () {
      final p = withFields();
      p.packagingOrigin = _f('Made in Korea', 'Open Food Facts');
      final sm = buildReportSummary(
          report: report,
          visualLabelsShown: false,
          ocrLineCount: 3,
          barcode: '1',
          product: p,
          researchRun: true);
      expect(sm.established.map((l) => l.text).join('\n'),
          contains('origin text on packaging (OFF origin)'));
      expect(sm.unresolved.map((l) => l.text).join('\n'),
          contains('Product country of origin is not established'));
    });

    String unk(ProductReport p) => buildReportSummary(
            report: report,
            visualLabelsShown: false,
            ocrLineCount: 3,
            barcode: '1',
            product: p,
            researchRun: true)
        .unresolved
        .map((l) => l.text)
        .join('\n');

    test('neither field stated: both stay unknown, never a claim', () {
      final u = unk(withFields());
      expect(u, contains('Product country of origin is not established'));
      expect(u, contains('Origin of ingredients is not stated'));
    });

    test('only manufacturing place known: product origin and ingredient origin stay unresolved', () {
      final u = unk(withFields(made: 'Japan'));
      expect(u, contains('Product country of origin is not established'));
      expect(u, contains('Origin of ingredients is not stated'));
    });

    test('only ingredient origin known: manufacturing stays unresolved', () {
      final u = unk(withFields(origin: 'Japan'));
      expect(u, contains('Product country of origin is not established'));
      expect(u, isNot(contains('Origin of ingredients is not stated')));
    });
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    final jb = FontLoader('JetBrainsMono')
      ..addFont(rootBundle.load('assets/fonts/JetBrainsMono.ttf'));
    await jb.load();
    final jp = FontLoader('NotoSansJP')
      ..addFont(rootBundle.load('assets/fonts/NotoSansJP-Regular.ttf'));
    await jp.load();
    tester.view.physicalSize = const Size(390, 1500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: hackerTheme(),
      home: Scaffold(
          body: SafeArea(
              child: ListView(
                  padding: const EdgeInsets.all(16), children: [child]))),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('golden: unresolved object (labels + OCR, no research)',
      (tester) async {
    await pump(
      tester,
      ForensicsResultView(
        report: report,
        sha256: sha256Hex(bytes),
        metadata: MetadataResult(format: 'JPEG'),
        visual: const VisualLabels([('Snack', 0.82), ('Food', 0.77)]),
        text: const TextLines(['SAMPLE LINE ONE', 'SAMPLE LINE TWO']),
      ),
    );
    expect(find.textContaining('Object identity is not established'),
        findsOneWidget);
    await expectLater(find.byType(ForensicsResultView),
        matchesGoldenFile('goldens/forensics_summary_unresolved.png'));
  });

  testWidgets('golden: product via barcode, dated news, unknown origin',
      (tester) async {
    final p = _product(barcode: '4901360000000')
      ..news = const [
        NewsItem('Fixture headline', 'https://news.example/1', 'Example News',
            'Sat, 28 Nov 2026'),
        NewsItem('Undated fixture headline', 'https://news.example/2', '', ''),
      ];
    await pump(
      tester,
      ForensicsResultView(
        report: report,
        sha256: sha256Hex(bytes),
        metadata: extractMetadata(bytes),
        visual: const VisualLabels([('Snack', 0.82)]),
        text: const TextLines(['SAMPLE LINE ONE']),
        barcode: '4901360000000',
        product: p,
      ),
    );
    expect(find.textContaining('identifier match'), findsOneWidget);
    expect(find.textContaining('(Example News, Sat, 28 Nov 2026)'),
        findsOneWidget);
    expect(find.textContaining('no source/date given'), findsOneWidget);
    await expectLater(find.byType(ForensicsResultView),
        matchesGoldenFile('goldens/forensics_summary_product.png'));
  });
}
