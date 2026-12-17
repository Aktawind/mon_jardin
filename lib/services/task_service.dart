/*
* Calcul des tâches du calendrier.
*
* Deux sortes de tâches :
* - à date précise, calculées (arrosage, engrais, rempotage) ;
* - de saison, issues de l'encyclopédie (semis, mise en terre, récolte, taille, période de rempotage).
*
* Une tâche de saison se déroule sur une « période » : une suite de mois consécutifs, qui peut
* passer d'une année à l'autre (novembre → février) et une espèce peut en avoir plusieurs
* (février-mars et septembre-octobre). Une tâche faite (journal) disparaît jusqu'à la période
* suivante ; pour la taille, jusqu'à la période située N ans plus tard (fréquence de la plante).
*/

import '../models/calendar_task.dart';
import '../models/plant.dart';
import 'encyclopedia_service.dart';

/// Date de la dernière fois que chaque action a été faite : { idPlante : { type : date } }.
typedef LastDone = Map<String, Map<String, DateTime>>;

class TaskService {
  // --- PÉRIODES DE SAISON ---

  /// Découpe une liste de mois en périodes consécutives, en tenant compte du passage
  /// décembre → janvier. Ex : [1, 2, 11, 12] → [[11, 12, 1, 2]] ; [2, 3, 9, 10] → [[2, 3], [9, 10]].
  static List<List<int>> monthRuns(List<int> months) {
    final set = months.where((m) => m >= 1 && m <= 12).toSet();
    if (set.isEmpty) return [];
    if (set.length == 12) return [List.generate(12, (i) => i + 1)];
    int prev(int m) => m == 1 ? 12 : m - 1;
    int next(int m) => m == 12 ? 1 : m + 1;
    final starts = set.where((m) => !set.contains(prev(m))).toList()..sort();
    return [
      for (final start in starts)
        [for (var m = start; set.contains(m); m = next(m)) m],
    ];
  }

  /// Période contenant [month], ou null.
  static List<int>? runContaining(List<int> months, int month) {
    for (final run in monthRuns(months)) {
      if (run.contains(month)) return run;
    }
    return null;
  }

  /// Début (1er jour) de l'occurrence de [run] qui contient le mois [month] de l'année [year].
  static DateTime runStart(List<int> run, int month, int year) {
    final start = run.first;
    // Période à cheval sur deux années : en janvier, elle a commencé l'année d'avant
    return start <= month ? DateTime(year, start) : DateTime(year - 1, start);
  }

  /// Une tâche de saison est-elle à faire pour l'occurrence qui commence à [start] ?
  /// [everyYears] : 1 = chaque année, 2 = une année sur deux… ; 0 = jamais.
  static bool seasonalDue(DateTime? lastDone, DateTime start, {int everyYears = 1}) {
    if (everyYears <= 0) return false;
    if (lastDone == null) return true;
    // Faite pendant cette période, ou moins de N ans avant : pas encore
    return lastDone.isBefore(DateTime(start.year - (everyYears - 1), start.month));
  }

  static DateTime? _last(LastDone lastDone, Plant plant, String type) => lastDone[plant.id]?[type];

  static const List<String> _monthNames = [
    "janvier", "février", "mars", "avril", "mai", "juin",
    "juillet", "août", "septembre", "octobre", "novembre", "décembre",
  ];

  /// « jusqu'en octobre », ou « en mars » pour une période d'un seul mois.
  static String periodText(List<int> run) =>
      run.length == 1 ? "En ${_monthNames[run.first - 1]}" : "Jusqu'en ${_monthNames[run.last - 1]}";

  // --- TÂCHES DE SAISON D'UN MOIS ---

