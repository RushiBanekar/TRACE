/// Instagram public-source probe, plus the gate for any account-based route.
///
/// Measured on 11 Dec 2026 from a plain HTTP client, no cookies and no
/// account, asking for a public profile:
///   GET /api/v1/users/web_profile_info/?username=<h>       -> 404
///   GET https://i.instagram.com/api/v1/users/<h>/usernameinfo/ -> 403
///   GET https://www.instagram.com/<h>/                      -> 302 to
///                                                              /accounts/login/
/// The same requests with a mobile browser user agent also land on the login
/// page, and instagram.com/robots.txt forbids automated collection without
/// written permission. So a logged-out client gets no profile data at all.
///
/// This module therefore reports what each public endpoint actually returned
/// and names the capabilities that stay locked, instead of inventing a
/// profile. If a network somewhere does serve profile JSON, the parser below
/// reads it. Nothing here signs in to anything, and nothing here retries a
/// refusal.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

enum IgState {
  /// The public endpoints answered with profile data.
  profileData,

  /// Every public endpoint refused; Instagram wants a login.
  loginRequired,

  /// Network failure, nothing established.
  networkError,

  /// The account route is switched off, so no request was made.
  accountRouteOff,
}

/// One endpoint attempt and what came back. Kept so the app can show evidence
/// rather than a shrug.
class IgCheck {
  const IgCheck(this.endpoint, this.result, {this.status, this.ok = false});
  final String endpoint;
  final String result;
  final int? status;
  final bool ok;
}

class IgSnapshot {
  IgSnapshot({
    required this.handle,
    required this.state,
    this.displayName,
    this.bio,
    this.profileUrl,
    this.followers,
    this.following,
    this.posts,
    this.checks = const [],
    this.note,
  });

  final String handle;
  final IgState state;
  final String? displayName;
  final String? bio;
  final String? profileUrl;
  final int? followers;
  final int? following;
  final int? posts;
  final List<IgCheck> checks;

  /// One line the UI shows under the state.
  final String? note;

  bool get hasProfileData => state == IgState.profileData;

  /// What Osintgram reads that needs a logged-in account. Listed even when
  /// the probe fails, so the screen says what is missing and why.
  static const lockedCapabilities = <String>[
    'followers list',
    'followings list',
    'emails and phone numbers found in follower bios',
    'geotagged addresses from photos',
    'captions, comments and hashtags',
    'posting times and post history',
    'profile and story photos at full size',
  ];

  /// Why those stay locked, in the user's terms.
  static const lockedReason =
      'Instagram serves a login page to every logged-out request, so a public '
      'read returns nothing. These lookups need a signed-in account, which '
      'Instagram treats as automated access and bans for.';
}

abstract class InstagramSource {
  String get name;
  Future<IgSnapshot> lookup(String handle);
}

String normalizeIgHandle(String raw) {
  var s = raw.trim();
  s = s.replaceAll(RegExp(r'^https?://'), '');
  s = s.replaceAll(RegExp(r'^(www\.|m\.)?instagram\.com/'), '');
  s = s.split(RegExp(r'[?#/]')).first;
  if (s.startsWith('@')) s = s.substring(1);
  return s.trim();
}

