import 'package:flutter/material.dart';

import '../core/apify_provider.dart';
import '../core/email_search.dart';
import '../core/helper_client.dart';
import '../core/person_search_settings.dart';
import '../core/token_store.dart';
import '../core/username_search.dart';
import '../core/about_me.dart';
import '../core/reports.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'dossier_screen.dart';
import 'reports_view.dart';
import 'email_search_view.dart';
import 'instagram_screen.dart';
import 'person_search_screen.dart';

/// DOSSIER: the merged section. Name, Email and Username (the original
/// DOSSIER username checks, unchanged) in one place. Paid switch on Name and
/// Email: ON = paid sources added, OFF = free sources only.
class DossierHubScreen extends StatefulWidget {
  const DossierHubScreen({
    super.key,
    required this.catalog,
    this.apifyStore,
    this.helperAddress,
    this.helperSecret,
    this.reportDir,
  });
  final SiteCatalog catalog;
  final TokenStore? apifyStore;
  final TokenStore? helperAddress;
  final TokenStore? helperSecret;

  /// Test hook; the app uses its private documents folder.
  final Directory? reportDir;

  @override
  State<DossierHubScreen> createState() => _DossierHubScreenState();
}

class _DossierHubScreenState extends State<DossierHubScreen> {
  late final TokenStore _apify = widget.apifyStore ?? SecureTokenStore();
  late final TokenStore _addr = widget.helperAddress ??
      SecureTokenStore(null, 'helper_address');
  late final TokenStore _sec =
      widget.helperSecret ?? SecureTokenStore(null, 'helper_secret');
  late final HelperClient _helper = HelperClient(config: () async {
    final a = await _addr.read();
    final s = await _sec.read();
    if (a == null || s == null) return null;
    return HelperConfig(a, s);
  });
  AboutMe _about = AboutMe.defaults;
  ReportStore? _reports;
  int _reportVersion = 0;
  bool? _paidName;
  bool _paidEmail = false;
  String _helperStatus = 'Laptop helper: not set up';

  @override
  void initState() {
    super.initState();
    PersonSearchSettings.loadApify().then((v) {
      if (mounted) setState(() => _paidName = v);
    });
    _refreshHelper();
    AboutMeStore.load().then((a) {
      if (mounted) setState(() => _about = a);
    });
    _openReports();
  }

  Future<void> _openReports() async {
    final d = widget.reportDir ??
        Directory('${(await getApplicationDocumentsDirectory()).path}/reports');
    if (mounted) setState(() => _reports = ReportStore(d));
  }

  Future<void> _saveReport(String kind, String title, String text) async {
    final st = _reports;
    if (st == null) return;
    await st.save(kind, title, text);
    if (!mounted) return;
    setState(() => _reportVersion++);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved to REPORTS')));
  }

  Future<void> _editAbout() async {
    final f = <String, String>{
      'names': _about.names.join(', '),
      'college': _about.college.join(', '),
      'city': _about.city.join(', '),
      'course': _about.course.join(', '),
      'interests': _about.interests.join(', '),
      'handles': _about.handles.join(', '),
    };
    const labels = {
      'names': 'Your names',
      'college': 'College (words in a bio)',
      'city': 'City',
      'course': 'Course / year',
      'interests': 'Interests',
      'handles': 'Your own handles',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('About me'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
              'Stays on this phone. Used only to rank results. Separate '
              'items with commas.',
              style: TextStyle(fontSize: 11),
            ),
            for (final k in labels.keys)
              TextFormField(
                key: Key('about-$k'),
                initialValue: f[k],
                onChanged: (v) => f[k] = v,
                decoration: InputDecoration(labelText: labels[k]),
              ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CANCEL')),
          TextButton(
              key: const Key('about-save'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('SAVE')),
        ],
      ),
    );
    if (ok != true) return;
    final a = AboutMe(
      names: AboutMe.parseList(f['names']!),
      college: AboutMe.parseList(f['college']!),
      city: AboutMe.parseList(f['city']!),
      course: AboutMe.parseList(f['course']!),
      interests: AboutMe.parseList(f['interests']!),
      handles: AboutMe.parseList(f['handles']!),
    );
    await AboutMeStore.save(a);
    if (mounted) setState(() => _about = a);
  }

  Future<void> _refreshHelper() async {
    final a = await _addr.read();
    if (!mounted) return;
    setState(() => _helperStatus = a == null
        ? 'Laptop helper: not set up'
        : 'Laptop helper: $a (tap to change or test)');
  }

  Future<void> _helperDialog() async {
    var addr = await _addr.read() ?? '';
    var sec = '';
    String? msg;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Laptop helper'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              key: const Key('helper-addr'),
              initialValue: addr,
              onChanged: (v) => addr = v.trim(),
              decoration: const InputDecoration(
                  hintText: 'http://192.168.1.20:8765'),
            ),
            TextField(
              key: const Key('helper-secret'),
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (v) => sec = v.trim(),
              decoration: const InputDecoration(
                  hintText: 'Secret (leave empty to keep saved)'),
            ),
            if (msg != null) Text(msg!),
          ]),
          actions: [
            TextButton(
              onPressed: () async {
                await _addr.clear();
                await _sec.clear();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('REMOVE'),
            ),
            TextButton(
              key: const Key('helper-save'),
              onPressed: () async {
                if (addr.isNotEmpty) await _addr.write(addr);
                if (sec.isNotEmpty) await _sec.write(sec);
                try {
                  final h = await _helper.health();
                  set(() => msg =
                      'Connected. maigret: ${h['maigret']}, holehe: ${h['holehe']}');
                } on HelperException catch (e) {
                  set(() => msg = e.message);
                }
              },
              child: const Text('SAVE + TEST'),
            ),
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('CLOSE')),
          ],
        ),
      ),
    );
    await _refreshHelper();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('DOSSIER'),
          bottom: const TabBar(tabs: [
            Tab(text: 'NAME'),
            Tab(text: 'EMAIL'),
            Tab(text: 'USERNAME'),
            Tab(text: 'INSTAGRAM'),
            Tab(text: 'REPORTS'),
          ]),
        ),
        body: Column(children: [
          ListTile(
            key: const Key('helper-tile'),
            dense: true,
            title: Text(_helperStatus,
                style: const TextStyle(fontSize: 11)),
            trailing: const Text('SETUP'),
            onTap: _helperDialog,
          ),
          Expanded(
            child: TabBarView(children: [
              _paidName == null
                  ? const SizedBox()
                  : PersonSearchScreen(
                      embedded: true,
                      aboutMe: _about,
                      onEditAbout: _editAbout,
                      onSaveReport: _saveReport,
                      providers: [MaigretNameProvider(_helper)],
                      tokenStore: _apify,
                      apifyProvider:
                          ApifyProvider(tokenSupplier: _apify.read),
                      initialApifyOn: _paidName!,
                      onApifyChanged: PersonSearchSettings.saveApify,
                    ),
              EmailSearchView(
                sources: [
                  GravatarSource(),
                  HoleheSource(_helper),
                  MaigretEmailSource(_helper),
                ],
                initialPaidOn: _paidEmail,
                onPaidChanged: (v) => _paidEmail = v,
                onSaveReport: _saveReport,
              ),
              DossierScreen(catalog: widget.catalog, onSaveReport: _saveReport),
              const InstagramScreen(),
              _reports == null
                  ? const SizedBox()
                  : ReportsView(store: _reports!, version: _reportVersion),
            ]),
          ),
        ]),
      ),
    );
  }
}
