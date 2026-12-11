import 'package:shared_preferences/shared_preferences.dart';

/// Place research from GPS coordinates found in a file's metadata.
///
/// Rules baked in:
/// - GPS in metadata is a FILE FACT - the UI must not present it as proof
///   of where the photo was taken (tags can be edited or stale).
/// - Reverse geocoding follows the Nominatim usage policy (verified
///   2026-11-28, https://operations.osmfoundation.org/policies/nominatim/):
///   absolute max 1 request/second enforced app-wide across taps, results
///   cached persistently, attribution shown in the UI, no bulk use, and the
///   endpoint is a RUNTIME setting so the provider can be switched without
///   an app update (OSMF requires that capability).
/// - Landmarks are CANDIDATES with distance and source, never "verified
///   location".
class PlaceReport {
  PlaceReport({required this.lat, required this.lon});

  final double lat;
  final double lon;

  /// Reverse-geocoded address text, when the service returned one.
  String? address;

  /// Landmark candidates: (title, distance in meters, wikipedia url).
  List<(String, int, String)> landmarks = [];

  /// True when the address came from the local cache, not a fresh request.
  bool fromCache = false;

  static const attribution = 'Address data (c) OpenStreetMap contributors, ODbL';
}

/// Runtime geocoding configuration. The endpoint is a persisted setting so
/// the service can be switched at any time without an app update (an OSMF
/// Nominatim-policy requirement). Default is the public Nominatim host.
class PlaceConfig {
  static const defaultEndpoint = 'nominatim.openstreetmap.org';
  static const _key = 'place_reverse_geocode_endpoint';

  static String _endpoint = defaultEndpoint;

  static String get endpoint => _endpoint;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _endpoint = p.getString(_key) ?? defaultEndpoint;
  }

  static Future<void> setEndpoint(String host) async {
    _endpoint = host;
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, host);
  }
}

/// Session+persistent cache and app-wide throttle for geocode calls.
class _GeoCache {
  static final Map<String, String> _mem = {};
  static DateTime _lastCall = DateTime.fromMillisecondsSinceEpoch(0);
  static const _minGap = Duration(milliseconds: 1100); // < 1 req/s, policy max

  static String _keyFor(double lat, double lon) =>
      'geo_${lat.toStringAsFixed(4)}_${lon.toStringAsFixed(4)}';

  static Future<String?> read(double lat, double lon) async {
    final k = _keyFor(lat, lon);
    if (_mem.containsKey(k)) return _mem[k];
    final p = await SharedPreferences.getInstance();
    final v = p.getString(k);
    if (v != null) _mem[k] = v;
    return v;
  }

  static Future<void> write(double lat, double lon, String address) async {
    final k = _keyFor(lat, lon);
    _mem[k] = address;
    final p = await SharedPreferences.getInstance();
    await p.setString(k, address);
  }

  /// Waits out the policy gap since the last geocode request, then stamps.
  static Future<void> throttle() async {
    final wait = _minGap - DateTime.now().difference(_lastCall);
    if (wait > Duration.zero) await Future.delayed(wait);
    _lastCall = DateTime.now();
  }

  /// Test hook.
  static void resetForTest() {
    _mem.clear();
    _lastCall = DateTime.fromMillisecondsSinceEpoch(0);
  }
}

Future<PlaceReport> researchPlace(
  double lat,
  double lon, {
  required Future<Map<String, dynamic>?> Function(Uri) getJson,
  String? endpoint,
}) async {
  final report = PlaceReport(lat: lat, lon: lon);

  // Reverse geocode: persistent cache first (Nominatim policy), one
  // throttled request per miss.
  final cached = await _GeoCache.read(lat, lon);
  if (cached != null) {
    report.address = cached;
    report.fromCache = true;
  } else {
    try {
      await _GeoCache.throttle();
      final geo = await getJson(Uri.https(
          endpoint ?? PlaceConfig.endpoint, '/reverse', {
        'lat': lat.toStringAsFixed(6),
        'lon': lon.toStringAsFixed(6),
        'format': 'jsonv2',
        'zoom': '16',
      }));
      final name = geo?['display_name'];
      if (name is String && name.isNotEmpty) {
        report.address = name;
        await _GeoCache.write(lat, lon, name);
      }
    } catch (_) {
      // address stays null - shown as unavailable, not guessed
    }
  }

  try {
    final wiki = await getJson(Uri.https('en.wikipedia.org', '/w/api.php', {
      'action': 'query',
      'list': 'geosearch',
      'gscoord': '${lat.toStringAsFixed(6)}|${lon.toStringAsFixed(6)}',
      'gsradius': '1000',
      'gslimit': '5',
      'format': 'json',
    }));
    final list = ((wiki?['query'] as Map?)?['geosearch'] as List?) ?? const [];
    for (final e in list) {
      final m = (e as Map).cast<String, dynamic>();
      final title = m['title']?.toString() ?? '';
      final dist = (m['dist'] as num?)?.round() ?? -1;
      final pageId = m['pageid'];
      if (title.isEmpty || pageId == null) continue;
      report.landmarks.add((
        title,
        dist,
        'https://en.wikipedia.org/?curid=$pageId',
      ));
    }
  } catch (_) {
    // landmarks stay empty
  }
  return report;
}

/// Exposed for tests only.
void resetGeoCacheForTest() => _GeoCache.resetForTest();
