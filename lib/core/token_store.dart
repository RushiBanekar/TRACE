import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the user's Apify API token lives on the phone. The token is only
/// ever read when an Apify call is about to be made (switch ON).
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

/// Android Keystore-backed storage via flutter_secure_storage.
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? s, this.key = 'apify_api_token'])
      : _s = s ?? const FlutterSecureStorage();
  final String key;
  final FlutterSecureStorage _s;

  @override
  Future<String?> read() async {
    try {
      final v = await _s.read(key: key);
      return (v == null || v.trim().isEmpty) ? null : v.trim();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String token) => _s.write(key: key, value: token.trim());

  @override
  Future<void> clear() => _s.delete(key: key);
}

class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this._v]);
  String? _v;
  @override
  Future<String?> read() async => _v;
  @override
  Future<void> write(String token) async => _v = token.trim();
  @override
  Future<void> clear() async => _v = null;
}
