import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/main.dart';
import 'package:workbench/ui/decoder_screen.dart';
import 'package:workbench/ui/theme.dart';

/// Pumps a widget at Oppo-class phone size with the bundled Roboto Mono
/// font actually loaded, so goldens show real text, not Ahem blocks.
Future<void> _pumpAtPhoneSize(WidgetTester tester, Widget child) async {
  final jetBrains = FontLoader('JetBrainsMono')
    ..addFont(rootBundle.load('assets/fonts/JetBrainsMono.ttf'));
  await jetBrains.load();

  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: hackerTheme(),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('dashboard renders the hacker theme', (tester) async {
    await _pumpAtPhoneSize(tester, const WorkbenchApp());
    await expectLater(
      find.byType(WorkbenchApp),
      matchesGoldenFile('goldens/dashboard.png'),
    );
  });

  testWidgets('decoder shows a decoded result', (tester) async {
    await _pumpAtPhoneSize(tester, const DecoderScreen());
    await tester.enterText(find.byType(TextField), 'aGVsbG8gd29ybGQ=');
    await tester.tap(find.text('[ RUN ]'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(DecoderScreen),
      matchesGoldenFile('goldens/decoder_result.png'),
    );
  });
}
