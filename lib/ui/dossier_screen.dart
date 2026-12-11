import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:http/http.dart' as http;

import '../core/profile_fields.dart';
import '../core/url_guard.dart';
import '../core/username_search.dart';
import 'theme.dart';

TextStyle _mono(double size, Color color, {FontWeight? w}) => TextStyle(
      fontFamily: 'JetBrainsMono',
      fontFamilyFallback: kJpFallback,
      fontSize: size,
      color: color,
      fontWeight: w,
    );

/// DOSSIER: one input, every compatible checker. Username discovery first.
/// [catalog] and [searchFactory] are injectable so tests run without a network.
class DossierScreen extends StatefulWidget {
  const DossierScreen({super.key, required this.catalog, this.searchFactory, this.profileClient, this.now, this.onSaveReport});

  /// Clock hook for stable test output.
  final DateTime Function()? now;

  /// Injectable client for profile reads and archive lookups (tests).
  final http.Client? profileClient;

  final SiteCatalog catalog;

  /// Called with (kind, title, text) when SAVE REPORT is tapped.
  final Future<void> Function(String kind, String title, String text)? onSaveReport;
  final UsernameSearch Function()? searchFactory;

  @override
  State<DossierScreen> createState() => _DossierScreenState();
}

class _DossierScreenState extends State<DossierScreen> {
  final _controller = TextEditingController();
  UsernameSearch? _search;
  bool _all = false;
  bool _running = false;
  String? _error;
  List<String> _variants = [];
  final Set<String> _picked = {};
  String _query = '';
  final List<MatchResult> _results = [];
  SearchProgress? _progress;
  int _plannedRules = 0;

  @override
  void dispose() {
    _search?.cancel();
    _controller.dispose();
    super.dispose();
  }

  List<SiteRule> get _scopeRules => _all ? widget.catalog.rules : widget.catalog.major();

  void _submit() {
    final raw = _controller.text.trim();
    setState(() {
      _error = null;
      _variants = [];
      _picked.clear();
    });
    if (raw.isEmpty) return;
    if (looksLikeFullName(raw)) {
      final v = usernameVariants(raw);
      setState(() {
        _variants = v;
        _picked.addAll(v.take(3));
      });
      return;
    }
    final u = normalizeUsername(raw);
    if (u == null) {
      setState(() => _error =
          'Enter one username (letters, digits, . _ -) or a full name with a space. Phone numbers and emails are not searched.');
      return;
    }
    _start([u]);
  }

  Future<void> _start(List<String> names) async {
    final rules = _scopeRules;
    setState(() {
      _running = true;
      _results.clear();
      _query = names.join(', ');
      _plannedRules = rules.length * names.length;
      _progress = SearchProgress(0, _plannedRules, 0);
    });
    _search = widget.searchFactory?.call() ?? UsernameSearch();
    var base = 0;
    for (final n in names) {
      final offset = base;
      await _search!.run(
        n,
        rules,
        onResult: (r) {
          if (mounted) setState(() => _results.add(r));
        },
        onProgress: (p) {
          if (mounted) {
            setState(() => _progress = SearchProgress(
                offset + p.done, _plannedRules, _results.where((r) => r.state == MatchState.found).length));
          }
        },
      );
      base += rules.length;
    }
    if (mounted) setState(() => _running = false);
  }

  void _stop() {
    _search?.cancel();
    setState(() => _running = false);
  }

  List<MatchResult> _by(MatchState s) => _results.where((r) => r.state == s).toList();

