import 'dart:convert';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/forensics.dart';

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
}
