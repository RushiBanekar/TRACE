import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'url_guard.dart';

/// Public username discovery engine.
///
/// Rules come from three open rule sets merged by tool/gen_username_sites.py:
/// WhatsMyName (CC BY-SA 4.0, Micah Hoffman), Sherlock (MIT, Sherlock Project)
/// and Maigret (MIT, Soxoj). The checker itself is our own Dart code.
///
/// Honesty rules baked in:
/// - A username hit is a CANDIDATE, never proof of the same person.
/// - Three states: found / not found / uncertain. A blocked page, a login wall
///   or an unrecognised response is UNCERTAIN, never "not found".
/// - Every result carries the evidence that produced it and its source set.
/// - No credentials, tokens, cookies, adult or dating rules, no private APIs.

enum MatchState { found, notFound, uncertain, skipped }

enum Confidence { high, medium, low }

class SiteRule {
  SiteRule({
    required this.name,
    required this.urlTemplate,
    required this.displayTemplate,
    required this.category,
    required this.source,
    required this.type,
    this.existsCode,
    this.existsStrings = const [],
    this.missingCode,
    this.missingStrings = const [],
    this.errorUrlTemplate,
    this.regex,
    this.protection = const [],
    this.headers = const {},
    this.stripChars = '',
  });

  final String name;
  final String urlTemplate;
  final String displayTemplate;
  final String category;

  /// 'w' WhatsMyName, 's' Sherlock, 'm' Maigret.
  final String source;

  /// 'wmn' (exists + missing signatures), 'status', 'msg', 'url'.
  final String type;
  final int? existsCode;
  final List<String> existsStrings;
  final int? missingCode;
  final List<String> missingStrings;
  final String? errorUrlTemplate;
  final String? regex;
  final List<String> protection;
  final Map<String, String> headers;
  final String stripChars;

  static List<String> _strs(dynamic v) {
    if (v == null) return const [];
    if (v is List) {
      return v.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
    }
    final s = v.toString();
    return s.isEmpty ? const [] : [s];
  }

  factory SiteRule.fromJson(Map<String, dynamic> j) => SiteRule(
        name: j['n'] as String,
        urlTemplate: j['u'] as String,
        displayTemplate: (j['p'] ?? j['u']) as String,
        category: (j['c'] ?? '') as String,
        source: j['s'] as String,
        type: j['t'] as String,
        existsCode: j['ec'] as int?,
        existsStrings: _strs(j['es']),
        missingCode: j['mc'] as int?,
        missingStrings: _strs(j['ms']),
        errorUrlTemplate: j['eu'] as String?,
        regex: j['re'] as String?,
        protection: _strs(j['pr']),
        headers: (j['h'] as Map?)
                ?.map((k, v) => MapEntry(k.toString(), v.toString())) ??
            const {},
        stripChars: (j['sb'] ?? '') as String,
      );

  String sourceLabel() => switch (source) {
        'w' => 'WhatsMyName',
        's' => 'Sherlock',
        _ => 'Maigret',
      };

  String host() => hostOf(displayTemplate.replaceAll('{u}', 'x'));

  /// Username as this site wants it; null when the site's own pattern rejects
  /// it (then the site is skipped, not reported as "not found").
  String? usernameFor(String username) {
    var u = username;
    if (stripChars.isNotEmpty) {
      for (final ch in stripChars.split('')) {
        u = u.replaceAll(ch, '');
      }
    }
    if (regex != null && regex!.isNotEmpty) {
      try {
        if (!RegExp(regex!).hasMatch(u)) return null;
      } catch (_) {
        // Unsupported regex syntax: do not guess, let the request decide.
      }
    }
    return u;
  }

  String urlFor(String u) => urlTemplate.replaceAll('{u}', Uri.encodeComponent(u));
  String displayUrlFor(String u) =>
      displayTemplate.replaceAll('{u}', Uri.encodeComponent(u));
}

