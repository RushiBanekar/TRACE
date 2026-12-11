// Manual live probe (host, plain HTTP, public organisation name only).
import 'package:workbench/core/person_search.dart';
import 'package:workbench/core/web_index_provider.dart';

Future<void> main(List<String> a) async {
  final name = a.isEmpty ? 'NASA' : a.first;
  final p = WebIndexProvider(GoogleHtmlBackend());
  for (final pl in Platform.values) {
    final r = await p.search(pl, name, limit: 10);
    print('${pl.name}: ${r.accessProblem != null ? 'NO ACCESS: ${r.accessProblem}' : '${r.candidates.length} candidate(s): ${r.candidates.map((c) => c.username).join(', ')}'}');
  }
}
