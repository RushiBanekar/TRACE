import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:workbench/core/instagram_source.dart';

/// Answers each request from a table keyed by path substring.
class _Fake extends http.BaseClient {
  _Fake(this.routes);
  final List<(String, http.Response Function())> routes;
  final List<String> seen = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    seen.add('${request.url}');
    for (final (needle, make) in routes) {
      if (request.url.toString().contains(needle)) {
        final r = make();
        return http.StreamedResponse(
          Stream.value(utf8.encode(r.body)),
          r.statusCode,
          headers: r.headers,
          request: request,
        );
      }
    }
    return http.StreamedResponse(Stream.value(<int>[]), 599, request: request);
  }
}

class _Throwing extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw http.ClientException('no network');
  }
}

void main() {
  test('a logged-out client gets loginRequired with every refusal recorded',
      () async {
    final client = _Fake([
      ('web_profile_info', () => http.Response('<html>not found</html>', 404)),
      ('usernameinfo',
          () => http.Response('{"message":"fail","status_code":403}', 403)),
      (
        'instagram.com/demo',
        () => http.Response('', 302, headers: {
              'location':
                  'https://www.instagram.com/accounts/login/?next=%2Fdemo%2F',
            })
      ),
    ]);
    final snap = await InstagramPublicProbe(client: client)
        .lookup('https://www.instagram.com/demo/?hl=en');

    expect(snap.handle, 'demo');
    expect(snap.state, IgState.loginRequired);
    expect(snap.checks.length, 3);
    expect(snap.checks.first.status, 404);
    expect(snap.checks.any((c) => c.result.contains('login page')), isTrue);
    expect(snap.followers, isNull);
    expect(IgSnapshot.lockedCapabilities, contains('followers list'));
    expect(snap.note, contains('login'));
  });

  test('profile JSON, when a source does answer, is parsed into fields',
      () async {
    final payload = jsonEncode({
      'data': {
        'user': {
          'full_name': 'Demo Account',
          'biography': 'synthetic profile for tests',
          'edge_followed_by': {'count': 1234},
          'edge_follow': {'count': 56},
          'edge_owner_to_timeline_media': {'count': 78},
        }
      }
    });
    final client = _Fake([
      ('web_profile_info', () => http.Response(payload, 200)),
    ]);
    final snap =
        await InstagramPublicProbe(client: client).lookup('@demo_account');

    expect(snap.handle, 'demo_account');
    expect(snap.state, IgState.profileData);
    expect(snap.displayName, 'Demo Account');
    expect(snap.bio, 'synthetic profile for tests');
    expect(snap.followers, 1234);
    expect(snap.following, 56);
    expect(snap.posts, 78);
    expect(snap.profileUrl, 'https://www.instagram.com/demo_account/');
    // The other endpoints are not called once one answers.
    expect(client.seen.length, 1);
  });

  test('no endpoint answering at all is a network error, not a verdict',
      () async {
    final snap =
        await InstagramPublicProbe(client: _Throwing()).lookup('demo');
    expect(snap.state, IgState.networkError);
    expect(snap.checks.every((c) => c.result == 'network error'), isTrue);
    expect(snap.followers, isNull);
  });

  test('the account route makes no request and says it is off', () async {
    final snap = await InstagramAccountRoute().lookup('demo');
    expect(snap.state, IgState.accountRouteOff);
    expect(snap.note, contains('never signed in'));
    expect(snap.checks, isEmpty);
  });

  test('handles are normalized from URLs, @names and plain names', () {
    expect(normalizeIgHandle('  @Demo.One  '), 'Demo.One');
    expect(normalizeIgHandle('https://www.instagram.com/demo_one/'), 'demo_one');
    expect(normalizeIgHandle('instagram.com/demo_one?hl=en'), 'demo_one');
    expect(normalizeIgHandle('demo_one'), 'demo_one');
  });
}
