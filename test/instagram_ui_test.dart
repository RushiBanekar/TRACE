import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/instagram_source.dart';
import 'package:workbench/ui/instagram_screen.dart';
import 'package:workbench/ui/theme.dart';

class _Stub implements InstagramSource {
  _Stub(this.snap);
  final IgSnapshot snap;
  String? asked;

  @override
  String get name => 'stub';

  @override
  Future<IgSnapshot> lookup(String handle) async {
    asked = handle;
    return snap;
  }
}

/// Unfocuses and tears the tree down so the text-field cursor animation does
/// not outlive the test.
Future<void> _end(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: hackerTheme(),
    home: Scaffold(body: child),
  ));
  await tester.pumpAndSettle();
}

void main() {
  // Fonts load once, before any tree exists: a per-test load leaves a
  // system-fonts relayout callback alive after the tree is disposed.
  setUpAll(() async {
    final jb = FontLoader('JetBrainsMono')
      ..addFont(rootBundle.load('assets/fonts/JetBrainsMono.ttf'));
    await jb.load();
  });

  testWidgets('a refused lookup shows the refusals and what needs an account',
      (tester) async {
    final stub = _Stub(IgSnapshot(
      handle: 'demo',
      state: IgState.loginRequired,
      profileUrl: 'https://www.instagram.com/demo/',
      checks: const [
        IgCheck('web_profile_info', 'HTTP 404', status: 404),
        IgCheck('i.instagram.com usernameinfo', 'HTTP 403', status: 403),
        IgCheck('profile page', 'HTTP 302 to the login page', status: 302),
      ],
      note: 'Every public endpoint refused or wanted a login.',
    ));
    await _pump(tester, InstagramScreen(source: stub));

    await tester.enterText(find.byKey(const Key('ig-handle')), 'demo');
    await tester.tap(find.byKey(const Key('ig-check')));
    await tester.pumpAndSettle();

    expect(stub.asked, 'demo');
    expect(find.text('LOGIN REQUIRED'), findsOneWidget);
    expect(find.textContaining('web_profile_info'), findsOneWidget);
    expect(find.textContaining('HTTP 302 to the login page'), findsOneWidget);
    expect(find.text('- followers list'), findsOneWidget);
    expect(find.textContaining('never signed in'), findsOneWidget);
    expect(find.text('No account connected'), findsOneWidget);
    await _end(tester);
  });

  testWidgets('profile data, when present, is shown with its numbers',
      (tester) async {
    final stub = _Stub(IgSnapshot(
      handle: 'demo',
      state: IgState.profileData,
      displayName: 'Demo Account',
      bio: 'synthetic bio',
      followers: 1234,
      following: 56,
      posts: 78,
      checks: const [IgCheck('web_profile_info', 'HTTP 200', status: 200, ok: true)],
    ));
    await _pump(tester, InstagramScreen(source: stub));
    await tester.enterText(find.byKey(const Key('ig-handle')), '@demo');
    await tester.tap(find.byKey(const Key('ig-check')));
    await tester.pumpAndSettle();

    expect(find.text('PROFILE READ'), findsOneWidget);
    expect(find.text('Demo Account'), findsOneWidget);
    expect(find.textContaining('1234 followers'), findsOneWidget);
    await _end(tester);
  });

  testWidgets('golden: refused lookup', (tester) async {
    final stub = _Stub(IgSnapshot(
      handle: 'demo',
      state: IgState.loginRequired,
      checks: const [
        IgCheck('web_profile_info', 'HTTP 404', status: 404),
        IgCheck('i.instagram.com usernameinfo', 'HTTP 403', status: 403),
        IgCheck('profile page', 'HTTP 302 to the login page', status: 302),
      ],
      note: 'Every public endpoint refused or wanted a login.',
    ));
    await _pump(tester, InstagramScreen(source: stub));
    await tester.enterText(find.byKey(const Key('ig-handle')), 'demo');
    await tester.tap(find.byKey(const Key('ig-check')));
    await tester.pumpAndSettle();
    await expectLater(find.byType(InstagramScreen),
        matchesGoldenFile('goldens/instagram_login_required.png'));
  });
}
