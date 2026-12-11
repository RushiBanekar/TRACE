import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Safety checks for every URL the dossier fetches. Page content, redirects
/// and cross-links are UNTRUSTED data: a profile can point anywhere, so a
/// fetch must never reach localhost, a private network, a link-local address,
/// or carry credentials in the URL.
typedef HostResolver = Future<List<InternetAddress>> Function(String host);

class BlockedUrl implements Exception {
  BlockedUrl(this.reason);
  final String reason;
  @override
  String toString() => 'BlockedUrl($reason)';
}

class UrlGuard {
  UrlGuard({this.resolver, this.resolveDns = true});

  /// Test hook: replaces real DNS lookups.
  final HostResolver? resolver;

  /// When false, hostnames are not resolved (tests). Literal IPs are always checked.
  final bool resolveDns;

  /// Shape rules that need no network.
  static String? shapeProblem(Uri u) {
    if (u.scheme != 'http' && u.scheme != 'https') return 'only http and https links are fetched';
    if (u.host.isEmpty) return 'no host';
    if (u.userInfo.isNotEmpty) return 'URL contains credentials';
    if (u.hasPort && u.port != 80 && u.port != 443) return 'non-standard port';
    final h = u.host.toLowerCase();
    if (h == 'localhost' ||
        h.endsWith('.localhost') ||
        h.endsWith('.local') ||
        h.endsWith('.internal') ||
        h.endsWith('.lan') ||
        h.endsWith('.home.arpa') ||
        !h.contains('.') && InternetAddress.tryParse(h) == null) {
      return 'local or internal host name';
    }
    return null;
  }

