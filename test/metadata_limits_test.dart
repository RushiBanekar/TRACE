import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/metadata.dart';

List<int> _ftyp(String brand) => [
      0, 0, 0, 0x18, ...ascii.encode('ftyp'), ...ascii.encode(brand),
      0, 0, 0, 0, ...ascii.encode('mif1'), ...ascii.encode('heic'),
    ];

void main() {
  test('HEIC is named as HEIF with EXIF unread, not as MP4/MOV', () {
    final r = extractMetadata(_ftyp('heic'));
    expect(r.format, startsWith('HEIF/AVIF'));
    expect(r.unsupportedNotes.join(' '), contains('NOT read'));
    expect(r.format, isNot(contains('MP4')));
  });

  test('real MP4 brand still goes to the MP4 reader', () {
    expect(extractMetadata(_ftyp('isom')).format, startsWith('MP4/MOV'));
  });

  test('GIF/PDF/BMP/TIFF are named as unread, never as empty', () {
    for (final e in {
      'GIF89a': 'GIF',
      '%PDF-1.7': 'PDF',
      'BM\x00\x00\x00\x00': 'BMP',
    }.entries) {
      final r = extractMetadata(ascii.encode(e.key + '\x00' * 8));
      expect(r.unsupportedNotes.join(' '), contains('${e.value} detected'));
      expect(r.present, isFalse);
    }
    final tiff = extractMetadata([0x49, 0x49, 0x2A, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    expect(tiff.unsupportedNotes.join(' '), contains('TIFF/RAW'));
  });

  test('JPEG with a comment and IPTC/ICC segments names the unread ones', () {
    List<int> seg(int m, List<int> body) =>
        [0xFF, m, (body.length + 2) >> 8, (body.length + 2) & 255, ...body];
    final jpeg = [
      0xFF, 0xD8,
      ...seg(0xFE, ascii.encode('hello')),
      ...seg(0xED, ascii.encode('Photoshop 3.0')),
      ...seg(0xE2, ascii.encode('ICC_PROFILE')),
      0xFF, 0xD9,
    ];
    final r = extractMetadata(jpeg);
    expect(r.entries.any((e) => e.value == 'hello'), isTrue);
    final n = r.unsupportedNotes.join(' ');
    expect(n, contains('IPTC'));
    expect(n, contains('ICC'));
  });
}
