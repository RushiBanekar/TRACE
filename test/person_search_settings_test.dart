import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workbench/core/person_search_settings.dart';

void main() {
  test('Apify switch defaults to off and persists', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await PersonSearchSettings.loadApify(), isFalse);
    await PersonSearchSettings.saveApify(true);
    expect(await PersonSearchSettings.loadApify(), isTrue);
    await PersonSearchSettings.saveApify(false);
    expect(await PersonSearchSettings.loadApify(), isFalse);
  });
}
