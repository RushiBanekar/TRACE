import 'package:flutter/material.dart';

import '../core/instagram_source.dart';
import 'theme.dart';

/// INSTAGRAM: what a public profile lookup can and cannot give.
///
/// The screen exists because the honest answer is short: Instagram answers a
/// logged-out client with a login page, so there is no profile data to show.
/// It reports the endpoints that were tried and what each returned, lists the
/// lookups that need an account, and keeps the account route visibly off.
class InstagramScreen extends StatefulWidget {
  const InstagramScreen({super.key, this.source});
  final InstagramSource? source;

  @override
  State<InstagramScreen> createState() => _InstagramScreenState();
}

class _InstagramScreenState extends State<InstagramScreen> {
  late final InstagramSource _source =
      widget.source ?? InstagramPublicProbe();
  final _controller = TextEditingController();
  IgSnapshot? _snap;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final h = _controller.text.trim();
    if (h.isEmpty || _busy) return;
    setState(() => _busy = true);
    final snap = await _source.lookup(h);
    if (!mounted) return;
    setState(() {
      _snap = snap;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const PromptHeader('instagram profile lookup'),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              key: const Key('ig-handle'),
              controller: _controller,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _run(),
              decoration: const InputDecoration(
                hintText: '@handle or profile URL',
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('ig-check'),
            onPressed: _busy ? null : _run,
            child: Text(_busy ? 'CHECKING' : 'CHECK'),
          ),
        ]),
        const SizedBox(height: 12),
        if (_snap != null) ...[
          _statePanel(_snap!),
          const SizedBox(height: 12),
          if (_snap!.checks.isNotEmpty) ...[
            HudPanel(
              title: 'what was tried',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final c in _snap!.checks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(children: [
                        Icon(
                          c.ok ? Icons.check_circle : Icons.remove_circle,
                          size: 13,
                          color: c.ok
                              ? HackerColors.primary
                              : HackerColors.muted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${c.endpoint}  ->  ${c.result}',
                            style: const TextStyle(
                                fontSize: 11, color: HackerColors.text),
                          ),
                        ),
                      ]),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          HudPanel(
            title: 'needs an account',
            accent: HackerColors.muted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final cap in IgSnapshot.lockedCapabilities)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('- $cap',
                        style: const TextStyle(
                            fontSize: 11, color: HackerColors.muted)),
                  ),
                const SizedBox(height: 6),
                Text(IgSnapshot.lockedReason,
                    style: const TextStyle(
                        fontSize: 11, color: HackerColors.text)),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        HudPanel(
          title: 'account route',
          trailing: 'OFF',
          accent: HackerColors.danger,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'TRACE has no Instagram account and has never signed in to '
                'one. Using an account would let the app read the lists above, '
                'and Instagram treats that as automated access: challenges, '
                'blocks and account bans are the usual outcome. It stays off '
                'until you decide it, and which account.',
                style: TextStyle(fontSize: 11, color: HackerColors.text),
              ),
              const SizedBox(height: 8),
              Row(children: [
                const Icon(Icons.lock_outline,
                    size: 14, color: HackerColors.muted),
                const SizedBox(width: 6),
                Text(
                  'No account connected',
                  style: TextStyle(
                      fontSize: 11, color: HackerColors.muted.withValues(alpha: 0.9)),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statePanel(IgSnapshot snap) {
    final (label, color) = switch (snap.state) {
      IgState.profileData => ('PROFILE READ', HackerColors.primary),
      IgState.loginRequired => ('LOGIN REQUIRED', HackerColors.accent),
      IgState.networkError => ('NO ANSWER', HackerColors.danger),
      IgState.accountRouteOff => ('ROUTE OFF', HackerColors.muted),
    };
    return HudPanel(
      title: '@${snap.handle}',
      trailing: label,
      accent: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (snap.displayName != null)
            Text(snap.displayName!,
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: HackerColors.text)),
          if (snap.bio != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(snap.bio!,
                  style: const TextStyle(
                      fontSize: 11, color: HackerColors.text)),
            ),
          if (snap.followers != null || snap.following != null || snap.posts != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${snap.followers ?? '-'} followers   '
                '${snap.following ?? '-'} following   '
                '${snap.posts ?? '-'} posts',
                style: const TextStyle(
                    fontSize: 11, color: HackerColors.primary),
              ),
            ),
          if (snap.note != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(snap.note!,
                  style: const TextStyle(
                      fontSize: 11, color: HackerColors.muted)),
            ),
        ],
      ),
    );
  }
}
