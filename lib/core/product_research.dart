import 'dart:convert';

import 'package:http/http.dart' as http;

/// Product research from extracted identifiers (barcode digits or OCR text).
///
/// Design rules:
/// - No API keys, no accounts, no payment: only keyless HTTPS endpoints.
/// - The photo itself NEVER leaves the device. Only the barcode digits or
///   the text the user tapped "research" on are sent, to the sources below.
/// - Every field carries its source URL and a status: verified (came from a
///   source we can link), or notFound (checked, absent). Nothing is invented.
/// - Open Food Facts requires a descriptive User-Agent; requests without one
///   can be rejected.

enum FieldStatus { verified, notFound }

class ReportField {
  const ReportField(this.value, this.status, this.sourceUrl, this.sourceName);

  final String? value;
  final FieldStatus status;
  final String? sourceUrl;
  final String? sourceName;
}

class NewsItem {
  const NewsItem(this.title, this.link, this.source, this.published);

  final String title;
  final String link;
  final String source;
  final String published;
}

class ProductReport {
  ProductReport({
    required this.query,
    required this.queriedAt,
    this.barcode,
    this.name,
    this.brand,
    this.quantity,
    this.origin,
    this.packagingOrigin,
    this.madeIn,
    this.soldIn,
    this.ingredients,
    this.companySummary,
    List<NewsItem>? news,
    List<String>? notes,
  })  : news = news ?? const [],
        notes = notes ?? const [];

  /// What was looked up (barcode digits or the text lines used).
  final String query;
  final DateTime queriedAt;
  final String? barcode;

  ReportField? name;
  ReportField? brand;
  ReportField? quantity;
  ReportField? origin; // origin of INGREDIENTS per OFF, not brand country
  ReportField? packagingOrigin; // OFF `origin`: packaging text, product and/or ingredients mixed
  ReportField? madeIn; // manufacturing places per OFF
  ReportField? soldIn;
  ReportField? ingredients;
  ReportField? companySummary;
  List<NewsItem> news;
  List<String> notes;
}

typedef GetJson = Future<Map<String, dynamic>?> Function(Uri url);
typedef GetText = Future<String?> Function(Uri url);

const _ua =
    'TRACE/1.0 - personal research tool - keyless public APIs';

Future<Map<String, dynamic>?> _defaultJson(Uri url) async {
  final r = await http
      .get(url, headers: {'User-Agent': _ua, 'Accept': 'application/json'})
      .timeout(const Duration(seconds: 12));
  if (r.statusCode != 200) return null;
  return jsonDecode(r.body) as Map<String, dynamic>;
}

Future<String?> _defaultText(Uri url) async {
  final r = await http
      .get(url, headers: {'User-Agent': _ua})
      .timeout(const Duration(seconds: 12));
  if (r.statusCode != 200) return null;
  return r.body;
}

/// Research a product from a barcode (strongest) or free text.
/// Live HTTP [GetJson] for production research calls (tests inject fakes).
Future<Map<String, dynamic>?> fetchJsonLive(Uri url) => _defaultJson(url);

