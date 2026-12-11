/// TRACE decoder core: pure detection/decoding/identification logic.
/// Ported from the tested JavaScript prototype (28/28 unit tests there).
/// No I/O, no Flutter imports - usable on-device, in tests, and server-side.
library;

import 'dart:convert';

// ---------- scoring ----------

double printableRatio(String s) {
  if (s.isEmpty) return 0;
  var ok = 0;
  for (final c in s.codeUnits) {
    // Strict: ASCII printable + whitespace only. Keeps mis-decoded binary out.
    if ((c >= 32 && c < 127) || c == 9 || c == 10 || c == 13) ok++;
  }
  return ok / s.length;
}

String? cleanDecode(String s) {
  if (s.contains('�')) return null;
  if (printableRatio(s) < 0.9) return null;
  return s;
}

const Map<String, double> engFreq = {
  'a': 8.17, 'b': 1.49, 'c': 2.78, 'd': 4.25, 'e': 12.70, 'f': 2.23,
  'g': 2.02, 'h': 6.09, 'i': 6.97, 'j': 0.15, 'k': 0.77, 'l': 4.03,
  'm': 2.41, 'n': 6.75, 'o': 7.51, 'p': 1.93, 'q': 0.10, 'r': 5.99,
  's': 6.33, 't': 9.06, 'u': 2.76, 'v': 0.98, 'w': 2.36, 'x': 0.15,
  'y': 1.97, 'z': 0.07,
};

const List<String> commonWords = [
  'the', 'and', 'you', 'that', 'have', 'for', 'not', 'with', 'this', 'are',
  'was', 'flag', 'key', 'http', 'www', 'hello', 'world', 'secret', 'message',
  'password', 'is', 'it', 'in', 'to', 'of', 'we', 'all', 'love', 'your',
];

/// Higher = more English-like.
double englishScore(String s) {
  if (s.isEmpty) return -1e9;
  var letters = 0;
  var chi = 0.0;
  final counts = <String, int>{};
  final lower = s.toLowerCase();
  for (var i = 0; i < lower.length; i++) {
    final ch = lower[i];
    if (ch.compareTo('a') >= 0 && ch.compareTo('z') <= 0) {
      counts[ch] = (counts[ch] ?? 0) + 1;
      letters++;
    }
  }
  if (letters == 0) return -50 + printableRatio(s); // no letters: noise, not a message
  engFreq.forEach((k, f) {
    final expected = f / 100 * letters;
    final got = (counts[k] ?? 0).toDouble();
    chi += (got - expected) * (got - expected) / (expected > 0.01 ? expected : 0.01);
  });
  var vowels = 0;
  for (var i = 0; i < lower.length; i++) {
    if ('aeiou'.contains(lower[i])) vowels++;
  }
  var score = -chi;
  score -= ((vowels / letters) - 0.395).abs() * 120;
  for (final w in commonWords) {
    final re = RegExp('\\b$w\\b');
    score += re.allMatches(lower).length * 20;
  }
  score += printableRatio(s) * 10;
  // Dense punctuation/symbols are a mis-decode signature (e.g. ROT47 of bytes).
  var symbols = 0;
  for (final c in s.codeUnits) {
    final isLetter = (c >= 65 && c < 91) || (c >= 97 && c < 123);
    final isDigit = c >= 48 && c < 58;
    final isSpace = c == 32 || c == 9 || c == 10 || c == 13;
    if (!isLetter && !isDigit && !isSpace) symbols++;
  }
  final symRatio = symbols / s.length;
  if (symRatio > 0.35) score -= (symRatio - 0.35) * 150;
  return score;
}

// ---------- individual decoders ----------

String _stripWs(String s) => s.replaceAll(RegExp(r'\s+'), '');

String? tryBase64(String s) {
  var t = _stripWs(s).replaceAll('-', '+').replaceAll('_', '/');
  if (t.length < 8 || t.length % 4 == 1) return null;
  if (!RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(t)) return null;
  while (t.length % 4 != 0) {
    t += '=';
  }
  try {
    final bytes = base64.decode(t);
    return cleanDecode(utf8.decode(bytes, allowMalformed: true));
  } catch (_) {
    return null;
  }
}

const String _b32 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

