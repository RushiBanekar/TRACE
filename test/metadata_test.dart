import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/metadata.dart';

import 'exif_fixture.dart';
import 'oppo_app1_fixture.dart';

List<int> _png(List<List<int>> chunks) {
  final out = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  for (final c in chunks) {
    final len = c.length - 4; // includes 4-byte type
    out.addAll([(len >> 24) & 0xFF, (len >> 16) & 0xFF, (len >> 8) & 0xFF, len & 0xFF]);
    out.addAll(c);
    out.addAll([0, 0, 0, 0]); // fake CRC - parser does not validate it
  }
  return out;
}

List<int> _tiffFromExifJpeg(List<int> jpg) {
  // slice the TIFF block out of the fixture's APP1
  final i = 2;
  assert(jpg[i] == 0xFF && jpg[i + 1] == 0xE1);
  final len = (jpg[i + 2] << 8) | jpg[i + 3];
  return jpg.sublist(i + 4 + 6, i + 2 + len);
}

void main() {
  group('extractMetadata', () {
    test('JPEG EXIF: entries carry location', () {
      final r = extractMetadata(exifJpegFixture());
      expect(r.format, 'JPEG');
      expect(r.present, isTrue);
      final make = r.entries.firstWhere((e) => e.field == 'Camera make');
      expect(make.value, 'AcmeCam');
      expect(make.location, contains('EXIF'));
    });

    test('REAL OPPO big-endian capture parses with provenance', () {
      final r = extractMetadata(oppoExifJpeg);
      expect(r.format, 'JPEG');
      expect(r.present, isTrue);
      final model = r.entries.firstWhere((e) => e.field == 'Camera model');
      expect(model.value, 'OPPO K13 Turbo Pro 5G');
      expect(model.location, contains('JPEG APP1 EXIF'));
      final taken = r.entries.firstWhere((e) => e.field == 'Date taken');
      expect(taken.value, startsWith('2026:11:28'));
    });

    test('JPEG with no metadata blocks says so, unsupported not absent', () {
      final jpg = [0xFF, 0xD8, 0xFF, 0xDB, 0x00, 0x05, 0, 1, 2, 0xFF, 0xD9];
      final r = extractMetadata(jpg);
      expect(r.present, isFalse);
      expect(r.unsupportedNotes.join(' '), contains('no metadata blocks'));
    });

    test('JPEG COM marker comment is read', () {
      final c = 'hello world';
      final len = 2 + c.length;
      final jpg = [
        0xFF, 0xD8,
        0xFF, 0xFE, (len >> 8) & 0xFF, len & 0xFF, ...c.codeUnits,
        0xFF, 0xD9,
      ];
      final r = extractMetadata(jpg);
      expect(r.entries.any((e) => e.location.contains('COM')), isTrue);
    });

    test('PNG tEXt chunk is read with location', () {
      final png = _png([
        [...'tEXt'.codeUnits, ...'Author'.codeUnits, 0, ...'Rushi'.codeUnits],
      ]);
      final r = extractMetadata(png);
      expect(r.format, 'PNG');
      final e = r.entries.firstWhere((e) => e.field == 'Author');
      expect(e.value, 'Rushi');
      expect(e.location, 'PNG tEXt chunk');
    });

    test('PNG eXIf chunk routes through the TIFF parser', () {
      final png = _png([
        [...'eXIf'.codeUnits, ..._tiffFromExifJpeg(exifJpegFixture())],
      ]);
      final r = extractMetadata(png);
      expect(r.entries.any((e) => e.value == 'AcmeCam' && e.location.contains('eXIf')),
          isTrue);
    });

    test('PNG with nothing reports it honestly', () {
      final png = _png([
        [...'IHDR'.codeUnits, ...List.filled(13, 0)],
      ]);
      final r = extractMetadata(png);
      expect(r.present, isFalse);
      expect(r.unsupportedNotes.join(' '), contains('no text/EXIF chunks'));
    });

    test('WebP EXIF chunk is read', () {
      final tiff = _tiffFromExifJpeg(exifJpegFixture());
      final chunk = <int>[...'EXIF'.codeUnits, tiff.length & 0xFF,
        (tiff.length >> 8) & 0xFF, (tiff.length >> 16) & 0xFF,
        (tiff.length >> 24) & 0xFF, ...tiff];
      if (tiff.length.isOdd) chunk.add(0);
      final webp = <int>[
        ...'RIFF'.codeUnits,
        (4 + chunk.length) & 0xFF, ((4 + chunk.length) >> 8) & 0xFF, 0, 0,
        ...'WEBP'.codeUnits,
        ...chunk,
      ];
      final r = extractMetadata(webp);
      expect(r.format, 'WebP');
      expect(r.entries.any((e) => e.value == 'AcmeCam'), isTrue);
    });

    test('MP4 mvhd times are read', () {
      // ftyp(isom) + moov(mvhd v0, created=1000s after 1904 epoch)
      List<int> box(String type, List<int> payload) => [
            ((8 + payload.length) >> 24) & 0xFF, ((8 + payload.length) >> 16) & 0xFF,
            ((8 + payload.length) >> 8) & 0xFF, (8 + payload.length) & 0xFF,
            ...type.codeUnits, ...payload];
      final mvhd = box('mvhd', [
        0, 0, 0, 0, // version+flags
        0, 0, 0x03, 0xE8, // created = 1000
        0, 0, 0x03, 0xE8, // modified
        ...List.filled(80, 0),
      ]);
      final mp4 = [
        ...box('ftyp', [...'isom'.codeUnits, 0, 0, 0, 0]),
        ...box('moov', mvhd),
      ];
      final r = extractMetadata(mp4);
      expect(r.format, contains('MP4'));
      expect(r.entries.any((e) => e.field == 'Creation time'), isTrue);
      expect(r.unsupportedNotes.join(' '), contains('varies widely'));
    });

    test('malformed inputs never throw', () {
      expect(extractMetadata(<int>[]).format, 'unknown');
      expect(extractMetadata([0xFF, 0xD8]).format, isNotEmpty);
      expect(extractMetadata(List.filled(5000, 0xAB)).format, 'unknown');
    });
  });
}
