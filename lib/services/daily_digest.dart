/*
* Résumé des soins d'une journée : ce qui est dû ce jour-là (et les retards).
* Sert à la notification quotidienne groupée et à l'écran « Aujourd'hui ».
*
* Règles :
* - Arrosage : dû ce jour-là ou en retard, rappelé tous les jours.
* - Engrais, rempotage : le jour prévu, puis une fois par semaine (dimanche) s'ils sont en retard.
*   Selon la saison : pas d'engrais pendant le repos de la plante, rempotage seulement pendant sa
*   période conseillée. Une période ratée ne s'accumule pas en retard : elle attend la suivante.
* - Tâches du mois (semis, mise en terre, récolte, taille) : le 1er du mois et le dimanche.
*/

import '../models/calendar_task.dart';
import '../models/plant.dart';
import 'task_service.dart';

class DigestEntry {
  final Plant plant;
  final int daysLate; // 0 = prévu ce jour-là

  const DigestEntry(this.plant, this.daysLate);
}

class DailyDigest {
  final DateTime day;
  final List<DigestEntry> water;
  final List<DigestEntry> fertilizer;
  final List<DigestEntry> repot;
  final List<CalendarTask> monthTasks;

  const DailyDigest({
    required this.day,
    this.water = const [],
    this.fertilizer = const [],
    this.repot = const [],
    this.monthTasks = const [],
  });

  int get careCount => water.length + fertilizer.length + repot.length;
  bool get isEmpty => careCount == 0 && monthTasks.isEmpty;
  int get lateCount => [...water, ...fertilizer, ...repot].where((e) => e.daysLate > 0).length;

  /// Titre de la notification.
  String get title {
    if (careCount == 0) return "📅 Au jardin ce mois-ci";
    return careCount == 1 ? "🌿 1 soin aujourd'hui" : "🌿 $careCount soins aujourd'hui";
  }

  /// Ligne affichée quand la notification est repliée :
  /// « 💧 Monstera, Pothos · 🌱 Ficus + 2 en attente ».
  String get summary {
    // Ce qui est prévu ce jour-là, par type ; les retards sont seulement comptés
    String? part(String emoji, List<DigestEntry> entries, int max) {
      final due = entries.where((e) => e.daysLate == 0).toList();
      return due.isEmpty ? null : "$emoji ${_names(due, max: max)}";
    }

    final parts = [
      part("💧", water, 3),
      part("🌱", fertilizer, 2),
      part("🪴", repot, 2),
    ].whereType<String>();
    var text = parts.join(' · ');
    final late = lateCount;
    if (late > 0) text = text.isEmpty ? "$late en attente" : "$text + $late en attente";
    if (text.isEmpty && monthTasks.isNotEmpty) text = _monthText(max: 3);
    return text;
  }

  /// Détail (notification dépliée), une ligne par type de soin.
  List<String> get lines => [
        if (water.isNotEmpty) "💧 Arroser : ${_detailed(water)}",
        if (fertilizer.isNotEmpty) "🌱 Engrais : ${_detailed(fertilizer)}",
        if (repot.isNotEmpty) "🪴 Rempoter : ${_detailed(repot)}",
        if (monthTasks.isNotEmpty) "📅 Ce mois-ci : ${_monthText(max: 6)}",
      ];

  static String _names(List<DigestEntry> entries, {required int max}) {
    final names = entries.map((e) => e.plant.displayName).toList();
    if (names.length <= max) return names.join(', ');
    return "${names.take(max).join(', ')}…";
  }

  static String _detailed(List<DigestEntry> entries) => entries
      .map((e) => e.daysLate > 0 ? "${e.plant.displayName} (${e.daysLate} j de retard)" : e.plant.displayName)
      .join(', ');

  String _monthText({required int max}) {
    final items = monthTasks.map((t) => "${monthTaskVerb(t.type)} ${t.plant.displayName}").toList();
    if (items.length <= max) return items.join(', ');
    return "${items.take(max).join(', ')}…";
  }
}

/// Verbe d'une tâche du mois : « semer Tomate ».
String monthTaskVerb(TaskType type) => switch (type) {
      TaskType.sow => "semer",
      TaskType.planting => "mettre en terre",
      TaskType.harvest => "récolter",
      TaskType.prune => "tailler",
      TaskType.wintering => "protéger",
      TaskType.repot => "rempoter",
      TaskType.fertilizer => "nourrir",
      TaskType.water => "arroser",
    };

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Le dimanche et le 1er du mois, on rappelle aussi ce qui traîne.
bool isWeeklyReminderDay(DateTime day) => day.weekday == DateTime.sunday || day.day == 1;

/// Construit le résumé d'une journée. Les plantes doivent être vivantes (DatabaseService.getPlants).
DailyDigest buildDigest(
  List<Plant> plants,
  DateTime day, {
  bool water = true,
  bool fertilizer = true,
  bool repot = true,
  bool monthTasks = true,
  bool full = false, // Écran « Aujourd'hui » : tout ce qui est en attente, chaque jour
  LastDone lastDone = const {}, // Journal : tâches de saison déjà faites
}) {
  final today = _dateOnly(day);
  final weekly = isWeeklyReminderDay(today);

  int? lateness(DateTime due) {
    final d = _dateOnly(due);
    if (d.isAfter(today)) return null; // Pas encore
    return today.difference(d).inDays;
  }

  final waterList = <DigestEntry>[];
  final fertList = <DigestEntry>[];
  final repotList = <DigestEntry>[];

  for (final plant in plants) {
    if (plant.isArchived) continue;
    final growing = plant.lifecycleStage != 'seed';

    if (water && growing && plant.trackWatering && plant.effectiveWaterFrequency > 0) {
      final late = lateness(plant.nextWateringDate);
      if (late != null) waterList.add(DigestEntry(plant, late));
    }
    // Engrais et rempotage selon la saison : pas pendant le repos, pas hors période de rempotage
    if (fertilizer && growing) {
      final due = TaskService.fertilizerDue(plant, today);
      final late = due == null ? null : lateness(due);
      if (late != null && (late == 0 || weekly || full)) fertList.add(DigestEntry(plant, late));
    }
    if (repot && growing) {
      final due = TaskService.repotDue(plant, today);
      final late = due == null ? null : lateness(due);
      if (late != null && (late == 0 || weekly || full)) repotList.add(DigestEntry(plant, late));
    }
  }

  // Les plus en retard d'abord, puis par nom
  int order(DigestEntry a, DigestEntry b) {
    final c = b.daysLate.compareTo(a.daysLate);
    return c != 0 ? c : a.plant.displayName.toLowerCase().compareTo(b.plant.displayName.toLowerCase());
  }

  waterList.sort(order);
  fertList.sort(order);
  repotList.sort(order);

  var month = <CalendarTask>[];
  if (monthTasks && (weekly || full)) {
    const kinds = {TaskType.sow, TaskType.planting, TaskType.harvest, TaskType.prune};
    month = TaskService()
        .seasonalTasks(plants, today.month, today.year, lastDone: lastDone)
        .where((t) => kinds.contains(t.type))
        .toList();
  }

  return DailyDigest(day: today, water: waterList, fertilizer: fertList, repot: repotList, monthTasks: month);
}
