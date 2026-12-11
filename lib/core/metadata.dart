import 'dart:convert';
import 'dart:io';

import 'forensics.dart';

/// One metadata field plus WHERE in the file it was found, so provenance
/// is visible per value instead of implied.
class MetadataEntry {
  const MetadataEntry(this.field, this.value, this.location);

  final String field;
  final String value;

  /// e.g. 'JPEG APP1 EXIF (IFD0)', 'PNG tEXt chunk', 'WebP EXIF chunk',
  /// 'JPEG COM marker', 'XMP packet', 'MP4 mvhd box'.
  final String location;
}

class MetadataResult {
  MetadataResult({required this.format});

  /// Container we identified: 'JPEG', 'PNG', 'WebP', 'MP4/MOV', 'unknown'.
  final String format;
  final List<MetadataEntry> entries = [];

  /// GPS coordinates when any supported metadata block carried them.
  /// A file fact, not proof of the scene location.
  double? gpsLat;
  double? gpsLng;

  /// Locations/blocks we do NOT read - shown so unsupported is never
  /// reported as absent.
  final List<String> unsupportedNotes = [];

  bool get present => entries.isNotEmpty;
}

/// Format-aware metadata extraction across the layouts different devices
/// actually write. Every value carries its location. Unsupported blocks are
/// named, never silently treated as absent. Never throws on malformed input.
MetadataResult extractMetadata(List<int> bytes) {
  try {
    return _extract(bytes);
  } catch (_) {
    final r = MetadataResult(format: 'unreadable');
    r.unsupportedNotes.add('parser stopped on malformed structure');
    return r;
  }
}

MetadataResult _extract(List<int> b) {
  if (b.length >= 4 && b[0] == 0xFF && b[1] == 0xD8) return _jpeg(b);
  if (b.length >= 8 &&
      b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
    return _png(b);
  }
  if (b.length >= 12 &&
      b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 &&
      b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) {
    return _webp(b);
  }
  if (b.length >= 12 && _isMp4(b)) {
    final brand = ascii.decode(b.sublist(8, 12), allowInvalid: true);
    if (_heifBrands.contains(brand)) {
      // HEIC/HEIF/AVIF share the ISO box layout but keep EXIF as an item,
      // which this tool does not parse. Say so instead of implying video.
      final r = MetadataResult(format: 'HEIF/AVIF image ($brand)');
      r.entries.add(MetadataEntry('Container brand', brand, 'ftyp box'));
      r.unsupportedNotes.add(
          'HEIF/AVIF: the EXIF/XMP items (camera, date, GPS) are NOT read. '
          'Absence of those fields here says nothing about the file.');
      return r;
    }
    return _mp4(b);
  }
  final r = MetadataResult(format: 'unknown');
  final kind = _sniffName(b);
  r.unsupportedNotes.add(kind == null
      ? 'unrecognized container - metadata may exist in a layout this tool does not read'
      : '$kind detected: its metadata is NOT read by this tool (supported: $supportedMetadataFormats)');
  return r;
}

/// Formats whose metadata this tool reads. Everything else is reported as
/// unread, never as empty.
const supportedMetadataFormats =
    'JPEG (EXIF, XMP, comment), PNG text chunks, WebP EXIF/XMP, MP4/MOV mvhd/udta';

const _heifBrands = {'heic', 'heix', 'hevc', 'hevx', 'mif1', 'msf1', 'avif', 'avis'};

String? _sniffName(List<int> b) {
  bool at(int i, String t) =>
      b.length >= i + t.length &&
      List.generate(t.length, (k) => b[i + k] == t.codeUnitAt(k)).every((x) => x);
  if (at(0, 'GIF8')) return 'GIF';
  if (at(0, 'BM')) return 'BMP';
  if (at(0, '%PDF')) return 'PDF';
  if (b.length >= 4 &&
      ((b[0] == 0x49 && b[1] == 0x49 && b[2] == 0x2A && b[3] == 0) ||
          (b[0] == 0x4D && b[1] == 0x4D && b[2] == 0 && b[3] == 0x2A))) {
    return 'TIFF/RAW';
  }
  if (at(0, 'PK')) return 'ZIP/Office container';
  return null;
}

