import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workbench/core/about_me.dart';
import 'package:workbench/core/closeness.dart';
import 'package:workbench/core/person_search.dart';
import 'package:workbench/core/reports.dart';
import 'package:workbench/core/token_store.dart';
import 'package:workbench/core/username_search.dart';
import 'package:workbench/ui/dossier_hub_screen.dart';
import 'package:workbench/ui/person_search_screen.dart';
import 'package:workbench/ui/theme.dart';
import 'package:workbench/ui/reports_view.dart';

class _Fx implements PersonSearchProvider {
  @override
  String get name => 'fixture';
  @override
  Set<Platform> get platforms => {Platform.instagram};
  @override
  Future<ProviderResult> search(Platform p, String n, {int limit = 10}) async =>
      ProviderResult.rows([
        PersonCandidate(
            platform: p, username: 'far_away', sourceName: 'fixture',
            displayName: 'Someone Else', bio: 'chef in Paris'),
        PersonCandidate(
            platform: p, username: 'rushi_b', sourceName: 'fixture',
            displayName: 'Rushi Banekar', bio: 'VIT Pune | OSINT'),
      ]);
}

void main() {
  iso();
  test('closeness: scores and reasons; best first', () {
    final a = PersonCandidate(
        platform: Platform.instagram, username: 'x1', sourceName: 's',
        displayName: 'Rushi Banekar', bio: 'VIT Pune student, OSINT');
    final b = PersonCandidate(
        platform: Platform.instagram, username: 'x2', sourceName: 's',
        displayName: 'Other Person', bio: 'hello');
    final r = Closeness.rank('Rushi Banekar', AboutMe.defaults, [b, a]);
    expect(r.first.candidate, a);
    expect(r.first.score, greaterThan(r.last.score));
    expect(r.first.reasons.join(' '), contains('VIT'));
    expect(r.last.reasons, isNotEmpty);
  });

  test('closeness: whole words only', () {
    expect(containsTerm('studies at VITAL labs', 'VIT'), isFalse);
    expect(containsTerm('at VIT Pune', 'VIT'), isTrue);
  });

  test('AboutMe store round-trip', () async {
    SharedPreferences.setMockInitialValues({});
    expect((await AboutMeStore.load()).city, ['Pune']);
    await AboutMeStore.save(AboutMe(city: AboutMe.parseList('Mumbai, Thane\nNashik')));
    expect((await AboutMeStore.load()).city, ['Mumbai', 'Thane', 'Nashik']);
  });

  test('ReportStore save/list/delete and integrity', () async {
    final d = Directory.systemTemp.createTempSync('rep');
    final s = ReportStore(d);
    final r = await s.save('name', 'Name: T', 'hello report');
    expect(r.sha256, sha256Of('hello report'));
    var l = await s.list();
    expect(l.length, 1);
    expect(l.first.intact, isTrue);
    File('${d.path}/report_${r.id}.json')
        .writeAsStringSync(File('${d.path}/report_${r.id}.json')
            .readAsStringSync()
            .replaceFirst('hello report', 'tampered'));
    l = await s.list();
    expect(l.first.intact, isFalse);
    await s.delete(r.id);
    expect(await s.list(), isEmpty);
    d.deleteSync(recursive: true);
  });

  testWidgets('Name tab ranks by About me, shows reasons, saves report',
      (t) async {
    final saved = <List<String>>[];
    await t.pumpWidget(MaterialApp(
      theme: hackerTheme(),
      home: PersonSearchScreen(
        providers: [_Fx()],
        aboutMe: AboutMe.defaults,
        onEditAbout: () {},
        onSaveReport: (k, ti, tx) async => saved.add([k, ti, tx]),
        now: () => DateTime(2026, 12, 2),
      ),
    ));
    await t.enterText(find.byKey(const Key('name-field')), 'Rushi Banekar');
    await t.tap(find.byKey(const Key('search-button')));
    await t.pumpAndSettle();
    final good = t.getTopLeft(find.byKey(const Key('cand-instagram:rushi_b'))).dy;
    final bad = t.getTopLeft(find.byKey(const Key('cand-instagram:far_away'))).dy;
    expect(good, lessThan(bad));
    expect(find.byKey(const Key('why-instagram:rushi_b')), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('save-report')), 300,
        scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const Key('save-report')));
    await t.pumpAndSettle();
    expect(saved.single[0], 'name');
    expect(saved.single[2], contains('rushi_b'));
    expect(saved.single[2], contains('why:'));
  });

  testWidgets('hub: four tabs; REPORTS lists a saved report', (t) async {
    SharedPreferences.setMockInitialValues({});
    final d = Directory.systemTemp.createTempSync('hub');
    await t.runAsync(
        () => ReportStore(d).save('username', 'Username: abc', 'body text'));
    final catalog = SiteCatalog.parse(
        File('assets/username/sites.json').readAsStringSync());
    await t.runAsync(() async {
      await t.pumpWidget(MaterialApp(
        theme: hackerTheme(),
        home: DossierHubScreen(
          catalog: catalog,
          apifyStore: MemoryTokenStore(),
          helperAddress: MemoryTokenStore(),
          helperSecret: MemoryTokenStore(),
          reportDir: d,
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pump(const Duration(seconds: 1));
    for (final tab in ['NAME', 'EMAIL', 'USERNAME', 'REPORTS']) {
      expect(find.text(tab), findsOneWidget);
    }
    await t.runAsync(() async {
      await t.tap(find.text('REPORTS'));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 200));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
    await t.pump(const Duration(seconds: 1));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Username: abc'), findsOneWidget);
  });
}

void iso() {
  testWidgets('reports view alone', (t) async {
    final d = Directory.systemTemp.createTempSync('iso');
    await t.runAsync(() => ReportStore(d).save('name', 'T1', 'x'));
    await t.runAsync(() async {
      await t.pumpWidget(MaterialApp(home: Scaffold(body: ReportsView(store: ReportStore(d)))));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump();
    expect(find.text('T1'), findsOneWidget);
  });
}
