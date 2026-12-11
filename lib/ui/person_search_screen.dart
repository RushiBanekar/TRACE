import 'package:flutter/material.dart';

import '../core/about_me.dart';
import '../core/closeness.dart';
import '../core/person_search.dart';
import '../core/reports.dart';
import '../core/token_store.dart';
import 'theme.dart';

/// One full-name input, reused for Instagram, Facebook, X and LinkedIn.
///
/// Status honesty: this screen shows whatever the configured providers
/// return. With no provider configured every platform reads "NOT ACCESSIBLE",
/// never "not found". The banner states the feature is unproven until a live
/// source has been tested.
class PersonSearchScreen extends StatefulWidget {
  const PersonSearchScreen({
    super.key,
    this.providers = const [],
    this.apifyProvider,
    this.initialApifyOn = false,
    this.onApifyChanged,
    this.tokenStore,
    this.embedded = false,
    this.aboutMe = AboutMe.defaults,
    this.onEditAbout,
    this.onSaveReport,
    this.now,
  });

  /// Always-on sources (everything except Apify).
  final List<PersonSearchProvider> providers;

  /// Used only while the Apify switch is on.
  final PersonSearchProvider? apifyProvider;
  final bool initialApifyOn;
  final void Function(bool on)? onApifyChanged;

  /// Where the Apify token is kept; null hides the token controls.
  final TokenStore? tokenStore;

  /// True inside the DOSSIER tabs: no Scaffold/app bar of its own.
  final bool embedded;

  /// Used only to rank results on this phone.
  final AboutMe aboutMe;
  final VoidCallback? onEditAbout;

  /// Called with (kind, title, text) when the user taps SAVE REPORT.
  final Future<void> Function(String kind, String title, String text)?
      onSaveReport;
  final DateTime Function()? now;

  @override
  State<PersonSearchScreen> createState() => _PersonSearchScreenState();
}

