import 'product_research.dart';

/// Identity confidence for a medicine match.
///
/// - notFound: no label whole-word-matched any OCR token, or every match was
///   ambiguous. NOTHING is shown as a product.
/// - brandOnly: a label's brand name whole-word-matched, but strength and/or
///   formulation and/or route could not all be verified against the actual
///   photo text. Identity-level fields may be shown; uses and directions are
///   ALWAYS suppressed in this state.
/// - verified: brand matched AND strength, formulation and route were each
///   found in the actual supplied photo text. Uses/directions may be shown,
///   still verbatim from the label, never generated.
/// - ambiguous: multiple distinct products matched (or multiple medicines in
///   one photo verified). Nothing is shown; the UI explains why.
enum MedicineIdentity { notFound, brandOnly, verified, ambiguous }

/// One medicine identification result from openFDA drug labels.
///
/// Safety rules baked in (acceptance checklist + 2026-11-28 review):
/// - A product is selected ONLY by a whole-word match on its brand name.
///   A generic/substance token (e.g. "acetaminophen") never selects a
///   branded product.
/// - "Food lookup failed" is NOT evidence for medicine; the match stands
///   on its own verification only.
/// - Uses and directions appear only when strength, formulation and route
///   are all confirmed in the actual supplied text. Label text is quoted
///   verbatim; the app never generates dosing advice, and label uses are
///   not guaranteed cures.
/// - openFDA labels are US-market; an Indian-market brand that misses is
///   unsupported, never mapped to a lookalike US product.
class MedicineReport {
  MedicineReport({required this.queriedTokens, required this.queriedAt});

  final List<String> queriedTokens;
  final DateTime queriedAt;

  MedicineIdentity identity = MedicineIdentity.notFound;

  /// Short reason string for the UI when notFound/brandOnly/ambiguous.
  String note = 'no medicine label matched the text';

  ReportField? brand;
  ReportField? generic;
  ReportField? manufacturer;
  ReportField? activeIngredient;
  ReportField? uses;
  ReportField? directions;
  ReportField? warnings;

  /// True only when an NDC printed in the photo text matches this label
  /// record's NDCs. That is the one grounded tie between the physical product
  /// and the US record. Without it, directions are NOT shown as applicable.
  bool marketMatched = false;

  /// Why directions are absent although identity text matched, when so.
  String? directionsNote;

  bool get showAny =>
      identity == MedicineIdentity.brandOnly ||
      identity == MedicineIdentity.verified;

  static const sourceName = 'openFDA drug label (US market)';
  static const sourceNote =
      'US label database. A brand sold in India may be absent - that means '
      'unsupported here, not that it is fake or identical to a US product.';
}

bool _wholeWord(String haystack, String needle) {
  if (haystack.isEmpty) return false;
  final re = RegExp('(^|[^A-Za-z])${RegExp.escape(needle)}([^A-Za-z]|\$)',
      caseSensitive: false);
  return re.hasMatch(haystack);
}

/// Extracts medicine-candidate tokens from OCR lines: alphabetic words of
/// 4+ letters, longest first, deduplicated, capped to bound API calls.
List<String> medicineCandidates(List<String> ocrLines, {int max = 6}) {
  final out = <String>[];
  for (final line in ocrLines) {
    for (final w in line.split(RegExp(r'[^A-Za-z]+'))) {
      if (w.length >= 4 &&
          !out.any((e) => e.toUpperCase() == w.toUpperCase())) {
        out.add(w);
      }
    }
  }
  out.sort((a, b) => b.length.compareTo(a.length));
  return out.take(max).toList();
}

final _strengthRe =
    RegExp(r'(\d+(?:\.\d+)?)\s*(mg|mcg|g|ml|%)', caseSensitive: false);

const _formWords = [
  'tablet', 'tablets', 'caplet', 'caplets', 'capsule', 'capsules', 'gelcap',
  'gelcaps', 'geltab', 'liquid', 'syrup', 'suspension', 'chewable', 'powder',
  'cream', 'ointment', 'spray', 'patch', 'drops', 'lotion', 'solution',
];

