/// REAL DATA captured live from Open Food Facts + Wikipedia on 2026-11-28
/// for barcode 4543112882783 (Chocobi). Kept as a fixture so goldens are
/// deterministic; provenance: world.openfoodfacts.org/api/v2/product and
/// en.wikipedia.org/api/rest_v1/page/summary/Tohato. The OCR text lines and
/// barcode below are fixture-derived from the user's own snack photo; the
/// fetched report content is real source data as of the capture date.
library;

const liveOffJson = r'''{"code": "4543112882783", "product": {"brands": "Tohato", "code": "4543112882783", "countries": "France, Spain", "ingredients_text": "", "manufacturing_places": "", "origins": "Japan", "product_name": "Chocobi Star Shaped Chocolate Biscuit", "quantity": "25 g"}, "status": 1, "status_verbose": "product found"}''';

const liveWikiExtract = 'Tohato Inc.  is a Japanese food company that specializes in snack food. They are known for their variety of the caramel corn snack, manufactured since 1971.';
const liveWikiUrl = 'https://en.wikipedia.org/wiki/Tohato';

/// Fixture-derived from the user's snack photo (visible box text).
const chocobiOcrLines = ['Tohato', 'チョコビ', 'チョコレート味', 'BANDAI NAMCO'];
const chocobiBarcode = '4543112882783';
