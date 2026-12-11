/// Person search core: one full name, four platforms, several candidates each.
///
/// Provider-agnostic on purpose. No live source is wired in here; providers
/// plug in behind [PersonSearchProvider] and can be replaced without touching
/// the UI or the merge rules. Nothing in this file performs network access.
///
/// Rules baked in (from docs/person-search-requirements.md):
/// - Every candidate names its source. Nothing is synthesized.
/// - A name alone does not identify a person: candidates stay separate. Two
///   candidates are the same only when platform AND normalized handle match.
///   Candidates on different platforms are never merged.
/// - Each platform reports exactly one state: checked / notAccessible /
///   notFound. A blocked, errored or unrecognised response is notAccessible,
///   never notFound. Zero rows from a working source is notFound.
/// - Missing fields stay null. A missing bio or photo is shown as missing.
library;

enum Platform { instagram, facebook, x, linkedin }

enum SourceState {
  /// The source answered and returned at least one candidate.
  checked,

  /// No access: blocked, challenged, rate limited, failed or unconfigured.
  notAccessible,

  /// The source answered normally and returned no candidate.
  notFound,
}

class PersonCandidate {
  PersonCandidate({
    required this.platform,
    required this.username,
    required this.sourceName,
    this.displayName,
    this.profileUrl,
    this.photoUrl,
    this.bio,
    this.extraText = const [],
    this.sourceUrl,
  });

  final Platform platform;

  /// Handle or profile slug as the platform shows it.
  final String username;
  final String? displayName;
  final String? profileUrl;

  /// Remote image URL only. Photos are never downloaded in bulk and no face
  /// matching is done on them.
  final String? photoUrl;
  final String? bio;

  /// Other public text (headline, location, follower counts as text).
  final List<String> extraText;

  /// Which provider produced this row, for the source log.
  final String sourceName;
  final String? sourceUrl;

  String get key => '${platform.name}:${normalizeHandle(username)}';

  /// Names the fields this candidate lacks, so the UI can say so.
  List<String> get missingFields => [
        if (photoUrl == null || photoUrl!.isEmpty) 'photo',
        if (bio == null || bio!.isEmpty) 'bio',
      ];
}

String normalizeHandle(String h) {
  var s = h.trim().toLowerCase();
  if (s.startsWith('@')) s = s.substring(1);
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

class PlatformOutcome {
  PlatformOutcome(this.platform, this.state, this.candidates, this.notes);

  final Platform platform;
  final SourceState state;
  final List<PersonCandidate> candidates;

  /// Source log lines: which provider answered, why access failed.
  final List<String> notes;
}

class ProviderResult {
  ProviderResult.rows(this.candidates)
      : accessProblem = null;
  ProviderResult.noAccess(String this.accessProblem) : candidates = const [];

  final List<PersonCandidate> candidates;

  /// Non-null when the provider could not answer.
  final String? accessProblem;
}

abstract class PersonSearchProvider {
  String get name;
  Set<Platform> get platforms;

  /// Must return [ProviderResult.noAccess] for any block, challenge, quota,
  /// HTTP error or response it does not recognise. Returning empty rows means
  /// "answered, found none".
  Future<ProviderResult> search(Platform platform, String fullName,
      {int limit = 10});
}

class PersonSearchReport {
  PersonSearchReport(this.query, this.outcomes);

  final String query;
  final Map<Platform, PlatformOutcome> outcomes;
}

class PersonSearch {
  PersonSearch(this.providers);

  final List<PersonSearchProvider> providers;

  /// One name, reused for every platform. Providers run in the given order;
  /// duplicates inside one platform (same handle) keep the richest row.
  Future<PersonSearchReport> run(String fullName, {int limit = 10}) async {
    final name = fullName.trim().replaceAll(RegExp(r'\s+'), ' ');
    final out = <Platform, PlatformOutcome>{};
    for (final p in Platform.values) {
      final rows = <String, PersonCandidate>{};
      final notes = <String>[];
      var answered = false;
      var tried = false;
      for (final prov in providers.where((v) => v.platforms.contains(p))) {
        tried = true;
        ProviderResult r;
        try {
          r = await prov.search(p, name, limit: limit);
        } catch (e) {
          notes.add('${prov.name}: failed (${e.runtimeType})');
          continue;
        }
        if (r.accessProblem != null) {
          notes.add('${prov.name}: no access (${r.accessProblem})');
          continue;
        }
        answered = true;
        notes.add('${prov.name}: answered, ${r.candidates.length} row(s)');
        for (final c in r.candidates) {
          final old = rows[c.key];
          rows[c.key] = old == null ? c : _richer(old, c);
        }
      }
      if (!tried) notes.add('no provider configured for ${p.name}');
      final list = rows.values.take(limit).toList();
      final state = list.isNotEmpty
          ? SourceState.checked
          : (answered ? SourceState.notFound : SourceState.notAccessible);
      out[p] = PlatformOutcome(p, state, list, notes);
    }
    return PersonSearchReport(name, out);
  }

  static int _score(PersonCandidate c) =>
      (c.photoUrl?.isNotEmpty == true ? 1 : 0) +
      (c.bio?.isNotEmpty == true ? 1 : 0) +
      c.extraText.length;

  static PersonCandidate _richer(PersonCandidate a, PersonCandidate b) =>
      _score(b) > _score(a) ? b : a;
}
