import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:workbench/core/person_search.dart';
import 'package:workbench/core/web_index_provider.dart';

class _B implements IndexBackend {
  _B(this.page);
  final IndexPage page;
  String? last;
  @override
  String get name => 'fake';
  @override
  Future<IndexPage> search(String q) async {
    last = q;
    return page;
  }
}

IndexHit _h(String u, [String t = '']) => IndexHit(Uri.parse(u), t);

void main() {
  test('classifier: profiles yes, posts and utility pages no', () {
    (Platform, String)? c(String u) => classifyProfileUrl(Uri.parse(u));
    expect(c('https://www.instagram.com/nasa/'), (Platform.instagram, 'nasa'));
    expect(c('https://www.instagram.com/p/abc/'), isNull);
    expect(c('https://www.instagram.com/reel/abc/'), isNull);
    expect(c('https://www.instagram.com/nasa/reels/'), isNull);
    expect(c('https://x.com/nasa'), (Platform.x, 'nasa'));
    expect(c('https://twitter.com/nasa'), (Platform.x, 'nasa'));
    expect(c('https://x.com/i/status/1'), isNull);
    expect(c('https://x.com/home'), isNull);
    expect(c('https://www.linkedin.com/in/jane-doe-1a2b'),
        (Platform.linkedin, 'jane-doe-1a2b'));
    expect(c('https://www.linkedin.com/company/nasa'), isNull);
    expect(c('https://www.facebook.com/jane.doe.5'),
        (Platform.facebook, 'jane.doe.5'));
    expect(c('https://www.facebook.com/profile.php?id=123'),
        (Platform.facebook, 'id:123'));
    expect(c('https://www.facebook.com/groups/abc'), isNull);
    expect(c('https://example.com/nasa'), isNull);
  });

  test('provider keeps only the asked platform, dedupes, caps, uses site: query',
      () async {
    final b = _B(IndexPage.hits([
      _h('https://www.instagram.com/ann_l/', 'Ann L'),
      _h('https://www.instagram.com/Ann_L', 'dup'),
      _h('https://www.instagram.com/p/xyz/', 'a post'),
      _h('https://x.com/ann_x', 'other platform'),
      _h('https://www.instagram.com/ann_two/', 'Ann Two'),
    ]));
    final r = await WebIndexProvider(b).search(Platform.instagram, 'Ann Lee');
    expect(b.last, 'site:instagram.com "Ann Lee"');
    expect(r.candidates.map((c) => c.username), ['ann_l', 'ann_two']);
    expect(r.candidates.first.bio, isNull);
    expect(r.candidates.first.missingFields, ['photo', 'bio']);
    final r1 = await WebIndexProvider(b).search(Platform.instagram, 'Ann Lee', limit: 1);
    expect(r1.candidates.length, 1);
  });

  test('backend problem is a no-access result, never empty rows', () async {
    final r = await WebIndexProvider(_B(IndexPage.noAccess('challenge')))
        .search(Platform.x, 'A B');
    expect(r.accessProblem, 'challenge');
  });

  group('google results page reader (fixture HTML, not live)', () {
    GoogleHtmlBackend g(int code, String body) =>
        GoogleHtmlBackend(client: MockClient((r) async => http.Response(body, code)));

    test('extracts direct and /url?q= links, ignores google links', () async {
      final p = await g(200, '''
<a href="/url?q=https://www.instagram.com/ann_l/&amp;sa=U"><h3>Ann L (@ann_l) &bull; Instagram</h3></a>
<a href="https://x.com/ann_x"><span>Ann X</span></a>
<a href="https://www.google.com/preferences">Settings</a>''').search('q');
      expect(p.problem, isNull);
      expect(p.hits.length, 2);
      expect(p.hits.first.url.host, 'www.instagram.com');
      expect(p.hits.first.title, contains('Ann L'));
    });

    test('block, consent and unknown pages are access problems', () async {
      expect((await g(429, 'x').search('q')).problem, contains('429'));
      expect((await g(200, '<a href="https://www.google.com/sorry/index">x</a> unusual traffic').search('q')).problem,
          contains('challenge'));
      expect((await g(200, '<html>nothing</html>').search('q')).problem,
          contains('unrecognised'));
    });
  });
}
