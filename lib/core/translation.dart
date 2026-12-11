/// On-device translation orchestration (original + English, always separated).
///
/// Design rules (acceptance):
/// - The ORIGINAL OCR line is always shown and retained; the English
///   translation is an additional field, never a replacement.
/// - Language detection is honest: undetermined/low-confidence language is
///   an explicit state, never silently guessed.
/// - OCR carries no per-line confidence from the recognizer, so a standing
///   caveat is attached: translation is of OCR output and OCR errors carry
///   into the translation.
/// - Translation models are downloaded on demand by the platform (~30 MB per
///   language pair, one-time); the UI discloses this BEFORE any download.
/// - Nothing leaves the device: language-id and translation run on-device.
library;

/// One OCR line with its optional English translation.
class TranslatedLine {
  const TranslatedLine({
    required this.original,
    required this.language,
    required this.languageCertain,
    this.english,
  });

  /// The OCR line exactly as recognized.
  final String original;

  /// BCP-47-ish tag reported by on-device language identification
  /// ('ja', 'en', ...), or 'und' when the language could not be determined.
  final String language;

  /// False when the detector's confidence was below threshold or it returned
  /// 'und'; the UI must show the language as uncertain in that case.
  final bool languageCertain;

  /// On-device English translation, null when not translated (English
  /// original, uncertain language, or translation failed/unavailable).
  final String? english;
}

sealed class TranslationState {
  const TranslationState();
}

/// Lines processed; each entry keeps original and translation separate.
class TranslationReady extends TranslationState {
  const TranslationReady(this.lines);
  final List<TranslatedLine> lines;
}

/// Translation could not run at all (e.g. gateway failure); originals are
/// still available to the caller - this state never hides the OCR text.
class TranslationUnavailable extends TranslationState {
  const TranslationUnavailable(this.reason);
  final String reason;
}

/// Result of a per-line language identification.
class LanguageGuess {
  const LanguageGuess(this.tag, this.confidence);
  final String tag; // 'und' when undetermined
  final double confidence; // 0..1, detector-reported
}

/// Native gateway - implemented by ML Kit on device, faked in host tests.
/// Host tests exercise ORCHESTRATION ONLY through fakes; native inference
/// (language identification and translation quality) is not executed here.
abstract class TranslationGateway {
  /// Identify the language of [text]; returns 'und' tag when undetermined.
  Future<LanguageGuess> identify(String text);

  /// Whether the on-device translation model for [languageTag] is present.
  Future<bool> isModelDownloaded(String languageTag);

  /// Download the on-device model for [languageTag] (~30 MB, one-time).
  /// Returns null on success, or a user-presentable failure reason.
  Future<String?> downloadModel(String languageTag);

  /// Translate [text] from [languageTag] to English on-device.
  /// Throws on failure; caller degrades to original-only.
  Future<String> translate(String text, String languageTag);
}

/// Below this detector confidence the language is reported as uncertain.
const double kLanguageConfidenceThreshold = 0.5;

class TranslationEngine {
  const TranslationEngine(this._gateway);
  final TranslationGateway _gateway;

  /// Process OCR [lines] into per-line original+translation records.
  ///
  /// Never throws for content reasons; per-line failures degrade to
  /// original-only entries so the OCR text is never lost. Throws nothing on
  /// empty input (returns an empty ready state).
  Future<TranslationState> process(List<String> lines) async {
    try {
      final out = <TranslatedLine>[];
      for (final raw in lines) {
        final line = raw.trim();
        if (line.isEmpty) continue;
        out.add(await _processLine(line));
      }
      return TranslationReady(out);
    } catch (e) {
      return TranslationUnavailable(
          'on-device translation failed (${e.runtimeType}); original text is unchanged');
    }
  }

  Future<TranslatedLine> _processLine(String line) async {
    final guess = await _gateway.identify(line);
    if (guess.tag == 'und' || guess.confidence < kLanguageConfidenceThreshold) {
      return TranslatedLine(
        original: line,
        language: guess.tag,
        languageCertain: false,
      );
    }
    if (guess.tag == 'en') {
      return TranslatedLine(original: line, language: 'en', languageCertain: true);
    }
    try {
      final english = await _gateway.translate(line, guess.tag);
      return TranslatedLine(
        original: line,
        language: guess.tag,
        languageCertain: true,
        english: english,
      );
    } catch (_) {
      // Translation failed (e.g. model vanished mid-run): keep original,
      // mark untranslated. Never invent an English line.
      return TranslatedLine(original: line, language: guess.tag, languageCertain: true);
    }
  }

  /// Whether ANY line needs a translation model that is not yet on device.
  /// The UI uses this to show the download disclosure before translating.
  Future<String?> firstMissingModelFor(List<String> lines) async {
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final guess = await _gateway.identify(line);
      if (guess.tag == 'und' ||
          guess.tag == 'en' ||
          guess.confidence < kLanguageConfidenceThreshold) {
        continue;
      }
      if (!await _gateway.isModelDownloaded(guess.tag)) return guess.tag;
    }
    return null;
  }

  /// Download disclosure copy. Shown BEFORE any model download.
  static String downloadDisclosure(String languageTag) =>
      'First translation from $languageTag downloads an on-device language '
      'model (about 30 MB, once, Wi-Fi recommended). Translation then runs '
      'entirely on this phone - text is not sent anywhere.';
}
