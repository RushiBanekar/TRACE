/// Workbench image-forensics core: pure byte-level analysis.
/// Ported from the tested JavaScript prototype. No I/O, no Flutter imports.
library;

const List<(List<int>, String)> _magics = [
  ([0xFF, 0xD8, 0xFF], 'JPEG image'),
  ([0x89, 0x50, 0x4E, 0x47], 'PNG image'),
  ([0x47, 0x49, 0x46, 0x38], 'GIF image'),
  ([0x25, 0x50, 0x44, 0x46], 'PDF document'),
  ([0x50, 0x4B, 0x03, 0x04], 'ZIP archive (also DOCX/XLSX/APK)'),
  ([0x1F, 0x8B], 'GZIP compressed data'),
  ([0x42, 0x4D], 'BMP image'),
  ([0x52, 0x49, 0x46, 0x46], 'RIFF container (WebP/WAV/AVI)'),
  ([0x49, 0x44, 0x33], 'MP3 audio (ID3)'),
  ([0x4D, 0x5A], 'Windows executable'),
  ([0x7F, 0x45, 0x4C, 0x46], 'Linux executable (ELF)'),
  ([0x52, 0x61, 0x72, 0x21], 'RAR archive'),
  ([0x37, 0x7A, 0xBC, 0xAF], '7-Zip archive'),
];

/// Identifies the real file type from its leading bytes.
/// Returns null when no common signature matches.
String? magicName(List<int> bytes) {
  for (final (sig, name) in _magics) {
    if (bytes.length < sig.length) continue;
    var hit = true;
    for (var j = 0; j < sig.length; j++) {
      if (bytes[j] != sig[j]) {
        hit = false;
        break;
      }
    }
    if (hit) return name;
  }
  if (bytes.length > 11 &&
      bytes[4] == 0x66 && bytes[5] == 0x74 && bytes[6] == 0x79 && bytes[7] == 0x70) {
    return 'MP4/MOV media';
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x53 && bytes[1] == 0x51 && bytes[2] == 0x4C &&
      bytes[3] == 0x69 && bytes[4] == 0x74 && bytes[5] == 0x65) {
    return 'SQLite database';
  }
  return null;
}

/// Extracts readable ASCII text runs (metadata, comments, hidden notes).
/// Keeps runs of at least [minLen] containing at least two letters.
List<String> extractStrings(List<int> bytes, {int minLen = 5, int maxOut = 300, int scanLimit = 4 * 1024 * 1024}) {
  final out = <String>[];
  final cur = StringBuffer();
  final limit = bytes.length < scanLimit ? bytes.length : scanLimit;
  for (var i = 0; i < limit; i++) {
    final b = bytes[i];
    if (b >= 32 && b < 127) {
      cur.writeCharCode(b);
    } else {
      if (cur.length >= minLen) out.add(cur.toString());
      cur.clear();
    }
    if (out.length >= 4000) break;
  }
  if (cur.length >= minLen) out.add(cur.toString());
  final good = out.where((s) => RegExp(r'[A-Za-z].*[A-Za-z]').hasMatch(s)).toList();
  return good.take(maxOut).toList();
}

/// Classic hex+ASCII dump of the first [max] bytes.
String hexDump(List<int> bytes, {int max = 512}) {
  final n = bytes.length < max ? bytes.length : max;
  final lines = <String>[];
  for (var off = 0; off < n; off += 16) {
    final hex = StringBuffer();
    final asc = StringBuffer();
    for (var i = 0; i < 16 && off + i < n; i++) {
      final b = bytes[off + i];
      hex.write('${b.toRadixString(16).padLeft(2, '0')} ');
      asc.write(b >= 32 && b < 127 ? String.fromCharCode(b) : '.');
    }
    lines.add('${off.toRadixString(16).padLeft(8, "0")}  ${hex.toString().padRight(48)}  $asc');
  }
  return lines.join('\n');
}

/// Extracts a bit plane (0 = least significant) of one channel from packed
/// RGB/RGBA bytes. [stride] is bytes per pixel (3 = RGB, 4 = RGBA).
/// Returns 0/255 values, one per pixel.
List<int> bitPlane(List<int> pixels, {required int channel, int bit = 0, int stride = 4}) {
  final count = pixels.length ~/ stride;
  final out = List<int>.filled(count, 0);
  for (var p = 0; p < count; p++) {
    out[p] = ((pixels[p * stride + channel] >> bit) & 1) == 1 ? 255 : 0;
  }
  return out;
}

/// Reads the LSB stream (R,G,B order, MSB-first packing) from packed pixels
/// and returns the raw decoded bytes as a Latin-1 string.
/// A hidden message sits inside noise, so callers grade runs, not the whole stream.
String lsbStream(List<int> pixels, {int stride = 4, int maxBytes = 600, int maxPixels = 400000}) {
  final count = pixels.length ~/ stride;
  final limit = count < maxPixels ? count : maxPixels;
  final out = <int>[];
  var byte = 0, used = 0;
  for (var p = 0; p < limit && out.length < maxBytes; p++) {
    for (var c = 0; c < 3; c++) {
      byte = (byte << 1) | (pixels[p * stride + c] & 1);
      if (++used == 8) {
        out.add(byte);
        byte = 0;
        used = 0;
      }
    }
  }
  return String.fromCharCodes(out);
}

/// Finds the longest printable-ASCII run (>= [minRun]) inside [text],
/// which is how a short LSB-hidden message is found inside noise.
/// Returns null when no qualifying run exists.
String? longestPrintableRun(String text, {int minRun = 10}) {
  final runs = text.split(RegExp(r'[^\x20-\x7E]+')).where((s) => s.length >= minRun && RegExp(r'[A-Za-z]{4}').hasMatch(s)).toList();
  if (runs.isEmpty) return null;
  runs.sort((a, b) => b.length.compareTo(a.length));
  return runs.first;
}