/// Whole-word / whole-number matching against ORIGINAL OCR text. Plain
/// substring checks let "500 mg" match inside "1500 mg" and "oral" match
/// inside "floral".
bool _hasWord(String text, String word) =>
    RegExp('(^|[^a-z])${RegExp.escape(word)}([^a-z]|\$)').hasMatch(text);

/// "500 mg" and "500mg" are the same printed strength. Numbers must not be
/// part of a longer number (1500 mg, 0.5 mg vs 5 mg).
String _compactStrength(String s) => s.toLowerCase().replaceAll(' ', '');

bool _hasStrength(String ocrText, String strength) {
  final m = RegExp(r'^(\d+(?:\.\d+)?)\s*(mg|mcg|g|ml|%)$').firstMatch(strength);
  if (m == null) return false;
  final re = RegExp(
      '(^|[^0-9.])${RegExp.escape(m.group(1)!)}\\s*${RegExp.escape(m.group(2)!)}(?![a-z])');
  return re.hasMatch(ocrText);
}

/// Every mass strength (mg/mcg) printed in the OCR text, compacted.
Set<String> _ocrMassStrengths(String ocrText) => {
      for (final m in RegExp(r'(?<![0-9.])(\d+(?:\.\d+)?)\s*(mg|mcg)(?![a-z])')
          .allMatches(ocrText))
        _compactStrength('${m.group(1)}${m.group(2)}')
    };

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Strength as printed on the label's active-ingredient line, e.g. "500 mg".
String? _labelStrength(String activeIngredient) {
  final m = _strengthRe.firstMatch(activeIngredient);
  return m == null ? null : _norm(m.group(0)!);
}

/// Every strength on the label's active-ingredient text (combination
/// products list several; all must appear in the photo text).
List<String> _labelStrengths(String activeIngredient) => [
      for (final m in _strengthRe.allMatches(activeIngredient))
        _norm(m.group(0)!)
    ];

/// Formulation words found in the label's own text.
List<String> _labelForms(String labelText) {
  final n = _norm(labelText);
  return [for (final f in _formWords) if (n.contains(f)) f];
}

class _Candidate {
  _Candidate(this.raw, this.brandName, this.setId, this.strength,
      this.allStrengths, this.forms, this.routes, this.ndcs, this.labelText,
      this.labelUrl);
  final Map<String, dynamic> raw;
  final String brandName;
  final String setId;
  final String? strength;
  final List<String> allStrengths;
  final List<String> forms;
  final List<String> routes;
  final List<String> ndcs;
  final String labelText;
  final String labelUrl;
}

