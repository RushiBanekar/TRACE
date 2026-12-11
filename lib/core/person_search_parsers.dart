import 'person_search.dart';

/// Pure parsers from provider JSON rows to [PersonCandidate].
///
/// STATUS: written against the output shapes each Apify actor page documents
/// (read 2026-11-30). No live run has been made, so none of these is a
/// tested integration. No network access and no token handling here.
///
/// Contract with [PersonSearch]: a non-empty response from which not one
/// row is recognised is an ACCESS problem ("unrecognised response"), never
/// "found nothing". An empty list is a real "found none".
class ParseOutcome {
  ParseOutcome(this.rows, this.problem);
  final List<PersonCandidate> rows;
  final String? problem;

  ProviderResult toResult() => problem != null
      ? ProviderResult.noAccess(problem!)
      : ProviderResult.rows(rows);
}

String? _s(Object? v) {
  if (v is String && v.trim().isNotEmpty) return v.trim();
  return null;
}

/// Photo values seen live are either a URL string or a map holding one.
String? _img(Object? v) {
  if (v is Map) {
    for (final k in ['uri', 'url', 'linkedinUrl', 'src']) {
      final x = _s(v[k]);
      if (x != null) return x;
    }
    return null;
  }
  return _s(v);
}

ParseOutcome _run(
  Object? json,
  PersonCandidate? Function(Map<String, dynamic>) one,
) {
  if (json is! List) return ParseOutcome([], 'response is not a list');
  if (json.isEmpty) return ParseOutcome([], null);
  final rows = <PersonCandidate>[];
  for (final r in json) {
    if (r is Map<String, dynamic>) {
      final c = one(r);
      if (c != null) rows.add(c);
    }
  }
  return rows.isEmpty
      ? ParseOutcome([], 'unrecognised response (${json.length} row(s), none usable)')
      : ParseOutcome(rows, null);
}

/// data-slayer/instagram-search-users. Basic tier has no bio; the enriched
/// tier adds biography, counts, links, location.
ParseOutcome parseInstagramSearchUsers(Object? json,
    {String source = 'apify:data-slayer/instagram-search-users'}) {
  return _run(json, (r) {
    final u = _s(r['username']);
    if (u == null) return null;
    final extra = <String>[
      if (r['is_private'] == true) 'private account (details not read)',
      if (r['is_verified'] == true) 'verified',
      if (r['follower_count'] is num) '${r['follower_count']} followers',
      if (_s(r['category']) != null) _s(r['category'])!,
      if (r['location_data'] is Map && _s((r['location_data'] as Map)['city_name']) != null)
        _s((r['location_data'] as Map)['city_name'])!,
      if (_s(r['external_url']) != null) _s(r['external_url'])!,
    ];
    return PersonCandidate(
      platform: Platform.instagram,
      username: u,
      displayName: _s(r['full_name']),
      profileUrl: 'https://www.instagram.com/$u/',
      photoUrl: _s(r['profile_pic_url']),
      bio: _s(r['biography']),
      extraText: extra,
      sourceName: source,
    );
  });
}

/// data-slayer/facebook-search-people. Documented fields: profile_id, url,
/// name, is_verified, profile_picture.uri. No bio is documented, so bio stays
/// null and shows as missing.
ParseOutcome parseFacebookSearchPeople(Object? json,
    {String source = 'apify:data-slayer/facebook-search-people'}) {
  return _run(json, (r) {
    final id = _s(r['profile_id']);
    final url = _s(r['url']);
    final name = _s(r['name']);
    if (id == null && url == null) return null;
    final pic = r['profile_picture'];
    return PersonCandidate(
      platform: Platform.facebook,
      username: id ?? url!,
      displayName: name,
      profileUrl: url,
      photoUrl: _img(pic),
      extraText: [if (r['is_verified'] == true) 'verified'],
      sourceName: source,
    );
  });
}

/// xquik/x-user-search-scraper. Documented profile row: username, name,
/// description (bio), followers, verified. No photo field is documented.
/// Rows of suggestionType "user" without a description are still accepted.
ParseOutcome parseXUserSearch(Object? json,
    {String source = 'apify:xquik/x-user-search-scraper'}) {
  return _run(json, (r) {
    final u = _s(r['username']);
    if (u == null) return null;
    return PersonCandidate(
      platform: Platform.x,
      username: u,
      displayName: _s(r['name']),
      profileUrl: 'https://x.com/$u',
      photoUrl: _img(r['profilePicture']),
      bio: _s(r['description']) ?? _s(r['profile_bio']),
      extraText: [
        if (r['verified'] == true) 'verified',
        if (r['followers'] is num) '${r['followers']} followers',
      ],
      sourceName: source,
    );
  });
}

/// harvestapi/linkedin-profile-search-by-name. Documented: publicIdentifier,
/// linkedinUrl, firstName, lastName, headline, about, photo, location
/// (object with linkedinText).
ParseOutcome parseLinkedinSearchByName(Object? json,
    {String source = 'apify:harvestapi/linkedin-profile-search-by-name'}) {
  return _run(json, (r) {
    final slug = _s(r['publicIdentifier']);
    final url = _s(r['linkedinUrl']);
    if (slug == null && url == null) return null;
    final name = _s(r['name']) ??
        [_s(r['firstName']), _s(r['lastName'])].whereType<String>().join(' ');
    final loc = r['location'];
    return PersonCandidate(
      platform: Platform.linkedin,
      username: slug ?? url!,
      displayName: name.isEmpty ? null : name,
      profileUrl: url,
      photoUrl: _img(r['photo']),
      bio: _s(r['about']),
      extraText: [
        if (_s(r['headline']) != null) _s(r['headline'])!,
        if (_s(r['position']) != null) _s(r['position'])!,
        if (loc is Map && _s(loc['linkedinText']) != null)
          _s(loc['linkedinText'])!,
      ],
      sourceName: source,
    );
  });
}
