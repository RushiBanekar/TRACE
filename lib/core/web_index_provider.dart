import 'dart:convert';

import 'package:http/http.dart' as http;

import 'person_search.dart';

/// Web-index discovery: find profile URLs for a name through a web search
/// results page, then classify each result URL per platform.
///
/// STATUS: UNPROVEN. Written from the earlier code reading (SurfSense: index
/// search for discovery, "not search parity") and one browser observation of
/// a Google results page. Not run against the live service by this code.
/// Results reflect the search engine's index, not the platform's own search.
///
/// What it returns: username/URL and the result title. A results page does
/// not give a reliable photo or bio, so those stay null and show as missing.
/// Enrichment from the profile pages is a separate, unbuilt step.
///
/// Caveat to keep visible: automated queries to a search engine may be
/// restricted by that engine's terms, and it may block or challenge them.
/// A block or challenge is reported as NOT ACCESSIBLE and is never retried
/// or worked around.
class IndexHit {
  IndexHit(this.url, this.title);
  final Uri url;
  final String title;
}

class IndexPage {
  IndexPage.hits(this.hits) : problem = null;
  IndexPage.noAccess(String this.problem) : hits = const [];
  final List<IndexHit> hits;
  final String? problem;
}

abstract class IndexBackend {
  String get name;
  Future<IndexPage> search(String query);
}

const _igReserved = {
  'p', 'reel', 'reels', 'explore', 'stories', 'tv', 'accounts', 'directory',
  'about', 'legal', 'developer', 'web', 'challenge', 'direct', 'popular',
};
const _xReserved = {
  'home', 'search', 'i', 'explore', 'hashtag', 'intent', 'share', 'settings',
  'login', 'signup', 'tos', 'privacy', 'about', 'messages', 'notifications',
  'compose',
};
const _fbReserved = {
  'login', 'public', 'groups', 'pages', 'watch', 'marketplace', 'events',
  'help', 'policies', 'privacy', 'photo', 'photos', 'posts', 'reel', 'share',
  'sharer', 'story.php', 'permalink.php', 'hashtag', 'gaming', 'about',
};

/// Returns (platform, handle) when [u] is a profile URL, else null.
(Platform, String)? classifyProfileUrl(Uri u) {
  final host = u.host.toLowerCase().replaceFirst(RegExp(r'^(www|m|mobile|[a-z]{2}-[a-z]{2})\.'), '');
  final seg = u.pathSegments.where((s) => s.isNotEmpty).toList();
  if (seg.isEmpty) return null;
  final first = seg.first;
  switch (host) {
    case 'instagram.com':
      if (seg.length == 1 && !_igReserved.contains(first.toLowerCase())) {
        return (Platform.instagram, first);
      }
    case 'x.com':
    case 'twitter.com':
      if (seg.length == 1 && !_xReserved.contains(first.toLowerCase())) {
        return (Platform.x, first);
      }
    case 'linkedin.com':
      if (seg.length >= 2 && first == 'in') return (Platform.linkedin, seg[1]);
    case 'facebook.com':
      if (first == 'profile.php' && u.queryParameters['id'] != null) {
        return (Platform.facebook, 'id:${u.queryParameters['id']}');
      }
      if (first == 'people' && seg.length >= 3) {
        return (Platform.facebook, seg[2]);
      }
      if (seg.length == 1 && !_fbReserved.contains(first.toLowerCase())) {
        return (Platform.facebook, first);
      }
  }
  return null;
}

String _siteFor(Platform p) => switch (p) {
      Platform.instagram => 'instagram.com',
      Platform.facebook => 'facebook.com',
      Platform.x => 'x.com',
      Platform.linkedin => 'linkedin.com/in',
    };

class WebIndexProvider implements PersonSearchProvider {
  WebIndexProvider(this.backend);
  final IndexBackend backend;

  @override
  String get name => 'web-index:${backend.name}';

  @override
  Set<Platform> get platforms => Platform.values.toSet();

  @override
  Future<ProviderResult> search(Platform platform, String fullName,
      {int limit = 10}) async {
    final page = await backend.search('site:${_siteFor(platform)} "$fullName"');
    if (page.problem != null) return ProviderResult.noAccess(page.problem!);
    final seen = <String>{};
    final out = <PersonCandidate>[];
    for (final h in page.hits) {
      final c = classifyProfileUrl(h.url);
      if (c == null || c.$1 != platform) continue;
      if (!seen.add(normalizeHandle(c.$2))) continue;
      out.add(PersonCandidate(
        platform: platform,
        username: c.$2,
        displayName: h.title.isEmpty ? null : h.title,
        profileUrl: h.url.toString(),
        sourceName: name,
        sourceUrl: h.url.toString(),
      ));
      if (out.length >= limit) break;
    }
    return ProviderResult.rows(out);
  }
}

/// Reads a Google results page over plain HTTP and extracts result links.
/// One request per call; no retries, no rotation, no challenge handling.
class GoogleHtmlBackend implements IndexBackend {
  GoogleHtmlBackend({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  @override
  String get name => 'google-results-page';

  static final _anchor =
      RegExp(r'<a\s[^>]*?href="([^"]+)"[^>]*>(.*?)</a>', dotAll: true);
  static final _tag = RegExp(r'<[^>]+>');

  @override
  Future<IndexPage> search(String query) async {
    final http.Response res;
    try {
      res = await _client.get(
        Uri.https('www.google.com', '/search', {'q': query, 'num': '20', 'hl': 'en'}),
        headers: {'Accept-Language': 'en'},
      ).timeout(const Duration(seconds: 20));
    } catch (e) {
      return IndexPage.noAccess('network error (${e.runtimeType})');
    }
    if (res.statusCode != 200) {
      return IndexPage.noAccess('HTTP ${res.statusCode}');
    }
    final body = utf8.decode(res.bodyBytes, allowMalformed: true);
    final lower = body.toLowerCase();
    if (lower.contains('/sorry/') ||
        lower.contains('unusual traffic') ||
        lower.contains('consent.google.com') ||
        lower.contains('recaptcha')) {
      return IndexPage.noAccess('search engine challenge or consent page');
    }
    final hits = <IndexHit>[];
    var resultLinks = 0;
    for (final m in _anchor.allMatches(body)) {
      var href = m.group(1)!.replaceAll('&amp;', '&');
      if (href.startsWith('/url?')) {
        final q = Uri.tryParse(href)?.queryParameters['q'];
        if (q == null) continue;
        href = q;
      }
      final u = Uri.tryParse(href);
      if (u == null || !u.hasScheme || !u.host.isNotEmpty) continue;
      if (u.host.endsWith('google.com')) continue;
      resultLinks++;
      final title = m.group(2)!.replaceAll(_tag, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      hits.add(IndexHit(u, title));
    }
    if (resultLinks == 0) {
      // A 200 page with no outbound result links is not "found nothing":
      // it is a page this reader does not recognise.
      return IndexPage.noAccess('unrecognised results page');
    }
    return IndexPage.hits(hits);
  }
}
