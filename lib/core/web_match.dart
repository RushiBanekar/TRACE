/// Optional web visual matching (Google Cloud Vision Web Detection), OFF by
/// default.
///
/// Design rules (all enforced in [runWebMatch] and covered by tests):
/// - Fail closed. No network call happens unless the mode is enabled, an
///   https endpoint is configured, AND the caller passes explicit per-use
///   consent for sending this photo.
/// - No paid fallback. A failure returns a failed outcome; nothing else is
///   called. The free local path is untouched and stays the default.
/// - No cloud credential lives in this app. The app talks to the owner's own
///   HTTPS backend ("endpoint"), which holds the Google credential and calls
///   the Vision API. Google's docs say not to include API keys in client code
///   and to have a server add the credential:
///   https://docs.cloud.google.com/docs/authentication/api-keys-best-practices
///   That backend does NOT exist yet; this file is only the client side.
/// - Results are web references (entities, pages, similar images), shown as
///   leads with their source. They are not treated as an identity here.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Production gate. Stays false until an AUTHENTICATED backend integration is
/// actually implemented and validated. While false, no photo can be sent in
/// production, whatever the settings say: an arbitrary https endpoint plus a
/// switch is not a secure configuration. Tests flip it only through the
/// explicit [backendValidated] parameter with a fake transport.
const bool kWebMatchBackendValidated = false;

class WebMatchSettings {
  const WebMatchSettings({this.enabled = false, this.endpoint = ''});
  final bool enabled;
  final String endpoint;

  static const off = WebMatchSettings();

  /// Valid only for https URLs with a host (no cleartext, no credentials in
  /// the URL).
  Uri? get endpointUri {
    final u = Uri.tryParse(endpoint.trim());
    if (u == null || u.scheme != 'https' || u.host.isEmpty) return null;
    if (u.userInfo.isNotEmpty) return null;
    if (u.queryParameters.keys
        .any((k) => k.toLowerCase().contains('key') || k.toLowerCase() == 'token')) {
      return null; // never carry a credential in the URL
    }
    return u;
  }

  static const _kEnabled = 'webmatch.enabled';
  static const _kEndpoint = 'webmatch.endpoint';

  static Future<WebMatchSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return WebMatchSettings(
      enabled: p.getBool(_kEnabled) ?? false,
      endpoint: p.getString(_kEndpoint) ?? '',
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEnabled, enabled);
    await p.setString(_kEndpoint, endpoint.trim());
  }
}

enum WebMatchStatus { disabled, notConfigured, unavailable, needsConsent, ready }

WebMatchStatus webMatchStatus(WebMatchSettings s,
    {bool consent = false, bool backendValidated = kWebMatchBackendValidated}) {
  if (!s.enabled) return WebMatchStatus.disabled;
  if (s.endpointUri == null) return WebMatchStatus.notConfigured;
  if (!backendValidated) return WebMatchStatus.unavailable;
  return consent ? WebMatchStatus.ready : WebMatchStatus.needsConsent;
}

String webMatchStatusText(WebMatchStatus s) => switch (s) {
      WebMatchStatus.disabled =>
        'Off. This optional mode sends no photo. (Text, barcode and GPS research still runs only when you tap it, and the local features are separate.)',
      WebMatchStatus.notConfigured =>
        'On, but no valid https backend endpoint is set, so nothing can be sent. A backend that holds the Google credential must be set up first.',
      WebMatchStatus.unavailable =>
        'Future setup only. Sending is unavailable in this build: it needs an authenticated backend that has not been built or validated. No photo can be sent.',
      WebMatchStatus.needsConsent =>
        'Configured. Each photo needs your explicit OK before it is sent.',
      WebMatchStatus.ready => 'Ready to send this photo.',
    };

class WebMatchItem {
  const WebMatchItem(this.label, {this.url, this.score});
  final String label;
  final String? url;
  final double? score;
}

class WebMatchResult {
  const WebMatchResult({
    required this.entities,
    required this.bestGuessLabels,
    required this.pages,
    required this.similarImageCount,
    required this.fullMatchCount,
    required this.checkedAt,
  });
  final List<WebMatchItem> entities;
  final List<String> bestGuessLabels;
  final List<WebMatchItem> pages;
  final int similarImageCount;
  final int fullMatchCount;
  final DateTime checkedAt;