String hostOf(String url) {
  final h = (Uri.tryParse(url)?.host ?? '').toLowerCase();
  return h.startsWith('www.') ? h.substring(4) : h;
}

class MatchResult {
  MatchResult({
    required this.rule,
    required this.username,
    required this.state,
    required this.reason,
    this.confidence,
    this.profileUrl,
    this.httpStatus,
  });

  final SiteRule rule;
  final String username;
  final MatchState state;

  /// Evidence for the verdict, in plain words.
  final String reason;
  final Confidence? confidence;
  final String? profileUrl;
  final int? httpStatus;
}

/// Statuses that mean "the site refused automated checking", never "no such
/// user".
const _blockStatuses = {401, 403, 407, 429, 451, 503, 520, 521, 522, 523, 524, 525, 526, 999};

final _challengeMarkers = RegExp(
    r'just a moment|attention required|captcha|verify you are human|access denied|enable javascript and cookies|are you a robot',
    caseSensitive: false);

bool _anyIn(List<String> needles, String body) =>
    needles.any((n) => body.contains(n));

/// Turns one HTTP response into a verdict for [rule]. Pure function so the
/// decision logic is testable without a network.
MatchResult classify(
  SiteRule rule,
  String username,
  int status,
  String body,
  String finalUrl,
) {
  final shown = rule.displayUrlFor(username);
  MatchResult r(MatchState s, String why, {Confidence? c}) => MatchResult(
        rule: rule,
        username: username,
        state: s,
        reason: why,
        confidence: c,
        profileUrl: shown,
        httpStatus: status,
      );

  bool blocked() =>
      _blockStatuses.contains(status) ||
      (status != 200 && _challengeMarkers.hasMatch(body)) ||
      (_challengeMarkers.hasMatch(body) && body.length < 20000);

  switch (rule.type) {
    case 'wmn':
      final foundSig = status == rule.existsCode &&
          (rule.existsStrings.isEmpty || _anyIn(rule.existsStrings, body));
      final missSig = status == rule.missingCode &&
          (rule.missingStrings.isEmpty || _anyIn(rule.missingStrings, body));
      if (foundSig && !missSig) {
        final strong = rule.existsStrings.isNotEmpty;
        return r(
          MatchState.found,
          strong
              ? 'HTTP $status and the profile marker is on the page; the "missing account" marker is absent'
              : 'HTTP $status; the rule has no page marker, so only the status was checked',
          c: strong ? Confidence.high : Confidence.medium,
        );
      }
      if (missSig && !foundSig) {
        return r(MatchState.notFound,
            'HTTP $status and the "missing account" signature matched');
      }
      if (foundSig && missSig) {
        return r(MatchState.uncertain,
            'both the found and the missing signatures matched');
      }
      if (blocked()) {
        return r(MatchState.uncertain, 'site blocked the check (HTTP $status)');
      }
      return r(MatchState.uncertain,
          'response (HTTP $status) matched neither signature');
    case 'status':
      if (blocked()) {
        return r(MatchState.uncertain, 'site blocked the check (HTTP $status)');
      }
      if (rule.missingCode != null && status == rule.missingCode) {
        return r(MatchState.notFound, 'HTTP $status (site\'s "no such user" status)');
      }
      if (status >= 200 && status < 300) {
        return r(MatchState.found,
            'HTTP $status only; this rule checks the status code and nothing on the page',
            c: Confidence.low);
      }
      if (status == 404 || status == 410) {
        return r(MatchState.notFound, 'HTTP $status');
      }
      return r(MatchState.uncertain, 'unexpected HTTP $status');
    case 'msg':
      if (rule.missingStrings.isNotEmpty && _anyIn(rule.missingStrings, body)) {
        return r(MatchState.notFound,
            'the site\'s "no such user" message is on the page');
      }
      if (blocked()) {
        return r(MatchState.uncertain, 'site blocked the check (HTTP $status)');
      }
      if (rule.existsStrings.isNotEmpty) {
        if (_anyIn(rule.existsStrings, body) && status >= 200 && status < 300) {
          return r(MatchState.found, 'HTTP $status and the profile marker is on the page',
              c: Confidence.medium);
        }
        return r(MatchState.uncertain,
            'the expected profile marker was not on the page (HTTP $status)');
      }
      if (status >= 200 && status < 300) {
        return r(MatchState.found,
            'HTTP $status and the "no such user" message is absent',
            c: Confidence.medium);
      }
      if (status == 404 || status == 410) {
        return r(MatchState.notFound, 'HTTP $status');
      }
      return r(MatchState.uncertain, 'unexpected HTTP $status');
    case 'url':
      final err = rule.errorUrlTemplate == null
          ? null
          : rule.errorUrlTemplate!.replaceAll('{u}', Uri.encodeComponent(username));
      if (err != null && finalUrl.startsWith(err)) {
        return r(MatchState.notFound, 'redirected to the site\'s "no such user" page');
      }
      if (blocked()) {
        return r(MatchState.uncertain, 'site blocked the check (HTTP $status)');
      }
      if (status >= 200 && status < 300) {
        return r(MatchState.found,
            'HTTP $status with no redirect to the "no such user" page',
            c: Confidence.medium);
      }
      return r(MatchState.uncertain, 'unexpected HTTP $status');
  }
  return r(MatchState.uncertain, 'unknown rule type');
}

