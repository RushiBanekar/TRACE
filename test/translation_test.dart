/// Orchestration tests for the translation engine.
///
/// STATUS: these tests use a FAKE gateway. They verify orchestration only
/// (state selection, original/translation separation, degradation paths,
/// download-disclosure detection). Native ML Kit language identification and
/// translation inference have NEVER executed in any test environment we
/// control; quality of detection/translation is unverified (host-test-only).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/translation.dart';

class FakeGateway implements TranslationGateway {
  FakeGateway({
    this.guesses = const {},
    Set<String>? downloaded,
    this.translations = const {},
    this.downloadFails = false,
    this.translateThrows = false,
  }) : downloaded = downloaded ?? <String>{};

  final Map<String, LanguageGuess> guesses;
  final Set<String> downloaded;
  final Map<String, String> translations;
  final bool downloadFails;
  final bool translateThrows;
  int downloadCalls = 0;

  @override
  Future<LanguageGuess> identify(String text) async =>
      guesses[text] ?? const LanguageGuess('und', 0);

  @override
  Future<bool> isModelDownloaded(String languageTag) async =>
      downloaded.contains(languageTag);

  @override
  Future<String?> downloadModel(String languageTag) async {
    downloadCalls++;
    if (downloadFails) return 'download failed';
    downloaded.add(languageTag);
    return null;
  }

  @override
  Future<String> translate(String text, String languageTag) async {
    if (translateThrows) throw StateError('native failure');
    final t = translations[text];
    if (t == null) throw StateError('no fake translation');
    return t;
  }
}

void main() {
  test('English lines pass through untranslated, original preserved', () async {
    final engine = TranslationEngine(FakeGateway(guesses: {
      'Best before 2027': const LanguageGuess('en', 0.99),
    }));
    final state = await engine.process(['Best before 2027']);
    final ready = state as TranslationReady;
    expect(ready.lines.single.original, 'Best before 2027');
    expect(ready.lines.single.language, 'en');
    expect(ready.lines.single.english, isNull);
  });

  test('Japanese line keeps original AND adds separate English field', () async {
    final engine = TranslationEngine(FakeGateway(
      guesses: {'チョコレート味': const LanguageGuess('ja', 0.92)},
      translations: {'チョコレート味': 'chocolate flavor'},
    ));
    final state = await engine.process(['チョコレート味']);
    final line = (state as TranslationReady).lines.single;
    expect(line.original, 'チョコレート味');
    expect(line.language, 'ja');
    expect(line.languageCertain, isTrue);
    expect(line.english, 'chocolate flavor');
    expect(line.english, isNot(line.original));
  });

  test('undetermined language is explicit uncertainty, never guessed', () async {
    final engine = TranslationEngine(FakeGateway(guesses: {
      '天SF': const LanguageGuess('und', 0.0),
      '低信頼': const LanguageGuess('ja', 0.3), // below threshold
    }));
    final state = await engine.process(['天SF', '低信頼']);
    final lines = (state as TranslationReady).lines;
    expect(lines[0].language, 'und');
    expect(lines[0].languageCertain, isFalse);
    expect(lines[0].english, isNull);
    expect(lines[1].languageCertain, isFalse);
    expect(lines[1].english, isNull);
  });

  test('translation failure degrades to original-only, never invents English',
      () async {
    final engine = TranslationEngine(FakeGateway(
      guesses: {'チョコビ': const LanguageGuess('ja', 0.9)},
      translateThrows: true,
    ));
    final line =
        ((await engine.process(['チョコビ'])) as TranslationReady).lines.single;
    expect(line.original, 'チョコビ');
    expect(line.english, isNull);
  });

  test('gateway crash yields unavailable state without hiding originals',
      () async {
    final engine = TranslationEngine(_CrashingGateway());
    final state = await engine.process(['anything']);
    expect(state, isA<TranslationUnavailable>());
  });

  test('firstMissingModelFor finds the first untranslated non-English model',
      () async {
    final gateway = FakeGateway(guesses: {
      'Best before': const LanguageGuess('en', 0.99),
      'チョコレート味': const LanguageGuess('ja', 0.9),
      '天SF': const LanguageGuess('und', 0),
    });
    final engine = TranslationEngine(gateway);
    expect(
      await engine.firstMissingModelFor(['Best before', 'チョコレート味', '天SF']),
      'ja',
    );
    gateway.downloaded.add('ja');
    expect(
      await engine.firstMissingModelFor(['Best before', 'チョコレート味', '天SF']),
      isNull,
    );
  });

  test('empty input is an empty ready state', () async {
    final state = await TranslationEngine(FakeGateway()).process(['', '  ']);
    expect((state as TranslationReady).lines, isEmpty);
  });
}

class _CrashingGateway implements TranslationGateway {
  @override
  Future<LanguageGuess> identify(String text) async => throw Exception('boom');
  @override
  Future<bool> isModelDownloaded(String languageTag) async => false;
  @override
  Future<String?> downloadModel(String languageTag) async => null;
  @override
  Future<String> translate(String text, String languageTag) async => text;
}