/// Queries openFDA drug labels for candidate tokens with strict identity
/// verification. [getJson] injects the HTTP layer (tests supply captures).
Future<MedicineReport> researchMedicine(
  List<String> ocrLines, {
  required Future<Map<String, dynamic>?> Function(Uri) getJson,
}) async {
  final tokens = medicineCandidates(ocrLines);
  final report =
      MedicineReport(queriedTokens: tokens, queriedAt: DateTime.now());
  final ocrText = _norm(ocrLines.join(' '));

  final verified = <_Candidate>[];
  _Candidate? brandOnly;
  final matchedSetIds = <String>{};

  for (final token in tokens) {
    final uri = Uri.https('api.fda.gov', '/drug/label.json', {
      'search': 'openfda.brand_name:"${token.toUpperCase()}"',
      'limit': '5',
    });
    Map<String, dynamic>? j;
    try {
      j = await getJson(uri);
    } catch (_) {
      j = null;
    }
    final results = (j?['results'] as List?) ?? const [];

    String first(dynamic v) =>
        v is List && v.isNotEmpty ? v.first.toString() : '';
    String labelField(Map<String, dynamic> r, String key) {
      final v = r[key];
      if (v is List && v.isNotEmpty) return v.first.toString();
      return '';
    }

    // Brand-name whole-word match ONLY - a generic/substance token can
    // never select a branded product.
    final cands = <_Candidate>[];
    for (final e in results) {
      final r = (e as Map).cast<String, dynamic>();
      final of = (r['openfda'] as Map?)?.cast<String, dynamic>() ?? const {};
      final brand = first(of['brand_name']);
      if (!_wholeWord(brand, token)) continue;
      final labelText = [
        labelField(r, 'package_label_principal_display_panel'),
        labelField(r, 'spl_product_data_elements'),
        labelField(r, 'purpose'),
        labelField(r, 'active_ingredient'),
      ].join(' ');
      cands.add(_Candidate(
        r,
        brand,
        first(of['spl_set_id']).isNotEmpty
            ? first(of['spl_set_id'])
            : '${r['id']}',
        _labelStrength(labelField(r, 'active_ingredient')),
        _labelStrengths(labelField(r, 'active_ingredient')),
        _labelForms(labelText),
        [
          for (final v in (of['route'] as List? ?? const []))
            _norm(v.toString())
        ],
        [
          for (final k in ['product_ndc', 'package_ndc'])
            for (final v in (of[k] as List? ?? const [])) v.toString()
        ],
        labelText,
        'https://api.fda.gov/drug/label.json?search=openfda.brand_name:%22${Uri.encodeComponent(brand.toUpperCase())}%22&limit=1',
      ));
    }
    if (cands.isEmpty) continue;

    // Disambiguate same brand / different strengths using the photo text.
    var pool = cands;
    final distinctStrengths =
        pool.map((c) => c.strength).whereType<String>().toSet();
    if (distinctStrengths.length > 1) {
      final byStrength = pool
          .where((c) => c.strength != null && _hasStrength(ocrText, c.strength!))
          .toList();
      if (byStrength.length == 1) {
        pool = byStrength;
      } else {
        report.identity = MedicineIdentity.ambiguous;
        report.note =
            'multiple variants of "$token" (different strengths) - cannot pick one from the photo text';
        return report;
      }
    }
    final distinctProducts = pool.map((c) => c.setId).toSet();
    if (distinctProducts.length > 1) {
      // Conflicting labels for the same brand: refuse to choose.
      final strengths = pool.map((c) => c.strength).toSet();
      if (strengths.length > 1) {
        report.identity = MedicineIdentity.ambiguous;
        report.note =
            'conflicting labels for "$token" - cannot pick one from the photo text';
        return report;
      }
    }

    final c = pool.first;
    matchedSetIds.add(c.setId);
    // Strict identity: strength, formulation AND route confirmed in the
    // actual supplied text. A conflicting form word in the photo text also
    // blocks verification.
    // Every label strength must be printed in the photo text as a whole
    // number+unit, and the photo must not print any OTHER mass strength
    // (a conflicting or extra strength blocks verification).
    final strengthOk = c.allStrengths.isNotEmpty &&
        c.allStrengths.every((st) => _hasStrength(ocrText, st));
    final labelMass = {
      for (final st in c.allStrengths)
        if (RegExp(r'(mg|mcg)$').hasMatch(st)) _compactStrength(st)
    };
    final strengthConflict =
        _ocrMassStrengths(ocrText).any((st) => !labelMass.contains(st));
    // A form word preceded by a quantity ("50 tablets") is a count, not
    // confirmed dosage form - strip those before matching form evidence.
    final ocrNoCounts =
        RegExp('\\d+(?:\\.\\d+)?\\s*(?:${_formWords.join('|')})')
            .allMatches(ocrText)
            .fold<String>(ocrText, (t, m) => t.replaceAll(m.group(0)!, ' '));
    final formsOk =
        c.forms.isNotEmpty && c.forms.any((f) => _hasWord(ocrNoCounts, f));
    final conflicts = _formWords
        .any((f) => _hasWord(ocrNoCounts, f) && !c.forms.contains(f));
    final routesOk =
        c.routes.isNotEmpty && c.routes.any((r) => _hasWord(ocrText, r));
    final fullyVerified =
        strengthOk && !strengthConflict && formsOk && routesOk && !conflicts;
    if (fullyVerified) {
      if (!verified.any((v) => v.setId == c.setId)) verified.add(c);
    } else {
      brandOnly ??= c;
    }
  }

  // Two different products named in one photo: never pick one, even when
  // neither reached full verification.
  if (verified.length > 1 || matchedSetIds.length > 1) {
    report.identity = MedicineIdentity.ambiguous;
    report.note =
        'more than one medicine matched the photo text - not showing details';
    return report;
  }

  final chosen = verified.isNotEmpty ? verified.first : brandOnly;
  if (chosen == null) return report; // notFound

  String first(dynamic v) =>
      v is List && v.isNotEmpty ? v.first.toString() : '';
  String labelField(String key) {
    final v = chosen.raw[key];
    if (v is List && v.isNotEmpty) {
      final t = v.first.toString();
      return t.length > 600 ? '${t.substring(0, 600)}...' : t;
    }
    return '';
  }

  final of =
      (chosen.raw['openfda'] as Map?)?.cast<String, dynamic>() ?? const {};
  report.identity =
      verified.isNotEmpty ? MedicineIdentity.verified : MedicineIdentity.brandOnly;
  report.brand = ReportField(chosen.brandName, FieldStatus.verified,
      chosen.labelUrl, MedicineReport.sourceName);
  final generic = first(of['generic_name']);
  if (generic.isNotEmpty) {
    report.generic = ReportField(
        generic, FieldStatus.verified, chosen.labelUrl, MedicineReport.sourceName);
  }
  final mfr = first(of['manufacturer_name']);
  if (mfr.isNotEmpty) {
    report.manufacturer = ReportField(
        mfr, FieldStatus.verified, chosen.labelUrl, MedicineReport.sourceName);
  }
  final active = labelField('active_ingredient');
  if (active.isNotEmpty) {
    report.activeIngredient = ReportField(
        active, FieldStatus.verified, chosen.labelUrl, MedicineReport.sourceName);
  }
  final warn = labelField('warnings');
  if (warn.isNotEmpty) {
    report.warnings = ReportField(
        warn, FieldStatus.verified, chosen.labelUrl, MedicineReport.sourceName);
  }
  if (verified.isNotEmpty) {
    final uses = labelField('indications_and_usage');
    if (uses.isNotEmpty) {
      report.uses = ReportField(
          uses, FieldStatus.verified, chosen.labelUrl, MedicineReport.sourceName);
    }
    // Directions need a grounded tie between THIS product and the US record.
    // Matching brand + strength + form + route text is not enough: the same
    // brand can be sold with different directions in another market.
    final ndcMatch = chosen.ndcs.any((n) => RegExp(
            '(^|[^0-9-])${RegExp.escape(n)}(?![0-9])')
        .hasMatch(ocrText));
    report.marketMatched = ndcMatch;
    final dir = labelField('dosage_and_administration');
    if (ndcMatch) {
      if (dir.isNotEmpty) {
        report.directions = ReportField(dir, FieldStatus.verified,
            chosen.labelUrl, MedicineReport.sourceName);
      }
    } else {
      report.directionsNote =
          'Applicable directions not established. The photo text matches a '
          'US label record, but nothing printed in it (such as a matching '
          'NDC number) ties your product to that record, and directions can '
          'differ by market. Follow your own package or ask a pharmacist.';
    }
    report.note = ndcMatch
        ? 'brand, strength, dosage form, route and NDC number in the photo '
            'text match this US label record'
        : 'brand, strength, dosage form and route in the photo text match '
            'this US label record. This is a text match only: not a check of '
            'the physical package or its market';
  } else {
    report.note =
        'brand matched, but strength/formulation/route not all confirmed in '
        'the photo text - uses and directions withheld';
  }
  return report;
}
