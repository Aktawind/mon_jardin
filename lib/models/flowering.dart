/*
* Texte court de floraison pour la fiche d'une plante : « En fleurs jusqu'en
* juin » ou « Floraison : avril à juin », à partir des mois de l'encyclopédie.
*/

const _months = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre',
];

/// Les périodes de floraison, mois consécutifs regroupés (décembre et janvier
/// se suivent) : [[4, 5, 6]] ou [[11, 12, 1, 2]].
List<List<int>> floweringRuns(List<int> months) {
  final set = months.where((m) => m >= 1 && m <= 12).toSet();
  if (set.isEmpty) return [];
  if (set.length == 12) return [List.generate(12, (i) => i + 1)];
  final runs = <List<int>>[];
  for (final m in set) {
    final prev = m == 1 ? 12 : m - 1;
    if (set.contains(prev)) continue; // pas un début de période
    final run = <int>[m];
    var next = m == 12 ? 1 : m + 1;
    while (set.contains(next)) {
      run.add(next);
      next = next == 12 ? 1 : next + 1;
    }
    runs.add(run);
  }
  runs.sort((a, b) => a.first.compareTo(b.first));
  return runs;
}

String _span(List<int> run) =>
    run.length == 1 ? _months[run.first - 1] : '${_months[run.first - 1]} à ${_months[run.last - 1]}';

String _until(int month) => "jusqu'en ${_months[month - 1]}";

/// Résumé affiché près de la photo, ou null si la plante ne fleurit pas.
String? floweringSummary(List<int> months, DateTime now) {
  final runs = floweringRuns(months);
  if (runs.isEmpty) return null;
  if (runs.first.length == 12) return 'En fleurs toute l\'année';
  final current = runs.where((r) => r.contains(now.month)).firstOrNull;
  if (current != null) {
    return current.last == now.month ? 'En fleurs ce mois-ci' : 'En fleurs ${_until(current.last)}';
  }
  return 'Floraison : ${runs.map(_span).join(' et ')}';
}
