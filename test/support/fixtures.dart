import 'dart:io';

/// Local-only test fixtures (user photos, verified model artifact, reference
/// embeddings) are never committed. Their directory is configurable:
///   WORKBENCH_FIXTURES=/path/to/dir flutter test
/// Default: /downloads (where the development environment stages them).
///
/// Tests that need a fixture must pass [skipIfMissing] as their `skip:`
/// argument. A missing fixture then shows up as SKIPPED with the missing path
/// in the run output. It must never return early and count as passed.
final String fixturesDir =
    Platform.environment['WORKBENCH_FIXTURES'] ?? '/downloads';

String fixturePath(String relative) => '$fixturesDir/$relative';

/// Returns a skip reason when [relative] is absent, otherwise null.
String? skipIfMissing(String relative) {
  final p = fixturePath(relative);
  final present = FileSystemEntity.typeSync(p) != FileSystemEntityType.notFound;
  return present ? null : 'MISSING FIXTURE (not validated): $p';
}