String? tryBase32(String s) {
  final t = _stripWs(s).toUpperCase().replaceAll(RegExp(r'=+$'), '');
  if (t.length < 8 || !RegExp(r'^[A-Z2-7]+$').hasMatch(t)) return null;
  var bits = 0, value = 0;
  final out = <int>[];
  for (var i = 0; i < t.length; i++) {
    value = (value << 5) | _b32.indexOf(t[i]);
    bits += 5;
    if (bits >= 8) {
      out.add((value >> (bits - 8)) & 255);
      bits -= 8;
    }
  }
  return cleanDecode(utf8.decode(out, allowMalformed: true));
}

String? tryHex(String s) {
  final t = s.trim().replaceAll(RegExp(r'^0x', caseSensitive: false), '').replaceAll(RegExp(r'[\s:-]'), '');
  if (t.length < 4 || t.length % 2 != 0 || !RegExp(r'^[0-9a-fA-F]+$').hasMatch(t)) return null;
  final bytes = <int>[];
  for (var i = 0; i < t.length; i += 2) {
    bytes.add(int.parse(t.substring(i, i + 2), radix: 16));
  }
  return cleanDecode(utf8.decode(bytes, allowMalformed: true));
}

String? tryBinary(String s) {
  final t = s.trim().replaceAll(RegExp(r'\s+'), '');
  if (t.length < 8 || t.length % 8 != 0 || !RegExp(r'^[01]+$').hasMatch(t)) return null;
  final bytes = <int>[];
  for (var i = 0; i < t.length; i += 8) {
    bytes.add(int.parse(t.substring(i, i + 8), radix: 2));
  }
  return cleanDecode(utf8.decode(bytes, allowMalformed: true));
}

String? tryDecimalBytes(String s) {
  final parts = s.trim().split(RegExp(r'[\s,;]+'));
  if (parts.length < 3) return null;
  final bytes = <int>[];
  for (final p in parts) {
    if (!RegExp(r'^\d{1,3}$').hasMatch(p)) return null;
    final n = int.parse(p);
    if (n > 255) return null;
    bytes.add(n);
  }
  return cleanDecode(utf8.decode(bytes, allowMalformed: true));
}

String? tryUrl(String s) {
  if (!RegExp(r'%[0-9A-Fa-f]{2}').hasMatch(s)) return null;
  try {
    final out = Uri.decodeComponent(s);
    return out == s ? null : out;
  } catch (_) {
    return null;
  }
}

const Map<String, String> _namedEntities = {
  'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' ',
};

String? tryHtmlEntities(String s) {
  if (!RegExp(r'&(#x?[0-9a-fA-F]+|[a-zA-Z]+);').hasMatch(s)) return null;
  var out = s.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'),
      (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)));
  out = out.replaceAllMapped(RegExp(r'&#(\d+);'),
      (m) => String.fromCharCode(int.parse(m.group(1)!)));
  out = out.replaceAllMapped(RegExp(r'&([a-zA-Z]+);'), (m) {
    final name = m.group(1)!.toLowerCase();
    return _namedEntities[name] ?? m.group(0)!;
  });
  return out == s ? null : out;
}

String? tryUnicodeEscapes(String s) {
  if (!RegExp(r'\\(u[0-9a-fA-F]{4}|x[0-9a-fA-F]{2})').hasMatch(s)) return null;
  var out = s.replaceAllMapped(RegExp(r'\\u([0-9a-fA-F]{4})'),
      (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)));
  out = out.replaceAllMapped(RegExp(r'\\x([0-9a-fA-F]{2})'),
      (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)));
  return out;
}

String caesarShift(String s, int n) {
  return s.replaceAllMapped(RegExp(r'[a-zA-Z]'), (m) {
    final ch = m.group(0)!;
    final code = ch.codeUnitAt(0);
    final base = code <= 90 ? 65 : 97;
    return String.fromCharCode((code - base + n + 26) % 26 + base);
  });
}

String rot13(String s) => caesarShift(s, 13);

String rot47(String s) {
  return s.replaceAllMapped(RegExp(r'[!-~]'), (m) {
    final code = m.group(0)!.codeUnitAt(0);
    return String.fromCharCode(33 + (code - 33 + 47) % 94);
  });
}

String atbash(String s) {
  return s.replaceAllMapped(RegExp(r'[a-zA-Z]'), (m) {
    final code = m.group(0)!.codeUnitAt(0);
    final base = code <= 90 ? 65 : 97;
    return String.fromCharCode(base + 25 - (code - base));
  });
}

