/*
* Tri et filtres de la liste des plantes (page d'accueil).
* Logique pure, sans interface, pour pouvoir la tester.
*/

import '../models/plant.dart';

enum PlantSort {
  thirst('À arroser en premier'),
  name('Nom (A → Z)'),
  room('Par pièce / zone'),
  newest('Ajoutées récemment'),
  oldest('Plus anciennes');

  final String label;
  const PlantSort(this.label);

  static PlantSort fromName(String? name) =>
      PlantSort.values.firstWhere((s) => s.name == name, orElse: () => PlantSort.thirst);
}

/// Étapes du potager, dans l'ordre.
const Map<String, String> potagerStages = {
  'seed': 'Graine',
  'seedling': 'Semis',
  'planted': 'En terre',
};

/// Libellé utilisé pour les plantes sans pièce / zone.
const String noRoomLabel = 'Sans pièce';

class PlantFilter {
  final String query;
  final Set<String> rooms; // vide = toutes
  final Set<String> stages; // vide = toutes (potager)
  final bool onlyThirsty;

  const PlantFilter({
    this.query = '',
    this.rooms = const {},
    this.stages = const {},
    this.onlyThirsty = false,
  });

  bool get isActive => query.trim().isNotEmpty || rooms.isNotEmpty || stages.isNotEmpty || onlyThirsty;

  PlantFilter copyWith({String? query, Set<String>? rooms, Set<String>? stages, bool? onlyThirsty}) =>
      PlantFilter(
        query: query ?? this.query,
        rooms: rooms ?? this.rooms,
        stages: stages ?? this.stages,
        onlyThirsty: onlyThirsty ?? this.onlyThirsty,
      );
}

/// Pièce / zone d'une plante, ou [noRoomLabel].
String roomOf(Plant plant) {
  final room = plant.room?.trim() ?? '';
  return room.isEmpty ? noRoomLabel : room;
}

/// La plante réclame-t-elle de l'eau (aujourd'hui ou en retard) ?
bool isThirsty(Plant plant) => wateringTracked(plant) && plant.daysUntilWatering <= 0;

/// L'arrosage de cette plante est-il suivi ?
bool wateringTracked(Plant plant) => plant.trackWatering && plant.lifecycleStage != 'seed';

/// Texte simplifié pour comparer et chercher : minuscules, sans accents.
String normalize(String text) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyyoa';
  final buffer = StringBuffer();
  for (final char in text.toLowerCase().split('')) {
    final i = from.indexOf(char);
    buffer.write(i >= 0 ? to[i] : char);
  }
  return buffer.toString().trim();
}

int _byName(Plant a, Plant b) => normalize(a.displayName).compareTo(normalize(b.displayName));

/// Pièces / zones présentes dans une liste, triées (« Sans pièce » à la fin).
List<String> roomsIn(Iterable<Plant> plants) {
  final rooms = plants.map(roomOf).toSet().toList()
    ..sort((a, b) {
      if (a == noRoomLabel) return 1;
      if (b == noRoomLabel) return -1;
      return normalize(a).compareTo(normalize(b));
    });
  return rooms;
}

/// Applique filtres puis tri.
List<Plant> applyQuery(Iterable<Plant> plants, PlantFilter filter, PlantSort sort) {
  final words = normalize(filter.query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

  final result = plants.where((p) {
    if (filter.onlyThirsty && !isThirsty(p)) return false;
    if (filter.rooms.isNotEmpty && !filter.rooms.contains(roomOf(p))) return false;
    if (filter.stages.isNotEmpty && !filter.stages.contains(p.lifecycleStage)) return false;
    if (words.isNotEmpty) {
      final haystack = normalize('${p.name} ${p.species} ${p.room ?? ''}');
      if (!words.every(haystack.contains)) return false;
    }
    return true;
  }).toList();

  switch (sort) {
    case PlantSort.thirst:
      // Plantes suivies d'abord (la plus assoiffée en tête), puis les autres par nom
      result.sort((a, b) {
        final ta = wateringTracked(a), tb = wateringTracked(b);
        if (ta != tb) return ta ? -1 : 1;
        if (ta) {
          final c = a.daysUntilWatering.compareTo(b.daysUntilWatering);
          if (c != 0) return c;
        }
        return _byName(a, b);
      });
    case PlantSort.name:
      result.sort(_byName);
    case PlantSort.room:
      final order = roomsIn(result);
      result.sort((a, b) {
        final c = order.indexOf(roomOf(a)).compareTo(order.indexOf(roomOf(b)));
        return c != 0 ? c : _byName(a, b);
      });
    case PlantSort.newest:
      result.sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
    case PlantSort.oldest:
      result.sort((a, b) => a.dateAdded.compareTo(b.dateAdded));
  }
  return result;
}

/// Petit texte d'état d'arrosage pour la liste (null si non suivi).
String? wateringLabel(Plant plant) {
  if (!wateringTracked(plant)) return null;
  final days = plant.daysUntilWatering;
  if (days >= 999) return null;
  if (days < 0) return 'Soif depuis ${-days} j';
  if (days == 0) return "À arroser aujourd'hui";
  if (days == 1) return 'Arrosage demain';
  return 'Arrosage dans $days j';
}
