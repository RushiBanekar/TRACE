import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/decoder.dart';

void main() {
  group('decoders', () {
    test('base64', () {
      expect(tryBase64('aGVsbG8gd29ybGQ='), 'hello world');
      expect(tryBase64('aGVsbG8gd29ybGQ'), 'hello world'); // missing padding
    });
    test('base64url', () {
      final enc = encodeBase64('test?ing').replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
      expect(tryBase64(enc), 'test?ing');
    });
    test('base64 noise rejected', () {
      expect(tryBase64('this is just plain english text with spaces'), isNull);
    });
    test('base32', () {
      expect(tryBase32('MZXW6YTBOI======'), 'foobar');
      expect(tryBase32('NBSWY3DPEB3W64TMMQQ'), 'hello world');
    });
    test('hex', () {
      expect(tryHex('68656c6c6f'), 'hello');
      expect(tryHex('68 65 6c 6c 6f'), 'hello');
      expect(tryHex('zzzz'), isNull);
    });
    test('binary', () {
      expect(tryBinary('01101000 01101001'), 'hi');
    });
    test('decimal bytes', () {
      expect(tryDecimalBytes('104 101 108 108 111'), 'hello');
    });
    test('url encoding', () {
      expect(tryUrl('hello%20world%21'), 'hello world!');
    });
    test('html entities', () {
      expect(tryHtmlEntities('&lt;script&gt;&#65;'), '<script>A');
    });
    test('unicode escapes', () {
      expect(tryUnicodeEscapes('\\u0048\\u0069'), 'Hi');
    });
    test('rot13 / atbash / rot47', () {
      expect(rot13('uryyb'), 'hello');
      expect(atbash('svool'), 'hello');
      expect(rot47(rot47('Test123!')), 'Test123!');
      expect(rot47('w6==@'), 'Hello');
    });
    test('morse', () {
      expect(tryMorse('.... . .-.. .-.. ---'), 'HELLO');
      expect(tryMorse('.... .. / - .... . .-. .'), 'HI THERE');
    });
    test('caesar brute finds best shift', () {
      final brute = caesarBrute('khoor zruog', 1);
      expect(brute.first.text, 'hello world');
    });
  });

  group('identify', () {
    test('md5-shaped hash', () {
      expect(identify('5d41402abc4b2a76b9719d911017c592').any((f) => f.kind.startsWith('Hash')), isTrue);
    });
    test('jwt', () {
      final f = identify('eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyIjoicnVzaGkifQ.c2lnbmF0dXJl');
      expect(f.any((x) => x.kind == 'JWT (JSON Web Token)'), isTrue);
    });
    test('luhn', () {
      final f = identify('4111 1111 1111 1111');
      expect(f.any((x) => x.detail.contains('Passes the Luhn')), isTrue);
    });
    test('coordinates', () {
      final f = identify('18.5204, 73.8567');
      expect(f.any((x) => x.kind == 'Possible coordinates'), isTrue);
    });
  });

  group('autoDecode', () {
    test('chained base64(hex(plaintext))', () {
      final inner = encodeBase64('68656c6c6f20776f726c64');
      final results = autoDecode(inner);
      expect(
        results.any((r) => r.text == 'hello world' && r.path.join('>') == 'Base64>Hex'),
        isTrue,
        reason: results.map((r) => '${r.path} -> ${r.text}').join('\n'),
      );
    });
    test('rot13 of english', () {
      final results = autoDecode('guvf vf n frperg zrffntr');
      expect(results.any((r) => r.text.contains('this is a secret message')), isTrue);
    });
    test('plain english stays quiet', () {
      expect(autoDecode('the quick brown fox jumps over the lazy dog').length, lessThanOrEqualTo(2));
    });
    test('morse via autoDecode', () {
      expect(autoDecode('.... . .-.. .-.. ---').any((r) => r.text == 'HELLO'), isTrue);
    });
    group('ranking (reported from device)', () {
      final flagBits = 'flag{binary}'
          .codeUnits
          .map((b) => b.toRadixString(2).padLeft(8, '0'))
          .join(' ');
      test('binary CTF flag is the best interpretation', () {
        final results = autoDecode(flagBits);
        expect(results, isNotEmpty);
        expect(results.first.text, 'flag{binary}');
        expect(results.first.path, ['Binary (8-bit)']);
      });
      test('one-step decode outranks multi-step noise chains', () {
        final results = autoDecode(flagBits);
        for (var i = 0; i + 1 < results.length; i++) {
          expect(results[i].path.length <= results[i + 1].path.length || results[i].score >= results[i + 1].score, isTrue);
        }
      });
      test('punctuation-only decodes never take best interpretation', () {
        final best = autoDecode(flagBits).first.text;
        expect(RegExp(r'[a-zA-Z]').hasMatch(best), isTrue);
      });
      test('base64 of hello world stays first', () {
        expect(autoDecode('aGVsbG8gd29ybGQ=').first.text, 'hello world');
      });
    });
  });

  group('encoders', () {
    test('encodeBase64/encodeHex round trip', () {
      expect(tryBase64(encodeBase64('round trip')), 'round trip');
      expect(tryHex(encodeHex('round trip')), 'round trip');
    });
  });

  group('autoDecode Caesar (user report 2026-11-28)', () {
    test('screenshot input ranks the Caesar -3 decode first', () {
      final r = autoDecode(
          'KHOOR ZRUOG! WKH WUHDVXUH LV KLGGHQ XQGHU WKH ROG RDN WUHH.');
      expect(r, isNotEmpty);
      expect(r.first.text,
          'HELLO WORLD! THE TREASURE IS HIDDEN UNDER THE OLD OAK TREE.');
      expect(r.first.path, ['Caesar -3']);
    });

    test('lowercase khoor zruog', () {
      final r = autoDecode('khoor zruog, wklv lv d whvw phvvdjh');
      expect(r.first.text, startsWith('hello world'));
      expect(r.first.path.single, 'Caesar -3');
    });

    test('other shifts: -7 and -1', () {
      final plain = 'the quick brown fox jumps over the lazy dog near the river';
      for (final k in [1, 7, 19, 25]) {
        final enc = caesarShift(plain, k);
        final r = autoDecode(enc);
        expect(r.first.text, plain, reason: 'shift $k');
        expect(r.first.path.single, 'Caesar -$k');
      }
    });

    test('Base64 then Caesar chain', () {
      final plain = 'the treasure is hidden under the old oak tree';
      final enc = encodeBase64(caesarShift(plain, 3));
      final r = autoDecode(enc);
      expect(r.first.text, plain);
      expect(r.first.path, ['Base64', 'Caesar -3']);
    });

    test('plain English input is not "decoded" into something else', () {
      final r = autoDecode('the quick brown fox jumps over the lazy dog');
      expect(r.where((e) => e.path.any((p) => p.startsWith('Caesar'))), isEmpty);
    });

    test('random letters do not produce a confident Caesar result', () {
      final r = autoDecode('qzxjkv wpqzmx bvnqk');
      expect(r.where((e) => e.path.any((p) => p.startsWith('Caesar'))), isEmpty);
    });
  });
}
