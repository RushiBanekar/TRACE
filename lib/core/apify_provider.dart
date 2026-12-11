import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'person_search.dart';
import 'person_search_parsers.dart';

/// Apify-backed [PersonSearchProvider], written against Apify's documented
/// "run actor synchronously and get dataset items" endpoint (read 2026-11-30):
///   POST https://api.apify.com/v2/acts/{owner~actor}/run-sync-get-dataset-items
///   Authorization: Bearer <token>   (documented as the recommended method)
///   HTTP 201 + JSON array on success; 408 after 300 s; 401/403 bad token.
///
/// STATUS: UNTESTED against the live service. Tests use a fake HTTP client
/// only. Nothing here stores or logs the token: it is fetched per call from
/// [tokenSupplier] and only ever placed in the Authorization header.
///
/// Spend control: every call sends `maxTotalChargeUsd` (default [maxChargeUsd])
/// as a hard cap per run and `maxItems` in the actor input. A null token means
/// "not configured", which reports no access without any network call.
class ApifyActor {
  const ApifyActor(this.platform, this.actorId, this.buildInput, this.parse);
  final Platform platform;

  /// Apify path form: owner~name.
  final String actorId;
  final Map<String, dynamic> Function(String fullName, int limit) buildInput;
  final ParseOutcome Function(Object? json) parse;
}

final List<ApifyActor> apifyActors = [
  ApifyActor(
    Platform.instagram,
    'data-slayer~instagram-search-users',
    // "enriched" is the documented tier that adds biography; it is the
    // costlier tier per the actor page.
    (n, l) => {'query': n, 'mode': 'enriched', 'maxItems': l},
    (j) => parseInstagramSearchUsers(j),
  ),
  ApifyActor(
    Platform.facebook,
    'data-slayer~facebook-search-people',
    (n, l) => {'query': n, 'maxItems': l},
    (j) => parseFacebookSearchPeople(j),
  ),
  ApifyActor(
    Platform.x,
    'xquik~x-user-search-scraper',
    (n, l) => {'searchTerms': [n], 'maxItems': l},
    (j) => parseXUserSearch(j),
  ),
  ApifyActor(
    Platform.linkedin,
    'harvestapi~linkedin-profile-search-by-name',
    (n, l) {
      final parts = n.split(' ');
      return {
        'firstName': parts.first,
        'lastName': parts.length > 1 ? parts.sublist(1).join(' ') : '',
        'maxPages': 1,
        'profileScraperMode': 'Short',
      };
    },
    (j) => parseLinkedinSearchByName(j),
  ),
];

class ApifyProvider implements PersonSearchProvider {
  ApifyProvider({
    required this.tokenSupplier,
    http.Client? client,
    this.maxChargeUsd = 0.05,
    this.timeout = const Duration(seconds: 120),
    List<ApifyActor>? actors,
    this.maxItemsCap = 5,
  })  : _client = client ?? http.Client(),
        _actors = actors ?? apifyActors;

  final Future<String?> Function() tokenSupplier;
  final http.Client _client;
  final double maxChargeUsd;
  final Duration timeout;
  final List<ApifyActor> _actors;

  /// Credit saving: never ask Apify for more than this many rows per run,
  /// whatever the UI limit is.
  final int maxItemsCap;

  /// Credit saving: a repeat of the same name and platform in one app session
  /// reuses the earlier successful answer instead of paying again.
  final Map<String, ProviderResult> _cache = {};

  @override
  String get name => 'apify';

  @override
  Set<Platform> get platforms => {for (final a in _actors) a.platform};

  @override
  Future<ProviderResult> search(Platform platform, String fullName,
      {int limit = 10}) async {
    final actor = _actors.where((a) => a.platform == platform).firstOrNull;
    if (actor == null) return ProviderResult.noAccess('no actor for platform');
    final token = await tokenSupplier();
    if (token == null || token.isEmpty) {
      return ProviderResult.noAccess('no Apify token configured');
    }
    final n = limit < maxItemsCap ? limit : maxItemsCap;
    final key = '${platform.name}|${fullName.trim().toLowerCase()}|$n';
    final cached = _cache[key];
    if (cached != null) return cached;
    final uri = Uri.https(
      'api.apify.com',
      '/v2/acts/${actor.actorId}/run-sync-get-dataset-items',
      {
        'maxTotalChargeUsd': maxChargeUsd.toString(),
        'maxItems': n.toString(),
      },
    );
    final http.Response res;
    try {
      res = await _client
          .post(uri,
              headers: {
                'Authorization': 'Bearer $token',
                'Content-Type': 'application/json',
              },
              body: jsonEncode(actor.buildInput(fullName, n)))
          .timeout(timeout);
    } on TimeoutException {
      return ProviderResult.noAccess('request timed out');
    } catch (e) {
      // Never include the exception text: it can echo request details.
      return ProviderResult.noAccess('network error (${e.runtimeType})');
    }
    // Only the status code is reported, never the body or headers.
    if (res.statusCode != 200 && res.statusCode != 201) {
      return ProviderResult.noAccess(switch (res.statusCode) {
        401 || 403 => 'Apify rejected the token (HTTP ${res.statusCode})',
        402 => 'Apify reports a usage or plan limit (HTTP 402)',
        408 => 'actor run exceeded the 300 s synchronous limit (HTTP 408)',
        429 => 'Apify rate limit (HTTP 429)',
        _ => 'HTTP ${res.statusCode}',
      });
    }
    Object? json;
    try {
      json = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      return ProviderResult.noAccess('response was not JSON');
    }
    final result = actor.parse(json).toResult();
    // Only successful answers are cached; failures stay retryable.
    if (result.accessProblem == null) _cache[key] = result;
    return result;
  }
}
