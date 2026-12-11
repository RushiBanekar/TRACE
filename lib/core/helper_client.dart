import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'email_search.dart';
import 'person_search.dart';

/// Talks to people_helper.py running on the user's own laptop (same Wi-Fi).
/// The shared secret is never sent: every request carries an HMAC signature
/// over timestamp, path and body. Lookup text and results travel unencrypted
/// on the local network (documented in the helper).
class HelperConfig {
  const HelperConfig(this.baseUrl, this.secret);
  final String baseUrl;
  final String secret;
}

class HelperException implements Exception {
  HelperException(this.message);
  final String message;
}

class HelperClient {
  HelperClient({
    required this.config,
    http.Client? client,
    this.now,
    this.timeout = const Duration(seconds: 300),
  }) : _c = client ?? http.Client();

  /// Null config means "not set up": no network call at all.
  final Future<HelperConfig?> Function() config;
  final http.Client _c;
  final int Function()? now;
  final Duration timeout;

  static String sign(String secret, int ts, String path, List<int> body) {
    final msg = utf8.encode('$ts.$path.${sha256.convert(body)}');
    return Hmac(sha256, utf8.encode(secret)).convert(msg).toString();
  }

  Future<Map<String, dynamic>> _call(String path, Map<String, dynamic>? body,
      {Duration? limit}) async {
    final cfg = await config();
    if (cfg == null || cfg.baseUrl.isEmpty || cfg.secret.isEmpty) {
      throw HelperException('laptop helper not set up');
    }
    final base = Uri.tryParse(cfg.baseUrl);
    if (base == null || !base.hasAuthority || base.scheme != 'http') {
      throw HelperException('helper address must look like http://192.168.x.x:8765');
    }
    final bytes = body == null ? <int>[] : utf8.encode(jsonEncode(body));
    final ts = now?.call() ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final headers = {
      'X-Time': '$ts',
      'X-Sig': sign(cfg.secret, ts, path, bytes),
      'Content-Type': 'application/json',
    };
    final uri = base.replace(path: path);
    final http.Response res;
    try {
      res = body == null
          ? await _c.get(uri, headers: headers).timeout(limit ?? timeout)
          : await _c
              .post(uri, headers: headers, body: bytes)
              .timeout(limit ?? timeout);
    } on TimeoutException {
      throw HelperException('helper timed out');
    } catch (e) {
      throw HelperException('cannot reach helper (${e.runtimeType})');
    }
    if (res.statusCode == 401) {
      throw HelperException('helper refused the secret (HTTP 401)');
    }
    if (res.statusCode != 200) {
      throw HelperException('helper HTTP ${res.statusCode}');
    }
    try {
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is Map<String, dynamic>) return j;
    } catch (_) {}
    throw HelperException('helper reply was not JSON');
  }

  Future<Map<String, dynamic>> health() =>
      _call('/health', null, limit: const Duration(seconds: 8));
  Future<Map<String, dynamic>> email(String e) => _call('/email', {'email': e});
  Future<Map<String, dynamic>> username(String u, {int top = 150}) =>
      _call('/username', {'username': u, 'top': top});
}

/// Holehe via the helper: "an account exists on this site". No photo, bio or
/// name. Gray area (it probes sites' sign-up/reset checks); labelled in the UI.
class HoleheSource implements EmailSource {
  HoleheSource(this.helper);
  final HelperClient helper;
  @override
  String get name => 'holehe (helper)';
  @override
  bool get paid => false;

  @override
  Future<EmailSourceResult> lookup(String email) async {
    try {
      final j = await helper.email(email);
      final used = (j['used'] as List?)?.whereType<String>().toList() ?? [];
      final lim = (j['rate_limited'] as List?)?.length ?? 0;
      final unused = j['not_used'] is int ? j['not_used'] as int : null;
      final checked = j['checked'] is int ? j['checked'] as int : null;
      if (used.isEmpty && lim > 0 && checked == null) {
        return EmailSourceResult.noAccess('sites rate-limited the check');
      }
      return EmailSourceResult.found([
        for (final d in used)
          EmailFinding(
            source: name,
            kind: 'account-exists',
            text: 'Account exists on $d',
            confidence: 'site says an account uses this email',
          ),
        // Coverage line: many sites block or rate-limit Holehe, and those say
        // nothing about the email. Shown so "no accounts" is never misread.
        if (checked != null)
          EmailFinding(
            source: name,
            kind: 'coverage',
            text: 'Holehe checked $checked sites: ${used.length} account(s) '
                'found${unused == null ? '' : ', $unused said no account'}, '
                '$lim blocked or rate-limited (no answer from those).',
            confidence: 'coverage note, not a finding',
          ),
      ]);
    } on HelperException catch (e) {
      return EmailSourceResult.noAccess(e.message);
    }
  }
}

