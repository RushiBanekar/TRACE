import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'closeness.dart';
import 'email_search.dart';
import 'person_search.dart';

/// A saved search report. The text is the report; [sha256] lets the user see
/// later that it was not changed.
class SavedReport {
  SavedReport(this.id, this.kind, this.title, this.createdAt, this.text, this.sha256);
  final String id;
  final String kind; // name | email | username
  final String title;
  final DateTime createdAt;
  final String text;
  final String sha256;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'title': title,
        'createdAt': createdAt.toIso8601String(),
        'text': text,
        'sha256': sha256,
      };

  static SavedReport? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      return SavedReport(
          j['id'] as String,
          j['kind'] as String,
          j['title'] as String,
          DateTime.parse(j['createdAt'] as String),
          j['text'] as String,
          j['sha256'] as String);
    } catch (_) {
      return null;
    }
  }

  bool get intact => sha256 == sha256Of(text);
}

String sha256Of(String t) => sha256.convert(utf8.encode(t)).toString();

/// Files in an app-private folder. Photos are never stored, only links.
class ReportStore {
  ReportStore(this.dir);
  final Directory dir;

  Future<SavedReport> save(String kind, String title, String text,
      {DateTime? at}) async {
    await dir.create(recursive: true);
    final now = at ?? DateTime.now();
    final id = '${now.microsecondsSinceEpoch}';
    final r = SavedReport(id, kind, title, now, text, sha256Of(text));
    await File('${dir.path}/report_$id.json').writeAsString(jsonEncode(r.toJson()));
    return r;
  }

  Future<List<SavedReport>> list() async {
    if (!await dir.exists()) return [];
    final out = <SavedReport>[];
    await for (final f in dir.list()) {
      if (f is File && f.path.endsWith('.json') && f.path.contains('report_')) {
        try {
          final r = SavedReport.fromJson(jsonDecode(await f.readAsString()));
          if (r != null) out.add(r);
        } catch (_) {}
      }
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  Future<void> delete(String id) async {
    final f = File('${dir.path}/report_$id.json');
    if (await f.exists()) await f.delete();
  }
}

String _stamp(DateTime t) => t.toIso8601String().split('.').first;

String buildNameReport(PersonSearchReport r, List<Scored> ranked,
    {required bool paidOn, required DateTime at}) {
  final b = StringBuffer()
    ..writeln('DOSSIER REPORT: NAME SEARCH')
    ..writeln('Query: ${r.query}')
    ..writeln('Time: ${_stamp(at)}')
    ..writeln('Paid sources (Apify): ${paidOn ? 'ON' : 'OFF'}')
    ..writeln('Ranking: local, against the user\'s About me; leads, not proof.')
    ..writeln();
  for (final p in Platform.values) {
    final o = r.outcomes[p]!;
    b.writeln('${p.name.toUpperCase()}: ${o.state.name}');
    for (final n in o.notes) {
      b.writeln('  note: $n');
    }
    for (final s in ranked.where((s) => s.candidate.platform == p)) {
      final c = s.candidate;
      b.writeln('  - @${normalizeHandle(c.username)}'
          '${c.displayName != null ? ' (${c.displayName})' : ''}'
          '  score ${s.score}');
      if (c.profileUrl != null) b.writeln('    link: ${c.profileUrl}');
      if (c.photoUrl != null) b.writeln('    photo: ${c.photoUrl}');
      if (c.bio != null && c.bio!.isNotEmpty) b.writeln('    bio: ${c.bio}');
      for (final t in c.extraText) {
        b.writeln('    ${t}');
      }
      b.writeln('    why: ${s.reasons.join('; ')}');
      b.writeln('    source: ${c.sourceName}');
    }
    b.writeln();
  }
  return b.toString().trimRight();
}

String buildEmailReport(String email, List<EmailSourceOutcome> out,
    {required bool paidOn, required DateTime at}) {
  final b = StringBuffer()
    ..writeln('DOSSIER REPORT: EMAIL SEARCH')
    ..writeln('Query: $email')
    ..writeln('Time: ${_stamp(at)}')
    ..writeln('Paid sources: ${paidOn ? 'ON' : 'OFF'}')
    ..writeln();
  for (final o in out) {
    b.writeln('${o.source}: ${o.state.name}${o.note != null ? ' (${o.note})' : ''}');
    for (final f in o.findings) {
      b.writeln('  - ${f.text}');
      if (f.url != null) b.writeln('    link: ${f.url}');
      if (f.photoUrl != null) b.writeln('    photo: ${f.photoUrl}');
      b.writeln('    ${f.confidence}');
    }
    b.writeln();
  }
  return b.toString().trimRight();
}
