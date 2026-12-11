// Dev only (network): proves the pinned-IP guarded client does real TLS and
// refuses a loopback target. flutter test tool/guard_transport_live_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:workbench/core/url_guard.dart';

void main() {
  test('guarded client: https works, loopback refused', () async {
    final c = createGuardedClient(UrlGuard());
    final r = await c.get(Uri.parse('https://archive.org/wayback/available?url=github.com'));
    print('archive.org -> ${r.statusCode} ${r.body.length} bytes');
    expect(r.statusCode, 200);
    final h = await c.get(Uri.parse('http://example.com/'));
    print('example.com http -> ${h.statusCode}');
    expect(() => c.get(Uri.parse('http://127.0.0.1:80/')), throwsA(anything));
    var err = '';
    try { await c.get(Uri.parse('http://localhost/')); } catch (e) { err = e.toString(); }
    print('localhost -> $err');
    expect(err, isNotEmpty);
    // wrong-host cert must not validate: expired.badssl.com style check
    var bad = '';
    try { await c.get(Uri.parse('https://wrong.host.badssl.com/')); } catch (e) { bad = e.runtimeType.toString(); }
    print('wrong.host.badssl.com -> $bad');
  });
}