/// Maigret via the helper on the part before the @. The same handle on a site
/// is a guess, not proof it is the same person.
class MaigretEmailSource implements EmailSource {
  MaigretEmailSource(this.helper, {this.top = 150});
  final HelperClient helper;
  final int top;
  @override
  String get name => 'maigret on username part (helper)';
  @override
  bool get paid => false;

  @override
  Future<EmailSourceResult> lookup(String email) async {
    final u = email.split('@').first.toLowerCase();
    if (!RegExp(r'^[a-z0-9._\-]{4,40}$').hasMatch(u)) {
      return EmailSourceResult.none();
    }
    try {
      final j = await helper.username(u, top: top);
      return EmailSourceResult.found(maigretFindings(j, name, u));
    } on HelperException catch (e) {
      return EmailSourceResult.noAccess(e.message);
    }
  }
}

List<EmailFinding> maigretFindings(
    Map<String, dynamic> j, String source, String handle) {
  final out = <EmailFinding>[];
  for (final f in (j['found'] as List?) ?? const []) {
    if (f is! Map) continue;
    final url = f['url'];
    if (url is! String || url.isEmpty) continue;
    final bits = [
      f['name'],
      f['bio'],
    ].whereType<String>().where((x) => x.trim().isNotEmpty).join(' | ');
    out.add(EmailFinding(
      source: source,
      kind: 'handle-match',
      text: '${f['site'] ?? 'site'}: @$handle${bits.isEmpty ? '' : ' ($bits)'}',
      url: url,
      photoUrl: f['image'] is String ? f['image'] as String : null,
      confidence: 'same handle, not confirmed to be the same person',
    ));
  }
  return out;
}

/// Name search, free: Maigret on a few handle guesses made from the name.
/// Only the four platforms of the Name tab are reported; everything is a
/// guess. One helper run per guess is shared by all four platforms (cache).
class MaigretNameProvider implements PersonSearchProvider {
  MaigretNameProvider(this.helper, {this.top = 150, this.maxGuesses = 3});
  final HelperClient helper;
  final int top;
  final int maxGuesses;
  final Map<String, Future<List<_Hit>>> _runs = {};

  @override
  String get name => 'maigret guesses (helper)';
  @override
  Set<Platform> get platforms => Platform.values.toSet();

  static List<String> guesses(String fullName) {
    final parts = fullName
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .map((p) => p.replaceAll(RegExp(r'[^a-z0-9]'), ''))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length < 2) return const [];
    final f = parts.first, l = parts.last;
    return {'$f$l', '$f.$l', '$l$f'}.toList();
  }

  static Platform? platformOf(String site, String url) {
    final u = url.toLowerCase();
    if (u.contains('instagram.com/')) return Platform.instagram;
    if (u.contains('facebook.com/')) return Platform.facebook;
    if (u.contains('twitter.com/') || u.contains('x.com/')) return Platform.x;
    if (u.contains('linkedin.com/')) return Platform.linkedin;
    return null;
  }

  Future<List<_Hit>> _run(String fullName) {
    return _runs.putIfAbsent(fullName.trim().toLowerCase(), () async {
      final hits = <_Hit>[];
      for (final g in guesses(fullName).take(maxGuesses)) {
        final j = await helper.username(g, top: top);
        for (final f in (j['found'] as List?) ?? const []) {
          if (f is! Map || f['url'] is! String) continue;
          final p = platformOf('${f['site']}', f['url'] as String);
          if (p == null) continue;
          hits.add(_Hit(p, g, f));
        }
      }
      return hits;
    });
  }

  @override
  Future<ProviderResult> search(Platform platform, String fullName,
      {int limit = 10}) async {
    if (guesses(fullName).isEmpty) {
      return ProviderResult.noAccess('need first and last name for handle guesses');
    }
    try {
      final hits = await _run(fullName);
      return ProviderResult.rows([
        for (final h in hits.where((h) => h.p == platform))
          PersonCandidate(
            platform: platform,
            username: h.handle,
            displayName: h.f['name'] is String ? h.f['name'] as String : null,
            profileUrl: h.f['url'] as String,
            photoUrl: h.f['image'] is String ? h.f['image'] as String : null,
            bio: h.f['bio'] is String ? h.f['bio'] as String : null,
            extraText: const ['handle guess, not confirmed to be this person'],
            sourceName: 'maigret (helper)',
          ),
      ]);
    } on HelperException catch (e) {
      _runs.clear();
      return ProviderResult.noAccess(e.message);
    }
  }
}

class _Hit {
  _Hit(this.p, this.handle, this.f);
  final Platform p;
  final String handle;
  final Map f;
}
