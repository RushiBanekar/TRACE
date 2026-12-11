/// Top-of-report synthesis for Forensics.
///
/// Pure Dart. It only restates what the sections below already contain and
/// names what is still unknown. It never upgrades a generic visual label,
/// a similarity score or a text-search match into an identity.
library;

import 'forensics.dart';
import 'medicine_research.dart';
import 'metadata.dart';
import 'place_research.dart';
import 'product_research.dart';

class SummaryLine {
  const SummaryLine(this.text, {this.source});
  final String text;

  /// Where the fact came from (on-device step or named external source).
  final String? source;
}

class ReportSummary {
  const ReportSummary({required this.established, required this.unresolved});

  /// Facts a reader can rely on, each with its origin.
  final List<SummaryLine> established;

  /// Things the report could not establish, stated plainly.
  final List<SummaryLine> unresolved;
}

ReportSummary buildReportSummary({
  required ForensicsReport report,
  required bool visualLabelsShown,
  required int ocrLineCount,
  String? barcode,
  MetadataResult? metadata,
  ProductReport? product,
  MedicineReport? medicine,
  PlaceReport? place,
  bool researchRun = false,
  bool researching = false,
}) {
  final est = <SummaryLine>[];
  final unk = <SummaryLine>[];

  est.add(SummaryLine(
    report.extensionMismatch
        ? 'File bytes say ${report.magic ?? 'unknown'} but the name says '
            '".${report.extension}" (mismatch).'
        : 'File bytes say ${report.magic ?? 'unknown type'}.',
    source: 'file header bytes',
  ));

  final mCount = metadata?.entries.length ?? 0;
  if (mCount > 0) {
    est.add(SummaryLine(
      '$mCount metadata field${mCount == 1 ? '' : 's'} found '
      '(${metadata!.format}). Self-reported by the writing device or app; '
      'editable.',
      source: 'file metadata',
    ));
  } else {
    unk.add(const SummaryLine(
      'No metadata found. It may be stripped or never recorded, so this '
      'says nothing about the device or date.',
    ));
  }
  if (metadata?.gpsLat != null) {
    est.add(const SummaryLine(
      'GPS coordinates are stored in the file. That is a file fact, not '
      'proof of where the scene is.',
      source: 'file metadata',
    ));
  }
  if (ocrLineCount > 0) {
    est.add(SummaryLine(
      '$ocrLineCount line${ocrLineCount == 1 ? '' : 's'} of text read from '
      'the image. OCR can misread.',
      source: 'on-device OCR',
    ));
  }
  if (barcode != null) {
    est.add(SummaryLine(
      'Barcode/QR payload read: $barcode (data only, never opened).',
      source: 'on-device scanner',
    ));
  }

  final productNamed = product?.name != null &&
      product!.name!.status == FieldStatus.verified &&
      product.name!.value != null;
  if (productNamed) {
    final byCode = product.barcode != null && barcode != null;
    est.add(SummaryLine(
      byCode
          ? 'Product record "${product.name!.value}" matches the scanned '
              'barcode digits. This is an identifier match, not a visual '
              'check of the object.'
          : 'Product record "${product.name!.value}" came from a text '
              'search. It is a candidate to confirm, not an identification.',
      source: product.name!.sourceName,
    ));
  }
  final medicineVerified =
      medicine != null && medicine.identity == MedicineIdentity.verified;
  if (medicineVerified) {
    if (!medicine.marketMatched) {
      unk.add(const SummaryLine(
        'Applicable medicine directions are not established: nothing in the '
        'photo ties the product to the US record.',
      ));
    }
    est.add(const SummaryLine(
      'Brand, strength, form and route in the photo text match a US label '
      'record. That is a text match, not proof your product is that product '
      'or sold in that market. No dose is personalized.',
      source: MedicineReport.sourceName,
    ));
  }
  if (place != null) {
    est.add(SummaryLine(
      place.address != null
          ? 'GPS in the file reverse-geocodes to: ${place.address}'
          : 'GPS in the file: ${place.lat.toStringAsFixed(5)}, '
              '${place.lon.toStringAsFixed(5)} (no address returned).',
      source: 'OpenStreetMap',
    ));
  }

  if (!productNamed && !medicineVerified) {
    unk.add(SummaryLine(
      visualLabelsShown
          ? 'Object identity is not established. The visual labels are '
              'generic categories from an on-device model, not a product '
              'identification, and no similarity score is used as one.'
          : 'Object identity is not established. No visual or text lead '
              'identified a product.',
    ));
  }
  if (researching && !researchRun) {
    unk.add(const SummaryLine(
      'Online research is running. Origin, maker, ingredients and news are '
      'unknown until it finishes.',
    ));
  } else if (!researchRun) {
    unk.add(const SummaryLine(
      'Online research has not run, so origin, maker, ingredients and news '
      'are unknown. Tap research when the text or barcode is readable.',
    ));
  } else if (productNamed) {
    bool has(ReportField? f) =>
        f?.status == FieldStatus.verified && f?.value != null;
    final made = product.madeIn;
    final pack = product.packagingOrigin;
    final ingr = product.origin;
    const src = 'Open Food Facts community DB';
    // Four separate facts. A manufacturing place is not a country of origin,
    // and mixed packaging text is not either. No checked source states
    // "product country of origin" as such, so it stays unresolved.
    if (has(made)) {
      est.add(SummaryLine(
          'made in (OFF manufacturing_places): ${made!.value}. Where it was '
          'made or processed; not by itself the product\'s country of origin.',
          source: src));
    }
    if (has(pack)) {
      est.add(SummaryLine(
          'origin text on packaging (OFF origin), as written: ${pack!.value}. '
          'May mix product and ingredient origin.',
          source: src));
    }
    if (has(ingr)) {
      est.add(SummaryLine(
          'ingredients origin (OFF origins): ${ingr!.value}. A different '
          'field from where the product was made.',
          source: src));
    }
    unk.add(const SummaryLine(
      'Product country of origin is not established: no checked source '
      'states it as such. Manufacturing place, packaging text and ingredient '
      'origin are listed separately and none of them is taken as that fact.',
    ));
    if (!has(ingr)) {
      unk.add(const SummaryLine(
        'Origin of ingredients is not stated in the checked sources. It is '
        'left unknown, not guessed.',
      ));
    }
  }
  return ReportSummary(established: est, unresolved: unk);
}
