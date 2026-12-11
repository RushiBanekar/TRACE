import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:workbench/core/email_search.dart';
import 'package:workbench/core/person_search.dart' show SourceState;

class _Fake implements EmailSource {
  _Fake(this.name, this.paid, this.res);
  @override
  final String name;
  @override
  final bool paid;
  final EmailSourceResult res;
  int calls = 0;
  @override
  Future<EmailSourceResult> lookup(String email) async {
    calls++;
    return res;
  }
}

void main() {
  test('paid source is never called while the paid switch is off', () async {
    final free = _Fake('free', false, EmailSourceResult.none());
    final paid = _Fake('bte-pro', true, EmailSourceResult.none());
    final off = await EmailSearch([free, paid]).run('a@b.co');
    expect(paid.calls, 0);
    expect(off.map((o) => o.source), ['free']);
    await EmailSearch([free, paid], paidOn: true).run('a@b.co');
    expect(paid.calls, 1);
  });

  test('merge dedupes by url; problems are not-accessible, never not-found',
      () async {
    const f = EmailFinding(
        source: 'x', kind: 'linked-account', text: 'GitHub', url: 'https://g/1');
    final a = _Fake('a', false, EmailSourceResult.found([f]));
    final b = _Fake('b', false, EmailSourceResult.found([f]));
    final c = _Fake('c', false, EmailSourceResult.noAccess('blocked'));
    final out = await EmailSearch([a, b, c]).run('A@B.co');
    expect(out[0].state, SourceState.checked);
    expect(out[1].state, SourceState.notFound);
    expect(out[2].state, SourceState.notAccessible);
  });

  test('invalid email runs nothing', () async {
    final a = _Fake('a', false, EmailSourceResult.none());
    expect(await EmailSearch([a]).run('not-an-email'), isEmpty);
    expect(a.calls, 0);
  });

  test('gravatar: hash, 404 = none, 429 = no access, fixture profile', () async {
    expect(GravatarSource.hash(' Test@Example.com '),
        GravatarSource.hash('test@example.com'));
    http.Response Function(http.Request) h = (r) => http.Response('{}', 404);
    final g = GravatarSource(client: MockClient((r) async {
      expect(r.url.host, 'api.gravatar.com');
      expect(r.url.path, '/v3/profiles/${GravatarSource.hash('t@e.co')}');
      return h(r);
    }));
    var r = await g.lookup('t@e.co');
    expect(r.problem, isNull);
    expect(r.findings, isEmpty);
    h = (r) => http.Response('x', 429);
    expect((await g.lookup('t@e.co')).problem, 'HTTP 429');
    h = (r) => http.Response(
        jsonEncode({
          'display_name': 'Ann Lee',
          'avatar_url': 'https://gravatar.com/avatar/abc',
          'profile_url': 'https://gravatar.com/annlee',
          'verified_accounts': [
            {'service_label': 'GitHub', 'url': 'https://github.com/annlee'}
          ],
        }),
        200);
    r = await g.lookup('t@e.co');
    expect(r.findings.length, 2);
    expect(r.findings.first.photoUrl, isNotNull);
  });
}
