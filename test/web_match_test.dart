import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workbench/core/web_match.dart';
import 'package:workbench/ui/theme.dart';
import 'package:workbench/ui/web_match_panel.dart';
import 'dart:typed_data';
import 'package:flutter/services.dart';

const _resp = {
  'responses': [
    {
      'webDetection': {
        'webEntities': [
          {'entityId': '/m/1', 'score': 1.2, 'description': 'Water bottle'},
          {'entityId': '/m/2', 'score': 0.9, 'description': ''},
        ],
        'bestGuessLabels': [
          {'label': 'steel bottle', 'languageCode': 'en'}
        ],
        'pagesWithMatchingImages': [
          {'url': 'https://example.com/p', 'pageTitle': 'Example page'},
          {'url': 'javascript:alert(1)', 'pageTitle': 'bad'},
        ],
        'fullMatchingImages': [
          {'url': 'https://example.com/a.jpg'}
        ],
        'visuallySimilarImages': [
          {'url': 'https://example.com/b.jpg'},
          {'url': 'https://example.com/c.jpg'}
        ],
      }
    }
  ]
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final img = [1, 2, 3];

  group('fail closed: no network call unless enabled+https+consent', () {
    for (final c in <String, (WebMatchSettings, bool)>{
      'default off': (WebMatchSettings.off, true),
      'enabled, no endpoint': (const WebMatchSettings(enabled: true), true),
      'enabled, http endpoint':
          (const WebMatchSettings(enabled: true, endpoint: 'http://x.example/a'), true),
      'enabled, key in URL': (
        const WebMatchSettings(enabled: true, endpoint: 'https://x.example/a?key=ABC'),
        true
      ),
      'enabled, creds in URL': (
        const WebMatchSettings(enabled: true, endpoint: 'https://u:p@x.example/a'),
        true
      ),
      'configured but disabled': (
        const WebMatchSettings(enabled: false, endpoint: 'https://x.example/a'),
        true
      ),
      'configured, no consent': (
        const WebMatchSettings(enabled: true, endpoint: 'https://x.example/a'),
        false
      ),
    }.entries) {
      test(c.key, () async {
        var calls = 0;
        final o = await runWebMatch(
            settings: c.value.$1,
            imageBytes: img,
            consent: c.value.$2,
            backendValidated: true,
            post: (u, b) async {
              calls++;
              return _resp;
            });
        expect(calls, 0);
        expect(o.kind, WebMatchOutcomeKind.notSent);
        expect(o.result, isNull);
      });
    }
  });

  test('production gate is closed: fully configured + consent still sends nothing',
      () async {
    expect(kWebMatchBackendValidated, isFalse);
    var calls = 0;
    final o = await runWebMatch(
        settings: const WebMatchSettings(enabled: true, endpoint: 'https://x.example/a'),
        imageBytes: img,
        consent: true,
        post: (u, b) async {
          calls++;
          return _resp;
        });
    expect(calls, 0);
    expect(o.kind, WebMatchOutcomeKind.notSent);
    expect(o.message, contains('unavailable'));
  });

  test('enabled + https + consent sends once, to that endpoint only', () async {
    final seen = <Uri>[];
    Map<String, dynamic>? body;
    final o = await runWebMatch(
        settings: const WebMatchSettings(enabled: true, endpoint: 'https://x.example/a'),
        imageBytes: img,
        consent: true,
        backendValidated: true,
        clock: () => DateTime.utc(2026, 11, 29, 6),
        post: (u, b) async {
          seen.add(u);
          body = b;
          return _resp;
        });
    expect(seen, [Uri.parse('https://x.example/a')]);
    expect(body!['image'], base64Encode(img));
    expect(body!.keys, containsAll(['image', 'feature']));
    expect(o.kind, WebMatchOutcomeKind.ok);
    final r = o.result!;
    expect(r.bestGuessLabels, ['steel bottle']);
    expect(r.entities.map((e) => e.label), ['Water bottle']); // empty dropped
    expect(r.pages.length, 1); // non-http page dropped
    expect(r.fullMatchCount, 1);
    expect(r.similarImageCount, 2);
  });

  test('failure never triggers a second call or other path', () async {
    var calls = 0;
    for (final fail in <Future<Map<String, dynamic>?> Function()>[
      () async => throw Exception('net'),
      () async => null,
      () async => {'responses': [{'error': {'code': 7}}]},
      () async => {'nope': 1},
    ]) {
      final o = await runWebMatch(
          settings: const WebMatchSettings(enabled: true, endpoint: 'https://x.example/a'),
          imageBytes: img,
          consent: true,
          backendValidated: true,
          post: (u, b) {
            calls++;
            return fail();
          });
      expect(o.kind, WebMatchOutcomeKind.failed);
      expect(o.result, isNull);
    }
    expect(calls, 4); // exactly one attempt per run, no retry/fallback
  });

  test('empty response is not reported as evidence either way', () async {
    final o = await runWebMatch(
        settings: const WebMatchSettings(enabled: true, endpoint: 'https://x.example/a'),
        imageBytes: img,
        consent: true,
        backendValidated: true,
        post: (u, b) async => {
              'responses': [
                {'webDetection': {}}
              ]
            });
    expect(o.kind, WebMatchOutcomeKind.ok);
    expect(o.message, contains('not evidence'));
  });

  test('settings default to off and persist', () async {
    SharedPreferences.setMockInitialValues({});
    expect((await WebMatchSettings.load()).enabled, isFalse);
    await const WebMatchSettings(enabled: true, endpoint: ' https://x.example/a ').save();
    final s = await WebMatchSettings.load();
    expect(s.enabled, isTrue);
    expect(s.endpointUri, Uri.parse('https://x.example/a'));
  });

  group('panel', () {
    Future<void> pump(WidgetTester t, Widget w) async {
      for (final f in {
        'JetBrainsMono': 'assets/fonts/JetBrainsMono.ttf',
        'NotoSansJP': 'assets/fonts/NotoSansJP-Regular.ttf',
        'Roboto': 'assets/fonts/JetBrainsMono.ttf',
      }.entries) {
        await (FontLoader(f.key)..addFont(rootBundle.load(f.value))).load();
      }
      t.view.physicalSize = const Size(358 * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          theme: hackerTheme(), home: Scaffold(body: SingleChildScrollView(child: w))));
      await t.pump();
    }

    testWidgets('default: off, no send button, golden', (t) async {
      var calls = 0;
      await pump(
          t,
          WebMatchPanel(
              imageBytes: Uint8List.fromList(img),
              initial: WebMatchSettings.off,
              post: (u, b) async {
                calls++;
                return _resp;
              }));
      expect(find.textContaining('Off. This optional mode sends no photo'), findsOneWidget);
      expect(find.textContaining('SEND THIS PHOTO'), findsNothing);
      expect(calls, 0);
      await expectLater(find.byType(WebMatchPanel),
          matchesGoldenFile('goldens/web_match_off.png'));
    });

    testWidgets('enabled without endpoint: not configured, no send button',
        (t) async {
      await pump(
          t,
          WebMatchPanel(
              imageBytes: Uint8List.fromList(img),
              initial: const WebMatchSettings(enabled: true)));
      expect(find.textContaining('no valid https backend'), findsOneWidget);
      expect(find.textContaining('SEND THIS PHOTO'), findsNothing);
      await expectLater(find.byType(WebMatchPanel),
          matchesGoldenFile('goldens/web_match_not_configured.png'));
    });

    testWidgets('production gate closed: configured panel has no send button',
        (t) async {
      var calls = 0;
      await pump(
          t,
          WebMatchPanel(
              imageBytes: Uint8List.fromList(img),
              initial: const WebMatchSettings(
                  enabled: true, endpoint: 'https://x.example/a'),
              post: (u, b) async {
                calls++;
                return _resp;
              }));
      expect(find.textContaining('Sending is unavailable in this build'), findsOneWidget);
      expect(find.textContaining('SEND THIS PHOTO'), findsNothing);
      expect(calls, 0);
      await expectLater(find.byType(WebMatchPanel),
          matchesGoldenFile('goldens/web_match_gate_closed.png'));
    });

    testWidgets('configured: cancel in dialog sends nothing; OK sends once',
        (t) async {
      var calls = 0;
      await pump(
          t,
          WebMatchPanel(
              imageBytes: Uint8List.fromList(img),
              initial: const WebMatchSettings(
                  enabled: true, endpoint: 'https://x.example/a'),
              clock: () => DateTime.utc(2026, 11, 29, 6),
              backendValidated: true,
              post: (u, b) async {
                calls++;
                return _resp;
              }));
      await t.tap(find.textContaining('SEND THIS PHOTO'));
      await t.pumpAndSettle();
      expect(find.text('Send this photo?'), findsOneWidget);
      await t.tap(find.text('CANCEL'));
      await t.pumpAndSettle();
      expect(calls, 0);
      await t.tap(find.textContaining('SEND THIS PHOTO'));
      await t.pumpAndSettle();
      await t.tap(find.text('SEND'));
      await t.pumpAndSettle();
      expect(calls, 1);
      expect(find.textContaining('steel bottle'), findsOneWidget);
      await expectLater(find.byType(WebMatchPanel),
          matchesGoldenFile('goldens/web_match_result.png'));
    });
  });
}