const Map<String, String> morseMap = {
  '.-': 'A', '-...': 'B', '-.-.': 'C', '-..': 'D', '.': 'E', '..-.': 'F',
  '--.': 'G', '....': 'H', '..': 'I', '.---': 'J', '-.-': 'K', '.-..': 'L',
  '--': 'M', '-.': 'N', '---': 'O', '.--.': 'P', '--.-': 'Q', '.-.': 'R',
  '...': 'S', '-': 'T', '..-': 'U', '...-': 'V', '.--': 'W', '-..-': 'X',
  '-.--': 'Y', '--..': 'Z',
  '-----': '0', '.----': '1', '..---': '2', '...--': '3', '....-': '4',
  '.....': '5', '-....': '6', '--...': '7', '---..': '8', '----.': '9',
  '.-.-.-': '.', '--..--': ',', '..--..': '?', '-.-.--': '!', '-..-.': '/',
  '.--.-.': '@',
};

String? tryMorse(String s) {
  final t = s.trim();
  if (t.length < 2 || !RegExp(r'^[.\-_/ |]+$').hasMatch(t) || !RegExp(r'[.\-]').hasMatch(t)) {
    return null;
  }
  final norm = t.replaceAll('_', '-').replaceAll('|', '/').replaceAll(RegExp(r'\s+/\s+|/'), '   ');
  final words = norm.split(RegExp(r' {3,}'));
  final decoded = <String>[];
  for (final w in words) {
    final codes = w.trim().split(RegExp(r'\s+')).where((c) => c.isNotEmpty);
    final buf = StringBuffer();
    for (final code in codes) {
      final ch = morseMap[code];
      if (ch == null) return null;
      buf.write(ch);
    }
    decoded.add(buf.toString());
  }
  return decoded.join(' ');
}

class CaesarCandidate {
  final int shift;
  final String text;
  final double score;
  CaesarCandidate(this.shift, this.text, this.score);
}

List<CaesarCandidate> caesarBrute(String s, [int topN = 3]) {
  if (!RegExp(r'[a-zA-Z]{3,}').hasMatch(s)) return [];
  final results = <CaesarCandidate>[];
  for (var n = 1; n < 26; n++) {
    final out = caesarShift(s, n);
    results.add(CaesarCandidate(n, out, englishScore(out)));
  }
  results.sort((a, b) => b.score.compareTo(a.score));
  return results.take(topN).toList();
}

const _caesarWords = {
  'the', 'and', 'you', 'that', 'have', 'for', 'not', 'with', 'this', 'are',
  'was', 'is', 'it', 'in', 'to', 'of', 'we', 'all', 'your', 'be', 'on', 'at',
  'as', 'by', 'he', 'she', 'me', 'my', 'or', 'an', 'if', 'so', 'do', 'no',
  'but', 'can', 'one', 'will', 'from', 'they', 'his', 'her', 'our', 'out',
  'who', 'what', 'when', 'where', 'here', 'there', 'hello', 'world', 'flag',
  'key', 'secret', 'message', 'password', 'meet', 'noon', 'attack', 'dawn',
  'treasure', 'hidden', 'under', 'over', 'old', 'tree', 'love', 'test',
  'quick', 'brown', 'fox', 'jumps', 'lazy', 'dog', 'river', 'night', 'day',
  'time', 'good', 'bad', 'yes', 'come', 'go', 'see', 'now', 'today',
};

({int words, int hits}) _wordHits(String s) {
  final toks = RegExp(r'[a-zA-Z]{2,}').allMatches(s).map((m) => m.group(0)!.toLowerCase()).toList();
  return (words: toks.length, hits: toks.where(_caesarWords.contains).length);
}

/// Best Caesar shift of [s] judged by whole common words (ties broken by
/// englishScore), or null when no shift is convincingly English. Returns the
/// forward shift n applied with [caesarShift].
CaesarCandidate? caesarBestByWords(String s) {
  if (!RegExp(r'[a-zA-Z]{3,}').hasMatch(s)) return null;
  final base = _wordHits(s);
  CaesarCandidate? best;
  var bestHits = -1;
  for (var n = 1; n < 26; n++) {
    final out = caesarShift(s, n);
    final h = _wordHits(out);
    final sc = englishScore(out);
    if (h.hits > bestHits || (h.hits == bestHits && best != null && sc > best.score)) {
      bestHits = h.hits;
      best = CaesarCandidate(n, out, sc);
    }
  }
  if (best == null) return null;
  final h = _wordHits(best.text);
  final enough = h.hits >= 2 || (h.words == 1 && h.hits == 1 && best.text.trim().length >= 4);
  final frac = h.words == 0 ? 0.0 : h.hits / h.words;
  if (!enough || frac < 0.4 || h.hits <= base.hits) return null;
  return best;
}