  Widget _chip(String label, bool on, VoidCallback tap) => GestureDetector(
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            border: Border.all(color: on ? HackerColors.primary : HackerColors.border),
          ),
          child: Text(label, style: _mono(11, on ? HackerColors.primary : HackerColors.muted)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final found = _by(MatchState.found)
      ..sort((a, b) => (a.confidence?.index ?? 9).compareTo(b.confidence?.index ?? 9));
    final uncertain = _by(MatchState.uncertain);
    final notFound = _by(MatchState.notFound);
    final skipped = _by(MatchState.skipped);
    final p = _progress;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const PromptHeader('dossier // one input, every checker'),
            const SizedBox(height: 4),
            Text(
              'Public username discovery. A match is a candidate, not proof of the same person.',
              style: _mono(11, HackerColors.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('dossier-input'),
              controller: _controller,
              style: _mono(13, HackerColors.text),
              decoration: const InputDecoration(hintText: 'username  or  full name'),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _chip('MAJOR (${widget.catalog.major().length} sites)', !_all, () => setState(() => _all = false)),
              _chip('ALL (${widget.catalog.rules.length} sites)', _all, () => setState(() => _all = true)),
            ]),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (_running)
                OutlinedButton(
                  onPressed: _stop,
                  child: Text('[ STOP ]', style: _mono(12, HackerColors.muted)),
                )
              else
                OutlinedButton(
                  key: const Key('dossier-run'),
                  style: OutlinedButton.styleFrom(side: const BorderSide(color: HackerColors.primary)),
                  onPressed: _submit,
                  child: Text('[ SEARCH ]', style: _mono(12, HackerColors.primary, w: FontWeight.w600)),
                ),
            ]),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: _mono(12, HackerColors.danger)),
              ),
            if (_variants.isNotEmpty && !_running) ...[
              const SizedBox(height: 8),
              Text('USERNAME GUESSES FROM THE NAME - tentative, pick what to check',
                  style: _mono(11, HackerColors.label)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final v in _variants)
                  _chip(v, _picked.contains(v),
                      () => setState(() => _picked.contains(v) ? _picked.remove(v) : _picked.add(v))),
              ]),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('${_picked.length * _scopeRules.length} requests${_picked.length * _scopeRules.length > 2500 ? ' (too many: pick fewer names or use MAJOR)' : ''}',
                    style: _mono(11, HackerColors.muted)),
                OutlinedButton(
                  onPressed: (_picked.isEmpty || _picked.length * _scopeRules.length > 2500)
                      ? null
                      : () => _start(_picked.toList()),
                  child: Text('[ CHECK SELECTED ]', style: _mono(12, HackerColors.primary)),
                ),
              ]),
            ],
            if (p != null) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: p.total == 0 ? 0 : p.done / p.total,
                color: HackerColors.primary,
                backgroundColor: HackerColors.surface,
              ),
              const SizedBox(height: 4),
              Text(
                '${p.done}/${p.total} checked  |  ${found.length} possible  |  ${uncertain.length} uncertain  |  ${notFound.length} not found',
                key: const Key('dossier-counts'),
                style: _mono(11, HackerColors.muted),
              ),
              if (uncertain.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'UNCERTAIN BECAUSE (observed): ' +
                        (uncertainBreakdown(_results).entries.toList()
                              ..sort((a, b) => b.value.compareTo(a.value)))
                            .map((e) => '${e.value} x ${e.key}')
                            .join('; '),
                    key: const Key('dossier-why'),
                    style: _mono(11, HackerColors.muted),
                  ),
                ),
            ],
            if (_results.isNotEmpty) ...[
              const Divider(height: 24),
              Text('POSSIBLE MATCHES (${found.length}) - "$_query"', style: _mono(12, HackerColors.label)),
              const SizedBox(height: 6),
              if (found.isEmpty && !_running)
                Text('// none confirmed by these checks', style: _mono(12, HackerColors.muted)),
              for (final r in found) _FoundTile(result: r, catalog: widget.catalog, client: widget.profileClient),
              const SizedBox(height: 8),
              _Fold(
                title: 'UNCERTAIN / BLOCKED (${uncertain.length}) - could not be decided',
                children: [for (final r in uncertain) _plainRow(r)],
              ),
              _Fold(
                title: 'NOT FOUND (${notFound.length})',
                children: [for (final r in notFound) _plainRow(r)],
              ),
              if (skipped.isNotEmpty)
                _Fold(
                  title: 'NOT CHECKED (${skipped.length}) - username not valid on that site',
                  children: [for (final r in skipped) _plainRow(r)],
                ),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (widget.onSaveReport != null)
                  OutlinedButton(
                    key: const Key('dossier-save-report'),
                    onPressed: () async {
                      final text = buildReport(_query, _results, ruleCount: _plannedRules, at: widget.now?.call());
                      await widget.onSaveReport!('username', 'Username: $_query', text);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('Report saved')));
                      }
                    },
                    child: Text('[ SAVE REPORT ]', style: _mono(12, HackerColors.primary)),
                  ),
                OutlinedButton(
                  key: const Key('dossier-report'),
                  onPressed: () {
                    final text = buildReport(_query, _results, ruleCount: _plannedRules, at: widget.now?.call());
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: HackerColors.bg,
                      builder: (ctx) => DraggableScrollableSheet(
                        expand: false,
                        initialChildSize: 0.8,
                        builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
                          Text('REPORT', style: _mono(14, HackerColors.primary, w: FontWeight.w700)),
                          const SizedBox(height: 8),
                          SelectableText(text, style: _mono(10, HackerColors.text)),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: text));
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(const SnackBar(content: Text('Report copied')));
                            },
                            child: Text('[ COPY ]', style: _mono(12, HackerColors.primary)),
                          ),
                        ]),
                      ),
                    );
                  },
                  child: Text('[ VIEW REPORT ]', style: _mono(12, HackerColors.muted)),
                ),
              ]),
            ],
            const Divider(height: 24),
            Text(
              'COVERAGE: ${widget.catalog.rules.length} rules from WhatsMyName (${widget.catalog.counts['wmn']}), '
              'Sherlock (${widget.catalog.counts['sherlock']}) and Maigret (${widget.catalog.counts['maigret']}). '
              'Adult and dating sites, POST-based and token-based checks are left out. Some big platforms '
              '(for example X, LinkedIn, Facebook) often block checks and will show as uncertain. '
              'Results depend on your connection and change as sites change.',
              style: _mono(10, HackerColors.muted),
            ),
            const SizedBox(height: 6),
            Text(
              'Rules: WhatsMyName by Micah Hoffman (CC BY-SA 4.0), Sherlock (MIT, Sherlock Project), '
              'Maigret (MIT, Soxoj). Full notices: assets/username/NOTICE.txt',
              style: _mono(10, HackerColors.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _plainRow(MatchResult r) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Text('${r.rule.name}: ${r.reason}', style: _mono(10, HackerColors.muted)),
      );
}

