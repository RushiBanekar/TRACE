import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:workbench/core/apify_provider.dart';
import 'package:workbench/core/person_search.dart';

// Fake HTTP only. This proves request shape and error mapping, not that the
// live service behaves this way.
void main() {
  ApifyProvider make(MockClient c, {String? token = 'tok-secret'}) =>
      ApifyProvider(tokenSupplier: () async => token, client: c);

  test('request shape: URL, bearer header, spend cap, per-actor input', () async {
    final seen = <http.Request>[];
    final p = make(MockClient((r) async {
      seen.add(r);
      return http.Response('[]', 201);
    }));
    await PersonSearch([p]).run('Ann Lee', limit: 7); // capped to 5
    expect(seen.length, 4);
    final byPath = {for (final r in seen) r.url.pathSegments[2]: r};
    final ig = byPath['data-slayer~instagram-search-users']!;
    expect(ig.url.host, 'api.apify.com');
    expect(ig.url.pathSegments.last, 'run-sync-get-dataset-items');
    expect(ig.url.queryParameters['maxTotalChargeUsd'], '0.05');
    expect(ig.headers['Authorization'], 'Bearer tok-secret');
    expect(jsonDecode(ig.body),
        {'query': 'Ann Lee', 'mode': 'enriched', 'maxItems': 5});
    expect(jsonDecode(byPath['xquik~x-user-search-scraper']!.body),
        {'searchTerms': ['Ann Lee'], 'maxItems': 5});
    expect(jsonDecode(byPath['harvestapi~linkedin-profile-search-by-name']!.body),
        {'firstName': 'Ann', 'lastName': 'Lee', 'maxPages': 1, 'profileScraperMode': 'Short'});
    expect(jsonDecode(byPath['data-slayer~facebook-search-people']!.body),
        {'query': 'Ann Lee', 'maxItems': 5});
    expect(ig.url.queryParameters.containsKey('token'), isFalse);
    expect(ig.url.queryParameters['maxItems'], '5');
  });

  test('no token: no network call, every platform not accessible', () async {
    var calls = 0;
    final p = make(MockClient((r) async {
      calls++;
      return http.Response('[]', 201);
    }), token: null);
    final r = await PersonSearch([p]).run('Ann Lee');
    expect(calls, 0);
    for (final o in r.outcomes.values) {
      expect(o.state, SourceState.notAccessible);
    }
  });

  test('error statuses map to access problems, never "not found"', () async {
    for (final code in [401, 402, 403, 408, 429, 500]) {
      final p = make(MockClient((r) async => http.Response('{"error":{}}', code)));
      final r = await p.search(Platform.x, 'A B');
      expect(r.accessProblem, contains('$code'), reason: '$code');
    }
  });

  test('empty 201 array is a real "found none"', () async {
    final p = make(MockClient((r) async => http.Response('[]', 201)));
    final r = await PersonSearch([p]).run('A B');
    expect(r.outcomes[Platform.x]!.state, SourceState.notFound);
  });

  test('sample rows flow through to candidates', () async {
    final p = make(MockClient((r) async => http.Response(
        jsonEncode([
          {'username': 'sample_user', 'name': 'Sample', 'description': 'bio'}
        ]),
        201)));
    final r = await p.search(Platform.x, 'A B');
    expect(r.candidates.single.bio, 'bio');
  });

  test('non-JSON body and network failure are access problems and leak no token',
      () async {
    final a = await make(MockClient((r) async => http.Response('<html>', 201)))
        .search(Platform.x, 'A B');
    expect(a.accessProblem, isNotNull);
    final b = await make(MockClient((r) async => throw Exception('tok-secret')))
        .search(Platform.x, 'A B');
    expect(b.accessProblem, isNot(contains('tok-secret')));
  });

  test('repeat of the same name and platform reuses the answer (no 2nd charge)',
      () async {
    var calls = 0;
    final p = make(MockClient((r) async {
      calls++;
      return http.Response('[]', 201);
    }));
    await p.search(Platform.x, 'Ann Lee');
    await p.search(Platform.x, ' ann lee ');
    expect(calls, 1);
  });

  test('failed answers are not cached and stay retryable', () async {
    var calls = 0;
    final p = make(MockClient((r) async {
      calls++;
      return http.Response('no', 429);
    }));
    await p.search(Platform.x, 'Ann Lee');
    await p.search(Platform.x, 'Ann Lee');
    expect(calls, 2);
  });
}
