// Dev only: flutter test tool/profile_live_test.dart (needs network)
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/profile_fields.dart';
import 'package:workbench/core/username_search.dart';

void main() {
  test('live profile pages', () async {
    final cat = SiteCatalog.parse(File('assets/username/sites.json').readAsStringSync());
    for (final u in ['https://github.com/sherlock-project', 'https://gitlab.com/gitlab-org', 'https://bsky.app/profile/bsky.app']) {
      final f = await fetchProfileFields(u);
      print('== $u\n${f.note}');
      f.fields.forEach((k, v) => print('  $k: ${v.length > 100 ? v.substring(0, 100) : v}'));
      final s = suggestFromLinks(f.links, cat.rules);
      print('  links ${f.links.length}, suggestions: ${s.map((x) => "${x.rule.name}:${x.username}").take(6).toList()}');
      print('  wayback: ${await waybackClosest(u)}');
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
