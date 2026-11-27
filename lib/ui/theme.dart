import 'package:flutter/material.dart';

/// Console theme from Rushi's design reference: near-black green-gray,
/// phosphor green accents, JetBrains Mono.
class HackerColors {
  static const bg = Color(0xFF111413);
  static const surface = Color(0xFF1A1F1C);
  static const border = Color(0xFF3A4A45);
  static const primary = Color(0xFF00FF66);
  static const dim = Color(0xFF1E7A34);
  static const label = Color(0xFF00E55B);
  static const text = Color(0xFFE1E3E1);
  static const muted = Color(0xFF8AA396);
  static const danger = Color(0xFFFFB4AB);
}

ThemeData hackerTheme() {
  const family = 'JetBrainsMono';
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
    textTheme: base.textTheme.apply(fontFamily: family).copyWith(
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

/// A bordered module card with a title, subtitle and trailing chevron.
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
      child: Material(
        color: HackerColors.surface,
        shape: const RoundedRectangleBorder(
          side: BorderSide(color: HackerColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono',
                          color: HackerColors.primary,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      status,
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono',
                        color: HackerColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: HackerColors.text,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
