/// ML Kit implementation of [TranslationGateway].
///
/// Package/model requirements (verified against Google's ML Kit docs,
/// 2026-11-28):
/// - google_mlkit_language_id: on-device language identification, bundled
///   variant (no runtime download; small size cost inside the APK).
/// - google_mlkit_translation: on-device translation between 50+ languages;
///   each language pair is an ON-DEMAND model download (~30 MB, one-time),
///   explicitly managed (downloadModelIfNeeded), Wi-Fi recommended.
/// Nothing leaves the device in either direction.
library;

import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import '../core/translation.dart';

class MlKitTranslationGateway implements TranslationGateway {
  MlKitTranslationGateway()
      : _identifier = LanguageIdentifier(confidenceThreshold: 0.0);

  final LanguageIdentifier _identifier;

  @override
  Future<LanguageGuess> identify(String text) async {
    final candidates = await _identifier.identifyPossibleLanguages(text);
    if (candidates.isEmpty) return const LanguageGuess('und', 0);
    final top = candidates.reduce((a, b) => a.confidence >= b.confidence ? a : b);
    return LanguageGuess(top.languageTag, top.confidence);
  }

  TranslateLanguage? _map(String tag) {
    for (final l in TranslateLanguage.values) {
      if (l.bcpCode == tag) return l;
    }
    return null;
  }

  final _manager = OnDeviceTranslatorModelManager();

  @override
  Future<bool> isModelDownloaded(String languageTag) async {
    final lang = _map(languageTag);
    if (lang == null) return false;
    return _manager.isModelDownloaded(lang.bcpCode);
  }

  @override
  Future<String?> downloadModel(String languageTag) async {
    final lang = _map(languageTag);
    if (lang == null) return 'no on-device translation model for "$languageTag"';
    final ok = await _manager.downloadModel(lang.bcpCode, isWifiRequired: true);
    return ok ? null : 'language model download failed; try again on Wi-Fi';
  }

  @override
  Future<String> translate(String text, String languageTag) async {
    final lang = _map(languageTag);
    if (lang == null) {
      throw StateError('unsupported language $languageTag');
    }
    final translator = OnDeviceTranslator(
        sourceLanguage: lang, targetLanguage: TranslateLanguage.english);
    try {
      return await translator.translateText(text);
    } finally {
      await translator.close();
    }
  }

  Future<void> dispose() => _identifier.close();
}