bool _isMp4(List<int> b) {
  // ISO base media: box size (4) then 'ftyp'
  return b[4] == 0x66 && b[5] == 0x74 && b[6] == 0x79 && b[7] == 0x70;
}

// ---------------- JPEG ----------------

MetadataResult _jpeg(List<int> b) {
  final r = MetadataResult(format: 'JPEG');
  var pos = 2;
  var sawXmp = false;
  final unread = <String>{};
  while (pos + 4 <= b.length) {
    if (b[pos] != 0xFF) break;
    final marker = b[pos + 1];
    if (marker == 0xDA || marker == 0xD9) break; // SOS / EOI
    if (marker == 0xD8 || (marker >= 0xD0 && marker <= 0xD7)) {
      pos += 2;
      continue;
    }
    final len = (b[pos + 2] << 8) | b[pos + 3];
    if (len < 2 || pos + 2 + len > b.length) break;
    final segStart = pos + 4;
    final segEnd = pos + 2 + len;
    // Present-but-unread segments are named, so a file with some readable
    // metadata is not taken as having nothing else.
    if (marker == 0xED) unread.add('IPTC/Photoshop (APP13)');
    if (marker == 0xE2) unread.add('ICC profile / MPF (APP2)');
    if (marker == 0xE1 &&
        _matches(b, segStart, 'http://ns.adobe.com/xmp/extension/')) {
      unread.add('extended XMP (APP1)');
    }

    if (marker == 0xE1) {
      if (_matches(b, segStart, 'Exif\x00\x00')) {
        final ex = parseExif(b);
        if (ex.gpsLat != null) {
          r.gpsLat = ex.gpsLat;
          r.gpsLng = ex.gpsLon;
        }
        for (final e in ex.tags.entries) {
          r.entries.add(MetadataEntry(e.key, e.value, 'JPEG APP1 EXIF'));
        }
        if (ex.tags.isEmpty) {
          r.unsupportedNotes.add('EXIF APP1 present but no readable tags');
        }
      } else if (_matches(b, segStart, 'http://ns.adobe.com/xap/1.0/\x00')) {
        sawXmp = true;
        _readXmp(b, segStart + 29, segEnd, r, 'JPEG APP1 XMP');
      }
    } else if (marker == 0xFE) {
      // COM marker: free-form comment
      final text = _asciiRun(b, segStart, segEnd);
      if (text.isNotEmpty) {
        r.entries.add(MetadataEntry('Comment', text, 'JPEG COM marker'));
      }
    }
    pos += 2 + len;
  }
  if (unread.isNotEmpty) {
    r.unsupportedNotes.add(
        'present but NOT read: ${unread.join(', ')}. EXIF MakerNote data is also not decoded.');
  }
  if (r.entries.isEmpty && r.unsupportedNotes.isEmpty) {
    r.unsupportedNotes.add(
        'no metadata blocks found in this JPEG - stripped, never recorded, or written by an app that drops them');
  }
  return r;
}

// ---------------- PNG ----------------

