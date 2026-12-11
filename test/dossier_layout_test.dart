import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/closeness.dart';
import 'package:workbench/core/person_search.dart';
import 'package:workbench/core/reports.dart';
import 'package:workbench/ui/person_search_screen.dart';
import 'package:workbench/ui/theme.dart';

/// Synthetic profiles only: no live source, no real person, no network image.
class _Fx implements PersonSearchProvider {
  @override
  String get name => 'synthetic';
  @override
  Set<Platform> get platforms => {Platform.instagram};
  @override
  Future<ProviderResult> search(Platform p, String n, {int limit = 10}) async =>
      ProviderResult.rows([
        PersonCandidate(
          platform: p,
          username: 'demo_one',
          sourceName: 'synthetic',
          displayName: 'Demo One',
          bio: 'synthetic bio for layout only',
        ),
        PersonCandidate(
            platform: p, username: 'demo_two', sourceName: 'synthetic'),
      ]);
}

void main() {
  testWidgets('name results: photo slot, then details underneath', (t) async {
    await t.pumpWidget(MaterialApp(
        theme: hackerTheme(), home: PersonSearchScreen(providers: [_Fx()])));
    await t.enterText(find.byKey(const Key('name-field')), 'Demo Person');
    await t.tap(find.byKey(const Key('search-button')));
    await t.pumpAndSettle();

    expect(find.text('@demo_one'), findsOneWidget);
    expect(find.text('Demo One'), findsOneWidget);
    expect(find.text('synthetic bio for layout only'), findsOneWidget);
    // Both synthetic profiles carry no photo, so the card says so.
    expect(find.text('no photo on this profile'), findsNWidgets(2));
  });

  test('report text is laid out in labelled blocks', () {
    final report = PersonSearchReport('Demo Person', {
      Platform.instagram: PlatformOutcome(
          Platform.instagram,
          SourceState.checked,
          [
            PersonCandidate(
              platform: Platform.instagram,
              username: 'demo_one',
              sourceName: 'synthetic',
              displayName: 'Demo One',
              bio: 'synthetic bio for layout only',
              profileUrl: 'https://example.invalid/demo_one',
            ),
          ],
          const []),
      Platform.facebook: PlatformOutcome(
          Platform.facebook, SourceState.notAccessible, const [], const []),
      Platform.x: PlatformOutcome(
          Platform.x, SourceState.notAccessible, const [], const []),
      Platform.linkedin: PlatformOutcome(
          Platform.linkedin, SourceState.notAccessible, const [], const []),
    });
    final cand = report.outcomes[Platform.instagram]!.candidates.single;
    final text = buildNameReport(
        report, [Scored(cand, 7, const ['same city'])],
        paidOn: false, at: DateTime.utc(2026, 12, 10, 9));
    final lines = text.split('\n');
    expect(lines.first, 'DOSSIER REPORT: NAME SEARCH');
    expect(lines.any((l) => l.startsWith('INSTAGRAM: checked')), isTrue);
    expect(lines.any((l) => l.trim().startsWith('- @demo_one (Demo One)')),
        isTrue);
    expect(lines.any((l) => l.trim() == 'bio: synthetic bio for layout only'),
        isTrue);
    // No run-together: handle, name and score stay on the candidate line.
    expect(lines.any((l) => l.trim() == '- @demo_one (Demo One)  score 7'),
        isTrue);
    expect(lines.any((l) => l.trim() == 'why: same city'), isTrue);
  });
}
