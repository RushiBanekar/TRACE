import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/web_match.dart';
import 'theme.dart';

/// Optional, off-by-default web matching panel. Shows status, a switch and the
/// owner's backend endpoint. Sending a photo needs an explicit dialog OK each
/// time. Not part of the free path.
class WebMatchPanel extends StatefulWidget {
  const WebMatchPanel({super.key, required this.imageBytes, this.post, this.initial, this.clock, this.backendValidated = kWebMatchBackendValidated});
  final Uint8List? imageBytes;
  final WebMatchPost? post;
  final WebMatchSettings? initial; // tests: skip storage
  final DateTime Function()? clock;
  /// Tests only; production uses the const gate, which is false.
  final bool backendValidated;

  @override
  State<WebMatchPanel> createState() => _WebMatchPanelState();
}

class _WebMatchPanelState extends State<WebMatchPanel> {
  WebMatchSettings _s = WebMatchSettings.off;
  final _ctl = TextEditingController();
  WebMatchOutcome? _outcome;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      _s = widget.initial!;
      _ctl.text = _s.endpoint;
    } else {
      WebMatchSettings.load().then((s) {
        if (!mounted) return;
        setState(() {
          _s = s;
          _ctl.text = s.endpoint;
        });
      });
    }
  }

  Future<void> _persist(WebMatchSettings s) async {
    setState(() => _s = s);
    if (widget.initial == null) await s.save();
  }

  Future<void> _send() async {
    final bytes = widget.imageBytes;
    if (bytes == null || _busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send this photo?'),
        content: Text(
            'The photo itself will leave this phone, go to ${_s.endpointUri?.host ?? 'your backend'} and from there to Google Cloud Vision (a paid, usage-based API). Google states it does not use submitted images for training. Send only if you accept that.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CANCEL')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('SEND')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    final post = widget.post;
    if (post == null) return; // no real transport exists in this build
    final o = await runWebMatch(
      settings: _s,
      imageBytes: bytes,
      consent: true,
      post: post,
      backendValidated: widget.backendValidated,
      clock: widget.clock,
    );
    if (!mounted) return;
    setState(() {
      _outcome = o;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = webMatchStatus(_s,
        consent: false, backendValidated: widget.backendValidated);
    const mono = TextStyle(
        fontFamily: 'JetBrainsMono',
        fontFamilyFallback: kJpFallback,
        fontSize: 12,
        height: 1.4,
        color: HackerColors.muted);
    final r = _outcome?.result;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: HackerColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('WEB MATCH (FUTURE OPTION, OFF, NOT ACTIVE)',
              style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Allow sending photos to Google web matching'),
            value: _s.enabled,
            onChanged: (v) =>
                _persist(WebMatchSettings(enabled: v, endpoint: _s.endpoint)),
          ),
          TextField(
            controller: _ctl,
            decoration: const InputDecoration(
                labelText: 'Backend https endpoint'),
            onChanged: (v) =>
                _persist(WebMatchSettings(enabled: _s.enabled, endpoint: v)),
          ),
          const SizedBox(height: 6),
          Text(webMatchStatusText(status), style: mono),
          const SizedBox(height: 4),
          const Text(
              'No Google credential is stored in this app. The authenticated backend that would hold it is not built, so this mode cannot send photos in this build. Usage-based cost would apply; free checks never fall back to it.',
              style: mono),
          if (status == WebMatchStatus.needsConsent)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton(
                onPressed: widget.imageBytes == null || _busy ? null : _send,
                child: Text(_busy ? 'SENDING...' : '[ SEND THIS PHOTO ]'),
              ),
            ),
          if (_outcome != null) ...[
            const SizedBox(height: 8),
            Text(_outcome!.message, style: mono),
          ],
          if (r != null && !r.isEmpty) ...[
            const SizedBox(height: 6),
            for (final g in r.bestGuessLabels) Text('best guess label: $g'),
            for (final e in r.entities.take(6)) Text('web entity: ${e.label}'),
            for (final p in r.pages.take(4))
              InkWell(
                onTap: () => launchUrl(Uri.parse(p.url!)),
                child: Text('page: ${p.label}  [open]',
                    style: const TextStyle(color: HackerColors.primary)),
              ),
            Text(
                '${r.fullMatchCount} full-match and ${r.similarImageCount} similar images found. Checked ${r.checkedAt.toIso8601String().substring(0, 16)} UTC. Web results are leads with sources, not an identification by themselves.',
                style: mono),
          ],
        ],
      ),
    );
  }
}
