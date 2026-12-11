import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/reports.dart';
import 'theme.dart';

/// REPORTS tab: saved reports kept on this phone until deleted or the app's
/// data is cleared / app uninstalled.
class ReportsView extends StatefulWidget {
  const ReportsView({super.key, required this.store, this.version = 0});
  final ReportStore store;

  /// Bumped by the parent after a save so the list reloads.
  final int version;

  @override
  State<ReportsView> createState() => _ReportsViewState();
}

class _ReportsViewState extends State<ReportsView> {
  List<SavedReport>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ReportsView old) {
    super.didUpdateWidget(old);
    if (old.version != widget.version) _load();
  }

  Future<void> _load() async {
    final l = await widget.store.list();
    if (mounted) setState(() => _items = l);
  }

  void _open(SavedReport r) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HackerColors.bg,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        builder: (_, sc) => ListView(
          controller: sc,
          padding: const EdgeInsets.all(16),
          children: [
            Text(r.title, style: const TextStyle(color: HackerColors.primary)),
            Text('saved ${r.createdAt.toIso8601String().split('.').first}  '
                'sha256 ${r.sha256.substring(0, 16)}...  '
                '${r.intact ? 'intact' : 'CHANGED'}',
                style: const TextStyle(color: HackerColors.muted, fontSize: 11)),
            const SizedBox(height: 8),
            _ReportBody(text: r.text),
            const SizedBox(height: 8),
            Row(children: [
              OutlinedButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: r.text));
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('Report copied')));
                },
                child: const Text('COPY'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: const Key('report-delete'),
                onPressed: () async {
                  await widget.store.delete(r.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _load();
                },
                child: const Text('DELETE'),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) return const SizedBox();
    if (items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'No saved reports yet. After a search, tap SAVE REPORT. Reports stay '
          'on this phone until you delete them; uninstalling the app or '
          'clearing its data removes them.',
          key: Key('reports-empty'),
          style: TextStyle(color: HackerColors.muted, fontSize: 12),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final r in items)
          ListTile(
            key: Key('report-${r.id}'),
            dense: true,
            title: Text(r.title),
            subtitle: Text(r.createdAt.toIso8601String().split('.').first,
                style: const TextStyle(color: HackerColors.muted, fontSize: 11)),
            trailing: Text(r.kind.toUpperCase()),
            onTap: () => _open(r),
          ),
      ],
    );
  }
}

/// Renders a saved report as readable blocks instead of one dense wall of
/// text: section headers, then one card per candidate with its photo on top
/// and labelled rows underneath. The stored text is unchanged - COPY still
/// gives the plain version, and the sha256 check still covers it.
class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final out = <Widget>[];
    var i = 0;
    while (i < lines.length) {
      final raw = lines[i];
      final t = raw.trim();
      if (t.isEmpty) {
        if (out.isNotEmpty) out.add(const SizedBox(height: 6));
        i++;
        continue;
      }
      if (raw.startsWith('  - ')) {
        final fields = <String>[];
        var j = i + 1;
        while (j < lines.length &&
            lines[j].startsWith('    ') &&
            !lines[j].trim().startsWith('- ')) {
          fields.add(lines[j].trim());
          j++;
        }
        out.add(_candidateCard(t.substring(4), fields));
        i = j;
        continue;
      }
      if (raw.startsWith('    ')) {
        out.add(_fieldLine(t));
        i++;
        continue;
      }
      final isSection = t == t.toUpperCase() && t.length > 3;
      out.add(Padding(
        padding: EdgeInsets.only(top: out.isEmpty ? 0 : 12, bottom: 4),
        child: Text(
          t,
          style: TextStyle(
            color: isSection ? HackerColors.accent : HackerColors.text,
            fontFamily: 'JetBrainsMono',
            fontFamilyFallback: kJpFallback,
            fontSize: isSection ? 12 : 12.5,
            fontWeight: isSection ? FontWeight.w700 : FontWeight.w400,
            letterSpacing: isSection ? 1.1 : 0,
          ),
        ),
      ));
      i++;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: out);
  }

  Widget _candidateCard(String title, List<String> fields) {
    String? photo;
    final rows = <Widget>[];
    for (final f in fields) {
      final low = f.toLowerCase();
      if (low.startsWith('photo:')) {
        photo = f.substring(f.indexOf(':') + 1).trim();
        continue;
      }
      rows.add(_fieldLine(f));
    }
    var head = title;
    var score = '';
    final si = title.indexOf('score ');
    if (si > 0) {
      head = title.substring(0, si).trim();
      score = title.substring(si).trim();
    }
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: HackerColors.surface,
        border: Border.all(color: HackerColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (photo != null && photo.isNotEmpty) _photo(photo),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(head,
                    style: const TextStyle(
                        color: HackerColors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                if (score.isNotEmpty)
                  Text(score,
                      style: const TextStyle(
                          color: HackerColors.primary, fontSize: 11)),
                const SizedBox(height: 4),
                ...rows,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _photo(String url) => Container(
        height: 200,
        color: Colors.black,
        alignment: Alignment.center,
        child: Image.network(
          url,
          fit: BoxFit.contain,
          loadingBuilder: (c, child, progress) => progress == null
              ? child
              : const Text('loading photo',
                  style: TextStyle(color: HackerColors.muted, fontSize: 11)),
          errorBuilder: (_, __, ___) => const Text('photo could not load',
              style: TextStyle(color: HackerColors.muted, fontSize: 11)),
        ),
      );

  Widget _fieldLine(String t) {
    final idx = t.indexOf(': ');
    if (idx <= 0) {
      return Padding(
        padding: const EdgeInsets.only(top: 2),
        child: SelectableText(t,
            style: const TextStyle(color: HackerColors.text, fontSize: 12)),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 68,
            child: Text(
              t.substring(0, idx).toUpperCase(),
              style: const TextStyle(
                  color: HackerColors.primary,
                  fontSize: 10,
                  letterSpacing: 0.7),
            ),
          ),
          Expanded(
            child: SelectableText(
              t.substring(idx + 2),
              style: const TextStyle(
                  color: HackerColors.text, fontSize: 12, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
