/// TRACE image-forensics core: pure byte-level analysis.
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
/// For JPEGs the scan stops where the compressed image data begins (the
/// SOS segment): strings inside compressed pixel data are random noise,
/// and metadata lives in the header segments before it.
List<String> extractStrings(List<int> bytes, {int minLen = 5, int maxOut = 300, int scanLimit = 4 * 1024 * 1024}) {
  final end = _meaningfulScanEnd(bytes);
  final out = <String>[];
  final cur = StringBuffer();
  final limit = end < scanLimit ? end : scanLimit;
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

/// Offset where meaningful text ends: for JPEG, the start of the entropy-
/// coded scan data; for anything else, the whole file.
int _meaningfulScanEnd(List<int> b) {
  if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return b.length;
  var pos = 2;
  while (pos + 4 <= b.length) {
    if (b[pos] != 0xFF) return b.length;
    final marker = b[pos + 1];
    if (marker == 0xDA) return pos; // start of scan: compressed data follows
    if (marker == 0xD9) return pos;
    final len = (b[pos + 2] << 8) | b[pos + 3];
    if (len < 2 || pos + 2 + len > b.length) return b.length;
    pos += 2 + len;
  }
  return b.length;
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

// ---------- whole-file report (pure: bytes in, report out) ----------

class ForensicsReport {
  final String fileName;
  final int sizeBytes;
  final String? magic; // detected type from leading bytes, null = unknown
  final String extension; // lowercased, '' when absent
  final bool extensionMismatch;
  final String identityNote;
  final List<String> strings;
  final int totalStrings;
  final String hexPreview;
  final bool pixelsScanned;
  final String? lsbMessage;
  final String stegoNote;
  final ExifData exif;
  ForensicsReport({
    required this.fileName,
    required this.sizeBytes,
    required this.magic,
    required this.extension,
    required this.extensionMismatch,
    required this.identityNote,
    required this.strings,
    required this.totalStrings,
    required this.hexPreview,
    required this.pixelsScanned,
    required this.lsbMessage,
    required this.stegoNote,
    required this.exif,
  });
}

/// Maps common extensions to the magic-signature family they should carry.
const Map<String, String> _extFamilies = {
  'jpg': 'JPEG', 'jpeg': 'JPEG', 'png': 'PNG', 'gif': 'GIF', 'bmp': 'BMP',
  'pdf': 'PDF', 'zip': 'ZIP', 'docx': 'ZIP', 'xlsx': 'ZIP', 'apk': 'ZIP',
  'gz': 'GZIP', 'mp3': 'MP3', 'exe': 'Windows', 'webp': 'RIFF', 'wav': 'RIFF',
  'avi': 'RIFF', 'rar': 'RAR', '7z': '7-Zip', 'mp4': 'MP4/MOV', 'mov': 'MP4/MOV',
  'sqlite': 'SQLite', 'db': 'SQLite',
};

/// Byte-level report for one file. [rgba] is decoded RGBA pixels when the
/// caller could decode the image; without it, stego checks are skipped.
ForensicsReport analyzeFileBytes(String fileName, List<int> bytes, {List<int>? rgba}) {
  final magic = magicName(bytes);
  final ext = fileName.contains('.')
      ? fileName.split('.').last.toLowerCase()
      : '';
  final expected = _extFamilies[ext];
  var mismatch = false;
  String note;
  if (magic == null) {
    note = ext.isEmpty
        ? 'No common file signature found in the leading bytes.'
        : 'Bytes carry no common .$ext signature - could be raw, truncated, or disguised.';
  } else if (expected != null && !magic.startsWith(expected)) {
    mismatch = true;
    note = 'MISMATCH: named .$ext but bytes say $magic. Renamed or disguised file.';
  } else if (expected != null) {
    note = 'Extension matches the bytes: $magic.';
  } else {
    note = 'Bytes say: $magic.';
  }

  final allStrings = extractStrings(bytes);
  final shown = allStrings.take(40).toList();

  String? lsb;
  String stego;
  if (rgba != null && rgba.length >= 4 * 64) {
    lsb = longestPrintableRun(lsbStream(rgba));
    stego = lsb != null
        ? 'Readable text found in RGB least-significant bits - consistent with simple LSB hiding, verify by eye.'
        : 'No readable message in the RGB least-significant bits scanned. This checks simple LSB hiding only - it does not rule out steganography.';
  } else {
    stego = 'Pixel-level stego check skipped - could not decode pixels from this file.';
  }

  return ForensicsReport(
    fileName: fileName,
    sizeBytes: bytes.length,
    magic: magic,
    extension: ext,
    extensionMismatch: mismatch,
    identityNote: note,
    strings: shown,
    totalStrings: allStrings.length,
    hexPreview: hexDump(bytes),
    pixelsScanned: rgba != null && rgba.length >= 4 * 64,
    lsbMessage: lsb,
    stegoNote: stego,
    exif: parseExif(bytes),
  );
}

// ---------- EXIF metadata (structured JPEG APP1/TIFF parsing) ----------

class ExifData {
  final Map<String, String> tags; // friendly name -> value
  final double? gpsLat;
  final double? gpsLon;
  final bool present;
  ExifData(this.tags, this.gpsLat, this.gpsLon) : present = tags.isNotEmpty;
  static final empty = ExifData(const {}, null, null);
}

/// Parses EXIF from JPEG bytes (APP1 -> TIFF IFDs). Extracts device make/
/// model, software, datetimes, orientation and GPS position when present.
/// Self-reported data: cameras/apps write it, editors can change or strip it.
ExifData parseExif(List<int> bytes) {
  try {
    return _parseExif(bytes);
  } catch (_) {
    return ExifData.empty;
  }
}

ExifData _parseExif(List<int> b) {
  if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return ExifData.empty;
  // Walk JPEG segments looking for APP1 (0xFFE1) with the Exif header.
  var pos = 2;
  while (pos + 4 <= b.length) {
    if (b[pos] != 0xFF) return ExifData.empty;
    final marker = b[pos + 1];
    if (marker == 0xDA || marker == 0xD9) return ExifData.empty; // SOS/EOI
    final len = (b[pos + 2] << 8) | b[pos + 3];
    if (len < 2 || pos + 2 + len > b.length) return ExifData.empty;
    if (marker == 0xE1 &&
        len >= 8 &&
        b[pos + 4] == 0x45 && // E
        b[pos + 5] == 0x78 && // x
        b[pos + 6] == 0x69 && // i
        b[pos + 7] == 0x66 && // f
        b[pos + 8] == 0 &&
        b[pos + 9] == 0) {
      return _parseTiff(b, pos + 10, pos + 2 + len);
    }
    pos += 2 + len;
  }
  return ExifData.empty;
}

/// Parse a raw TIFF block (as embedded in PNG eXIf / WebP EXIF chunks).
ExifData parseTiffBytes(List<int> bytes) {
  try {
    return _parseTiff(bytes, 0, bytes.length);
  } catch (_) {
    return ExifData.empty;
  }
}

ExifData _parseTiff(List<int> b, int tiff, int end) {
  final le = b[tiff] == 0x49 && b[tiff + 1] == 0x49; // 'II' little-endian
  if (!le && !(b[tiff] == 0x4D && b[tiff + 1] == 0x4D)) return ExifData.empty;
  int u16(int o) =>
      le ? b[o] | (b[o + 1] << 8) : (b[o] << 8) | b[o + 1];
  int u32(int o) => le
      ? b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)
      : (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

  String ascii(int off, int count) {
    final chars = <int>[];
    for (var i = 0; i < count && tiff + off + i < end; i++) {
      final c = b[tiff + off + i];
      if (c == 0) break;
      if (c < 32 || c > 126) return '';
      chars.add(c);
    }
    return String.fromCharCodes(chars).trim();
  }

  final tags = <String, String>{};
  double? lat, lon;

  void readIfd(int ifdOff, Map<int, String> names, {String? prefix}) {
    if (ifdOff <= 0 || tiff + ifdOff + 2 > end) return;
    final count = u16(tiff + ifdOff);
    for (var i = 0; i < count; i++) {
      final e = tiff + ifdOff + 2 + i * 12;
      if (e + 12 > end) return;
      final tag = u16(e);
      final type = u16(e + 2);
      final n = u32(e + 4);
      final name = names[tag];
      if (name == null) continue;
      String? value;
      if (type == 2) {
        // ASCII: <=4 bytes inline, else at offset
        value = n <= 4
            ? ascii(e + 8 - tiff, n)
            : ascii(u32(e + 8), n);
      } else if (type == 3 && n == 1) {
        value = '${u16(e + 8)}';
      } else if (type == 4 && n == 1) {
        value = '${u32(e + 8)}';
      }
      if (value != null && value.isNotEmpty) tags[name] = value;
    }
  }

  // Sub-IFD pointers live in IFD0.
  int subPtr(int wantedTag) {
    final ifd0 = u32(tiff + 4);
    if (tiff + ifd0 + 2 > end) return 0;
    final count = u16(tiff + ifd0);
    for (var i = 0; i < count; i++) {
      final e = tiff + ifd0 + 2 + i * 12;
      if (e + 12 > end) return 0;
      if (u16(e) == wantedTag && u16(e + 2) == 4) return u32(e + 8);
    }
    return 0;
  }

  readIfd(u32(tiff + 4), {
    0x010F: 'Camera make',
    0x0110: 'Camera model',
    0x0112: 'Orientation',
    0x0131: 'Software',
    0x0132: 'Date modified',
  });
  readIfd(subPtr(0x8769), {
    0x9003: 'Date taken',
    0x9004: 'Date digitized',
    0x9286: 'User comment',
  });

  // GPS IFD: rationals deg/min/sec + hemisphere refs.
  final gpsOff = subPtr(0x8825);
  if (gpsOff > 0 && tiff + gpsOff + 2 <= end) {
    String refLat = 'N', refLon = 'E';
    double? latV, lonV;
    double? rat3(int e) {
      final off = u32(e + 8);
      if (tiff + off + 24 > end) return null;
      double r(int i) {
        final num = u32(tiff + off + i * 8).toDouble();
        final den = u32(tiff + off + i * 8 + 4).toDouble();
        return den == 0 ? 0 : num / den;
      }

      return r(0) + r(1) / 60 + r(2) / 3600;
    }

    final count = u16(tiff + gpsOff);
    for (var i = 0; i < count; i++) {
      final e = tiff + gpsOff + 2 + i * 12;
      if (e + 12 > end) break;
      final tag = u16(e);
      final type = u16(e + 2);
      if (tag == 1 && type == 2) refLat = ascii(e + 8 - tiff, 2).isEmpty ? 'N' : String.fromCharCode(b[e + 8]);
      if (tag == 3 && type == 2) refLon = ascii(e + 8 - tiff, 2).isEmpty ? 'E' : String.fromCharCode(b[e + 8]);
      if (tag == 2 && type == 5) latV = rat3(e);
      if (tag == 4 && type == 5) lonV = rat3(e);
    }
    if (latV != null && lonV != null) {
      lat = refLat == 'S' ? -latV : latV;
      lon = refLon == 'W' ? -lonV : lonV;
      tags['GPS position'] =
          '${lat.toStringAsFixed(6)}, ${lon.toStringAsFixed(6)} ($refLat/$refLon)';
    }
  }

  return ExifData(tags, lat, lon);
}
