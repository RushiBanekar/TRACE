import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/username_search.dart';
import 'decoder_screen.dart';
import 'dossier_hub_screen.dart';
import 'forensics_screen.dart';
import 'theme.dart';

/// Home: header plus the three working modules.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const _Header(),
            const SizedBox(height: 16),
            _Module(
              glyph: '[/]',
              name: 'DECODER',
              desc: 'Base64, hex, morse, caesar, chain decode',
              status: 'READY',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DecoderScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _Module(
              glyph: '<*>',
              name: 'FORENSICS',
              desc: 'Magic bytes, strings, bit planes, LSB, image metadata',
              status: 'READY',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ForensicsScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _Module(
              glyph: '[?]',
              name: 'DOSSIER',
              desc: 'Name, email and username lookup, saved reports',
              status: 'BETA',
              onTap: () async {
                final nav = Navigator.of(context);
                final catalog = SiteCatalog.parse(await rootBundle
                    .loadString('assets/username/sites.json'));
                nav.push(MaterialPageRoute(
                    builder: (_) => DossierHubScreen(catalog: catalog)));
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return const HudPanel(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(width: 64, height: 64, child: RadarMark()),
              SizedBox(width: 14),
              Text(
                'TRACE',
                key: Key('app-title'),
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  color: HackerColors.primary,
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 8,
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(
            '// SCAN. LOCATE. TRACE.',
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              color: HackerColors.accent,
              fontSize: 11,
              letterSpacing: 3,
            ),
          ),
        ],
      ),
    );
  }
}

/// The TRACE radar logo, drawn as vectors (same geometry as the launcher icon).
class RadarMark extends StatelessWidget {
  const RadarMark({super.key});

  @override
  Widget build(BuildContext context) =>
      const RepaintBoundary(child: CustomPaint(painter: _RadarPainter()));
}

class _RadarPainter extends CustomPainter {
  const _RadarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / 2 / 185;
    final c = size.center(Offset.zero);
    Paint stroke(Color col, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * k).clamp(1.2, 99)
      ..color = col;
    const dim = HackerColors.border;
    canvas.drawCircle(c, 170 * k, stroke(HackerColors.primary, 6));
    canvas.drawCircle(c, 115 * k, stroke(dim, 5));
    canvas.drawCircle(c, 60 * k, stroke(dim, 5));
    canvas.drawLine(c - Offset(185 * k, 0), c + Offset(185 * k, 0), stroke(dim, 4));
    canvas.drawLine(c - Offset(0, 185 * k), c + Offset(0, 185 * k), stroke(dim, 4));
    final rect = Rect.fromCircle(center: c, radius: 170 * k);
    double rad(double d) => d * 3.14159265 / 180;
    for (final (a0, col) in [
      (-70.0, const Color(0xFF145C62)),
      (-45.0, const Color(0xFF1C8C8A)),
      (-28.0, HackerColors.primary),
    ]) {
      canvas.drawArc(rect, rad(a0), rad(-20 - a0), true, Paint()..color = col);
    }
    final fill = Paint();
    canvas.drawCircle(c + Offset(80 * k, -95 * k), 16 * k, fill..color = HackerColors.accent);
    canvas.drawCircle(c, 9 * k, fill..color = HackerColors.primary);
  }

  @override
  bool shouldRepaint(_RadarPainter old) => false;
}

class _Module extends StatelessWidget {
  const _Module({
    required this.glyph,
    required this.name,
    required this.desc,
    required this.status,
    required this.onTap,
  });

  final String glyph;
  final String name;
  final String desc;
  final String status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HudPanel(
      title: name,
      trailing: status,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
      child: Row(
        children: [
          Text(
            glyph,
            style: const TextStyle(
              fontFamily: 'JetBrainsMono',
              color: HackerColors.accent,
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              desc,
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                color: HackerColors.text,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
