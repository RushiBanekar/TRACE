import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The user's own public-ish context, used only on the phone to rank name
/// search leads. Nothing here is sent to any source.
class AboutMe {
  const AboutMe({
    this.names = const [],
    this.college = const [],
    this.city = const [],
    this.course = const [],
    this.interests = const [],
    this.handles = const [],
  });

  final List<String> names;
  final List<String> college;
  final List<String> city;
  final List<String> course;
  final List<String> interests;
  final List<String> handles;

  /// Starting values taken from what the user told his assistant; he edits
  /// them in the app.
  static const defaults = AboutMe(
    names: ['Rushi Banekar', 'Banekar Rushi Nilesh'],
    college: ['VIT Pune', 'Vishwakarma Institute of Technology', 'VIT'],
    city: ['Pune'],
    course: ['CSE', 'IoT', 'CSBT', 'B.Tech', 'TY'],
    interests: ['cybersecurity', 'ethical hacking', 'OSINT', 'AIoT', 'Kaggle'],
    handles: ['rushibanekar'],
  );

  Map<String, dynamic> toJson() => {
        'names': names,
        'college': college,
        'city': city,
        'course': course,
        'interests': interests,
        'handles': handles,
      };

  static List<String> _l(Object? v) =>
      v is List ? v.whereType<String>().map((e) => e.trim()).where((e) => e.isNotEmpty).toList() : const [];

  factory AboutMe.fromJson(Map<String, dynamic> j) => AboutMe(
        names: _l(j['names']),
        college: _l(j['college']),
        city: _l(j['city']),
        course: _l(j['course']),
        interests: _l(j['interests']),
        handles: _l(j['handles']),
      );

  static List<String> parseList(String s) => s
      .split(RegExp(r'[,\n]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
}

class AboutMeStore {
  static const key = 'about_me_json';

  static Future<AboutMe> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(key);
    if (raw == null) return AboutMe.defaults;
    try {
      final j = jsonDecode(raw);
      if (j is Map<String, dynamic>) return AboutMe.fromJson(j);
    } catch (_) {}
    return AboutMe.defaults;
  }

  static Future<void> save(AboutMe a) async =>
      (await SharedPreferences.getInstance()).setString(key, jsonEncode(a.toJson()));
}
