import 'dart:convert';

import 'package:http/http.dart' as http;

import 'url_guard.dart';
import 'username_search.dart';

/// Public fields read from ONE profile page the user opened. Generic
/// extraction (page title, OpenGraph, meta description, schema.org JSON-LD,
/// outbound links). This is our own code; it is NOT a port of socid_extractor's
/// per-site parsers. Fields vary by site and break when pages change.
/// Nothing here is proof of identity; photo URLs are listed, never downloaded.
class ProfileFields {
  ProfileFields({
    required this.url,
    required this.fields,
    required this.links,
    required this.note,
  });

  final String url;

  /// Label -> value, e.g. title, description, og:site_name, name, image URL.
  final Map<String, String> fields;

  /// Absolute outbound links found on the page (deduplicated).
  final List<String> links;
  final String note;
}

String _decode(String s) => s
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&#x27;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String? _metaContent(String html, String attr, String name) {
  final a = RegExp(
      '<meta[^>]+$attr=["\']${RegExp.escape(name)}["\'][^>]*content=["\']([^"\']*)["\']',
      caseSensitive: false);
  final b = RegExp(
      '<meta[^>]+content=["\']([^"\']*)["\'][^>]*$attr=["\']${RegExp.escape(name)}["\']',
      caseSensitive: false);
  final m = a.firstMatch(html) ?? b.firstMatch(html);
  final v = m?.group(1);
  return (v == null || v.trim().isEmpty) ? null : _decode(v);
}

/// Pure function: HTML text in, fields out. Testable without a network.
ProfileFields extractProfileFields(String html, String pageUrl) {
  final fields = <String, String>{};
  final title = RegExp(r'<title[^>]*>([\s\S]*?)</title>', caseSensitive: false)
      .firstMatch(html)
      ?.group(1);
  if (title != null && _decode(title).isNotEmpty) fields['title'] = _decode(title);
  for (final (label, attr, name) in const [
    ('description', 'name', 'description'),
    ('og:title', 'property', 'og:title'),
    ('og:description', 'property', 'og:description'),
    ('og:site_name', 'property', 'og:site_name'),
    ('og:image (URL only)', 'property', 'og:image'),
    ('og:url', 'property', 'og:url'),
    ('author', 'name', 'author'),
  ]) {
    final v = _metaContent(html, attr, name);
    if (v != null) fields[label] = v;
  }
  final canonical = RegExp(
          r'''<link[^>]+rel=["']canonical["'][^>]*href=["']([^"']+)["']''',
          caseSensitive: false)
      .firstMatch(html)
      ?.group(1);
  if (canonical != null) fields['canonical'] = canonical;

  final links = <String>{};
  // schema.org JSON-LD: name, sameAs, description.
  for (final m in RegExp(
          r'''<script[^>]+type=["']application/ld\+json["'][^>]*>([\s\S]*?)</script>''',
          caseSensitive: false)
      .allMatches(html)) {
    try {
      _walkLd(jsonDecode(m.group(1)!), fields, links);
    } catch (_) {}
  }
  final base = Uri.tryParse(pageUrl);
  for (final m in RegExp(r'''<a[^>]+href=["']([^"'#][^"']*)["']''', caseSensitive: false)
      .allMatches(html)) {
    var href = _decode(m.group(1)!);
    final uri = Uri.tryParse(href);
    if (uri == null) continue;
    final abs = base != null ? base.resolveUri(uri) : uri;
    if (UrlGuard.shapeProblem(abs) != null) continue;
    if (base != null && hostOf(abs.toString()) == hostOf(base.toString())) continue;
    links.add(abs.toString());
    if (links.length >= 200) break;
  }
  fields.updateAll((k, v) => v.length > 400 ? '${v.substring(0, 400)}...' : v);
  return ProfileFields(
    url: pageUrl,
    fields: fields,
    links: links.toList(),
    note: fields.isEmpty
        ? 'No public fields were readable (page may need login, a browser, or JavaScript).'
        : 'Fields are what the page itself states. They can be wrong, outdated or edited.',
  );
}

bool _okLink(String s) {
  final u = Uri.tryParse(s);
  return u != null && UrlGuard.shapeProblem(u) == null;
}