/// Hosts treated as "major platforms" for the quick scope.
const majorHosts = {
  'github.com', 'gitlab.com', 'reddit.com', 'youtube.com', 'instagram.com',
  'facebook.com', 'tiktok.com', 'twitter.com', 'x.com', 'linkedin.com',
  'pinterest.com', 'twitch.tv', 'steamcommunity.com', 'medium.com',
  'tumblr.com', 'flickr.com', 'soundcloud.com', 'spotify.com', 'vimeo.com',
  'telegram.me', 't.me', 'bsky.app', 'mastodon.social', 'dev.to',
  'stackoverflow.com', 'quora.com', 'behance.net', 'dribbble.com',
  'deviantart.com', 'patreon.com', 'producthunt.com', 'keybase.io',
  'hackerone.com', 'bugcrowd.com', 'kaggle.com', 'replit.com', 'npmjs.com',
  'pypi.org', 'codepen.io', 'wordpress.com', 'about.me', 'linktr.ee',
  'gravatar.com', 'last.fm', 'goodreads.com', 'chess.com', 'lichess.org',
  'threads.net', 'snapchat.com', 'ko-fi.com', 'etsy.com', 'imgur.com',
  'wikipedia.org', 'hackernews.com', 'news.ycombinator.com', 'strava.com',
};

class SiteCatalog {
  SiteCatalog(this.rules, this.counts);
  final List<SiteRule> rules;
  final Map<String, int> counts;

  factory SiteCatalog.parse(String jsonText) {
    final m = jsonDecode(jsonText) as Map<String, dynamic>;
    final rules = (m['sites'] as List)
        .map((e) => SiteRule.fromJson(e as Map<String, dynamic>))
        .toList();
    final counts = (m['counts'] as Map?)?.map((k, v) => MapEntry(k.toString(), v as int)) ??
        const <String, int>{};
    return SiteCatalog(rules, counts);
  }

  List<SiteRule> major() =>
      rules.where((r) => majorHosts.contains(r.host())).toList();
}

class SearchProgress {
  SearchProgress(this.done, this.total, this.found);
  final int done;
  final int total;
  final int found;
}

const _ua =
    'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';

class UsernameSearch {
  UsernameSearch({
    http.Client? client,
    UrlGuard? guard,
    this.concurrency = 8,
    this.timeout = const Duration(seconds: 12),
    this.perHostGap = const Duration(milliseconds: 600),
  })  : _guard = guard ?? UrlGuard(),
        _client = client ?? createGuardedClient(guard ?? UrlGuard());