class _PersonSearchScreenState extends State<PersonSearchScreen> {
  final _controller = TextEditingController();
  PersonSearchReport? _report;
  bool _busy = false;
  late bool _apifyOn = widget.initialApifyOn;
  bool? _hasToken;
  List<Scored> _ranked = const [];
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _refreshToken();
  }

  Future<void> _refreshToken() async {
    final st = widget.tokenStore;
    if (st == null) return;
    final t = await st.read();
    if (mounted) setState(() => _hasToken = t != null);
  }

  Future<void> _editToken() async {
    final st = widget.tokenStore!;
    var entered = '';
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apify API token'),
        content: TextField(
          key: const Key('token-field'),
          onChanged: (v) => entered = v,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(hintText: 'Paste token'),
        ),
        actions: [
          if (_hasToken == true)
            TextButton(
                key: const Key('token-clear'),
                onPressed: () => Navigator.pop(ctx, 'clear'),
                child: const Text('REMOVE')),
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          TextButton(
              key: const Key('token-save'),
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('SAVE')),
        ],
      ),
    );
    if (action == 'save' && entered.trim().isNotEmpty) {
      await st.write(entered);
    } else if (action == 'clear') {
      await st.clear();
    }
    await _refreshToken();
  }

  List<PersonSearchProvider> get _active => [
        ...widget.providers,
        if (_apifyOn && widget.apifyProvider != null) widget.apifyProvider!,
      ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final name = _controller.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    final r = await PersonSearch(_active).run(name);
    if (!mounted) return;
    final all = [
      for (final p in Platform.values) ...r.outcomes[p]!.candidates,
    ];
    setState(() {
      _report = r;
      _ranked = Closeness.rank(name, widget.aboutMe, all);
      _saved = false;
      _busy = false;
    });
  }

  static String _label(Platform p) => switch (p) {
        Platform.instagram => 'INSTAGRAM',
        Platform.facebook => 'FACEBOOK',
        Platform.x => 'X',
        Platform.linkedin => 'LINKEDIN',
      };

  static String _state(SourceState s) => switch (s) {
        SourceState.checked => 'CHECKED',
        SourceState.notAccessible => 'NOT ACCESSIBLE',
        SourceState.notFound => 'NOT FOUND',
      };

  @override
  Widget build(BuildContext context) {
    final r = _report;
    final body = ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Container(
            key: const Key('unproven-banner'),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              border: Border.all(color: HackerColors.border),
            ),
            child: Text(
              _active.isEmpty
                  ? 'UNPROVEN: no live source is connected yet. Results '
                      'below cannot be real.'
                  : 'UNPROVEN: no source here has been tested live end to '
                      'end. Matches are leads, not proof of identity. '
                      'Name-only matching can return near-names.',
              style: const TextStyle(color: HackerColors.muted, fontSize: 12),
            ),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            key: const Key('apify-switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Use paid sources (Apify)'),
            subtitle: Text(
              _apifyOn
                  ? 'ON: paid sources added (Apify, uses your free credits). '
                      'Needs an Apify token.'
                  : 'OFF: free sources only (laptop helper handle guesses).',
              style: const TextStyle(color: HackerColors.muted, fontSize: 11),
            ),
            value: _apifyOn,
            onChanged: (v) {
              setState(() => _apifyOn = v);
              widget.onApifyChanged?.call(v);
            },
          ),
          if (widget.onEditAbout != null)
            ListTile(
              key: const Key('about-tile'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('About me (used to rank results)'),
              subtitle: Text(
                [...widget.aboutMe.college.take(2), ...widget.aboutMe.city]
                    .join(', '),
                style: const TextStyle(color: HackerColors.muted, fontSize: 11),
              ),
              trailing: const Text('EDIT'),
              onTap: widget.onEditAbout,
            ),
          if (widget.tokenStore != null)
            ListTile(
              key: const Key('token-tile'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Apify token'),
              subtitle: Text(
                _hasToken == null
                    ? '...'
                    : _hasToken!
                        ? 'Saved in secure storage on this phone'
                        : 'Not set. Apify cannot run without it.',
                key: const Key('token-status'),
                style:
                    const TextStyle(color: HackerColors.muted, fontSize: 11),
              ),
              trailing: const Text('EDIT'),
              onTap: _editToken,
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'Google web index: INACTIVE (failed live test, kept off). '
              'Free name search is only handle guesses through your laptop '
              'helper; they are not confirmed matches.',
              key: Key('web-inactive-note'),
              style: TextStyle(color: HackerColors.muted, fontSize: 11),
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            key: const Key('name-field'),
            controller: _controller,
            decoration: const InputDecoration(hintText: 'Full name'),
            onSubmitted: (_) => _run(),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('search-button'),
            onPressed: _busy ? null : _run,
            child: Text(_busy ? 'SEARCHING' : 'SEARCH'),
          ),
          if (r != null) ...[
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(
                'Ranked by closeness to your About me (local, leads only, '
                'not proof).',
                key: Key('ranking-note'),
                style: TextStyle(color: HackerColors.muted, fontSize: 11),
              ),
            ),
            for (final p in Platform.values) _section(r.outcomes[p]!),
            if (widget.onSaveReport != null)
              OutlinedButton(
                key: const Key('save-report'),
                onPressed: _saved
                    ? null
                    : () async {
                        final text = buildNameReport(r, _ranked,
                            paidOn: _apifyOn,
                            at: (widget.now ?? DateTime.now)());
                        await widget.onSaveReport!(
                            'name', 'Name: ${r.query}', text);
                        if (mounted) setState(() => _saved = true);
                      },
                child: Text(_saved ? 'REPORT SAVED' : 'SAVE REPORT'),
              ),
          ],
        ],
      );
    return widget.embedded
        ? body
        : Scaffold(appBar: AppBar(title: const Text('NAME SEARCH')), body: body);
  }

  Widget _section(PlatformOutcome o) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(_label(o.platform),
                style: const TextStyle(color: HackerColors.label)),
            const Spacer(),
            Text(_state(o.state),
                key: Key('state-${o.platform.name}'),
                style: TextStyle(
                    color: o.state == SourceState.checked
                        ? HackerColors.primary
                        : HackerColors.muted,
                    fontSize: 11)),
          ]),
          for (final n in o.notes)
            Text(n, style: const TextStyle(color: HackerColors.muted, fontSize: 11)),
          for (final sc in _ranked.where((x) => x.candidate.platform == o.platform))
            _card(sc),
        ],
      ),
    );
  }

  Widget _card(Scored sc) {
    final c = sc.candidate;
    final photo = c.photoUrl?.trim() ?? '';
    return Container(
      key: Key('cand-${c.key}'),
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: HackerColors.surface,
        border: Border.all(color: HackerColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _photoBlock(photo, c.key),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('@${normalizeHandle(c.username)}',
                    style: const TextStyle(
                        color: HackerColors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
                if (c.displayName != null && c.displayName!.isNotEmpty)
                  Text(c.displayName!,
                      style: const TextStyle(
                          color: HackerColors.muted, fontSize: 12)),
                if (c.bio != null && c.bio!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(c.bio!,
                      style: const TextStyle(
                          color: HackerColors.text,
                          fontSize: 13,
                          height: 1.35)),
                ],
                for (final t in c.extraText)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('\u00b7 $t',
                        style: const TextStyle(
                            color: HackerColors.muted, fontSize: 12)),
                  ),
                const SizedBox(height: 6),
                Text('closeness ${sc.score}: ${sc.reasons.join('; ')}',
                    key: Key('why-${c.key}'),
                    style: const TextStyle(
                        color: HackerColors.primary, fontSize: 11)),
                Text('source: ${c.sourceName}',
                    style: const TextStyle(
                        color: HackerColors.muted, fontSize: 11)),
                if (c.missingFields.isNotEmpty)
                  Text('missing: ${c.missingFields.join(', ')}',
                      style: const TextStyle(
                          color: HackerColors.muted, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Profile photo above the details, at a size you can actually recognise.
  /// The image is loaded from its public URL by the platform's own image
  /// loader; nothing is uploaded, cached by us or matched against a face.
  Widget _photoBlock(String url, String key) {
    if (url.isEmpty) {
      return Container(
        height: 110,
        color: HackerColors.bg,
        alignment: Alignment.center,
        child: const Text('no photo on this profile',
            style: TextStyle(color: HackerColors.muted, fontSize: 11)),
      );
    }
    return Container(
      height: 240,
      color: Colors.black,
      alignment: Alignment.center,
      child: Image.network(
        url,
        key: Key('photo-$key'),
        fit: BoxFit.contain,
        loadingBuilder: (ctx, child, progress) => progress == null
            ? child
            : const Text('loading photo',
                style: TextStyle(color: HackerColors.muted, fontSize: 11)),
        errorBuilder: (_, __, ___) => const Text('photo could not load',
            style: TextStyle(color: HackerColors.muted, fontSize: 11)),
      ),
    );
  }
}