  /// Semis, mise en terre, récolte, taille et période de rempotage à faire pendant ce mois.
  List<CalendarTask> seasonalTasks(List<Plant> plants, int month, int year, {LastDone lastDone = const {}}) {
    final tasks = <CalendarTask>[];
    final endOfMonth = DateTime(year, month + 1, 0);

    for (final plant in plants) {
      if (plant.isArchived) continue;
      final data = EncyclopediaService().getData(plant.species);
      if (data == null) continue;

      // Graine : seul le semis compte
      if (plant.lifecycleStage == 'seed') {
        final run = runContaining(data.sowingMonths, month);
        if (run != null) {
          tasks.add(CalendarTask(plant: plant, type: TaskType.sow, title: "Semis", subtitle: periodText(run)));
        }
        continue;
      }

      // Mise en terre : potager, pas encore en terre
      if (plant.location == 'Potager' && plant.lifecycleStage != 'planted') {
        final run = runContaining(data.plantingMonths, month);
        if (run != null) {
          tasks.add(CalendarTask(plant: plant, type: TaskType.planting, title: "Mise en pleine terre", subtitle: periodText(run)));
        }
      }

      // Récolte : en terre, pas encore notée pour cette période
      if (plant.lifecycleStage == 'planted') {
        final run = runContaining(data.harvestMonths, month);
        if (run != null && seasonalDue(_last(lastDone, plant, 'harvest'), runStart(run, month, year))) {
          tasks.add(CalendarTask(plant: plant, type: TaskType.harvest, title: "Récolte", subtitle: periodText(run)));
        }
      }

      // Taille : selon la fréquence de la plante (tous les N ans)
      final prune = runContaining(data.pruningMonths, month);
      if (prune != null &&
          seasonalDue(_last(lastDone, plant, 'prune'), runStart(prune, month, year), everyYears: plant.pruneEveryYears)) {
        tasks.add(CalendarTask(plant: plant, type: TaskType.prune, title: "Taille", subtitle: periodText(prune)));
      }

      // Période de rempotage : seulement si le rempotage est dû (fréquence de la plante)
      if (plant.trackRepotting && plant.repottingFreq > 0 && !plant.nextRepottingDate.isAfter(endOfMonth)) {
        final run = runContaining(data.repottingMonths, month);
        if (run != null) {
          tasks.add(CalendarTask(plant: plant, type: TaskType.repot, title: "Rempotage", subtitle: periodText(run)));
        }
      }
    }
    return tasks;
  }

  // --- VUE MOIS ---

  // Tâches de saison + engrais / rempotage datés tombant dans le mois
  List<CalendarTask> getTasksForMonth(List<Plant> myPlants, int month, int year, {LastDone lastDone = const {}}) {
    final tasks = seasonalTasks(myPlants, month, year, lastDone: lastDone);
    final seasonalRepot = tasks.where((t) => t.type == TaskType.repot).map((t) => t.plant.id).toSet();

    for (final plant in myPlants) {
      if (plant.isArchived || plant.lifecycleStage == 'seed') continue;

      if (plant.trackWatering && _inMonth(plant.nextWateringDate, month, year)) {
        tasks.add(CalendarTask(
          plant: plant,
          type: TaskType.water,
          title: "Arrosage prévu",
          subtitle: "Le ${plant.nextWateringDate.day}",
          specificDate: plant.nextWateringDate,
        ));
      }
      if (plant.trackFertilizer && plant.fertilizerFreq > 0 && _inMonth(plant.nextFertilizingDate, month, year)) {
        tasks.add(CalendarTask(
          plant: plant,
          type: TaskType.fertilizer,
          title: "Apport d'engrais",
          subtitle: "Pour soutenir la croissance.",
          specificDate: plant.nextFertilizingDate,
        ));
      }
      // Rempotage daté, si l'espèce n'a pas de période conseillée
      if (plant.trackRepotting &&
          plant.repottingFreq > 0 &&
          !seasonalRepot.contains(plant.id) &&
          _inMonth(plant.nextRepottingDate, month, year)) {
        tasks.add(CalendarTask(
          plant: plant,
          type: TaskType.repot,
          title: "Rempotage",
          subtitle: "Prévu ce mois-ci",
          specificDate: plant.nextRepottingDate,
        ));
      }
    }

    // Tâches datées d'abord, par date
    tasks.sort((a, b) {
      if (a.specificDate != null && b.specificDate != null) return a.specificDate!.compareTo(b.specificDate!);
      if (a.specificDate != null) return -1;
      if (b.specificDate != null) return 1;
      return 0;
    });
    return tasks;
  }

  // --- VUE JOUR / SEMAINE ---

  /// Tâches datées de ce jour. Pour aujourd'hui, ajoute les retards et les tâches de saison du mois.
  List<CalendarTask> getTasksForDay(List<Plant> myPlants, DateTime date, {LastDone lastDone = const {}}) {
    final tasks = <CalendarTask>[];
    final day = DateTime(date.year, date.month, date.day);
    final now = DateTime.now();
    final isToday = isSameDay(day, now);

    String when(DateTime due) {
      final late = day.difference(DateTime(due.year, due.month, due.day)).inDays;
      return late > 0 ? "En retard de $late j" : "Prévu aujourd'hui";
    }

    bool dueOn(DateTime due) {
      final d = DateTime(due.year, due.month, due.day);
      return isToday ? !d.isAfter(day) : d == day;
    }

    for (final plant in myPlants) {
      if (plant.isArchived || plant.lifecycleStage == 'seed') continue;

      if (plant.trackWatering && plant.effectiveWaterFrequency > 0 && dueOn(plant.nextWateringDate)) {
        tasks.add(CalendarTask(
          plant: plant,
          type: TaskType.water,
          title: "Arrosage",
          subtitle: isToday ? when(plant.nextWateringDate) : "Cycle de ${plant.effectiveWaterFrequency} jours",
          specificDate: plant.nextWateringDate,
        ));
      }
      if (plant.trackFertilizer && plant.fertilizerFreq > 0 && dueOn(plant.nextFertilizingDate)) {
        tasks.add(CalendarTask(
          plant: plant,
          type: TaskType.fertilizer,
          title: "Engrais",
          subtitle: isToday ? when(plant.nextFertilizingDate) : "Prévu ce jour",
          specificDate: plant.nextFertilizingDate,
        ));
      }
      if (plant.trackRepotting && plant.repottingFreq > 0 && dueOn(plant.nextRepottingDate)) {
        tasks.add(CalendarTask(
          plant: plant,
          type: TaskType.repot,
          title: "Rempotage",
          subtitle: isToday ? when(plant.nextRepottingDate) : "Prévu ce jour",
          specificDate: plant.nextRepottingDate,
        ));
      }
    }

    // Aujourd'hui : aussi les travaux de saison du mois (sauf rempotage, déjà compté ci-dessus)
    if (isToday) {
      final repotted = tasks.where((t) => t.type == TaskType.repot).map((t) => t.plant.id).toSet();
      tasks.addAll(seasonalTasks(myPlants, day.month, day.year, lastDone: lastDone)
          .where((t) => !(t.type == TaskType.repot && repotted.contains(t.plant.id))));
    }
    return tasks;
  }

