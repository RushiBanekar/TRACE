import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'person_search.dart' show SourceState;

/// Email lookup core. Same honesty rules as name search: a blocked, failed or
/// unconfigured source is NOT ACCESSIBLE, never NOT FOUND.

class EmailFinding {
  const EmailFinding({
    required this.source,
    required this.kind,
    required this.text,
    this.url,
    this.photoUrl,
    this.confidence = 'confirmed by source',
  });

  final String source;

  /// e.g. profile, account-exists, linked-account.
  final String kind;
  final String text;
  final String? url;
  final String? photoUrl;
  final String confidence;
}

class EmailSourceResult {
  EmailSourceResult.found(this.findings) : problem = null;
  EmailSourceResult.none()
      : findings = const [],
        problem = null;
  EmailSourceResult.noAccess(String this.problem) : findings = const [];
  final List<EmailFinding> findings;
  final String? problem;
}

abstract class EmailSource {
  String get name;

  /// Paid sources only run when the paid switch is on.
  bool get paid;
  Future<EmailSourceResult> lookup(String email);
}

class EmailSourceOutcome {
  EmailSourceOutcome(this.source, this.state, this.findings, this.note);
  final String source;
  final SourceState state;
  final List<EmailFinding> findings;
  final String? note;
}

bool looksLikeEmail(String s) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s.trim());

class EmailSearch {
  EmailSearch(this.sources, {this.paidOn = false});
  final List<EmailSource> sources;
  final bool paidOn;

  /// Paid sources are skipped entirely (never called) when [paidOn] is false.
  Future<List<EmailSourceOutcome>> run(String email) async {
    final e = email.trim().toLowerCase();
    final out = <EmailSourceOutcome>[];
    if (!looksLikeEmail(e)) return out;
    final seen = <String>{};
    for (final s in sources) {
      if (s.paid && !paidOn) continue;
      EmailSourceResult r;
      try {
        r = await s.lookup(e);
      } catch (_) {
        r = EmailSourceResult.noAccess('source failed');
      }
      if (r.problem != null) {
        out.add(EmailSourceOutcome(
            s.name, SourceState.notAccessible, const [], r.problem));
        continue;
      }
      final fresh = <EmailFinding>[];
      for (final f in r.findings) {
        // Merge: the same URL (or same text for url-less rows) shows once.
        final k = f.url ?? '${f.kind}|${f.text}'.toLowerCase();
        if (seen.add(k)) fresh.add(f);
      }
      out.add(EmailSourceOutcome(
          s.name,
          fresh.isEmpty ? SourceState.notFound : SourceState.checked,
          fresh,
          null));
    }
    return out;
  }
}

/// Gravatar public profile lookup by SHA-256 of the lowercased email.
/// Documented public endpoint; HTTP 404 means this email has no public
/// Gravatar profile (it says nothing about other accounts).
/// Live-checked 2026-11-30: 404 "Profile not found" for the user's own
/// address. The positive-case shape is parsed defensively and is only
/// fixture-tested.
class GravatarSource implements EmailSource {
  GravatarSource({http.Client? client}) : _c = client ?? http.Client();
  final http.Client _c;

  @override
  String get name => 'gravatar';
  @override
  bool get paid => false;

  static String hash(String email) =>
      sha256.convert(utf8.encode(email.trim().toLowerCase())).toString();

  @override
  Future<EmailSourceResult> lookup(String email) async {
    final uri =
        Uri.https('api.gravatar.com', '/v3/profiles/${hash(email)}');
    final http.Response res;
    try {
      res = await _c.get(uri).timeout(const Duration(seconds: 20));
    } on TimeoutException {
      return EmailSourceResult.noAccess('request timed out');
    } catch (e) {
      return EmailSourceResult.noAccess('network error (${e.runtimeType})');
    }
    if (res.statusCode == 404) return EmailSourceResult.none();
    if (res.statusCode != 200) {
      return EmailSourceResult.noAccess('HTTP ${res.statusCode}');
    }
    Object? j;
    try {
      j = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      return EmailSourceResult.noAccess('response was not JSON');
    }
    if (j is! Map<String, dynamic>) {
      return EmailSourceResult.noAccess('unexpected response shape');
    }
    String? s(Object? v) =>
        (v is String && v.trim().isNotEmpty) ? v.trim() : null;
    final out = <EmailFinding>[];
    final profileUrl = s(j['profile_url']);
    final bits = [
      s(j['display_name']),
      s(j['job_title']),
      s(j['location']),
      s(j['description']),
    ].whereType<String>().join(' | ');
    out.add(EmailFinding(
      source: name,
      kind: 'profile',
      text: bits.isEmpty ? 'Public Gravatar profile' : bits,
      url: profileUrl,
      photoUrl: s(j['avatar_url']),
    ));
    final va = j['verified_accounts'];
    if (va is List) {
      for (final a in va) {
        if (a is Map) {
          final u = s(a['url']);
          if (u == null) continue;
          out.add(EmailFinding(
            source: name,
            kind: 'linked-account',
            text: s(a['service_label']) ?? s(a['service_type']) ?? 'account',
            url: u,
          ));
        }
      }
    }
    return EmailSourceResult.found(out);
  }
}
