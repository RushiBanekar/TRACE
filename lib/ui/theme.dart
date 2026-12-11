import 'package:flutter/material.dart';

/// Console theme from Rushi's design reference: near-black green-gray,
/// phosphor green accents, JetBrains Mono.
/// Bundled Japanese fallback for JetBrainsMono styles (OFL Noto Sans JP subset).
const kJpFallback = <String>['NotoSansJP'];

class HackerColors {
  // Navy HUD palette: deep navy panels, cyan data, orange frames.
  static const bg = Color(0xFF06111B);
  static const surface = Color(0xFF0B1C2B);
  static const border = Color(0xFF1B4558);
  static const primary = Color(0xFF2FF0DC);
  static const accent = Color(0xFFFF7A3D);
  static const dim = Color(0xFF1B8F86);
  static const label = Color(0xFF2FF0DC);
  static const text = Color(0xFFDCEBF0);
  static const muted = Color(0xFF7F9BA8);
  static const danger = Color(0xFFFFB4AB);
}

ThemeData hackerTheme() {
  const family = 'JetBrainsMono';
  const fallback = kJpFallback;
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: HackerColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: HackerColors.primary,
      onPrimary: Colors.black,
      surface: HackerColors.surface,
      onSurface: HackerColors.text,
      outline: HackerColors.border,
      error: HackerColors.danger,
    ),
    textTheme: base.textTheme.apply(fontFamily: family, fontFamilyFallback: fallback).copyWith(
          bodyMedium:
              const TextStyle(fontFamily: family, color: HackerColors.text),
        ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: HackerColors.surface,
      hintStyle: TextStyle(fontFamily: family, color: HackerColors.muted),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: HackerColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: HackerColors.primary, width: 1.5),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: HackerColors.primary,
        side: const BorderSide(color: HackerColors.accent),
        shape: const BeveledRectangleBorder(
            borderRadius: BorderRadius.only(
                topLeft: Radius.circular(8), bottomRight: Radius.circular(8))),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: HackerColors.accent,
        foregroundColor: Colors.black,
        shape: const BeveledRectangleBorder(
            borderRadius: BorderRadius.only(
                topLeft: Radius.circular(8), bottomRight: Radius.circular(8))),
      ),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: HackerColors.primary,
      unselectedLabelColor: HackerColors.muted,
      indicatorColor: HackerColors.accent,
    ),
    dividerTheme: const DividerThemeData(
      color: HackerColors.border,
      thickness: 1,
    ),
  );
}

/// Reusable section header, styled like a shell prompt.
class PromptHeader extends StatelessWidget {
  const PromptHeader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      '> $text',
      style: const TextStyle(
        fontFamily: 'JetBrainsMono',
        color: HackerColors.primary,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.5,
      ),
    );
  }
}

/// Framed panel: thin border, orange angular corner brackets, optional
/// title strip. Static paint only (no animation) so it stays cheap.
class HudPanel extends StatelessWidget {
  const HudPanel({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.onTap,
    this.padding = const EdgeInsets.all(12),
    this.accent = HackerColors.accent,
  });

  final Widget child;
  final String? title;
  final String? trailing;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    Widget body = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Row(children: [
              Container(width: 6, height: 6, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title!.toUpperCase(),
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: HackerColors.primary,
                    fontSize: 11,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing != null)
                Text(trailing!,
                    style: const TextStyle(
                        fontFamily: 'JetBrainsMono',
                        color: HackerColors.muted,
                        fontSize: 10,
                        letterSpacing: 1)),
            ]),
            const SizedBox(height: 8),
          ],
          child,
        ],
      ),
    );
    if (onTap != null) {
      body = InkWell(onTap: onTap, child: body);
    }
    return RepaintBoundary(
      child: CustomPaint(
        painter: _HudFramePainter(accent),
        child: Material(type: MaterialType.transparency, child: body),
      ),
    );
  }
}

class _HudFramePainter extends CustomPainter {
  _HudFramePainter(this.accent);
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    const cut = 12.0;
    final w = size.width, h = size.height;
    final outline = Path()
      ..moveTo(cut, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h - cut)
      ..lineTo(w - cut, h)
      ..lineTo(0, h)
      ..lineTo(0, cut)
      ..close();
    canvas.drawPath(outline, Paint()..color = HackerColors.surface);
    canvas.drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = HackerColors.border);
    final b = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = accent;
    const l = 18.0;
    canvas.drawPath(
        Path()
          ..moveTo(0, l + cut)
          ..lineTo(0, cut)
          ..lineTo(cut, 0)
          ..lineTo(cut + l, 0),
        b);
    canvas.drawPath(
        Path()
          ..moveTo(w, h - cut - l)
          ..lineTo(w, h - cut)
          ..lineTo(w - cut, h)
          ..lineTo(w - cut - l, h),
        b);
  }

  @override
  bool shouldRepaint(_HudFramePainter old) => old.accent != accent;
}

/// Module card used by screens that list sections.
class ModuleCard extends StatelessWidget {
  const ModuleCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.status,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final String status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: HudPanel(
        title: title,
        trailing: status,
        onTap: onTap,
        child: Text(
          subtitle,
          style: const TextStyle(
            fontFamily: 'JetBrainsMono',
            color: HackerColors.text,
            fontSize: 12.5,
            height: 1.45,
          ),
        ),
      ),
    );
  }
}
