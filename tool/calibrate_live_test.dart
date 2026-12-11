// Live calibration (dev only, needs network). Uses the rule sets' own published
// test usernames, which can be individuals' public handles: before any further
// run replace known_accounts.json with organisation/sample accounts only.
//   python3 tool/gen_username_sites.py --known-out tool/known_accounts.json (file is git-ignored)
//   flutter test tool/calibrate_live_test.dart
// For every shipped rule: known-existing account vs a made-up username.
// Writes /tmp/calibration.json. NOT run in CI. Results depend on the network
// of the machine running it (a datacenter IP is blocked more than a phone).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/username_search.dart';

void main() {
  test('calibrate', () async {
    final cat = SiteCatalog.parse(File('assets/username/sites.json').readAsStringSync());
    final known = jsonDecode(File('tool/known_accounts.json').readAsStringSync()) as Map<String, dynamic>;
    final eng = UsernameSearch(concurrency: 1, timeout: const Duration(seconds: 10));
    final out = <Map<String, dynamic>>[];
    final fake = 'zq${DateTime.now().millisecondsSinceEpoch % 100000}xkvw';
    final all = cat.rules.where((r) => known.containsKey('${r.source}|${r.name}')).toList();
    final a0 = int.parse(Platform.environment['START'] ?? '0');
    final a1 = int.parse(Platform.environment['END'] ?? '100000');
    final rules = all.sublist(a0, a1 > all.length ? all.length : a1);
    final byRule = {for (final r in rules) r: known['${r.source}|${r.name}'] as String};
    final jobs = <Future<void>>[];
    var i = 0;
    Future<void> worker() async {
      while (true) {
        final idx = i++;
        if (idx >= rules.length) return;
        final r = rules[idx];
        final k = byRule[r]!;
        final a = (await eng.run(k, [r])).first;
        // Stop immediately on a block/challenge: no second request to that site.
        final b = a.state == MatchState.uncertain && RegExp('blocked|rate').hasMatch(a.reason)
            ? a
            : (await eng.run(fake, [r])).first;
        out.add({'n': r.name, 's': r.source, 't': r.type, 'known': a.state.name, 'kc': a.confidence?.name,
          'kr': a.reason, 'fake': b.state.name, 'fr': b.reason});
      }
    }
    for (var w = 0; w < 16; w++) { jobs.add(worker()); }
    await Future.wait(jobs);
    File('/tmp/calibration_${a0}.json').writeAsStringSync(jsonEncode(out));
  }, timeout: const Timeout(Duration(minutes: 25)));
}