  // --- VUE ANNÉE ---

  /// { mois : tâches qui commencent ce mois-là }. Chaque période apparaît à son mois de début.
  Map<int, List<CalendarTask>> getTasksForYear(List<Plant> myPlants, int year, {LastDone lastDone = const {}}) {
    final yearMap = {for (var i = 1; i <= 12; i++) i: <CalendarTask>[]};

    void addRuns(Plant plant, List<int> months, TaskType type, String title, {bool Function(List<int> run, DateTime start)? due}) {
      for (final run in monthRuns(months)) {
        // Occurrence qui commence pendant l'année affichée
        final start = DateTime(year, run.first);
        if (due != null && !due(run, start)) continue;
        yearMap[run.first]!.add(CalendarTask(plant: plant, type: type, title: title, subtitle: periodText(run)));
      }
    }

    for (final plant in myPlants) {
      if (plant.isArchived) continue;
      final data = EncyclopediaService().getData(plant.species);
      if (data == null) continue;

      // Rempotage : l'année où il est dû, à la période conseillée (ou au mois calculé)
      if (plant.trackRepotting && plant.repottingFreq > 0) {
        final next = plant.nextRepottingDate;
        if (data.repottingMonths.isNotEmpty) {
          final currentYear = DateTime.now().year;
          addRuns(plant, data.repottingMonths, TaskType.repot, "Rempotage", due: (run, start) {
            final runEnd = DateTime(year, run.first + run.length, 0);
            // Dû cette année-là ; un retard des années passées s'affiche sur l'année en cours
            return !next.isAfter(runEnd) && (next.year == year || (next.year < year && year == currentYear));
          });
        } else if (next.year == year) {
          yearMap[next.month]!.add(CalendarTask(plant: plant, type: TaskType.repot, title: "Rempotage", subtitle: "Prévu ce mois-ci"));
        }
      }

      // Taille : selon la fréquence et la dernière taille
      addRuns(plant, data.pruningMonths, TaskType.prune, "Taille",
          due: (run, start) => seasonalDue(_last(lastDone, plant, 'prune'), start, everyYears: plant.pruneEveryYears));

      if (plant.lifecycleStage == 'seed') {
        addRuns(plant, data.sowingMonths, TaskType.sow, "Semis");
      }
      if (plant.location == 'Potager') {
        if (plant.lifecycleStage != 'planted') {
          addRuns(plant, data.plantingMonths, TaskType.planting, "Mise en terre");
        }
        addRuns(plant, data.harvestMonths, TaskType.harvest, "Récoltes",
            due: (run, start) => seasonalDue(_last(lastDone, plant, 'harvest'), start));
      }
    }
    return yearMap;
  }

  // --- RETARDS ---

  // Arrosages en retard (avant aujourd'hui)
  List<CalendarTask> getOverdueTasks(List<Plant> myPlants) {
    final overdue = <CalendarTask>[];
    final now = DateTime.now();
    final todayMidnight = DateTime(now.year, now.month, now.day);

    for (final plant in myPlants) {
      // Plantes non suivies (ex: extérieur), en graine ou en souvenir : rien à réclamer
      if (plant.isArchived || !plant.trackWatering || plant.lifecycleStage == 'seed') continue;
      if (plant.nextWateringDate.isBefore(todayMidnight)) {
        final daysLate = todayMidnight.difference(plant.nextWateringDate).inDays;
        overdue.add(CalendarTask(
          plant: plant,
          type: TaskType.water,
          title: "En retard !",
          subtitle: "$daysLate jours de retard",
          specificDate: plant.nextWateringDate,
        ));
      }
    }
    return overdue;
  }

  bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  static bool _inMonth(DateTime d, int month, int year) => d.month == month && d.year == year;
}
