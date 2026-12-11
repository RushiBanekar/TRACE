import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:workbench/core/apify_provider.dart';
import 'package:workbench/core/person_search.dart';
import 'package:workbench/core/token_store.dart';
import 'package:workbench/ui/person_search_screen.dart';
import 'package:workbench/ui/theme.dart';

class _Fx implements PersonSearchProvider {
  @override
  String get name => 'fixture';
  @override
  Set<Platform> get platforms => {Platform.instagram};
  @override
  Future<ProviderResult> search(Platform p, String n, {int limit = 10}) async =>
      ProviderResult.rows([
        PersonCandidate(
            platform: p, username: 'a_one', sourceName: 'fixture', bio: 'bio A'),
        PersonCandidate(platform: p, username: 'a_two', sourceName: 'fixture'),
      ]);
}

Future<void> _go(WidgetTester t, List<PersonSearchProvider> pr) async {
  await t.pumpWidget(MaterialApp(
      theme: hackerTheme(), home: PersonSearchScreen(providers: pr)));
  await t.enterText(find.byKey(const Key('name-field')), 'Test Person');
  await t.tap(find.byKey(const Key('search-button')));
  await t.pumpAndSettle();
}

void main() {
  switchTests();
  testWidgets('no provider: every platform NOT ACCESSIBLE, banner says unproven',
      (t) async {
    await _go(t, []);
    expect(find.textContaining('UNPROVEN'), findsOneWidget);
    for (final p in Platform.values) {
      expect(find.byKey(Key('state-${p.name}')), findsOneWidget);
      expect(
          (t.widget(find.byKey(Key('state-${p.name}'))) as Text).data,
          'NOT ACCESSIBLE');
    }
    expect(find.text('NOT FOUND'), findsNothing);
  });

  testWidgets('fixture rows: two separate candidates, missing fields shown',
      (t) async {
    await _go(t, [_Fx()]);
    expect(find.byKey(const Key('cand-instagram:a_one')), findsOneWidget);
    expect(find.byKey(const Key('cand-instagram:a_two')), findsOneWidget);
    expect(find.text('bio A'), findsOneWidget);
    expect(find.textContaining('missing: photo'), findsNWidgets(2));
  });
}

class _Named implements PersonSearchProvider {
  _Named(this.name, this.log);
  @override
  final String name;
  final List<String> log;
  @override
  Set<Platform> get platforms => {Platform.x};
  @override
  Future<ProviderResult> search(Platform p, String n, {int limit = 10}) async {
    log.add(name);
    return ProviderResult.rows([]);
  }
}

void switchTests() {
  testWidgets('Apify switch: off = web only, on = web plus apify', (t) async {
    final log = <String>[];
    final toggles = <bool>[];
    await t.pumpWidget(MaterialApp(
      theme: hackerTheme(),
      home: PersonSearchScreen(
        providers: [_Named('web', log)],
        apifyProvider: _Named('apify', log),
        onApifyChanged: toggles.add,
      ),
    ));
    expect(t.widget<SwitchListTile>(find.byKey(const Key('apify-switch'))).value,
        isFalse);
    await t.enterText(find.byKey(const Key('name-field')), 'Test Person');
    await t.tap(find.byKey(const Key('search-button')));
    await t.pumpAndSettle();
    expect(log, ['web']);
    log.clear();
    await t.tap(find.byKey(const Key('apify-switch')));
    await t.pumpAndSettle();
    expect(toggles, [true]);
    await t.tap(find.byKey(const Key('search-button')));
    await t.pumpAndSettle();
    expect(log, ['web', 'apify']);
    log.clear();
    await t.tap(find.byKey(const Key('apify-switch')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('search-button')));
    await t.pumpAndSettle();
    expect(log, ['web']);
    expect(toggles, [true, false]);
  });

  testWidgets('switch OFF: the real ApifyProvider makes zero network calls',
      (t) async {
    var http_calls = 0;
    var token_reads = 0;
    final apify = ApifyProvider(
      tokenSupplier: () async {
        token_reads++;
        return 'tok';
      },
      client: MockClient((r) async {
        http_calls++;
        return http.Response('[]', 201);
      }),
    );
    await t.pumpWidget(MaterialApp(
      theme: hackerTheme(),
      home: PersonSearchScreen(
        providers: [_Named('web', <String>[])],
        apifyProvider: apify,
      ),
    ));
    await t.enterText(find.byKey(const Key('name-field')), 'Test Person');
    await t.tap(find.byKey(const Key('search-button')));
    await t.pumpAndSettle();
    expect(http_calls, 0);
    expect(token_reads, 0);
  });

  testWidgets('token: save, status, remove; token never shown in the UI',
      (t) async {
    final store = MemoryTokenStore();
    await t.pumpWidget(MaterialApp(
      theme: hackerTheme(),
      home: PersonSearchScreen(tokenStore: store),
    ));
    await t.pumpAndSettle();
    expect(find.textContaining('Not set'), findsOneWidget);
    expect(find.byKey(const Key('web-inactive-note')), findsOneWidget);
    await t.tap(find.byKey(const Key('token-tile')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('token-field')), 'apify_api_SECRET');
    await t.tap(find.byKey(const Key('token-save')));
    await t.pumpAndSettle();
    expect(await store.read(), 'apify_api_SECRET');
    expect(find.textContaining('Saved in secure storage'), findsOneWidget);
    expect(find.textContaining('apify_api_SECRET'), findsNothing);
    await t.tap(find.byKey(const Key('token-tile')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('token-clear')));
    await t.pumpAndSettle();
    expect(await store.read(), isNull);
  });

  testWidgets('switch ON with a stored token sends it only on search',
      (t) async {
    final store = MemoryTokenStore('tok-1');
    var reads = 0;
    var calls = 0;
    final apify = ApifyProvider(
      tokenSupplier: () async {
        reads++;
        return store.read();
      },
      client: MockClient((r) async {
        calls++;
        expect(r.headers['Authorization'], 'Bearer tok-1');
        return http.Response('[]', 201);
      }),
    );
    await t.pumpWidget(MaterialApp(
      theme: hackerTheme(),
      home: PersonSearchScreen(
          apifyProvider: apify, tokenStore: store, initialApifyOn: true),
    ));
    await t.pumpAndSettle();
    expect(reads, 0);
    await t.enterText(find.byKey(const Key('name-field')), 'Test Person');
    await t.tap(find.byKey(const Key('search-button')));
    await t.pumpAndSettle();
    expect(calls, 4);
  });
}
