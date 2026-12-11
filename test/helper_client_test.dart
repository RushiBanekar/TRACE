import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:workbench/core/email_search.dart';
import 'package:workbench/core/helper_client.dart';
import 'package:workbench/core/person_search.dart';
import 'package:workbench/ui/email_search_view.dart';
import 'package:workbench/ui/theme.dart';

HelperClient _h(MockClient c, {HelperConfig? cfg}) => HelperClient(
    config: () async => cfg ?? const HelperConfig('http://192.168.1.5:8765', 'secret'),
    client: c,
    now: () => 1700000000);

void main() {
  test('signature matches the helper (python reference vector)', () {
    expect(
        HelperClient.sign('secret', 1700000000, '/email',
            utf8.encode('{"email":"a@b.co"}')),
        '51061925557cd881c3a2173dec59fe46d208cf040f2c59e8b6942dbe7fc15db3');
  });

  test('no config: no network call, not accessible', () async {
    var calls = 0;
    final c = HelperClient(
        config: () async => null,
        client: MockClient((r) async {
          calls++;
          return http.Response('{}', 200);
        }));
    final r = await HoleheSource(c).lookup('a@b.co');
    expect(r.problem, contains('not set up'));
    expect(calls, 0);
  });

  test('holehe via helper: used sites become findings; 401 is an access problem',
      () async {
    var code = 200;
    final c = _h(MockClient((r) async {
      expect(r.headers['X-Sig'], isNotEmpty);
      expect(r.headers.containsKey('X-Secret'), isFalse);
      expect(r.headers.values.any((v) => v == 'secret'), isFalse);
      return http.Response(
          jsonEncode({'used': ['spotify.com', 'x.com'], 'rate_limited': [], 'checked': 121}),
          code);
    }));
    final src = HoleheSource(c);
    var r = await src.lookup('a@b.co');
    expect(r.findings.map((f) => f.text).take(2),
        ['Account exists on spotify.com', 'Account exists on x.com']);
    expect(r.findings.last.kind, 'coverage');
    expect(r.findings.last.text, contains('121 sites'));
    code = 401;
    r = await src.lookup('a@b.co');
    expect(r.problem, contains('401'));
  });

  test('maigret on username part: short or odd parts are skipped, hits labelled guess',
      () async {
    var calls = 0;
    final c = _h(MockClient((r) async {
      calls++;
      return http.Response(
          jsonEncode({'found': [{'site': 'GitHub', 'url': 'https://github.com/rushibanekar', 'image': 'https://i/x.png'}]}),
          200);
    }));
    final s = MaigretEmailSource(c);
    expect((await s.lookup('ab@x.co')).findings, isEmpty);
    expect(calls, 0);
    final r = await s.lookup('rushibanekar@x.co');
    expect(r.findings.single.confidence, contains('not confirmed'));
    expect(r.findings.single.photoUrl, 'https://i/x.png');
  });

  test('name guesses and platform mapping; one helper run shared by 4 platforms',
      () async {
    expect(MaigretNameProvider.guesses('Rushi Banekar'),
        ['rushibanekar', 'rushi.banekar', 'banekarrushi']);
    expect(MaigretNameProvider.guesses('Madonna'), isEmpty);
    var calls = 0;
    final c = _h(MockClient((r) async {
      calls++;
      return http.Response(
          jsonEncode({'found': [
            {'site': 'Instagram', 'url': 'https://www.instagram.com/rushibanekar/'},
            {'site': 'GitHub', 'url': 'https://github.com/rushibanekar'},
          ]}),
          200);
    }));
    final p = MaigretNameProvider(c);
    final ig = await p.search(Platform.instagram, 'Rushi Banekar');
    final x = await p.search(Platform.x, 'Rushi Banekar');
    expect(ig.candidates, isNotEmpty);
    expect(ig.candidates.first.extraText.first, contains('guess'));
    expect(x.candidates, isEmpty);
    expect(x.accessProblem, isNull);
    expect(calls, 3); // three guesses, once, not once per platform
    final one = await p.search(Platform.x, 'Madonna');
    expect(one.accessProblem, isNotNull);
  });

  testWidgets('email view: invalid email runs nothing; paid switch gates a paid source',
      (t) async {
    var paidCalls = 0, freeCalls = 0;
    final free = _Src('free', false, () => freeCalls++);
    final paid = _Src('paid', true, () => paidCalls++);
    await t.pumpWidget(MaterialApp(
        theme: hackerTheme(),
        home: Scaffold(body: EmailSearchView(sources: [free, paid]))));
    await t.enterText(find.byKey(const Key('email-field')), 'nope');
    await t.tap(find.byKey(const Key('email-search-button')));
    await t.pumpAndSettle();
    expect(freeCalls, 0);
    await t.enterText(find.byKey(const Key('email-field')), 'a@b.co');
    await t.tap(find.byKey(const Key('email-search-button')));
    await t.pumpAndSettle();
    expect((freeCalls, paidCalls), (1, 0));
    expect(find.byKey(const Key('email-state-free')), findsOneWidget);
    await t.tap(find.byKey(const Key('email-paid-switch')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('email-search-button')));
    await t.pumpAndSettle();
    expect((freeCalls, paidCalls), (2, 1));
  });
}

class _Src implements EmailSource {
  _Src(this.name, this.paid, this.hit);
  @override
  final String name;
  @override
  final bool paid;
  final void Function() hit;
  @override
  Future<EmailSourceResult> lookup(String email) async {
    hit();
    return EmailSourceResult.none();
  }
}
