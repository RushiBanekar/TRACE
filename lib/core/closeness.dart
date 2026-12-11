import 'about_me.dart';
import 'person_search.dart';

/// Local, transparent ranking of name-search leads against the user's
/// About-me. Every point has a stated reason. It orders leads; it never
/// proves identity, and it uses no face matching and no follower data.
class Scored {
  Scored(this.candidate, this.score, this.reasons);
  final PersonCandidate candidate;
  final int score;
  final List<String> reasons;
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');

List<String> _tokens(String s) =>
    _norm(s).split(' ').where((t) => t.isNotEmpty).toList();

/// Whole-word (or whole-phrase) match so "VIT" does not hit "visit".
bool containsTerm(String haystack, String term) {
  final h = ' ${_norm(haystack).split(' ').where((t) => t.isNotEmpty).join(' ')} ';
  final t = _norm(term).split(' ').where((x) => x.isNotEmpty).join(' ');
  if (t.isEmpty) return false;
  return h.contains(' $t ');
}

class Closeness {
  static String text(PersonCandidate c) => [
        c.displayName,
        c.bio,
        ...c.extraText,
      ].whereType<String>().join(' | ');

  /// [all] is every candidate of the search (for the cross-platform check).
  static List<Scored> rank(
      String query, AboutMe me, List<PersonCandidate> all) {
    final handleCount = <String, Set<Platform>>{};
    for (final c in all) {
      handleCount
          .putIfAbsent(_norm(normalizeHandle(c.username)).replaceAll(' ', ''),
              () => {})
          .add(c.platform);
    }
    final out = [for (final c in all) _score(query, me, c, handleCount)];
    final order = {for (var i = 0; i < all.length; i++) all[i]: i};
    out.sort((a, b) {
      final d = b.score.compareTo(a.score);
      return d != 0 ? d : order[a.candidate]!.compareTo(order[b.candidate]!);
    });
    return out;
  }

  static Scored _score(String query, AboutMe me, PersonCandidate c,
      Map<String, Set<Platform>> handleCount) {
    var s = 0;
    final why = <String>[];
    final qt = _tokens(query);
    final hay = '${c.displayName ?? ''} ${c.username}';
    final ht = _tokens(hay).toSet();
    final flat = _norm(hay).replaceAll(' ', '');
    final hit = qt.where((t) => ht.contains(t) || flat.contains(t)).length;
    if (qt.isNotEmpty && hit == qt.length) {
      s += 3;
      why.add('name matches');
    } else if (hit > 0) {
      s += 1;
      why.add('name partly matches');
    } else {
      s -= 1;
      why.add('name does not match');
    }
    final body = text(c);
    void terms(List<String> list, int pts, String label) {
      final hits = list.where((t) => containsTerm(body, t)).toList();
      if (hits.isNotEmpty) {
        s += pts;
        why.add('$label: ${hits.take(3).join(', ')}');
      }
    }

    terms(me.college, 3, 'college in profile text');
    terms(me.city, 1, 'city in profile text');
    terms(me.course, 1, 'course in profile text');
    terms(me.interests, 1, 'interest in profile text');
    final h = _norm(normalizeHandle(c.username)).replaceAll(' ', '');
    if (me.handles.any((x) => _norm(x).replaceAll(' ', '') == h)) {
      s += 4;
      why.add('handle is one of yours');
    }
    final n = handleCount[h]?.length ?? 0;
    if (n >= 2) {
      s += 2;
      why.add('same handle on $n platforms');
    }
    return Scored(c, s, why);
  }
}
