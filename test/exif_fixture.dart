/// Shared test fixture: synthetic EXIF JPEG bytes.
/// Builds a minimal JPEG holding EXIF: Make=AcmeCam, Model=Z9,
/// DateTaken=2024:01:02 03:04:05, GPS 18.52N 73.85E.
List<int> exifJpegFixture({String latRef = 'N', String lonRef = 'E', bool bigEndian = false}) {
  final tiff = <int>[];
  void le16(List<int> l, int v) { l.add(v & 0xFF); l.add((v >> 8) & 0xFF); }
  void le32(List<int> l, int v) { le16(l, v & 0xFFFF); le16(l, (v >> 16) & 0xFFFF); }
  void be16(List<int> l, int v) { l.add((v >> 8) & 0xFF); l.add(v & 0xFF); }
  void be32(List<int> l, int v) { be16(l, (v >> 16) & 0xFFFF); be16(l, v & 0xFFFF); }
  void Function(List<int>, int) e16 = bigEndian ? be16 : le16;
  void Function(List<int>, int) e32 = bigEndian ? be32 : le32;
  void ascii(List<int> l, String v) { l.addAll(v.codeUnits); l.add(0); }

  final data = <int>[]; // overflow data area (beyond 4-byte inline values)
  final dataBase = 8 + 2 + 4 * 12 + 4; // after IFD0 header+entries+next
  // IFD0 entries: tag, type, count, value/offset (little endian)
  List<int> entry(int tag, int type, int count, List<int> valueField) {
    final e = <int>[];
    e16(e, tag); e16(e, type); e32(e, count); e.addAll(valueField);
    return e;
  }
  List<int> inlineAscii(String v) {
    final b = [...v.codeUnits, 0];
    while (b.length < 4) { b.add(0); }
    return b;
  }
  List<int> offRef(String v) {
    final off = dataBase + data.length;
    ascii(data, v);
    final e = <int>[]; e32(e, off); return e;
  }

  // Exif sub-IFD lives after data area starts; compute sizes first.
  final dateStr = '2024:01:02 03:04:05';
  // data area layout: 'AcmeCam'(8) + dateStr(20) + latRats(24) + lonRats(24) = 76
  final exifIfdOff = dataBase + 76;
  final gpsIfdOff = exifIfdOff + 2 + 12 + 4;

  final ifd0 = <int>[];
  e16(ifd0, 4);
  ifd0.addAll(entry(0x010F, 2, 8, offRef('AcmeCam')));
  ifd0.addAll(entry(0x0110, 2, 3, inlineAscii('Z9')));
  { final e = <int>[]; e16(e, 0x8769); e16(e, 4); e32(e, 1); e32(e, exifIfdOff); ifd0.addAll(e); }
  { final e = <int>[]; e16(e, 0x8825); e16(e, 4); e32(e, 1); e32(e, gpsIfdOff); ifd0.addAll(e); }
  e32(ifd0, 0);

  // data area continues: date, lat rationals, lon rationals
  // ('AcmeCam' was already appended by offRef above)
  ascii(data, dateStr);
  for (final pair in [[18, 1], [312, 10], [0, 1]]) { e32(data, pair[0]); e32(data, pair[1]); }
  for (final pair in [[73, 1], [51, 1], [0, 1]]) { e32(data, pair[0]); e32(data, pair[1]); }

  final exifIfd = <int>[];
  e16(exifIfd, 1);
  { final e = <int>[]; e16(e, 0x9003); e16(e, 2); e32(e, dateStr.length + 1); e32(e, dataBase + 8); exifIfd.addAll(e); }
  e32(exifIfd, 0);

  final gpsIfd = <int>[];
  e16(gpsIfd, 4);
  gpsIfd.addAll(entry(1, 2, 2, inlineAscii(latRef)));
  { final e = <int>[]; e16(e, 2); e16(e, 5); e32(e, 3); e32(e, dataBase + 28); gpsIfd.addAll(e); }
  gpsIfd.addAll(entry(3, 2, 2, inlineAscii(lonRef)));
  { final e = <int>[]; e16(e, 4); e16(e, 5); e32(e, 3); e32(e, dataBase + 52); gpsIfd.addAll(e); }
  e32(gpsIfd, 0);

  tiff.addAll(bigEndian ? [0x4D, 0x4D] : [0x49, 0x49]); e16(tiff, 42); e32(tiff, 8);
  tiff.addAll(ifd0); tiff.addAll(data); tiff.addAll(exifIfd); tiff.addAll(gpsIfd);

  final app1 = <int>[0xFF, 0xE1];
  final segLen = tiff.length + 8; // includes the 2 length bytes + 'Exif00'
  app1.add((segLen >> 8) & 0xFF); app1.add(segLen & 0xFF);
  app1.addAll([0x45, 0x78, 0x69, 0x66, 0, 0]);
  app1.addAll(tiff);
  return [0xFF, 0xD8, ...app1, 0xFF, 0xD9];
}