/// Asks the public endpoints and records each answer.
class InstagramPublicProbe implements InstagramSource {
  InstagramPublicProbe({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  @override
  String get name => 'instagram:public-probe';

  static const _appId = '936619743392459';
  static const _ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0 Safari/537.36';

  @override
  Future<IgSnapshot> lookup(String rawHandle) async {
    final handle = normalizeIgHandle(rawHandle);
    if (handle.isEmpty) {
      return IgSnapshot(
          handle: rawHandle,
          state: IgState.loginRequired,
          note: 'Enter a handle or a profile URL.');
    }
    final checks = <IgCheck>[];
    Map<String, dynamic>? user;

    // 1. The old web profile JSON endpoint.
    final r1 = await _get(Uri.https('www.instagram.com',
        '/api/v1/users/web_profile_info/', {'username': handle}));
    final u1 = _userFrom(r1);
    if (u1 != null) user = u1;
    checks.add(IgCheck(
      'web_profile_info',
      r1 == null ? 'network error' : 'HTTP ${r1.statusCode}',
      status: r1?.statusCode,
      ok: u1 != null,
    ));

    // 2. The app API on i.instagram.com.
    if (user == null) {
      final r2 = await _get(Uri.https(
          'i.instagram.com', '/api/v1/users/$handle/usernameinfo/'));
      final u2 = _userFrom(r2);
      if (u2 != null) user = u2;
      checks.add(IgCheck(
        'i.instagram.com usernameinfo',
        r2 == null ? 'network error' : 'HTTP ${r2.statusCode}',
        status: r2?.statusCode,
        ok: u2 != null,
      ));
    }

    // 3. The profile page itself, redirects not followed so the login
    //    redirect is visible instead of hidden.
    if (user == null) {
      final r3 = await _get(Uri.https('www.instagram.com', '/$handle/'),
          follow: false);
      final loc = r3?.headers['location'] ?? '';
      final toLogin = r3 != null &&
          (r3.isRedirect || r3.statusCode == 302 || r3.statusCode == 301) &&
          loc.contains('accounts/login');
      checks.add(IgCheck(
        'profile page',
        r3 == null
            ? 'network error'
            : toLogin
                ? 'HTTP ${r3.statusCode} to the login page'
                : 'HTTP ${r3.statusCode}',
        status: r3?.statusCode,
        ok: false,
      ));
    }

    if (user != null) {
      final followedBy = user['edge_followed_by'];
      final follows = user['edge_follow'];
      final media = user['edge_owner_to_timeline_media'];
      return IgSnapshot(
        handle: handle,
        state: IgState.profileData,
        displayName: (user['full_name'] as String?)?.trim().isEmpty ?? true
            ? null
            : (user['full_name'] as String).trim(),
        bio: (user['biography'] as String?)?.trim().isEmpty ?? true
            ? null
            : (user['biography'] as String).trim(),
        profileUrl: 'https://www.instagram.com/$handle/',
        followers: _count(followedBy),
        following: _count(follows),
        posts: _count(media),
        checks: checks,
        note: 'Read from a public endpoint that answered without a login.',
      );
    }

    final allNetwork = checks.every((c) => c.result == 'network error');
    return IgSnapshot(
      handle: handle,
      state: allNetwork ? IgState.networkError : IgState.loginRequired,
      profileUrl: 'https://www.instagram.com/$handle/',
      checks: checks,
      note: allNetwork
          ? 'No endpoint answered. Check the connection and run it again.'
          : 'Every public endpoint refused or wanted a login. This is what '
              'Instagram returns to any logged-out client, so the handle '
              'cannot be confirmed or filled in from here.',
    );
  }

  Future<http.Response?> _get(Uri url, {bool follow = true}) async {
    try {
      final req = http.Request('GET', url)
        ..followRedirects = follow
        ..headers.addAll({
          'user-agent': _ua,
          'accept-language': 'en-US,en;q=0.9',
          'x-ig-app-id': _appId,
        });
      final streamed =
          await _client.send(req).timeout(const Duration(seconds: 20));
      return await http.Response.fromStream(streamed);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _userFrom(http.Response? r) {
    if (r == null || r.statusCode != 200) return null;
    try {
      final body = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
      if (body is! Map) return null;
      final data = body['data'];
      if (data is Map && data['user'] is Map) {
        return Map<String, dynamic>.from(data['user'] as Map);
      }
      final u = body['user'];
      if (u is Map) return Map<String, dynamic>.from(u);
      return null;
    } catch (_) {
      return null;
    }
  }

  int? _count(Object? edge) {
    if (edge is Map && edge['count'] is num) {
      return (edge['count'] as num).toInt();
    }
    return null;
  }
}

/// The account route. Off unless the user turns it on, and even then this
/// class only reports that state: TRACE has never signed in to an Instagram
/// account, and will not until he decides that it may.
class InstagramAccountRoute implements InstagramSource {
  InstagramAccountRoute({this.enabled = false, this.account});
  final bool enabled;

  /// Label of the account that would be used, if one is ever chosen.
  final String? account;

  @override
  String get name => 'instagram:account-route';

  @override
  Future<IgSnapshot> lookup(String rawHandle) async {
    return IgSnapshot(
      handle: normalizeIgHandle(rawHandle),
      state: IgState.accountRouteOff,
      note: enabled
          ? 'An account route was switched on but is not built. Nothing was '
              'sent and no account was touched.'
          : 'TRACE has no Instagram account and has never signed in to one. '
              'Turning this on is your call, and it carries account risk.',
    );
  }
}
