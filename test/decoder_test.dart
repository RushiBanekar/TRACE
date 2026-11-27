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
  });

  group('encoders', () {
    test('encodeBase64/encodeHex round trip', () {
      expect(tryBase64(encodeBase64('round trip')), 'round trip');
      expect(tryHex(encodeHex('round trip')), 'round trip');
    });
  });
}
