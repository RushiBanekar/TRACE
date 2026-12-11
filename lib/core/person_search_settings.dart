import 'package:shared_preferences/shared_preferences.dart';

/// Persisted NAME SEARCH switches. The Apify switch defaults to OFF: with it
/// off a search uses every source except Apify; with it on, Apify is added.
class PersonSearchSettings {
  static const apifyKey = 'person_search_apify_enabled';

  static Future<bool> loadApify() async =>
      (await SharedPreferences.getInstance()).getBool(apifyKey) ?? false;

  static Future<void> saveApify(bool on) async =>
      (await SharedPreferences.getInstance()).setBool(apifyKey, on);
}
