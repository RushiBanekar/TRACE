import 'package:flutter/material.dart';

import '../core/decoder.dart';
import 'theme.dart';

class DecoderScreen extends StatefulWidget {
  const DecoderScreen({super.key});

  @override
  State<DecoderScreen> createState() => _DecoderScreenState();
}

class _DecoderScreenState extends State<DecoderScreen> {
  final _controller = TextEditingController();
  List<DecodeResult> _results = [];
  bool _ran = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _run() {
    final input = _controller.text.trim();
    setState(() {
      _ran = true;
      _results = input.isEmpty ? [] : autoDecode(input);
    });
  }

  void _clear() {
    setState(() {
      _controller.clear();
      _results = [];
      _ran = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const PromptHeader('decoder // paste unknown text'),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLines: 4,
              style: const TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: HackerColors.text,
                fontSize: 13,
              ),
              decoration: const InputDecoration(
                hintText: 'aGVsbG8gd29ybGQ=',
              ),
              onSubmitted: (_) => _run(),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: HackerColors.muted,
                    side: const BorderSide(color: HackerColors.border),
                    textStyle: const TextStyle(
                      fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.5,
                    ),
                  ),
                  onPressed: _clear,
                  child: const Text('[ CLEAR ]'),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: HackerColors.primary,
                    side: const BorderSide(color: HackerColors.primary),
                    textStyle: const TextStyle(
                      fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.5,
                    ),
                  ),
                  onPressed: _run,
                  child: const Text('[ RUN ]'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            if (_ran && _results.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '// no encoding recognized - looks like plain text',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                    color: HackerColors.muted,
                    fontSize: 12,
                  ),
                ),
              ),
            if (_results.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.only(top: 4, bottom: 2),
                child: Text(
                  'BEST INTERPRETATION - unverified, sanity-check it',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                    color: HackerColors.label,
                    fontSize: 11,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              _ResultCard(result: _results.first),
              if (_results.length > 1)
                Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    iconColor: HackerColors.label,
                    collapsedIconColor: HackerColors.label,
                    title: Text(
                      'all candidates (${_results.length - 1} more, unverified)',
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                        color: HackerColors.label,
                        fontSize: 12,
                      ),
                    ),
                    children: [
                      for (final r in _results.skip(1).take(9))
                        _ResultCard(result: r),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final DecodeResult result;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: HackerColors.surface,
        border: Border.all(color: HackerColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            result.path.join(' -> '),
            style: const TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: HackerColors.label,
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            result.text,
            style: const TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: HackerColors.primary,
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