// ---------- format identification (on the RAW input) ----------

class Finding {
  final String kind;
  final String detail;
  Finding(this.kind, this.detail);
}

List<Finding> identify(String s) {
  final t = s.trim();
  final findings = <Finding>[];
  void add(String kind, String detail) => findings.add(Finding(kind, detail));

  if (RegExp(r'^[a-f0-9]{32}$', caseSensitive: false).hasMatch(t)) {
    add('Hash (32 hex chars)', 'MD5 or NTLM - hashing, not encoding. Cannot be decoded, only cracked against wordlists.');
  }
  if (RegExp(r'^[a-f0-9]{40}$', caseSensitive: false).hasMatch(t)) {
    add('Hash (40 hex chars)', 'Likely SHA-1. Hashing, not encoding.');
  }
  if (RegExp(r'^[a-f0-9]{64}$', caseSensitive: false).hasMatch(t)) {
    add('Hash (64 hex chars)', 'Likely SHA-256. Hashing, not encoding.');
  }
  if (RegExp(r'^[a-f0-9]{128}$', caseSensitive: false).hasMatch(t)) {
    add('Hash (128 hex chars)', 'Likely SHA-512. Hashing, not encoding.');
  }
  if (RegExp(r'^\$2[aby]\$\d{2}\$[./A-Za-z0-9]{53}$').hasMatch(t)) {
    add('bcrypt hash', 'Password hash. Cannot be reversed.');
  }
  if (t.startsWith(r'$argon2')) add('Argon2 hash', 'Password hash. Cannot be reversed.');
  if (t.startsWith(r'$6$')) add('sha512crypt hash', 'Unix password hash. Cannot be reversed.');

  final jwtParts = t.split('.');
  if (jwtParts.length == 3 &&
      jwtParts.every((p) => RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(p))) {
    final hdr = tryBase64(jwtParts[0]);
    if (hdr != null && hdr.contains('"alg"')) {
      add('JWT (JSON Web Token)', 'Header: $hdr');
      final payload = tryBase64(jwtParts[1]);
      if (payload != null) add('JWT payload', payload);
      add('JWT note', 'The signature only proves the token was issued with the key. Decoding it does not verify it.');
    }
  }

  final ip = RegExp(r'\b(\d{1,3}\.){3}\d{1,3}\b').firstMatch(t);
  if (ip != null) add('IPv4 address', ip.group(0)!);
  final mac = RegExp(r'\b([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}\b').firstMatch(t);
  if (mac != null) add('MAC address', mac.group(0)!);
  final email = RegExp(r'\b[\w.+-]+@[\w-]+\.[\w.]+\b').firstMatch(t);
  if (email != null) add('Email address', email.group(0)!);
  final url = RegExp(r'https?://\S+').firstMatch(t);
  if (url != null) add('URL', url.group(0)!);
  if (RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false).hasMatch(t)) {
    add('UUID', 'Universally unique identifier.');
  }

  final coord = RegExp(r'(-?\d{1,2}\.\d+)[,\s]+(-?\d{1,3}\.\d+)').firstMatch(t);
  if (coord != null) {
    final lat = double.tryParse(coord.group(1)!) ?? 999;
    final lon = double.tryParse(coord.group(2)!) ?? 999;
    if (lat.abs() <= 90 && lon.abs() <= 180) {
      add('Possible coordinates',
          '${coord.group(1)}, ${coord.group(2)} -> https://www.google.com/maps?q=${coord.group(1)},${coord.group(2)}');
    }
  }

  final card = t.replaceAll(RegExp(r'[\s-]'), '');
  if (RegExp(r'^\d{13,19}$').hasMatch(card)) {
    var sum = 0;
    var dbl = false;
    for (var i = card.length - 1; i >= 0; i--) {
      var d = int.parse(card[i]);
      if (dbl) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
      dbl = !dbl;
    }
    add('Number (${card.length} digits)',
        sum % 10 == 0
            ? 'Passes the Luhn check - shaped like a valid card/IMEI-style number.'
            : 'Fails the Luhn check - not a valid card-style number.');
  }

  final phone = RegExp(r'\+?\d[\d\s-]{7,14}\d').firstMatch(t);
  if (phone != null) {
    add('Possible phone number', '${phone.group(0)} - format only; this does not identify the owner.');
  }

  return findings;
}

