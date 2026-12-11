import 'dart:convert';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/forensics.dart';

import 'exif_fixture.dart';


List<int> _pngBytes() {
  // Minimal PNG magic + a readable embedded note.
  final bytes = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  bytes.addAll(' photographer: Jane Example, shot on Pixel '.codeUnits);
  bytes.addAll(List<int>.filled(64, 0));
  return bytes;
}


void main() {
  group('magicName', () {
    test('jpeg', () {
      expect(magicName([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0]), 'JPEG image');
    });
    test('png', () {
      expect(magicName([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]), 'PNG image');
    });
    test('mp4 via ftyp', () {
      expect(magicName([0, 0, 0, 0x20, 0x66, 0x74, 0x79, 0x70, 0x69, 0x73, 0x6F, 0x6D]), 'MP4/MOV media');
    });
    test('sqlite', () {
      expect(magicName(ascii.encode('SQLite format 3\0')), 'SQLite database');
    });
    test('unknown', () {
      expect(magicName([0x01, 0x02, 0x03, 0x04]), isNull);
    });
  });

  group('extractStrings', () {
    test('finds embedded text, skips binary noise', () {
      final bytes = <int>[
        0x00, 0x01, 0x02,
        ...ascii.encode('hidden note inside the file'),
        0x00, 0xFF, 0xFE, 0x03, 0x04,
        ...ascii.encode('ab'), // too short and filtered
      ];
      final out = extractStrings(bytes);
      expect(out, contains('hidden note inside the file'));
      expect(out, isNot(contains('ab')));
    });
  });

  group('hexDump', () {
    test('format', () {
      final dump = hexDump(ascii.encode('hello world'), max: 16);
      expect(dump, contains('00000000'));
      expect(dump, contains('68 65 6c 6c 6f'));
      expect(dump, contains('hello world'));
    });
  });

  group('stego', () {
    test('lsbStream recovers a planted message', () {
      // Plant FLAG{lsb_h1dd3n_m3ss4g3}##END## into RGB LSBs of random pixels
      final rng = Random(7);
      final pixelCount = 400 * 300;
      final pixels = List<int>.generate(pixelCount * 3, (_) => rng.nextInt(256));
      final msg = ascii.encode('FLAG{lsb_h1dd3n_m3ss4g3}##END##');
      var bitIndex = 0;
      for (final byte in msg) {
        for (var k = 7; k >= 0; k--) {
          final bit = (byte >> k) & 1;
          pixels[bitIndex] = (pixels[bitIndex] & 0xFE) | bit;
          bitIndex++;
        }
      }
      final stream = lsbStream(pixels, stride: 3);
      final run = longestPrintableRun(stream);
      expect(run, isNotNull);
      expect(run, startsWith('FLAG{lsb_h1dd3n_m3ss4g3}'));
    });

    test('clean noise yields no long run', () {
      final rng = Random(99);
      final pixels = List<int>.generate(50000 * 3, (_) => rng.nextInt(256));
      final run = longestPrintableRun(lsbStream(pixels, stride: 3));
      expect(run, isNull);
    });

    test('bitPlane extracts channel bit', () {
      // pixels: R=0b10101010, G=0xFF, B=0x00 per pixel, stride 3
      final pixels = [0xAA, 0xFF, 0x00, 0xAA, 0xFF, 0x00];
      expect(bitPlane(pixels, channel: 0, bit: 1, stride: 3), [255, 255]);
      expect(bitPlane(pixels, channel: 0, bit: 0, stride: 3), [0, 0]);
      expect(bitPlane(pixels, channel: 1, bit: 0, stride: 3), [255, 255]);
      expect(bitPlane(pixels, channel: 2, bit: 0, stride: 3), [0, 0]);
    });
  });

  group('analyzeFileBytes', () {
    test('detects extension/magic mismatch', () {
      final r = analyzeFileBytes('photo.jpg', _pngBytes());
      expect(r.magic, 'PNG image');
      expect(r.extensionMismatch, isTrue);
      expect(r.identityNote, contains('MISMATCH'));
    });
    test('matching extension reports cleanly', () {
      final r = analyzeFileBytes('photo.png', _pngBytes());
      expect(r.extensionMismatch, isFalse);
      expect(r.identityNote, contains('matches'));
    });
    test('extracts readable metadata strings', () {
      final r = analyzeFileBytes('photo.png', _pngBytes());
      expect(r.strings.any((x) => x.contains('Jane Example')), isTrue);
    });
    test('finds a simple LSB-hidden message when pixels are given', () {
      final msg = 'flag{hidden_lsb}';
      // 8 pixels per char * 3 channels = 24 bits per byte; build RGBA pixels
      // whose RGB LSBs pack the message MSB-first, then noise after.
      final pixels = <int>[];
      void pushBit(int bit) {
        pixels.addAll([bit, 255, 255, 255]); // vary only R bit then G,B fixed...
      }
      // Simpler: pack across R,G,B sequentially as the engine reads them.
      pixels.clear();
      final bits = <int>[];
      for (final unit in msg.codeUnits) {
        for (var b = 7; b >= 0; b--) bits.add((unit >> b) & 1);
      }
      var i = 0;
      while (i < bits.length) {
        final r8 = bits[i++];
        final g = i < bits.length ? bits[i++] : 0;
        final b = i < bits.length ? bits[i++] : 0;
        pixels.addAll([r8, g, b, 255]);
      }
      // Engine requires >= 64 pixels to scan; pad with null bytes.
      while (pixels.length < 4 * 64) {
        pixels.addAll([0, 0, 0, 255]);
      }
      final r = analyzeFileBytes('img.png', _pngBytes(), rgba: pixels);
      expect(r.pixelsScanned, isTrue);
      expect(r.lsbMessage, contains('flag{hidden_lsb}'));
    });
    test('extracts structured EXIF tags and GPS from a JPEG', () {
      final r = analyzeFileBytes('shot.jpg', exifJpegFixture());
      expect(r.exif.present, isTrue);
      expect(r.exif.tags['Camera make'], 'AcmeCam');
      expect(r.exif.tags['Camera model'], 'Z9');
      expect(r.exif.tags['Date taken'], '2024:01:02 03:04:05');
      expect(r.exif.gpsLat, closeTo(18.52, 0.001));
      expect(r.exif.gpsLon, closeTo(73.85, 0.001));
      expect(r.exif.tags['GPS position'], contains('18.52'));
    });
    test('plain non-EXIF bytes report no EXIF honestly', () {
      final r = analyzeFileBytes('photo.png', _pngBytes());
      expect(r.exif.present, isFalse);
    });
    test('non-image file skips the stego check honestly', () {
      final r = analyzeFileBytes('notes.bin', [1, 2, 3, 4, 5, 6, 7, 8]);
      expect(r.pixelsScanned, isFalse);
      expect(r.stegoNote, contains('skipped'));
    });
  });

  group('exif edge cases', () {
    test('malformed APP1 segment does not crash, reports absent', () {
      final bad = [0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x05, 0x45, 0x78];
      final r = analyzeFileBytes('bad.jpg', bad);
      expect(r.exif.present, isFalse);
      expect(parseExif(bad).present, isFalse);
    });

    test('truncated real EXIF jpeg does not crash', () {
      final full = exifJpegFixture();
      final r = analyzeFileBytes('cut.jpg', full.sublist(0, full.length ~/ 3));
      expect(r.exif.present, anyOf(isTrue, isFalse)); // must not throw
    });

    test('garbage with no APP1 reports absent', () {
      final r = analyzeFileBytes('x.jpg', List<int>.filled(4096, 7));
      expect(r.exif.present, isFalse);
    });

    test('S/W hemispheres give negative lat/lon', () {
      final ex = parseExif(exifJpegFixture(latRef: 'S', lonRef: 'W'));
      expect(ex.present, isTrue);
      expect(ex.gpsLat, lessThan(0));
      expect(ex.gpsLon, lessThan(0));
      expect(ex.tags['GPS position'], contains('S/W'));
    });

    test('strings scan stops at JPEG scan data (compressed noise excluded)', () {
      // JPEG: SOI, APP0 with readable header text, SOS, then compressed noise
      final b = <int>[
        0xFF, 0xD8,
        0xFF, 0xE0, 0x00, 0x10,
        ...'ACMEHEADER'.codeUnits, 0, 1, 0, 1,
        0xFF, 0xDA, 0x00, 0x0C, 0x03, 0x01, 0, 2, 0x11, 3, 0x11, 0, 0x3F, 0,
        // entropy-coded noise that used to produce garbage strings
        0x7B, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49, 0x7D,
      ];
      final strs = extractStrings(b);
      expect(strs.join(' '), contains('ACMEHEADER'));
      // 'ABCDEFGHI' sits after SOS - must NOT appear
      expect(strs.join(' '), isNot(contains('ABCDEFGHI')));
    });

    test('big-endian (MM) EXIF parses like little-endian', () {
      final ex = parseExif(exifJpegFixture(bigEndian: true));
      expect(ex.present, isTrue);
      expect(ex.tags['Camera make'], 'AcmeCam');
      expect(ex.tags['Date taken'], '2024:01:02 03:04:05');
      expect(ex.gpsLat, closeTo(18.52, 0.01));
      expect(ex.gpsLon, closeTo(73.85, 0.01));
    });

    test('big-endian S/W hemispheres give negative lat/lon', () {
      final ex = parseExif(exifJpegFixture(bigEndian: true, latRef: 'S', lonRef: 'W'));
      expect(ex.gpsLat, lessThan(0));
      expect(ex.gpsLon, lessThan(0));
    });

    test('large input (6MB) analyzes without error', () {
      final big = List<int>.generate(6 * 1024 * 1024, (i) => (i * 31) & 0xFF);
      final r = analyzeFileBytes('big.bin', big);
      expect(r.sizeBytes, big.length);
      expect(r.hexPreview.isNotEmpty, isTrue);
    });
  });
}
