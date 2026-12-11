import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/product_research.dart';

/// SYNTHETIC canned API payloads - fixtures for parser tests, not real
/// product data from the live sources.
const _offBarcodeJson = '''
{"status": 1, "product": {
  "code": "0000000000000",
  "product_name": "Test Snack Stars",
  "brands": "Acme Foods",
  "quantity": "25 g",
  "origins": "Japan",
  "origin": "Product of Japan",
  "manufacturing_places": "Osaka, Japan",
  "countries": "France, Spain",
  "ingredients_text": ""
}}
''';

const _offSearchJson = '''
{"count": 1, "products": [{
  "code": "0000000000001",
  "product_name": "Test Snack Stars",
  "brands": "Acme Foods",
  "quantity": "25 g",
  "origins": "Japan",
  "countries": "Japan",
  "ingredients_text": "corn grits, sugar, cocoa"
}]}
''';

const _wikiJson = '''
{"extract": "Acme Foods is a fictional test company.",
 "content_urls": {"desktop": {"page": "https://en.wikipedia.org/wiki/Acme_Foods"}}}
''';

const _rss = '''
<rss version="2.0"><channel>
<item><title>Snack anniversary edition launches</title>
<link>https://news.example/1</link><source>Example News</source>
<pubDate>Sat, 28 Nov 2026 00:00:00 GMT</pubDate></item>
<item><title><![CDATA[Second headline <b>bold</b>]]></title>
<link>https://news.example/2</link><source>Wire</source>
<pubDate>Fri, 27 Nov 2026 00:00:00 GMT</pubDate></item>
</channel></rss>
''';

void main() {
  group('researchProduct', () {
    test('barcode path marks exact match and surfaces sources', () async {
      final r = await researchProduct(
        barcode: '0000000000000',
        getJson: (u) async {
          if (u.host == 'world.openfoodfacts.org') {
            return _json(_offBarcodeJson);
          }
          if (u.host == 'en.wikipedia.org') return _json(_wikiJson);
          return null;
        },
        getText: (u) async => u.host == 'news.google.com' ? _rss : null,
      );
      expect(r.name!.value, 'Test Snack Stars');
      expect(r.name!.sourceName, contains('barcode match'));
      expect(r.name!.sourceUrl, contains('openfoodfacts.org'));
      expect(r.origin!.value, 'Japan');
      expect(r.madeIn!.value, 'Osaka, Japan');
      expect(r.packagingOrigin!.value, 'Product of Japan');
      expect(r.notes.join(' '), contains('community-maintained'));
      expect(r.brand!.value, 'Acme Foods');
      // empty ingredients_text -> explicit notFound, never invented
      expect(r.ingredients!.status, FieldStatus.notFound);
      expect(r.ingredients!.value, isNull);
      expect(r.companySummary!.value, contains('fictional test company'));
      expect(r.companySummary!.sourceUrl, contains('wikipedia.org'));
      expect(r.news.length, 2);
      expect(r.notes.join(' '), contains('price'));
    });

    test('text path labels the match as a candidate to confirm', () async {
      final r = await researchProduct(
        text: 'Test Snack Stars Acme',
        getJson: (u) async {
          if (u.path.contains('search.pl')) return _json(_offSearchJson);
          return null;
        },
        getText: (u) async => null,
      );
      expect(r.name!.value, 'Test Snack Stars');
      expect(r.notes.join(' '), contains('text search'));
      expect(r.ingredients!.status, FieldStatus.verified);
    });

    test('no match anywhere degrades to explicit emptiness', () async {
      final r = await researchProduct(
        text: 'nonexistent product xyzzy',
        getJson: (u) async => null,
        getText: (u) async => null,
      );
      expect(r.name, isNull);
      expect(r.notes.join(' '), contains('no Open Food Facts match'));
    });
  });

  group('source guards', () {
    test('wikipedia disambiguation page is not presented as maker background', () async {
      final r = await researchProduct(
        barcode: '0000000000000',
        getJson: (u) async {
          if (u.host == 'world.openfoodfacts.org') return _json(_offBarcodeJson);
          if (u.host == 'en.wikipedia.org') {
            return _json('{"type":"disambiguation","extract":"Acme may refer to several things."}');
          }
          return null;
        },
        getText: (u) async => null,
      );
      expect(r.companySummary, isNull);
    });

    test('news is skipped when no product was identified', () async {
      var newsCalled = false;
      final r = await researchProduct(
        text: 'unmatched noise text',
        getJson: (u) async => null,
        getText: (u) async {
          newsCalled = true;
          return null;
        },
      );
      expect(r.name, isNull);
      expect(newsCalled, isFalse);
    });
  });

  group('parseNewsRss', () {
    test('extracts items with CDATA handling', () {
      final items = parseNewsRss(_rss);
      expect(items.length, 2);
      expect(items[0].title, contains('anniversary'));
      expect(items[1].title, contains('Second headline'));
      expect(items[0].source, 'Example News');
    });

    test('garbage input yields no items, no crash', () {
      expect(parseNewsRss('not xml at all'), isEmpty);
    });
  });

  group('pickQueryLines', () {
    test('prefers longer alphanumeric lines, drops noise', () {
      final lines = pickQueryLines(['!!', 'ok', 'BANDAI NAMCO', 'Tohato', 'ab']);
      expect(lines.first, 'BANDAI NAMCO');
      expect(lines, contains('Tohato'));
      expect(lines, isNot(contains('!!')));
      expect(lines, isNot(contains('ab')));
    });

    test('keeps Japanese text lines', () {
      final lines = pickQueryLines(['チョコレート味', 'xx']);
      expect(lines.first, 'チョコレート味');
    });

    test('dedupes and caps at max', () {
      final lines =
          pickQueryLines(['Tohato', 'Tohato', 'Acme', 'Bandai', 'Orion'], max: 3);
      expect(lines.length, 3);
    });
  });
}

Map<String, dynamic> _json(String s) =>
    jsonDecode(s) as Map<String, dynamic>;
