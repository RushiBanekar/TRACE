import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/ui/forensics_screen.dart';
import 'package:workbench/ui/theme.dart';

/// Screenshot-only test: renders the scan panel with a synthetic picture and
/// synthetic boxes. No real photo, no network, no source.
Future<Uint8List> syntheticPhoto() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const size = Size(600, 800);
  canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF223344));
  for (var i = 0; i < 6; i++) {
    canvas.drawRect(Rect.fromLTWH(60, 120.0 + i * 90, 480, 40),
        Paint()..color = const Color(0xFF8899AA));
  }
  final pic = recorder.endRecording();
  final img = await pic.toImage(600, 800);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('scan panel screenshot', (t) async {
    final bytes = (await t.runAsync(syntheticPhoto))!;
    await t.pumpWidget(MaterialApp(
      theme: hackerTheme(),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: ScanPanel(
            bytes: bytes,
            busy: false,
            boxes: const [
              Rect.fromLTWH(60, 120, 480, 40),
              Rect.fromLTWH(60, 300, 480, 40),
              Rect.fromLTWH(60, 480, 480, 40),
            ],
            imageSize: const Size(600, 800),
            enhanced: false,
            note: 'enhanced copy re-read: grayscale, contrast and sharpen',
            onEnhance: _noop,
            onToggle: _noop,
          ),
        ),
      ),
    ));
    await t.runAsync(() async {
      final el = t.element(find.byType(ScanPanel));
      await precacheImage(MemoryImage(bytes), el);
    });
    await t.pump(const Duration(milliseconds: 400));
    await expectLater(
        find.byType(ScanPanel), matchesGoldenFile('goldens/new_scan_panel.png'));
  });
}

void _noop() {}
