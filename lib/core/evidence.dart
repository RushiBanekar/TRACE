/// Evidence core: content hashing and a chain-of-custody style log.
///
/// Every artifact the workbench touches (an image, a decoded string, a
/// downloaded page) gets a SHA-256 digest recorded alongside what it is,
/// where it came from, and when it was seen. The log is append-only:
/// entries are never edited or deleted, only added, so the record of an
/// investigation stays ordered and tamper-evident.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

/// SHA-256 hex digest of raw bytes. This is the fingerprint used to tell
/// two files apart and to prove a file has not changed since it was logged.
String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

/// What kind of thing an evidence entry describes.
enum EvidenceKind { image, text, url, file, other }

EvidenceKind evidenceKindFromName(String name) => EvidenceKind.values
    .firstWhere((k) => k.name == name, orElse: () => EvidenceKind.other);

/// One append-only entry in the evidence log.
class EvidenceEntry {
  EvidenceEntry({
    required this.kind,
    required this.label,
    required this.sha256,
    required this.createdAt,
    this.note = '',
    this.tags = const [],
  });

  final EvidenceKind kind;

  /// Human label, e.g. the original filename or a short description.
  final String label;

  /// SHA-256 hex digest of the artifact's bytes at log time.
  final String sha256;

  /// When the entry was created (UTC).
  final DateTime createdAt;

  /// Free-text observation. Keep facts, not speculation, here.
  final String note;

  final List<String> tags;

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        'label': label,
        'sha256': sha256,
        'createdAt': createdAt.toIso8601String(),
        'note': note,
        'tags': tags,
      };

  factory EvidenceEntry.fromJson(Map<String, Object?> json) => EvidenceEntry(
        kind: evidenceKindFromName(json['kind'] as String? ?? ''),
        label: json['label'] as String? ?? '',
        sha256: json['sha256'] as String? ?? '',
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '')?.toUtc() ??
                DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        note: json['note'] as String? ?? '',
        tags: (json['tags'] as List?)?.cast<String>() ?? const [],
      );
}

/// An ordered, append-only collection of evidence entries.
class EvidenceLog {
  final List<EvidenceEntry> _entries = [];

  List<EvidenceEntry> get entries => List.unmodifiable(_entries);

  int get length => _entries.length;

  /// Hash [bytes] and record the artifact. Returns the created entry.
  EvidenceEntry record(
    List<int> bytes, {
    required EvidenceKind kind,
    required String label,
    String note = '',
    List<String> tags = const [],
    DateTime? at,
  }) {
    final entry = EvidenceEntry(
      kind: kind,
      label: label,
      sha256: sha256Hex(bytes),
      createdAt: (at ?? DateTime.now()).toUtc(),
      note: note,
      tags: tags,
    );
    _entries.add(entry);
    return entry;
  }

  /// True when an artifact with this digest is already in the log.
  bool containsDigest(String digest) =>
      _entries.any((e) => e.sha256 == digest);

  /// Re-hash [bytes] and compare against the logged digest for [label].
  /// Returns null when the label is not in the log.
  bool? verify(List<int> bytes, String label) {
    for (final e in _entries) {
      if (e.label == label) return e.sha256 == sha256Hex(bytes);
    }
    return null;
  }

  /// Export as newline-delimited JSON: one entry per line, oldest first.
  /// NDJSON streams well and diffs line-by-line in git.
  String toNdjson() =>
      _entries.map((e) => jsonEncode(e.toJson())).join('\n');

  /// Parse an NDJSON export back into a log.
  static EvidenceLog fromNdjson(String text) {
    final log = EvidenceLog();
    for (final line in const LineSplitter().convert(text)) {
      if (line.trim().isEmpty) continue;
      Object? decoded;
      try {
        decoded = jsonDecode(line);
      } on FormatException {
        continue; // tolerate corrupted lines in an export
      }
      if (decoded is Map<String, Object?>) {
        log._entries.add(EvidenceEntry.fromJson(decoded));
      }
    }
    return log;
  }
}