/// [getJson]/[getText] are injectable for tests; defaults hit the live
/// keyless endpoints.
Future<ProductReport> researchProduct({
  String? barcode,
  String? text,
  String? brandHint,
  GetJson? getJson,
  GetText? getText,
  DateTime Function()? clock,
}) async {
  final gj = getJson ?? _defaultJson;
  final gt = getText ?? _defaultText;
  final report = ProductReport(
    query: barcode ?? text ?? '',
    barcode: barcode,
    queriedAt: (clock ?? DateTime.now)(),
  );
  final notes = <String>[];

  // 1) Open Food Facts: barcode hit is an exact identifier match; text
  //    search is a candidate match and stays clearly labeled as such.
  Map<String, dynamic>? product;
  String? offUrl;
  var exact = false;
  if (barcode != null && barcode.isNotEmpty) {
    offUrl =
        'https://world.openfoodfacts.org/api/v2/product/$barcode.json';
    final d = await gj(Uri.parse(
        'https://world.openfoodfacts.org/api/v2/product/$barcode.json'
        '?fields=product_name,brands,quantity,countries,origins,origin,'
        'manufacturing_places,ingredients_text,code'));
    if (d != null && d['status'] == 1) {
      product = d['product'] as Map<String, dynamic>?;
      exact = true;
    } else {
      notes.add('barcode not in Open Food Facts - fell back to text search');
    }
  }
  if (product == null && text != null && text.isNotEmpty) {
    final d = await gj(Uri.parse(
        'https://world.openfoodfacts.org/cgi/search.pl'
        '?search_terms=${Uri.encodeQueryComponent(text)}'
        '&search_simple=1&action=process&json=1&page_size=5'));
    final list = (d?['products'] as List?) ?? const [];
    if (list.isNotEmpty) {
      product = list.first as Map<String, dynamic>;
      offUrl =
          'https://world.openfoodfacts.org/product/${product['code']}';
      notes.add('matched by text search, not an exact identifier - '
          'confirm this is the same product');
    }
  }
  if (product != null && offUrl != null) {
    if (exact) {
      notes.add('barcode matched an entry in a community-maintained database - '
          'it identifies the product line, it does not verify this specific '
          'item is authentic or that contents/ingredients are current');
    }
    String? s(dynamic v) {
      final t = v?.toString().trim();
      return (t == null || t.isEmpty) ? null : t;
    }

    report.name = ReportField(s(product['product_name']), FieldStatus.verified,
        offUrl, 'Open Food Facts community DB${exact ? ' (barcode match)' : ''}');
    report.brand = ReportField(
        s(product['brands']), FieldStatus.verified, offUrl, 'Open Food Facts community DB');
    report.quantity = ReportField(
        s(product['quantity']), FieldStatus.verified, offUrl, 'Open Food Facts community DB');
    report.origin = ReportField(s(product['origins']), FieldStatus.verified,
        offUrl, 'Open Food Facts community DB');
    // OFF `origin` (singular) is free text from the packaging that may mix
    // product and ingredient origin. Kept as its own field, never merged.
    report.packagingOrigin = ReportField(s(product['origin']),
        FieldStatus.verified, offUrl, 'Open Food Facts community DB');
    report.madeIn = ReportField(s(product['manufacturing_places']),
        FieldStatus.verified, offUrl, 'Open Food Facts community DB');
    report.soldIn = ReportField(s(product['countries']), FieldStatus.verified,
        offUrl, 'Open Food Facts community DB');
    final ing = s(product['ingredients_text']);
    report.ingredients = ReportField(
        ing,
        ing == null ? FieldStatus.notFound : FieldStatus.verified,
        offUrl,
        'Open Food Facts community DB');
  } else {
    notes.add('no Open Food Facts match for this product');
  }

  // 2) Wikipedia summary for the brand/company (background, HQ).
  final brandTerm = brandHint ??
      (report.brand?.value?.split(',').first.trim() ?? '');
  if (brandTerm.isNotEmpty) {
    final d = await gj(Uri.parse(
        'https://en.wikipedia.org/api/rest_v1/page/summary/'
        '${Uri.encodeComponent(brandTerm)}'));
    final extract = d?['extract']?.toString();
    final type = d?['type']?.toString();
    final title = d?['title']?.toString() ?? brandTerm;
    if (extract != null && extract.isNotEmpty && type != 'disambiguation') {
      report.companySummary = ReportField(
          extract,
          FieldStatus.verified,
          d?['content_urls']?['desktop']?['page']?.toString() ??
              'https://en.wikipedia.org/wiki/${Uri.encodeComponent(brandTerm)}',
          'Wikipedia article "$title" - check it is the right company');
    }
  }

  // 3) News via Google News RSS (titles + links only). Only when a product
  //    was actually identified - raw OCR text makes noisy, misleading queries.
  final newsQuery = (report.name?.value ?? '').trim();
  if (newsQuery.isNotEmpty) {
    final rss = await gt(Uri.parse(
        'https://news.google.com/rss/search'
        '?q=${Uri.encodeQueryComponent(newsQuery)}&hl=en'));
    if (rss != null) report.news = parseNewsRss(rss);
  }

  // 4) Price: no keyless API gives trustworthy current retail prices.
  report.notes = [
    ...notes,
    'price: no keyless source gives trustworthy current retail prices - '
        'left open rather than guessed; search the product name for local prices',
  ];
  return report;
}

/// Parse Google News RSS into headline items (best-effort, no XML dependency).
List<NewsItem> parseNewsRss(String rss) {
  final items = <NewsItem>[];
  final blocks = RegExp(r'<item>(.*?)</item>', dotAll: true).allMatches(rss);
  for (final b in blocks.take(5)) {
    final item = b.group(1)!;
    String? grab(String tag) {
      final m = RegExp('<$tag[^>]*>(.*?)</$tag>', dotAll: true)
          .firstMatch(item);
      if (m == null) return null;
      var v = m.group(1)!.trim();
      if (v.startsWith('<![CDATA[')) v = v.substring(9, v.length - 3);
      return v;
    }

    final title = grab('title');
    final link = grab('link');
    if (title == null || link == null) continue;
    items.add(NewsItem(
      title,
      link,
      grab('source') ?? '',
      grab('pubDate') ?? '',
    ));
  }
  return items;
}

/// Pick the most product-like lines from raw OCR output: brand-ish tokens,
/// not tiny fragments, not pure symbols. Heuristic, kept visible in the UI.
List<String> pickQueryLines(List<String> ocrLines, {int max = 3}) {
  final cleaned = ocrLines
      .map((l) => l.trim())
      .where((l) => l.length >= 3 && RegExp(r'[A-Za-z\u3040-\u30FF\u4E00-\u9FFF]').hasMatch(l))
      .toList();
  cleaned.sort((a, b) => b.length.compareTo(a.length));
  final seen = <String>{};
  final out = <String>[];
  for (final l in cleaned) {
    final key = l.toLowerCase();
    if (seen.add(key)) out.add(l);
    if (out.length >= max) break;
  }
  return out;
}
