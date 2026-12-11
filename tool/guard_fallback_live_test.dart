// Live check: dead IPv6 first, real IPv4 second. Uses only example.com.
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:workbench/core/url_guard.dart';

Future<void> main() async {
  final real = (await InternetAddress.lookup('example.com', type: InternetAddressType.IPv4)).first;
  final g = UrlGuard(resolver: (h) async => [InternetAddress('192.0.2.1'), real]);
  final c = createGuardedClient(g);
  final sw = Stopwatch()..start();
  try {
    final r = await c.get(Uri.parse('https://example.com/')).timeout(const Duration(seconds: 20));
    print('fallback OK status=${r.statusCode} ms=${sw.elapsedMilliseconds}');
  } catch (e) { print('fallback FAIL $e ms=${sw.elapsedMilliseconds}'); }
  // wrong-host cert must still fail (pinned IP, TLS against name)
  final g2 = UrlGuard(resolver: (h) async => [real]);
  try { await createGuardedClient(g2).get(Uri.parse('https://www.wikipedia.org/')).timeout(const Duration(seconds: 15)); print('cert check FAIL: connected'); }
  catch (e) { print('cert/other refused: ${e.runtimeType}'); }
  // private blocked
  try { await createGuardedClient(UrlGuard(resolver: (h) async => [InternetAddress('10.0.0.5')])).get(Uri.parse('https://a.example.com/')); print('private FAIL'); }
  catch (e) { print('private refused: ${e.runtimeType}'); }
  exit(0);
}