  static bool isPrivate(InternetAddress a) {
    if (a.isLoopback || a.isLinkLocal || a.isMulticast) return true;
    final b = a.rawAddress;
    if (a.type == InternetAddressType.IPv4) {
      return b[0] == 0 ||
          b[0] == 10 ||
          b[0] >= 224 ||
          (b[0] == 100 && b[1] >= 64 && b[1] <= 127) ||
          (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
          (b[0] == 192 && b[1] == 168) ||
          (b[0] == 192 && b[1] == 0 && b[2] == 0) ||
          (b[0] == 198 && (b[1] == 18 || b[1] == 19));
    }
    // IPv6: unspecified, unique-local fc00::/7, link-local fe80::/10, mapped IPv4.
    if (b.every((x) => x == 0)) return true;
    if ((b[0] & 0xfe) == 0xfc) return true;
    if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return true;
    final mapped = b.sublist(0, 10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff;
    if (mapped) return isPrivate(InternetAddress.fromRawAddress(b.sublist(12)));
    return false;
  }

  /// Null when the URL is fine to fetch, otherwise the reason it is refused.
  Future<String?> check(Uri u) async {
    final p = shapeProblem(u);
    if (p != null) return p;
    final lit = InternetAddress.tryParse(u.host);
    if (lit != null) return isPrivate(lit) ? 'private or local address' : null;
    if (!resolveDns && resolver == null) return null;
    try {
      final addrs = await (resolver ?? ((h) => InternetAddress.lookup(h)))(u.host)
          .timeout(const Duration(seconds: 6));
      if (addrs.any(isPrivate)) return 'host resolves to a private or local address';
    } catch (_) {
      // Unresolvable host: the request itself will fail and be reported as uncertain.
    }
    return null;
  }
}

extension UrlGuardConnect on UrlGuard {
  /// Resolves [host] ONCE and refuses if any address is private. The caller
  /// must connect to the returned address, never re-resolve the name, so the
  /// check and the connection cannot disagree (DNS rebinding).
  Future<InternetAddress> resolveSafe(String host) async {
    final lit = InternetAddress.tryParse(host);
    final addrs = lit != null
        ? [lit]
        : await (resolver ?? ((h) => InternetAddress.lookup(h))).call(host).timeout(const Duration(seconds: 8));
    if (addrs.isEmpty) throw BlockedUrl('host did not resolve');
    if (addrs.any(UrlGuard.isPrivate)) throw BlockedUrl('host resolves to a private or local address');
    return addrs.first;
  }
}

/// Every address of [host], all checked, ordered so IPv4 and IPv6 alternate
/// (IPv6 first only if the resolver listed it first). One DNS answer only.
extension UrlGuardAll on UrlGuard {
  Future<List<InternetAddress>> resolveAllSafe(String host) async {
    final lit = InternetAddress.tryParse(host);
    final addrs = lit != null
        ? [lit]
        : await (resolver ?? ((h) => InternetAddress.lookup(h))).call(host).timeout(const Duration(seconds: 8));
    if (addrs.isEmpty) throw BlockedUrl('host did not resolve');
    if (addrs.any(UrlGuard.isPrivate)) throw BlockedUrl('host resolves to a private or local address');
    final v4 = addrs.where((a) => a.type == InternetAddressType.IPv4).toList();
    final v6 = addrs.where((a) => a.type != InternetAddressType.IPv4).toList();
    final firstIs6 = addrs.first.type != InternetAddressType.IPv4;
    final out = <InternetAddress>[];
    var i4 = 0, i6 = 0, take6 = firstIs6;
    while (i4 < v4.length || i6 < v6.length) {
      if ((take6 && i6 < v6.length) || i4 >= v4.length) {
        out.add(v6[i6++]);
      } else {
        out.add(v4[i4++]);
      }
      take6 = !take6;
    }
    return out;
  }
}

/// Opens the socket for one request: shape check, single DNS resolution,
/// private-address check of EVERY returned address, then a connection to one
/// of those exact addresses (never a second lookup). If an address does not
/// connect within [perAddressTimeout], the next already-checked address is
/// tried, so a dead IPv6 route falls back to IPv4. TLS verifies the
/// certificate against the original host name.
Future<ConnectionTask<Socket>> guardedConnect(UrlGuard guard, Uri uri,
    {Duration perAddressTimeout = const Duration(seconds: 4)}) async {
  final why = UrlGuard.shapeProblem(uri);
  if (why != null) throw BlockedUrl(why);
  final ips = await guard.resolveAllSafe(uri.host);
  final port = uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80);
  var cancelled = false;
  ConnectionTask<Socket>? current;
  Future<Socket> attempt() async {
    Object? last;
    for (final ip in ips) {
      if (cancelled) break;
      try {
        final pinned = InternetAddress.fromRawAddress(ip.rawAddress);
        final t = await Socket.startConnect(pinned, port);
        current = t;
        final sock = await t.socket.timeout(perAddressTimeout, onTimeout: () {
          t.cancel();
          throw TimeoutException('connect');
        });
        if (uri.scheme != 'https') return sock;
        return await SecureSocket.secure(sock, host: uri.host);
      } on HandshakeException {
        rethrow; // a certificate problem is not an address problem
      } catch (e) {
        last = e;
      }
    }
    throw last ?? const SocketException('no address connected');
  }

  return ConnectionTask.fromSocket(attempt(), () {
    cancelled = true;
    current?.cancel();
  });
}

/// An HTTP client whose every connection goes through [guardedConnect]
/// (direct only, no proxy), so redirects and cross-host fetches cannot reach
/// private networks even if DNS answers change between check and connect.
http.Client createGuardedClient(UrlGuard guard) {
  final hc = HttpClient()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionFactory = (Uri uri, String? proxyHost, int? proxyPort) => guardedConnect(guard, uri);
  return IOClient(hc);
}

class GuardedResponse {
  GuardedResponse(this.response, this.finalUrl);
  final http.StreamedResponse response;
  final Uri finalUrl;
}

/// Sends [req] and follows up to [maxRedirects] redirects by hand, checking
/// every hop with [guard]. Throws [BlockedUrl] on an unsafe hop.
Future<GuardedResponse> guardedSend(
  http.Client client,
  http.Request req,
  UrlGuard guard, {
  Duration timeout = const Duration(seconds: 12),
  int maxRedirects = 5,
}) async {
  var url = req.url;
  for (var hop = 0; hop <= maxRedirects; hop++) {
    final why = await guard.check(url);
    if (why != null) throw BlockedUrl(why);
    final r = http.Request('GET', url)..followRedirects = false;
    r.headers.addAll(req.headers);
    final resp = await client.send(r).timeout(timeout);
    final loc = resp.headers['location'];
    if (const {301, 302, 303, 307, 308}.contains(resp.statusCode) && loc != null) {
      await resp.stream.drain<void>();
      final next = Uri.tryParse(loc);
      if (next == null) throw BlockedUrl('bad redirect target');
      url = url.resolveUri(next);
      continue;
    }
    return GuardedResponse(resp, url);
  }
  throw BlockedUrl('too many redirects');
}