  final http.Client _client;
  final UrlGuard _guard;
  final int concurrency;
  final Duration timeout;

  /// Minimum gap between two requests to the same host.
  final Duration perHostGap;
  bool _cancelled = false;
  final Map<String, DateTime> _nextSlot = {};

  /// Hosts that answered 429 in this session: never asked again, no retries.
  final Set<String> _coolHosts = {};

  void cancel() => _cancelled = true;

  Future<void> _pace(String host) async {
    if (perHostGap == Duration.zero) return;
    final now = DateTime.now();
    final slot = _nextSlot[host];
    final at = (slot != null && slot.isAfter(now)) ? slot : now;
    _nextSlot[host] = at.add(perHostGap);
    final wait = at.difference(now);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
  }

  /// Checks [username] against [rules]. Results arrive in completion order via
  /// [onResult]. Network errors become UNCERTAIN results, not "not found".
  Future<List<MatchResult>> run(
    String username,
    List<SiteRule> rules, {
    void Function(MatchResult)? onResult,
    void Function(SearchProgress)? onProgress,
  }) async {
    _cancelled = false;
    final results = <MatchResult>[];
    var next = 0, done = 0, found = 0;

    Future<void> worker() async {
      while (!_cancelled) {
        final i = next++;
        if (i >= rules.length) return;
        final rule = rules[i];
        final res = await _check(rule, username);
        results.add(res);
        done++;
        if (res.state == MatchState.found) found++;
        onResult?.call(res);
        onProgress?.call(SearchProgress(done, rules.length, found));
      }
    }

    await Future.wait(List.generate(concurrency, (_) => worker()));
    return results;
  }

  MatchResult _unc(SiteRule rule, String username, String why, [String? shown]) => MatchResult(
      rule: rule,
      username: username,
      state: MatchState.uncertain,
      reason: why,
      profileUrl: shown);

  Future<MatchResult> _check(SiteRule rule, String username) async {
    final u = rule.usernameFor(username);
    if (u == null) {
      return MatchResult(
          rule: rule,
          username: username,
          state: MatchState.skipped,
          reason: 'username does not fit this site\'s allowed pattern, not checked');
    }
    final shown = rule.displayUrlFor(u);
    final host = rule.host();
    if (_coolHosts.contains(host)) {
      return _unc(rule, username, 'this site rate-limited us earlier in this session; not asked again', shown);
    }
    try {
      await _pace(host);
      final req = http.Request('GET', Uri.parse(rule.urlFor(u)))
        ..headers['User-Agent'] = _ua
        ..headers['Accept'] = 'text/html,application/json;q=0.9,*/*;q=0.8'
        ..headers['Accept-Language'] = 'en-US,en;q=0.9';
      rule.headers.forEach((k, v) => req.headers[k] = v);
      final g = await guardedSend(_client, req, _guard, timeout: timeout);
      final bytes = await g.response.stream.toBytes().timeout(timeout);
      final body = utf8.decode(bytes.length > 400000 ? bytes.sublist(0, 400000) : bytes,
          allowMalformed: true);
      if (g.response.statusCode == 429) _coolHosts.add(host);
      return classify(rule, u, g.response.statusCode, body, g.finalUrl.toString());
    } on BlockedUrl catch (e) {
      return _unc(rule, username, 'blocked by the app\'s safety check (${e.reason}); nothing was fetched', shown);
    } on TimeoutException {
      return _unc(rule, username, 'request timed out', shown);
    } catch (e) {
      return _unc(rule, username, 'network error (${e.runtimeType}); this is not a "not found"', shown);
    }
  }

  void close() => _client.close();
}

/// Valid single-token usernames only. Returns null when [raw] is not usable.
String? normalizeUsername(String raw) {
  var s = raw.trim();
  if (s.startsWith('@')) s = s.substring(1);
  if (s.isEmpty || s.length > 64) return null;
  if (!RegExp(r'^[A-Za-z0-9._\-]+$').hasMatch(s)) return null;
  return s;
}