void _walkLd(dynamic node, Map<String, String> fields, Set<String> links) {
  if (node is List) {
    for (final e in node) {
      _walkLd(e, fields, links);
    }
  } else if (node is Map) {
    final type = node['@type']?.toString() ?? '';
    if (type.contains('Person') || type.contains('ProfilePage') || type.contains('Organization')) {
      for (final k in const ['name', 'alternateName', 'description', 'jobTitle', 'address']) {
        final v = node[k];
        if (v is String && v.trim().isNotEmpty) fields.putIfAbsent('ld:$k', () => _decode(v));
      }
      final same = node['sameAs'];
      if (same is List) {
        links.addAll(same.whereType<String>().where(_okLink));
      } else if (same is String) {
        if (_okLink(same)) links.add(same);
      }
    }
    for (final v in node.values) {
      if (v is Map || v is List) _walkLd(v, fields, links);
    }
  }
}

/// Public cross-links on a profile page that point to a profile on another
/// known site. TENTATIVE: a person can link to anyone, and pages can be edited.
class LinkSuggestion {
  LinkSuggestion(this.rule, this.username, this.url);
  final SiteRule rule;
  final String username;
  final String url;
}

List<LinkSuggestion> suggestFromLinks(List<String> links, List<SiteRule> rules) {
  final out = <LinkSuggestion>[];
  final seen = <String>{};
  // Build one matcher per rule that has a simple /{u} style display template.
  final matchers = <(SiteRule, RegExp)>[];
  for (final r in rules) {
    final t = r.displayTemplate;
    if (!t.contains('{u}')) continue;
    final esc = RegExp.escape(t.replaceFirst(RegExp(r'^https?://(www\.)?'), ''))
        .replaceAll(RegExp.escape('{u}'), r'([A-Za-z0-9._\-]{2,64})');
    matchers.add((r, RegExp('^https?://(www\\.)?$esc(?:[/?#].*)?\$', caseSensitive: false)));
  }
  for (final link in links) {
    final lh = hostOf(link);
    for (final (r, re) in matchers) {
      if (r.host() != lh) continue;
      final m = re.firstMatch(link);
      if (m == null) continue;
      final u = m.group(m.groupCount) ?? m.group(1);
      if (u == null) continue;
      if (seen.add('${r.name}|$u')) out.add(LinkSuggestion(r, u, link));
      break;
    }
  }
  return out;
}

/// Fetch one profile page the user selected and extract fields. Every redirect
/// hop is checked by [guard]; the page content is treated as untrusted data.
Future<ProfileFields> fetchProfileFields(String url, {http.Client? client, UrlGuard? guard}) async {
  final c = client ?? createGuardedClient(guard ?? UrlGuard());
  ProfileFields fail(String why) =>
      ProfileFields(url: url, fields: const {}, links: const [], note: why);
  try {
    final uri = Uri.tryParse(url);
    if (uri == null) return fail('Not a valid URL.');
    final req = http.Request('GET', uri)
      ..headers['User-Agent'] =
          'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36'
      ..headers['Accept'] = 'text/html,application/xhtml+xml';
    final g = await guardedSend(c, req, guard ?? UrlGuard(), timeout: const Duration(seconds: 15));
    final code = g.response.statusCode;
    if (code < 200 || code >= 300) {
      await g.response.stream.drain<void>();
      return fail('The page answered HTTP $code; nothing was extracted.');
    }
    final bytes = await g.response.stream.toBytes().timeout(const Duration(seconds: 15));
    final body = utf8.decode(bytes.length > 600000 ? bytes.sublist(0, 600000) : bytes,
        allowMalformed: true);
    return extractProfileFields(body, g.finalUrl.toString());
  } on BlockedUrl catch (e) {
    return fail('Not fetched: ${e.reason}.');
  } catch (e) {
    return fail('Could not load the page (${e.runtimeType}).');
  } finally {
    if (client == null) c.close();
  }
}

/// Internet Archive availability API (public, no key). Returns the closest
/// archived snapshot URL and its timestamp, or null when none is archived.
Future<(String, String)?> waybackClosest(String url, {http.Client? client}) async {
  final target = Uri.tryParse(url);
  if (target == null || UrlGuard.shapeProblem(target) != null) return null;
  final c = client ?? createGuardedClient(UrlGuard());
  try {
    final resp = await c
        .get(Uri.parse('https://archive.org/wayback/available?url=${Uri.encodeComponent(url)}'))
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) return null;
    final j = jsonDecode(resp.body) as Map<String, dynamic>;
    final snap = (j['archived_snapshots'] as Map?)?['closest'] as Map?;
    if (snap == null || snap['available'] != true) return null;
    return (snap['url'].toString(), snap['timestamp'].toString());
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}
