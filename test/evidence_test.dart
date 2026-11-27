import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/evidence.dart';

void main() {
  group('sha256Hex', () {
    test('matches the published SHA-256 test vector for "abc"', () {
      expect(
        sha256Hex(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('empty input matches the published empty-string digest', () {
      expect(
        sha256Hex(const <int>[]),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
    });

    test('different bytes give different digests', () {
      expect(sha256Hex(utf8.encode('a')), isNot(sha256Hex(utf8.encode('b'))));
    });
  });

  group('EvidenceLog', () {
    test('record hashes bytes and appends in order', () {
      final log = EvidenceLog();
      final e1 = log.record(utf8.encode('abc'),
          kind: EvidenceKind.text, label: 'note', at: DateTime.utc(2026, 1, 1));
      final e2 = log.record(utf8.encode('xyz'),
          kind: EvidenceKind.image,
          label: 'photo.jpg',
          at: DateTime.utc(2026, 1, 2));
      expect(log.length, 2);
      expect(log.entries[0], same(e1));
      expect(log.entries[1], same(e2));
      expect(
          e1.sha256,
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(e1.createdAt, DateTime.utc(2026, 1, 1));
    });

    test('entries list is unmodifiable (append-only)', () {
      final log = EvidenceLog();
      log.record(utf8.encode('a'), kind: EvidenceKind.file, label: 'f');
      expect(() => log.entries.clear(), throwsUnsupportedError);
      expect(log.length, 1);
    });

    test('containsDigest finds recorded artifacts', () {
      final log = EvidenceLog();
      log.record(utf8.encode('abc'), kind: EvidenceKind.text, label: 'n');
      expect(
          log.containsDigest(
              'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'),
          isTrue);
      expect(log.containsDigest('00' * 32), isFalse);
    });

    test('verify confirms unchanged bytes and rejects changed bytes', () {
      final log = EvidenceLog();
      log.record(utf8.encode('original'), kind: EvidenceKind.file, label: 'ev');
      expect(log.verify(utf8.encode('original'), 'ev'), isTrue);
      expect(log.verify(utf8.encode('tampered'), 'ev'), isFalse);
      expect(log.verify(utf8.encode('original'), 'unknown-label'), isNull);
    });

    test('NDJSON export round-trips through fromNdjson', () {
      final log = EvidenceLog();
      log.record(utf8.encode('abc'),
          kind: EvidenceKind.image,
          label: 'a.png',
          note: 'found on forum',
          tags: const ['stego', 'suspect'],
          at: DateTime.utc(2026, 2, 3, 4, 5, 6));
      log.record(utf8.encode('def'), kind: EvidenceKind.url, label: 'page');
      final restored = EvidenceLog.fromNdjson(log.toNdjson());
      expect(restored.length, 2);
      final e = restored.entries[0];
      expect(e.kind, EvidenceKind.image);
      expect(e.label, 'a.png');
      expect(e.note, 'found on forum');
      expect(e.tags, ['stego', 'suspect']);
      expect(e.createdAt, DateTime.utc(2026, 2, 3, 4, 5, 6));
      expect(e.sha256, sha256Hex(utf8.encode('abc')));
      expect(restored.entries[1].kind, EvidenceKind.url);
    });

    test('fromNdjson skips blank lines and ignores non-object lines', () {
      final log = EvidenceLog();
      log.record(utf8.encode('a'), kind: EvidenceKind.other, label: 'x');
      final messy = '${log.toNdjson()}\n\nnot json\n[1,2]';
      final restored = EvidenceLog.fromNdjson(messy);
      expect(restored.length, 1);
    });

    test('unknown kind name falls back to EvidenceKind.other', () {
      final e = EvidenceEntry.fromJson({'kind': 'hologram', 'label': 'x'});
      expect(e.kind, EvidenceKind.other);
    });
  });
}