class _Fold extends StatelessWidget {
  const _Fold({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(title, style: _mono(11, HackerColors.muted)),
          children: children,
        ),
      );
}

class _FoundTile extends StatelessWidget {
  const _FoundTile({required this.result, required this.catalog, this.client});
  final MatchResult result;
  final SiteCatalog catalog;
  final http.Client? client;

  @override
  Widget build(BuildContext context) {
    final c = result.confidence ?? Confidence.low;
    final label = switch (c) {
      Confidence.high => 'FOUND + MISSING MARKERS CHECKED',
      Confidence.medium => 'POSSIBLE',
      Confidence.low => 'WEAK (status only)',
    };
    return InkWell(
      onTap: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: HackerColors.bg,
        builder: (_) => _ProfileSheet(result: result, catalog: catalog, client: client),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: HackerColors.surface,
          border: Border.all(color: c == Confidence.low ? HackerColors.border : HackerColors.dim),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(result.rule.name, style: _mono(13, HackerColors.text, w: FontWeight.w600))),
            Text(label, style: _mono(10, c == Confidence.low ? HackerColors.muted : HackerColors.primary)),
          ]),
          const SizedBox(height: 2),
          Text(result.profileUrl ?? '', style: _mono(10, HackerColors.label)),
          const SizedBox(height: 4),
          Text('${result.reason}  [${result.rule.sourceLabel()}]', style: _mono(10, HackerColors.muted)),
        ]),
      ),
    );
  }
}

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet({required this.result, required this.catalog, this.client});
  final MatchResult result;
  final SiteCatalog catalog;
  final http.Client? client;

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  ProfileFields? _fields;
  String? _archive;
  bool _loading = false;
  bool _archiveLoaded = false;
  List<LinkSuggestion> _sugg = [];

  Future<void> _load() async {
    setState(() => _loading = true);
    final f = await fetchProfileFields(widget.result.profileUrl!,
        client: widget.client, guard: widget.client != null ? UrlGuard(resolveDns: false) : null);
    if (!mounted) return;
    setState(() {
      _fields = f;
      _sugg = suggestFromLinks(f.links, widget.catalog.rules)
          .where((s) => s.rule.name != widget.result.rule.name)
          .take(12)
          .toList();
      _loading = false;
    });
  }

  Future<void> _wayback() async {
    final w = await waybackClosest(widget.result.profileUrl!, client: widget.client);
    if (!mounted) return;
    setState(() {
      _archiveLoaded = true;
      _archive = w == null ? null : '${w.$1}  (snapshot ${w.$2})';
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (_, sc) => ListView(
        controller: sc,
        padding: const EdgeInsets.all(16),
        children: [
          Text(r.rule.name, style: _mono(15, HackerColors.primary, w: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(r.profileUrl ?? '', style: _mono(11, HackerColors.label)),
          const SizedBox(height: 4),
          Text('Evidence: ${r.reason} (${r.rule.sourceLabel()} rule)', style: _mono(11, HackerColors.muted)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            OutlinedButton(
              onPressed: () => launchUrl(Uri.parse(r.profileUrl!), mode: LaunchMode.externalApplication),
              child: Text('[ OPEN ]', style: _mono(12, HackerColors.primary)),
            ),
            OutlinedButton(
              onPressed: _loading ? null : _load,
              child: Text(_loading ? '[ READING... ]' : '[ READ PUBLIC FIELDS ]',
                  style: _mono(12, HackerColors.primary)),
            ),
            OutlinedButton(
              onPressed: _wayback,
              child: Text('[ ARCHIVE HISTORY ]', style: _mono(12, HackerColors.muted)),
            ),
          ]),
          if (_archiveLoaded)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_archive ?? 'No archived snapshot found by the Internet Archive.',
                  style: _mono(11, HackerColors.muted)),
            ),
          if (_fields != null) ...[
            const Divider(height: 24),
            Text('PUBLIC FIELDS ON THIS PAGE', style: _mono(12, HackerColors.label)),
            const SizedBox(height: 4),
            Text(_fields!.note, style: _mono(10, HackerColors.muted)),
            const SizedBox(height: 6),
            for (final e in _fields!.fields.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text('${e.key}: ${e.value}', style: _mono(11, HackerColors.text)),
              ),
            if (_sugg.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('PUBLIC LINKS TO OTHER PROFILES ON THIS PAGE - tentative, not proof',
                  style: _mono(11, HackerColors.label)),
              for (final s in _sugg)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text('${s.rule.name}: ${s.username}  ${s.url}', style: _mono(10, HackerColors.muted)),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
