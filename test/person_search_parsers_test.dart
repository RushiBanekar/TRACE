import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/person_search.dart';
import 'package:workbench/core/person_search_parsers.dart';

// Fixtures below are the SAMPLE rows printed on each actor's Apify page
// (read 2026-11-30), not live output. They test parsing only.
void main() {
  test('instagram enriched sample: bio, photo, extras', () {
    final o = parseInstagramSearchUsers([
      {
        'username': 'sarahfitcoach',
        'full_name': 'Sarah M.',
        'profile_pic_url': 'https://scontent.cdninstagram.com/v/x',
        'biography': 'Helping busy moms',
        'follower_count': 34200,
        'is_private': false,
        'location_data': {'city_name': 'Austin, Texas'},
      }
    ]);
    final c = o.rows.single;
    expect(c.platform, Platform.instagram);
    expect(c.bio, 'Helping busy moms');
    expect(c.photoUrl, isNotNull);
    expect(c.extraText, contains('34200 followers'));
    expect(c.missingFields, isEmpty);
  });

  test('instagram basic tier: no bio shown as missing', () {
    final c = parseInstagramSearchUsers([
      {'username': 'a', 'profile_pic_url': 'u', 'is_private': true}
    ]).rows.single;
    expect(c.missingFields, ['bio']);
    expect(c.extraText, contains('private account (details not read)'));
  });

  test('facebook sample: photo yes, bio missing', () {
    final c = parseFacebookSearchPeople([
      {
        'type': 'search_profile',
        'profile_id': 'pfbid0X',
        'url': 'https://www.facebook.com/people/Sarah-Thompson/pfbid0X/',
        'name': 'Sarah Thompson',
        'is_verified': true,
        'profile_picture': {'uri': 'https://fbcdn/x.jpg', 'width': 120},
      }
    ]).rows.single;
    expect(c.photoUrl, 'https://fbcdn/x.jpg');
    expect(c.missingFields, ['bio']);
  });

  test('x sample: bio yes, photo missing', () {
    final c = parseXUserSearch([
      {'username': 'sample_user', 'name': 'Sample User',
       'description': 'Sample bio', 'followers': 2500}
    ]).rows.single;
    expect(c.bio, 'Sample bio');
    expect(c.missingFields, ['photo']);
  });

  test('linkedin sample: photo, about, headline, location', () {
    final c = parseLinkedinSearchByName([
      {
        'publicIdentifier': 'towhid-rahman',
        'linkedinUrl': 'https://www.linkedin.com/in/towhid-rahman',
        'firstName': 'Towhid', 'lastName': 'Rahman, PharmD',
        'headline': 'Pharmacology', 'about': 'I find myself',
        'photo': 'https://media.licdn.com/x',
        'location': {'linkedinText': 'Los Angeles, California, United States'},
      }
    ]).rows.single;
    expect(c.displayName, 'Towhid Rahman, PharmD');
    expect(c.extraText, ['Pharmacology', 'Los Angeles, California, United States']);
    expect(c.missingFields, isEmpty);
  });

  test('empty list is a real "found none", not an access problem', () {
    final r = parseXUserSearch(<dynamic>[]).toResult();
    expect(r.accessProblem, isNull);
    expect(r.candidates, isEmpty);
  });

  test('unrecognised or non-list responses are access problems', () {
    for (final f in [parseInstagramSearchUsers, parseFacebookSearchPeople,
        parseXUserSearch, parseLinkedinSearchByName]) {
      expect(f([{'error': 'rate limited'}]).toResult().accessProblem, isNotNull);
      expect(f({'error': 'x'}).toResult().accessProblem, isNotNull);
      expect(f(null).toResult().accessProblem, isNotNull);
    }
  });

  test('one bad row does not drop the good ones', () {
    final o = parseXUserSearch([
      {'junk': 1},
      {'username': 'ok'}
    ]);
    expect(o.rows.length, 1);
    expect(o.problem, isNull);
  });
}