  bool get isEmpty =>
      entities.isEmpty && bestGuessLabels.isEmpty && pages.isEmpty;
}

enum WebMatchOutcomeKind { notSent, failed, ok }

class WebMatchOutcome {
  const WebMatchOutcome(this.kind, this.message, {this.result});
  final WebMatchOutcomeKind kind;
  final String message;
  final WebMatchResult? result;
}

/// POST of the photo to the owner's backend. Injected so tests can prove no
/// call happens when disabled. Returns the decoded JSON body or null.
typedef WebMatchPost = Future<Map<String, dynamic>?> Function(
    Uri endpoint, Map<String, dynamic> body);

/// Request body contract with the owner's backend: the backend forwards it to
/// Vision `images:annotate` with feature WEB_DETECTION and returns the Vision
/// response JSON unchanged.
Map<String, dynamic> webMatchRequestBody(List<int> imageBytes) => {
      'image': base64Encode(imageBytes),
      'feature': 'WEB_DETECTION',
    };

Future<WebMatchOutcome> runWebMatch({
  required WebMatchSettings settings,
  required List<int> imageBytes,
  required bool consent,
  required WebMatchPost post,
  DateTime Function()? clock,
  bool backendValidated = kWebMatchBackendValidated,
}) async {
  final status = webMatchStatus(settings,
      consent: consent, backendValidated: backendValidated);
  if (status != WebMatchStatus.ready) {
    return WebMatchOutcome(WebMatchOutcomeKind.notSent, webMatchStatusText(status));
  }
  try {
    final json = await post(settings.endpointUri!, webMatchRequestBody(imageBytes));
    if (json == null) {
      return const WebMatchOutcome(WebMatchOutcomeKind.failed,
          'The endpoint did not return a usable answer. Nothing else was tried.');
    }
    final r = parseWebDetection(json, clock: clock);
    if (r == null) {
      return const WebMatchOutcome(WebMatchOutcomeKind.failed,
          'The answer was not a Web Detection response. Nothing else was tried.');
    }
    return WebMatchOutcome(
        WebMatchOutcomeKind.ok,
        r.isEmpty
            ? 'No web references came back for this photo. That is not evidence either way.'
            : 'Web references came back. They are leads from the web, shown with their sources.',
        result: r);
  } catch (_) {
    return const WebMatchOutcome(WebMatchOutcomeKind.failed,
        'The request failed. Nothing else was tried and nothing was sent elsewhere.');
  }
}

/// Parses the documented Vision response shape:
/// responses[0].webDetection.{webEntities, bestGuessLabels,
/// pagesWithMatchingImages, fullMatchingImages, visuallySimilarImages}.
WebMatchResult? parseWebDetection(Map<String, dynamic> json,
    {DateTime Function()? clock}) {
  final responses = json['responses'];
  if (responses is! List || responses.isEmpty) return null;
  final first = responses.first;
  if (first is! Map) return null;
  if (first['error'] != null) return null;
  final wd = first['webDetection'];
  if (wd is! Map) return null;
  List<Map> list(String k) =>
      [for (final e in (wd[k] as List? ?? const [])) if (e is Map) e];
  return WebMatchResult(
    entities: [
      for (final e in list('webEntities'))
        if ((e['description'] ?? '').toString().trim().isNotEmpty)
          WebMatchItem(e['description'].toString().trim(),
              score: (e['score'] as num?)?.toDouble()),
    ],
    bestGuessLabels: [
      for (final e in list('bestGuessLabels'))
        if ((e['label'] ?? '').toString().trim().isNotEmpty)
          e['label'].toString().trim(),
    ],
    pages: [
      for (final e in list('pagesWithMatchingImages'))
        if ((e['url'] ?? '').toString().startsWith('http'))
          WebMatchItem((e['pageTitle'] ?? e['url']).toString(),
              url: e['url'].toString()),
    ],
    similarImageCount: list('visuallySimilarImages').length,
    fullMatchCount: list('fullMatchingImages').length,
    checkedAt: (clock ?? DateTime.now)().toUtc(),
  );
}