MetadataResult _png(List<int> b) {
  final r = MetadataResult(format: 'PNG');
  var pos = 8;
  var sawExif = false;
  while (pos + 8 <= b.length) {
    final len = (b[pos] << 24) | (b[pos + 1] << 16) | (b[pos + 2] << 8) | b[pos + 3];
    if (len < 0 || pos + 12 + len > b.length) break;
    final type = ascii.decode(b.sublist(pos + 4, pos + 8), allowInvalid: true);
    final data = pos + 8;
    final end = data + len;
    if (type == 'tEXt') {
      final nul = _indexOf(b, 0, data, end);
      if (nul > data) {
        final key = ascii.decode(b.sublist(data, nul), allowInvalid: true);
        final val = ascii.decode(b.sublist(nul + 1, end), allowInvalid: true);
        r.entries.add(MetadataEntry(key, val, 'PNG tEXt chunk'));
      }
    } else if (type == 'zTXt') {
      final nul = _indexOf(b, 0, data, end);
      if (nul > data && nul + 2 < end) {
        final key = ascii.decode(b.sublist(data, nul), allowInvalid: true);
        try {
          final inflated =
              ZLibDecoder().convert(b.sublist(nul + 2, end));
          r.entries.add(MetadataEntry(
              key, ascii.decode(inflated, allowInvalid: true), 'PNG zTXt chunk'));
        } catch (_) {
          r.unsupportedNotes.add('zTXt chunk "$key" could not be inflated');
        }
      }
    } else if (type == 'iTXt') {
      // keyword\0 compFlag compMethod lang\0 translated\0 text
      final nul = _indexOf(b, 0, data, end);
      if (nul > data && nul + 3 < end) {
        final key = ascii.decode(b.sublist(data, nul), allowInvalid: true);
        final compressed = b[nul + 1] == 1;
        var p = nul + 3;
        p = _skipNul(b, p, end); // language tag
        p = _skipNul(b, p, end); // translated keyword
        if (p < end) {
          try {
            final raw = b.sublist(p, end);
            final out = compressed
                ? ZLibDecoder().convert(raw)
                : raw;
            r.entries.add(MetadataEntry(key, utf8.decode(out, allowMalformed: true),
                'PNG iTXt chunk'));
          } catch (_) {
            r.unsupportedNotes.add('iTXt chunk "$key" could not be decoded');
          }
        }
      }
    } else if (type == 'eXIf') {
      sawExif = true;
      final ex = parseTiffBytes(b.sublist(data, end));
      if (ex.gpsLat != null) {
        r.gpsLat = ex.gpsLat;
        r.gpsLng = ex.gpsLon;
      }
      for (final e in ex.tags.entries) {
        r.entries.add(MetadataEntry(e.key, e.value, 'PNG eXIf chunk'));
      }
    }
    pos += 12 + len;
  }
  if (r.entries.isEmpty && !sawExif) {
    r.unsupportedNotes.add(
        'no text/EXIF chunks found in this PNG - most screenshots and chat-app PNGs carry none');
  }
  return r;
}

// ---------------- WebP ----------------

MetadataResult _webp(List<int> b) {
  final r = MetadataResult(format: 'WebP');
  var pos = 12;
  while (pos + 8 <= b.length) {
    final fourcc = ascii.decode(b.sublist(pos, pos + 4), allowInvalid: true);
    final size = b[pos + 4] | (b[pos + 5] << 8) | (b[pos + 6] << 16) | (b[pos + 7] << 24);
    final data = pos + 8;
    final end = data + size > b.length ? b.length : data + size;
    if (fourcc == 'EXIF') {
      final ex = parseTiffBytes(b.sublist(data, end));
      if (ex.gpsLat != null) {
        r.gpsLat = ex.gpsLat;
        r.gpsLng = ex.gpsLon;
      }
      for (final e in ex.tags.entries) {
        r.entries.add(MetadataEntry(e.key, e.value, 'WebP EXIF chunk'));
      }
    } else if (fourcc == 'XMP ') {
      _readXmp(b, data, end, r, 'WebP XMP chunk');
    }
    pos = data + size + (size.isOdd ? 1 : 0);
  }
  if (r.entries.isEmpty) {
    r.unsupportedNotes.add('no EXIF/XMP chunks found in this WebP');
  }
  return r;
}

// ---------------- MP4 / MOV ----------------

MetadataResult _mp4(List<int> b) {
  final brand = ascii.decode(b.sublist(8, 12), allowInvalid: true);
  final r = MetadataResult(format: 'MP4/MOV ($brand)');
  r.entries.add(MetadataEntry('Container brand', brand, 'ftyp box'));
  // Walk top-level boxes for moov -> mvhd / udta.
  var pos = 0;
  while (pos + 8 <= b.length && pos < 1024 * 1024 * 64) {
    var size = (b[pos] << 24) | (b[pos + 1] << 16) | (b[pos + 2] << 8) | b[pos + 3];
    final type = ascii.decode(b.sublist(pos + 4, pos + 8), allowInvalid: true);
    if (size == 1 && pos + 16 <= b.length) {
      // 64-bit size - read low 4 bytes (files here are far below 4GB boxes)
      size = (b[pos + 12] << 24) | (b[pos + 13] << 16) | (b[pos + 14] << 8) | b[pos + 15];
      if (type == 'moov') _readMoov(b, pos + 16, pos + size, r);
    } else if (type == 'moov' && size > 8) {
      _readMoov(b, pos + 8, (pos + size).clamp(0, b.length), r);
    }
    if (size < 8) break;
    pos += size;
  }
  r.unsupportedNotes.add(
      'MP4 metadata varies widely by device (QuickTime keys, udta, XMP); this reads mvhd times and free-form udta text only');
  return r;
}

