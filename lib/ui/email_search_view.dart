import 'package:flutter/material.dart';

import '../core/email_search.dart';
import '../core/person_search.dart' show SourceState;
import '../core/reports.dart';
import 'theme.dart';

/// Email tab body: one email box, free sources combined and deduped. The
/// paid switch exists on this tab too; there is no paid email source
/// connected, so turning it on adds nothing and the screen says so.
class EmailSearchView extends StatefulWidget {
  const EmailSearchView({
    super.key,
    required this.sources,
    this.initialPaidOn = false,
    this.onPaidChanged,
    this.onSaveReport,
    this.now,
  });

  final List<EmailSource> sources;
  final bool initialPaidOn;
  final void Function(bool on)? onPaidChanged;
  final Future<void> Function(String kind, String title, String text)?
      onSaveReport;
  final DateTime Function()? now;

  @override
  State<EmailSearchView> createState() => _EmailSearchViewState();
}

class _EmailSearchViewState extends State<EmailSearchView> {
  final _c = TextEditingController();
  late bool _paid = widget.initialPaidOn;
  bool _busy = false;
  List<EmailSourceOutcome>? _out;
  String? _bad;
  String _lastEmail = '';
  bool _saved = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final e = _c.text.trim();
    if (_busy) return;
    if (!looksLikeEmail(e)) {
      setState(() => _bad = 'Enter a full email address.');
      return;
    }
    setState(() {
      _busy = true;
      _bad = null;
    });
    final r = await EmailSearch(widget.sources, paidOn: _paid).run(e);
    if (!mounted) return;
    setState(() {
      _out = r;
      _lastEmail = e;
      _saved = false;
      _busy = false;
    });
  }

  static String _state(SourceState s) => switch (s) {
        SourceState.checked => 'CHECKED',
        SourceState.notAccessible => 'NOT ACCESSIBLE',
        SourceState.notFound => 'NOT FOUND',
      };

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'Free sources: Gravatar (phone), plus Holehe and Maigret through '
          'your laptop helper. Holehe probes sites\' sign-up/reset checks, a '
          'gray area: use it only for emails you have a real reason to look '
          'up. Maigret only guesses from the part before the @.',
          key: Key('email-note'),
          style: TextStyle(color: HackerColors.muted, fontSize: 11),
        ),
        SwitchListTile(
          key: const Key('email-paid-switch'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Use paid sources'),
          subtitle: Text(
            _paid
                ? 'ON: no paid email source is connected yet, so nothing '
                    'extra runs.'
                : 'OFF: free sources only.',
            style: const TextStyle(color: HackerColors.muted, fontSize: 11),
          ),
          value: _paid,
          onChanged: (v) {
            setState(() => _paid = v);
            widget.onPaidChanged?.call(v);
          },
        ),
        TextField(
          key: const Key('email-field'),
          controller: _c,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
              hintText: 'Email address', errorText: _bad),
          onSubmitted: (_) => _run(),
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('email-search-button'),
          onPressed: _busy ? null : _run,
          child: Text(_busy ? 'SEARCHING' : 'SEARCH'),
        ),
        if (_out != null)
          for (final o in _out!)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                        child: Text(o.source.toUpperCase(),
                            style:
                                const TextStyle(color: HackerColors.label))),
                    Text(_state(o.state),
                        key: Key('email-state-${o.source}'),
                        style: const TextStyle(
                            color: HackerColors.muted, fontSize: 11)),
                  ]),
                  if (o.note != null)
                    Text(o.note!,
                        style: const TextStyle(
                            color: HackerColors.muted, fontSize: 11)),
                  for (final f in o.findings) _card(f),
                ],
              ),
            ),
        if (_out != null && widget.onSaveReport != null)
          OutlinedButton(
            key: const Key('save-report'),
            onPressed: _saved
                ? null
                : () async {
                    final text = buildEmailReport(_lastEmail, _out!,
                        paidOn: _paid, at: (widget.now ?? DateTime.now)());
                    await widget.onSaveReport!(
                        'email', 'Email: $_lastEmail', text);
                    if (mounted) setState(() => _saved = true);
                  },
            child: Text(_saved ? 'REPORT SAVED' : 'SAVE REPORT'),
          ),
      ],
    );
  }

  Widget _card(EmailFinding f) => Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: HackerColors.surface,
          border: Border.all(color: HackerColors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (f.photoUrl != null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Image.network(f.photoUrl!,
                    width: 40,
                    height: 40,
                    errorBuilder: (_, __, ___) => const SizedBox(
                        width: 40, height: 40, child: Center(child: Text('?')))),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f.text),
                  if (f.url != null)
                    SelectableText(f.url!,
                        style: const TextStyle(
                            color: HackerColors.muted, fontSize: 11)),
                  Text(f.confidence,
                      style: const TextStyle(
                          color: HackerColors.muted, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      );
}
