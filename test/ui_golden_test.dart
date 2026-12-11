import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/forensics.dart';
import 'package:workbench/core/medicine_research.dart';
import 'package:workbench/core/metadata.dart';
import 'package:workbench/core/place_research.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workbench/core/product_research.dart';
import 'package:workbench/main.dart';
import 'package:workbench/ui/decoder_screen.dart';
import 'package:workbench/ui/forensics_screen.dart';

import 'exif_fixture.dart';
import 'live_capture_fixture.dart';
import 'medicine_place_fixtures.dart';
import 'dart:convert';
import 'package:workbench/ui/theme.dart';

/// Pumps a widget at Oppo-class phone size with the bundled Roboto Mono
/// font actually loaded, so goldens show real text, not Ahem blocks.
Future<void> _pumpAtPhoneSize(WidgetTester tester, Widget child) async {
  final jetBrains = FontLoader('JetBrainsMono')
    ..addFont(rootBundle.load('assets/fonts/JetBrainsMono.ttf'));
  await jetBrains.load();
  // Bundled Japanese fallback - same asset the app ships, so goldens render
  // the glyphs a device would see.
  final notoJp = FontLoader('NotoSansJP')
    ..addFont(rootBundle.load('assets/fonts/NotoSansJP-Regular.ttf'));
  await notoJp.load();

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

const _tylenolOcrWithNdc = [
  'TYLENOL Extra Strength',
  'acetaminophen 500 mg',
  'tablet form',
  'oral use',
  'NDC 50580-590-10',
];

void main() {
  testWidgets('dashboard renders the hacker theme', (tester) async {
    await _pumpAtPhoneSize(tester, const TraceApp());
    await expectLater(
      find.byType(TraceApp),
      matchesGoldenFile('goldens/dashboard.png'),
    );
  });

  testWidgets('forensics entry screen offers camera and file pick', (tester) async {
    await _pumpAtPhoneSize(tester, const ForensicsScreen());
    await expectLater(
      find.byType(ForensicsScreen),
      matchesGoldenFile('goldens/forensics_entry.png'),
    );
  });

  testWidgets('forensics shows a file report', (tester) async {
    // EXIF JPEG with device tags + GPS: exercises structured metadata.
    final report = analyzeFileBytes('IMG_2041.jpg', exifJpegFixture());
    await _pumpAtPhoneSize(
      tester,
      Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ForensicsResultView(
                report: report,
                metadata: extractMetadata(exifJpegFixture()),
                visual: const VisualLabels([('Laptop', 0.86), ('Desk', 0.71)]),
              ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(ForensicsResultView),
      matchesGoldenFile('goldens/forensics_result.png'),
    );
  });

  testWidgets('product research card shows sourced fields', (tester) async {
    // SYNTHETIC canned report fixture - not live research output.
    final r = ProductReport(
      query: '0000000000000',
      barcode: '0000000000000',
      queriedAt: DateTime(2026, 11, 28),
    )
      ..name = const ReportField('Test Snack Stars', FieldStatus.verified,
          'https://world.openfoodfacts.org/product/0000000000000',
          'Open Food Facts (barcode match)')
      ..brand = const ReportField('Acme Foods', FieldStatus.verified,
          'https://world.openfoodfacts.org/product/0000000000000',
          'Open Food Facts')
      ..origin = const ReportField('Japan', FieldStatus.verified,
          'https://world.openfoodfacts.org/product/0000000000000',
          'Open Food Facts')
      ..ingredients = const ReportField(null, FieldStatus.notFound,
          'https://world.openfoodfacts.org/product/0000000000000',
          'Open Food Facts')
      ..companySummary = const ReportField(
          'Acme Foods is a fictional test company.', FieldStatus.verified,
          'https://en.wikipedia.org/wiki/Acme_Foods', 'Wikipedia')
      ..news = const [
        NewsItem('Snack anniversary edition launches',
            'https://news.example/1', 'Example News', 'Sat, 28 Nov 2026'),
      ];
    await _pumpAtPhoneSize(
      tester,
      Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [ProductResearchView(report: r)],
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(ProductResearchView),
      matchesGoldenFile('goldens/product_research.png'),
    );
  });

  testWidgets('full forensics flow: fixture text/barcode + real fetched report',
      (tester) async {
    // OCR lines + barcode: fixture-derived from the user's snack photo.
    // Product data: REAL, captured live from OFF/Wikipedia 2026-11-28
    // (see live_capture_fixture.dart). News skipped (no live capture).
    final live = await researchProduct(
      clock: () => DateTime.utc(2026, 11, 28, 12),
      barcode: chocobiBarcode,
      getJson: (u) async {
        if (u.host == 'world.openfoodfacts.org') {
          return jsonDecode(liveOffJson) as Map<String, dynamic>;
        }
        if (u.host == 'en.wikipedia.org') {
          return {
            'type': 'standard',
            'title': 'Tohato',
            'extract': liveWikiExtract,
            'content_urls': {
              'desktop': {'page': liveWikiUrl}
            },
          };
        }
        return null;
      },
      getText: (u) async => null,
    );
    final report = analyzeFileBytes('IMG-WA0028.jpg', exifJpegFixture());
    await _pumpAtPhoneSize(
      tester,
      Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ForensicsResultView(
                report: report,
                metadata: extractMetadata(exifJpegFixture()),
                visual: const VisualLabels([('Food', 0.56), ('Toy', 0.54)]),
                text: const TextLines(chocobiOcrLines),
                barcode: chocobiBarcode,
                product: live,
              ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(ForensicsResultView),
      matchesGoldenFile('goldens/forensics_full_flow.png'),
    );
  });

  testWidgets('research error state is explicit', (tester) async {
    final report = analyzeFileBytes('IMG-WA0028.jpg', exifJpegFixture());
    await _pumpAtPhoneSize(
      tester,
      Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ForensicsResultView(
                report: report,
                metadata: extractMetadata(exifJpegFixture()),
                text: const TextLines(chocobiOcrLines),
                barcode: chocobiBarcode,
                researching: true,
              ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(ForensicsResultView),
      matchesGoldenFile('goldens/forensics_researching.png'),
    );
  });

  testWidgets('medicine flow: verified Tylenol from photo text', (tester) async {
    // Medicine result from the REAL captured openFDA fixture
    // (medicine_place_fixtures.dart, 2026-11-28). OCR lines supply
    // strength+formulation+route so identity is fully confirmed.
    final med = await researchMedicine(
      _tylenolOcrWithNdc,
      getJson: (u) async =>
          jsonDecode(liveFdaTylenolJson) as Map<String, dynamic>,
    );
    expect(med.identity, MedicineIdentity.verified);
    expect(med.marketMatched, isTrue);
    expect(_tylenolOcrWithNdc.join(' '), contains('50580-590'));
    final report = analyzeFileBytes('IMG-tylenol.jpg', exifJpegFixture());
    await _pumpAtPhoneSize(
      tester,
      Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ForensicsResultView(
                report: report,
                metadata: extractMetadata(exifJpegFixture()),
                text: const TextLines(_tylenolOcrWithNdc),
                medicine: med,
              ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(ForensicsResultView),
      matchesGoldenFile('goldens/forensics_medicine.png'),
    );
  });

  testWidgets('medicine flow: Tylenol text match, NO NDC: directions withheld', (tester) async {
    // Medicine result from the REAL captured openFDA fixture
    // (medicine_place_fixtures.dart, 2026-11-28). OCR lines supply
    // strength+formulation+route so identity is fully confirmed.
    final med = await researchMedicine(
      const [
        'TYLENOL Extra Strength',
        'acetaminophen 500 mg',
        'tablet form',
        'oral use',
      ],
      getJson: (u) async =>
          jsonDecode(liveFdaTylenolJson) as Map<String, dynamic>,
    );
    expect(med.identity, MedicineIdentity.verified);
    expect(med.directions, isNull);
    final report = analyzeFileBytes('IMG-tylenol.jpg', exifJpegFixture());
    await _pumpAtPhoneSize(
      tester,
      Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ForensicsResultView(
                report: report,
                metadata: extractMetadata(exifJpegFixture()),
                text: const TextLines([
                  'TYLENOL Extra Strength',
                  'acetaminophen 500 mg',
                  'tablet form',
                  'oral use',
                ]),
                medicine: med,
              ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(ForensicsResultView),
      matchesGoldenFile('goldens/forensics_medicine_no_ndc.png'),
    );
  });

  testWidgets('place flow: GPS in file -> address + landmark candidates',
      (tester) async {
    // Place result from REAL captured Nominatim/GeoSearch fixtures.
    SharedPreferences.setMockInitialValues({});
    resetGeoCacheForTest();
    final place = await researchPlace(18.52, 73.85, getJson: (u) async {
      if (u.host == 'nominatim.openstreetmap.org') {
        return jsonDecode(liveNominatimJson) as Map<String, dynamic>;
      }
      return jsonDecode(liveGeosearchJson) as Map<String, dynamic>;
    });
    final report = analyzeFileBytes('IMG-gps.jpg', exifJpegFixture());
    await _pumpAtPhoneSize(
      tester,
      Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ForensicsResultView(
                report: report,
                metadata: extractMetadata(exifJpegFixture()),
                place: place,
                gpsInFile: true,
              ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(ForensicsResultView),
      matchesGoldenFile('goldens/forensics_place.png'),
    );
  });

  testWidgets('decoder shows a decoded result', (tester) async {
    await _pumpAtPhoneSize(tester, const DecoderScreen());
    await tester.enterText(find.byType(TextField), 'aGVsbG8gd29ybGQ=');
    await tester.tap(find.text('[ RUN ]'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(DecoderScreen),
      matchesGoldenFile('goldens/decoder_result.png'),
    );
  });
}