/// A full name has whitespace between tokens.
bool looksLikeFullName(String raw) =>
    RegExp(r'^[A-Za-z][A-Za-z.\-\x27]*(\s+[A-Za-z][A-Za-z.\-\x27]*)+$')
        .hasMatch(raw.trim());

/// Candidate usernames from a name. Every one is a GUESS the user selects;
/// none is a finding.
List<String> usernameVariants(String fullName, {int max = 8}) {
  final parts = fullName
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z\s]'), '')
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.length < 2) return [];
  final f = parts.first, l = parts.last;
  final out = <String>{
    '$f$l', '$f.$l', '${f}_$l', '${f[0]}$l', '$f${l[0]}', '$l$f', '$f-$l',
  }..removeWhere((v) => v.length < 3);
  return out.take(max).toList();
}

/// Why uncertain results could not be decided, counted by OBSERVED cause.
/// A generic 403 or network error is never turned into "needs login".
Map<String, int> uncertainBreakdown(List<MatchResult> results) {
  final m = <String, int>{};
  for (final r in results.where((r) => r.state == MatchState.uncertain)) {
    final why = r.reason;
    final String k;
    if (why.contains('rate-limited us earlier')) {
      k = 'skipped after host rate-limit (429) earlier';
    } else if (why.contains('timed out')) {
      k = 'timed out';
    } else if (why.startsWith('network error')) {
      k = 'network error (no HTTP response)';
    } else if (why.contains('safety check')) {
      k = 'refused by app safety check';
    } else if (why.contains('blocked the check')) {
      k = 'site refused or challenged (HTTP ${r.httpStatus})';
    } else if (why.contains('neither signature') || why.contains('marker was not')) {
      k = 'page answered (HTTP ${r.httpStatus}) but matched no rule marker';
    } else {
      k = 'other: $why';
    }
    m[k] = (m[k] ?? 0) + 1;
  }
  return m;
}

/// Plain-text report: results with evidence, coverage and source credits.
String buildReport(
  String query,
  List<MatchResult> results, {
  required int ruleCount,
  DateTime? at,
}) {
  final t = (at ?? DateTime.now()).toUtc().toIso8601String();
  int n(MatchState s) => results.where((r) => r.state == s).length;
  final b = StringBuffer()
    ..writeln('USERNAME SEARCH REPORT')
    ..writeln('Query: $query')
    ..writeln('Run (UTC): $t')
    ..writeln('Sites checked: ${results.length} of $ruleCount rules')
    ..writeln('Possible matches: ${n(MatchState.found)} | Not found: ${n(MatchState.notFound)} '
        '| Uncertain: ${n(MatchState.uncertain)} | Skipped: ${n(MatchState.skipped)}')
    ..writeln('A username match is a candidate, not proof of the same person.');
  final why = uncertainBreakdown(results).entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  if (why.isNotEmpty) {
    b.writeln('Uncertain because (observed):');
    for (final e in why) {
      b.writeln('  ${e.value} x ${e.key}');
    }
  }
  b.writeln();
  final found = results.where((r) => r.state == MatchState.found).toList()
    ..sort((a, b) => (a.confidence?.index ?? 9).compareTo(b.confidence?.index ?? 9));
  for (final r in found) {
    b.writeln('[${r.confidence?.name.toUpperCase()}] ${r.rule.name} - ${r.profileUrl}');
    b.writeln('    evidence: ${r.reason} (rule: ${r.rule.sourceLabel()})');
  }
  b
    ..writeln()
    ..writeln('Rule sources: WhatsMyName (CC BY-SA 4.0, Micah Hoffman), '
        'Sherlock (MIT, Sherlock Project), Maigret (MIT, Soxoj).');
  return b.toString();
}
