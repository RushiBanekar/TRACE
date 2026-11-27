import 'package:flutter/material.dart';

import 'decoder_screen.dart';
import 'theme.dart';

/// Console dashboard in the layout of Rushi's reference design:
/// status header, 2x2 module grid, event log card, bottom nav.
/// Simplified to the app's real modules; statuses are honest.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  const _Header(),
                  const SizedBox(height: 14),
                  const PromptHeader('tactical modules'),
                  const SizedBox(height: 8),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.05,
                    children: [
                      _ModuleTile(
                        glyph: '[/]',
                        name: 'DECODER',
                        desc: 'Base64, hex, morse, caesar, chain decode',
                        status: 'READY',
                        statusColor: HackerColors.primary,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const DecoderScreen()),
                        ),
                      ),
                      const _ModuleTile(
                        glyph: '<*>',
                        name: 'FORENSICS',
                        desc: 'Magic bytes, strings, bit planes, LSB',
                        status: 'ENGINE',
                        statusColor: HackerColors.muted,
                      ),
                      const _ModuleTile(
                        glyph: '(#)',
                        name: 'EVIDENCE',
                        desc: 'SHA-256 log, append-only record',
                        status: 'ENGINE',
                        statusColor: HackerColors.muted,
                      ),
                      const _ModuleTile(
                        glyph: '[?]',
                        name: 'DOSSIER',
                        desc: 'Person search across platforms',
                        status: 'V3',
                        statusColor: HackerColors.muted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const _EventLogCard(),
                ],
              ),
            ),
            const _BottomNav(active: 0),
          ],
        ),
      ),
    );
  }
}

class _Glyph extends StatelessWidget {
  const _Glyph(this.text, {this.color = HackerColors.primary});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'JetBrainsMono',
        color: color,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: HackerColors.surface,
        border: Border.all(color: HackerColors.border),
      ),
      child: const Row(
        children: [
          const _Glyph('>_'),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'WORKBENCH // CONSOLE',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: HackerColors.text,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
          ),
          Text(
            'LOCAL',
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              color: HackerColors.primary,
              fontSize: 11,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({
    required this.glyph,
    required this.name,
    required this.desc,
    required this.status,
    required this.statusColor,
    this.onTap,
  });

  final String glyph;
  final String name;
  final String desc;
  final String status;
  final Color statusColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HackerColors.surface,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: HackerColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _Glyph(glyph),
                  const Spacer(),
                  Text(
                    status,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      color: statusColor,
                      fontSize: 10,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                name,
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono',
                  color: HackerColors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                desc,
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono',
                  color: HackerColors.muted,
                  fontSize: 10.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventLogCard extends StatelessWidget {
  const _EventLogCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: HackerColors.surface,
        border: Border.all(color: HackerColors.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _Glyph('=]'),
              SizedBox(width: 8),
              Text(
                'EVENT_LOG // EVIDENCE',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  color: HackerColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          SizedBox(height: 10),
          Text(
            '// no evidence logged yet - analyzed\n'
            '// files will be fingerprinted here',
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              color: HackerColors.muted,
              fontSize: 11,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.active});

  final int active;

  static const _items = [
    ('>_', 'CONSOLE'),
    ('[/]', 'DECODER'),
    ('<*>', 'FORENSICS'),
    ('[?]', 'DOSSIER'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: HackerColors.surface,
        border: Border(top: BorderSide(color: HackerColors.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (var i = 0; i < _items.length; i++)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Glyph(
                  _items[i].$1,
                  color: i == active ? HackerColors.primary : HackerColors.muted,
                ),
                const SizedBox(height: 2),
                Text(
                  _items[i].$2,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 9,
                    letterSpacing: 1,
                    color:
                        i == active ? HackerColors.primary : HackerColors.muted,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