void _readMoov(List<int> b, int start, int end, MetadataResult r) {
  var pos = start;
  while (pos + 8 <= end && pos + 8 <= b.length) {
    final size = (b[pos] << 24) | (b[pos + 1] << 16) | (b[pos + 2] << 8) | b[pos + 3];
    final type = ascii.decode(b.sublist(pos + 4, pos + 8), allowInvalid: true);
    if (type == 'mvhd' && pos + 32 <= b.length) {
      final version = b[pos + 8];
      int created, modified;
      if (version == 1 && pos + 36 <= b.length) {
        // 64-bit times: low 32 bits suffice for real dates
        created = _u32be(b, pos + 16);
        modified = _u32be(b, pos + 24);
      } else {
        created = _u32be(b, pos + 12);
        modified = _u32be(b, pos + 16);
      }
      final epoch = DateTime.utc(1904, 1, 1);
      if (created > 0) {
        r.entries.add(MetadataEntry(
            'Creation time',
            epoch.add(Duration(seconds: created)).toIso8601String(),
            'MP4 mvhd box'));
      }
      if (modified > 0) {
        r.entries.add(MetadataEntry(
            'Modification time',
            epoch.add(Duration(seconds: modified)).toIso8601String(),
            'MP4 mvhd box'));
      }
    } else if (type == 'udta' && size > 8) {
      final text = _asciiRun(b, pos + 8, (pos + size).clamp(0, b.length));
      if (text.length >= 4) {
        r.entries.add(MetadataEntry('User data', text, 'MP4 udta box'));
      }
    }
    if (size < 8) break;
    pos += size;
  }
}

// ---------------- XMP ----------------

void _readXmp(List<int> b, int start, int end, MetadataResult r, String loc) {
  final text = utf8.decode(b.sublist(start, end.clamp(0, b.length)),
      allowMalformed: true);
  // Pull a handful of common, meaningful XMP fields.
  final fields = {
    'xmp:CreatorTool': 'Creator tool',
    'xmp:CreateDate': 'Create date',
    'xmp:ModifyDate': 'Modify date',
    'tiff:Make': 'Camera make',
    'tiff:Model': 'Camera model',
    'dc:format': 'Format',
    'xmpMM:DocumentID': 'Document ID',
  };
  fields.forEach((tag, label) {
    final m = RegExp('$tag="([^"]{1,200})"').firstMatch(text) ??
        RegExp('<$tag>([^<]{1,200})</$tag>').firstMatch(text);
    if (m != null) r.entries.add(MetadataEntry(label, m.group(1)!, loc));
  });
}

// ---------------- helpers ----------------

int _u32be(List<int> b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

bool _matches(List<int> b, int start, String prefix) {
  final p = prefix.codeUnits;
  if (start + p.length > b.length) return false;
  for (var i = 0; i < p.length; i++) {
    if (b[start + i] != p[i]) return false;
  }
  return true;
}

int _indexOf(List<int> b, int byte, int start, int end) {
  for (var i = start; i < end; i++) {
    if (b[i] == byte) return i;
  }
  return -1;
}

int _skipNul(List<int> b, int p, int end) {
  final n = _indexOf(b, 0, p, end);
  return n < 0 ? end : n + 1;
}

String _asciiRun(List<int> b, int start, int end) {
  final chars = <int>[];
  for (var i = start; i < end && i < b.length; i++) {
    final c = b[i];
    if (c >= 32 && c < 127) {
      chars.add(c);
    } else if (chars.isNotEmpty && chars.length >= 3) {
      break;
    } else if (chars.isNotEmpty) {
      chars.clear();
    }
  }
  return String.fromCharCodes(chars).trim();
}
