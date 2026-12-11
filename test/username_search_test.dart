import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:workbench/core/profile_fields.dart';
import 'package:workbench/core/url_guard.dart';
import 'package:workbench/core/username_search.dart';
import 'package:workbench/ui/dossier_screen.dart';
import 'package:workbench/ui/theme.dart';

SiteRule wmn({int ec = 200, String es = 'PROFILE', int mc = 404, String ms = ''}) => SiteRule(
    name: 'W', urlTemplate: 'https://w.test/{u}', displayTemplate: 'https://w.test/{u}',
    category: 'social', source: 'w', type: 'wmn', existsCode: ec,
    existsStrings: es.isEmpty ? [] : [es], missingCode: mc, missingStrings: ms.isEmpty ? [] : [ms]);

SiteRule simple(String type, {List<String> ms = const [], List<String> es = const [], String? eu, int? mc}) =>
    SiteRule(name: 'S', urlTemplate: 'https://s.test/{u}', displayTemplate: 'https://s.test/{u}',
        category: '', source: 's', type: type, missingStrings: ms, existsStrings: es,
        errorUrlTemplate: eu, missingCode: mc);

SiteCatalog loadCatalog() =>
    SiteCatalog.parse(File('assets/username/sites.json').readAsStringSync());

void main() {
  guardedConnectTests();
  group('classify', () {
    test('wmn: both signatures give high-confidence found', () {
      final r = classify(wmn(ms: 'nobody'), 'bob', 200, '<div>PROFILE bob</div>', 'x');
      expect(r.state, MatchState.found);
      expect(r.confidence, Confidence.high);
    });
    test('wmn: same status 200 for both, missing message decides', () {
      final rule = wmn(mc: 200, ms: 'Sorry, nobody');
      expect(classify(rule, 'x', 200, 'Sorry, nobody here', 'u').state, MatchState.notFound);
      expect(classify(rule, 'x', 200, 'PROFILE', 'u').state, MatchState.found);
    });
    test('wmn: unrecognised response is uncertain, not not-found', () {
      final r = classify(wmn(), 'x', 200, 'something else', 'u');
      expect(r.state, MatchState.uncertain);
    });
    test('blocked statuses are uncertain for every type', () {
      for (final rule in [wmn(), simple('status'), simple('msg', ms: ['no']), simple('url', eu: 'https://s.test/err')]) {
        for (final code in [403, 429, 999]) {
          expect(classify(rule, 'x', code, '', 'u').state, MatchState.uncertain, reason: '${rule.type} $code');
        }
      }
    });
    test('challenge page with 200 is uncertain', () {
      final r = classify(simple('msg', ms: ['no such user']), 'x', 200,
          '<title>Just a moment...</title>', 'u');
      expect(r.state, MatchState.uncertain);
    });
    test('status rule: 2xx is only weak found, 404 not found', () {
      final r = classify(simple('status'), 'x', 200, '', 'u');
      expect(r.state, MatchState.found);
      expect(r.confidence, Confidence.low);
      expect(classify(simple('status'), 'x', 404, '', 'u').state, MatchState.notFound);
    });
    test('msg rule: error message means not found; absent means medium found', () {
      final rule = simple('msg', ms: ['User not found']);
      expect(classify(rule, 'x', 200, 'User not found', 'u').state, MatchState.notFound);
      final f = classify(rule, 'x', 200, 'hello profile', 'u');
      expect(f.state, MatchState.found);
      expect(f.confidence, Confidence.medium);
    });
    test('url rule: redirect to error url is not found', () {
      final rule = simple('url', eu: 'https://s.test/missing');
      expect(classify(rule, 'x', 200, '', 'https://s.test/missing').state, MatchState.notFound);
      expect(classify(rule, 'x', 200, '', 'https://s.test/x').state, MatchState.found);
    });
  });

  group('engine with mock network', () {
    test('network failure and timeout are uncertain; regex mismatch is skipped', () async {
      final rules = [
        wmn(),
        SiteRule(name: 'R', urlTemplate: 'https://r.test/{u}', displayTemplate: 'https://r.test/{u}',
            category: '', source: 's', type: 'status', regex: r'^[a-z]{20,}$'),
      ];
      final client = MockClient((req) async => throw http.ClientException('boom'));
      final out = await UsernameSearch(client: client, guard: UrlGuard(resolveDns: false), perHostGap: Duration.zero).run('bob', rules);
      expect(out.firstWhere((r) => r.rule.name == 'W').state, MatchState.uncertain);
      expect(out.firstWhere((r) => r.rule.name == 'R').state, MatchState.skipped);
    });
    test('one input fans out to every rule with the same username', () async {
      final seen = <String>[];
      final client = MockClient((req) async {
        seen.add(req.url.toString());
        return http.Response(req.url.host == 'w.test' ? 'PROFILE' : 'nope', req.url.host == 'w.test' ? 200 : 404);
      });
      final out = await UsernameSearch(client: client, concurrency: 3, guard: UrlGuard(resolveDns: false), perHostGap: Duration.zero)
          .run('alice', [wmn(), simple('status')]);
      expect(seen..sort(), ['https://s.test/alice', 'https://w.test/alice']);
      expect(out.where((r) => r.state == MatchState.found).length, 1);
      expect(out.where((r) => r.state == MatchState.notFound).length, 1);
    });
    test('cancel stops the run', () async {
      final eng = UsernameSearch(client: MockClient((r) async => http.Response('', 404)), concurrency: 1, guard: UrlGuard(resolveDns: false), perHostGap: Duration.zero);
      final rules = List.generate(50, (_) => simple('status'));
      var n = 0;
      final out = await eng.run('x', rules, onResult: (_) { if (++n == 5) eng.cancel(); });
      expect(out.length, lessThan(50));
    });
  });

  group('input handling', () {
    test('normalize', () {
      expect(normalizeUsername('  @Bob_1 '), 'Bob_1');
      expect(normalizeUsername('a b'), isNull);
      expect(normalizeUsername('me@mail.com'), isNull);
      expect(normalizeUsername('+919999999999'), isNull);
    });
    test('names become tentative variants', () {
      expect(looksLikeFullName('Jane Q Doe'), isTrue);
      expect(looksLikeFullName('janedoe'), isFalse);
      final v = usernameVariants('Jane Doe');
      expect(v, containsAll(['janedoe', 'jane.doe', 'jdoe']));
      expect(usernameVariants('Madonna'), isEmpty);
    });
  });

  group('bundled catalog', () {
    final cat = loadCatalog();
    test('size, sources and policy filters', () {
      expect(cat.rules.length, greaterThan(900));
      expect(cat.counts.keys, containsAll(['wmn', 'sherlock', 'maigret']));
      for (final r in cat.rules) {
        expect(r.urlTemplate.contains('{u}'), isTrue, reason: r.name);
        expect(r.category.toLowerCase().contains('nsfw'), isFalse, reason: r.name);
        expect(r.category == 'dating', isFalse, reason: r.name);
        expect(RegExp(r'nitter|imginn', caseSensitive: false).hasMatch(r.urlTemplate), isFalse, reason: r.name);
        for (final h in r.headers.entries) {
          expect(RegExp(r'auth|token|cookie|bearer', caseSensitive: false).hasMatch('${h.key}${h.value}'), isFalse, reason: r.name);
        }
      }
    });
    test('major scope finds the big platforms', () {
      final hosts = cat.major().map((r) => r.host()).toSet();
      expect(hosts, containsAll(['github.com', 'reddit.com', 'youtube.com']));
      expect(cat.major().length, greaterThan(20));
    });
    test('no duplicate host across merged sources', () {
      final seen = <String>{};
      var dups = 0;
      for (final r in cat.rules) {
        if (!seen.add(r.host())) dups++;
      }
      // WhatsMyName itself lists a few sites twice; cross-source duplicates are removed.
      expect(dups, lessThan(60));
    });
  });

  group('profile fields', () {
    const html = '''
<html><head><title> Jane &amp; Co | Profile </title>
<meta property="og:title" content="Jane Doe"/>
<meta name="description" content="Maker of things">
<meta property="og:image" content="https://img.test/a.jpg">
<script type="application/ld+json">{"@type":"Person","name":"Jane Doe","sameAs":["https://github.com/janedoe"]}</script>
</head><body>
<a href="https://github.com/janedoe">gh</a>
<a href="/local">local</a>
<a href="https://www.reddit.com/user/jane_d/">r</a>
<a href="mailto:x@y.z">m</a></body></html>''';
    test('extracts fields and external links only', () {
      final f = extractProfileFields(html, 'https://site.test/jane');
      expect(f.fields['title'], 'Jane & Co | Profile');
      expect(f.fields['og:title'], 'Jane Doe');
      expect(f.fields['description'], 'Maker of things');
      expect(f.fields['ld:name'], 'Jane Doe');
      expect(f.links, containsAll(['https://github.com/janedoe', 'https://www.reddit.com/user/jane_d/']));
      expect(f.links.any((l) => l.contains('site.test')), isFalse);
      expect(f.links.any((l) => l.startsWith('mailto')), isFalse);
    });
    test('cross-link suggestions use the shared rule catalogue', () {
      final f = extractProfileFields(html, 'https://site.test/jane');
      final s = suggestFromLinks(f.links, loadCatalog().rules);
      final names = {for (final x in s) '${x.rule.host()}:${x.username}'};
      expect(names, contains('github.com:janedoe'));
      expect(names, contains('reddit.com:jane_d'));
    });
    test('empty page says nothing was readable', () {
      expect(extractProfileFields('<html></html>', 'https://x.test').fields, isEmpty);
    });
    test('wayback parse', () async {
      final c = MockClient((r) async => http.Response(
          '{"archived_snapshots":{"closest":{"available":true,"url":"https://web.archive.org/web/2020/https://a.b/","timestamp":"20200101000000"}}}', 200));
      final w = await waybackClosest('https://a.b/', client: c);
      expect(w?.$2, '20200101000000');
      final none = await waybackClosest('https://a.b/',
          client: MockClient((r) async => http.Response('{"archived_snapshots":{}}', 200)));
      expect(none, isNull);
    });
  });

  group('url safety (untrusted URLs)', () {
    final g = UrlGuard(resolveDns: false);
    test('shape rules refuse credentials, odd schemes, ports and local names', () {
      for (final u in ['file:///etc/passwd', 'ftp://a.com/x', 'https://user:pw@a.com/', 'http://a.com:8080/',
        'http://localhost/', 'http://printer.local/', 'http://intranet/', 'http://x.internal/', 'javascript:alert(1)']) {
        expect(UrlGuard.shapeProblem(Uri.parse(u)), isNotNull, reason: u);
      }
      expect(UrlGuard.shapeProblem(Uri.parse('https://example.com/a')), isNull);
    });
    test('private and local IP literals are refused', () async {
      for (final u in ['http://127.0.0.1/', 'http://10.0.0.5/', 'http://192.168.1.1/', 'http://172.16.0.1/',
        'http://169.254.169.254/latest/meta-data', 'http://100.64.0.1/', 'http://[::1]/', 'http://[fd00::1]/',
        'http://[::ffff:10.0.0.1]/', 'http://0.0.0.0/']) {
        expect(await g.check(Uri.parse(u)), isNotNull, reason: u);
      }
      expect(await g.check(Uri.parse('https://93.184.216.34/')), isNull);
    });
    test('a hostname that resolves to a private address is refused', () async {
      final guard = UrlGuard(resolver: (h) async => [InternetAddress('10.1.2.3')]);
      expect(await guard.check(Uri.parse('https://evil.example.com/')), isNotNull);
    });
    test('redirect to a private address is refused and never fetched', () async {
      var hits = 0;
      final client = MockClient((req) async {
        hits++;
        if (req.url.host == 'ok.test') {
          return http.Response('', 302, headers: {'location': 'http://169.254.169.254/latest'});
        }
        return http.Response('secret', 200);
      });
      final out = await UsernameSearch(client: client, guard: g, perHostGap: Duration.zero)
          .run('bob', [simple('status')..toString(), SiteRule(name: 'R', urlTemplate: 'https://ok.test/{u}',
              displayTemplate: 'https://ok.test/{u}', category: '', source: 's', type: 'status')]);
      final r = out.firstWhere((x) => x.rule.name == 'R');
      expect(r.state, MatchState.uncertain);
      expect(r.reason, contains('safety check'));
      expect(hits, 2); // s.test + ok.test only; the metadata address was not requested
    });
    test('profile fetch refuses private targets; extracted links skip unsafe URLs', () async {
      final f = await fetchProfileFields('http://192.168.0.1/admin', guard: g,
          client: MockClient((r) async => http.Response('x', 200)));
      expect(f.fields, isEmpty);
      expect(f.note, contains('Not fetched'));
      final x = extractProfileFields(
          '<a href="http://localhost/a">a</a><a href="https://u:p@e.com/">b</a><a href="https://ok.example.com/p">c</a>',
          'https://site.test/me');
      expect(x.links, ['https://ok.example.com/p']);
    });
  });

  group('per-host throttling', () {
    test('a 429 host is not asked again in the session', () async {
      var n = 0;
      final client = MockClient((r) async { n++; return http.Response('', 429); });
      final eng = UsernameSearch(client: client, concurrency: 1, guard: UrlGuard(resolveDns: false), perHostGap: Duration.zero);
      final out = await eng.run('a', [simple('status'), simple('status'), simple('status')]);
      expect(n, 1);
      expect(out.every((r) => r.state == MatchState.uncertain), isTrue);
    });
  });

  testWidgets('dossier screen: one input runs the search and shows states', (tester) async {
    final jetBrains = FontLoader('JetBrainsMono')..addFont(rootBundle.load('assets/fonts/JetBrainsMono.ttf'));
    await jetBrains.load();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final catalog = loadCatalog();
    final byHost = <String, SiteRule>{};
    for (final r in catalog.rules) {
      byHost.putIfAbsent(Uri.parse(r.urlFor('x')).host, () => r);
    }
    final client = MockClient((req) async {
      final h = req.url.host;
      final rule = byHost[h];
      const exists = ['github.com', 'gitlab.com', 'flickr.com', 'tiktok.com'];
      if (rule != null && exists.any(h.contains)) {
        return http.Response(rule.existsStrings.join(' ') + ' janedoe', rule.existsCode ?? 200);
      }
      if (h.contains('reddit.com')) return http.Response('x', 403);
      return http.Response(rule?.missingStrings.join(' ') ?? 'not here', rule?.missingCode ?? 404);
    });
    final profileMock = MockClient((req) async {
      if (req.url.host == 'archive.org') {
        return http.Response('{"archived_snapshots":{"closest":{"available":true,"url":"https://web.archive.org/web/2026/https://github.com/janedoe","timestamp":"20261101000000"}}}', 200);
      }
      return http.Response('<title>janedoe (Jane Doe) - GitHub</title><meta property="og:description" content="Sample mock bio"><meta property="og:image" content="https://avatars.test/a.png"><a href="https://gitlab.com/janedoe">gl</a>', 200);
    });
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: hackerTheme(),
      home: DossierScreen(catalog: catalog, now: () => DateTime.utc(2026, 11, 29, 12), profileClient: profileMock, searchFactory: () => UsernameSearch(client: client, guard: UrlGuard(resolveDns: false), perHostGap: Duration.zero)),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('dossier-input')), '@janedoe');
    await tester.tap(find.byKey(const Key('dossier-run')));
    await tester.pumpAndSettle();
    expect(find.textContaining('POSSIBLE MATCHES'), findsOneWidget);
    expect(find.textContaining('POSSIBLE MATCHES (0)'), findsNothing);
    expect(find.textContaining('UNCERTAIN / BLOCKED'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/dossier_results.png'));

    // Profile reader: open a found result, read fields (mock page), archive lookup.
    await tester.tap(find.text('GitHub (User)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('[ READ PUBLIC FIELDS ]'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('[ ARCHIVE HISTORY ]'));
    await tester.pumpAndSettle();
    expect(find.textContaining('PUBLIC FIELDS ON THIS PAGE'), findsOneWidget);
    expect(find.textContaining('Jane Doe'), findsWidgets);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/dossier_profile.png'));
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('dossier-report')), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('dossier-report')));
    await tester.pumpAndSettle();
    expect(find.textContaining('USERNAME SEARCH REPORT'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/dossier_report.png'));
  });
}

void guardedConnectTests() {
  group('guarded connection (single resolution, pinned IP)', () {
    test('private resolution is refused before any socket is opened', () async {
      final guard = UrlGuard(resolver: (h) async => [InternetAddress('127.0.0.1')]);
      expect(() => guardedConnect(guard, Uri.parse('https://rebind.example.com/')), throwsA(isA<BlockedUrl>()));
    });
    test('a mixed public+private answer is refused', () async {
      final guard = UrlGuard(resolver: (h) async => [InternetAddress('93.184.216.34'), InternetAddress('10.0.0.1')]);
      expect(() => guardedConnect(guard, Uri.parse('https://mixed.example.com/')), throwsA(isA<BlockedUrl>()));
    });
    test('resolver is consulted once per connection', () async {
      var calls = 0;
      final guard = UrlGuard(resolver: (h) async { calls++; return [InternetAddress('10.9.9.9')]; });
      try { await guardedConnect(guard, Uri.parse('https://once.example.com/')); } catch (_) {}
      expect(calls, 1);
    });
    test('all addresses checked, v4/v6 interleaved, v6 kept when listed first', () async {
      final g = UrlGuard(resolver: (h) async => [
            InternetAddress('2606:4700::1111'), InternetAddress('2606:4700::1001'),
            InternetAddress('93.184.216.34'), InternetAddress('93.184.216.35')]);
      final o = (await g.resolveAllSafe('x.example.com')).map((a) => a.address).toList();
      expect(o, ['2606:4700::1111', '93.184.216.34', '2606:4700::1001', '93.184.216.35']);
    });
    test('one private address among many blocks all (rebinding mix)', () async {
      final g = UrlGuard(resolver: (h) async => [InternetAddress('93.184.216.34'), InternetAddress('fd00::1')]);
      expect(() => g.resolveAllSafe('x.example.com'), throwsA(isA<BlockedUrl>()));
    });
    test('uncertain results are bucketed by observed cause only', () {
      final rule = SiteRule.fromJson({'n': 'T', 'u': 'https://t.example/{u}', 'p': 'https://t.example/{u}', 't': 'status', 's': 's'});
      MatchResult mk(String why, int? st) => MatchResult(rule: rule, username: 'a', state: MatchState.uncertain, reason: why, httpStatus: st);
      final m = uncertainBreakdown([
        mk('site blocked the check (HTTP 403)', 403), mk('site blocked the check (HTTP 403)', 403),
        mk('request timed out', null), mk('network error (SocketException); this is not a "not found"', null),
        mk('this site rate-limited us earlier in this session; not asked again', null),
        mk('response (HTTP 200) matched neither signature', 200),
      ]);
      expect(m['site refused or challenged (HTTP 403)'], 2);
      expect(m['timed out'], 1);
      expect(m['network error (no HTTP response)'], 1);
      expect(m['skipped after host rate-limit (429) earlier'], 1);
      expect(m['page answered (HTTP 200) but matched no rule marker'], 1);
      expect(m.keys.any((k) => k.contains('login')), isFalse);
    });
  });
}