// ---------- auto chain decoder ----------

class DecodeResult {
  final String text;
  final List<String> path;
  final double score;
  DecodeResult(this.text, this.path, this.score);
}

class _Node {
  final String text;
  final List<String> path;
  _Node(this.text, this.path);
}

final List<MapEntry<String, String? Function(String)>> _transforms = [
  MapEntry('Base64', tryBase64),
  MapEntry('Base32', tryBase32),
  MapEntry('Hex', tryHex),
  MapEntry('Binary (8-bit)', tryBinary),
  MapEntry('Decimal byte codes', tryDecimalBytes),
  MapEntry('URL encoding', tryUrl),
  MapEntry('HTML entities', tryHtmlEntities),
  MapEntry('Unicode escapes', tryUnicodeEscapes),
  MapEntry('Morse code', tryMorse),
  MapEntry('ROT47', (s) => RegExp(r'[!-~]').hasMatch(s) ? rot47(s) : null),
];

final List<MapEntry<String, String Function(String)>> _scoredTransforms = [
  MapEntry('ROT13', rot13),
  MapEntry('Atbash', atbash),
  MapEntry('Reversed', (s) => s.split('').reversed.join()),
];

List<DecodeResult> autoDecode(String input) {
  final results = <DecodeResult>[];
  final visited = <String>{input.trim()};
  final queue = <_Node>[_Node(input, [])];
  var guard = 0;
  while (queue.isNotEmpty && guard++ < 400 && results.length < 8) {
    final node = queue.removeAt(0);
    if (node.path.length >= 5) continue;
    for (final tr in _transforms) {
      String? out;
      try {
        out = tr.value(node.text);
      } catch (_) {
        continue;
      }
      if (out == null || out == node.text) continue;
      final key = out.trim();
      if (visited.contains(key) || key.length < 2) continue;
      visited.add(key);
      queue.add(_Node(out, [...node.path, tr.key]));
    }
    for (final tr in _scoredTransforms) {
      final out = tr.value(node.text);
      if (out == node.text) continue;
      final key = out.trim();
      if (visited.contains(key)) continue;
      if (englishScore(out) > englishScore(node.text) + 12) {
        visited.add(key);
        queue.add(_Node(out, [...node.path, tr.key]));
      }
    }
    // Caesar: all 25 shifts are tried at each node. englishScore alone cannot
    // separate real text from gibberish (short real sentences score lower
    // than some gibberish), so a shift is only queued when whole common
    // English words appear in it and clearly more than in the input.
    final cb = caesarBestByWords(node.text);
    if (cb != null) {
      final key = cb.text.trim();
      if (!visited.contains(key)) {
        visited.add(key);
        // caesarShift(s, n) shifts forward by n, i.e. undoes a cipher shift
        // of 26-n; the label names the shift that was undone.
        queue.add(_Node(cb.text, [...node.path, 'Caesar -${26 - cb.shift}']));
      }
    }
    if (node.path.isNotEmpty && printableRatio(node.text) >= 0.9 && !node.text.contains('�')) {
      // Prefer fewer steps: chains must earn extra steps with clearly better text.
      final depthPenalty = (node.path.length - 1) * 8.0;
      results.add(DecodeResult(
          node.text, node.path, englishScore(node.text) - depthPenalty));
    }
  }
  results.sort((a, b) => b.score.compareTo(a.score));
  final seen = <String>{};
  return results.where((r) {
    final k = r.text.trim();
    final kk = k.length > 200 ? k.substring(0, 200) : k;
    if (seen.contains(kk)) return false;
    seen.add(kk);
    return true;
  }).take(5).toList();
}

// ---------- encoders (manual transforms) ----------

String encodeBase64(String s) => base64.encode(utf8.encode(s));

String encodeHex(String s) =>
    utf8.encode(s).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
