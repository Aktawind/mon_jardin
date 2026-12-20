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

  // --- SOINS DATÉS, RAMENÉS À LEUR SAISON ---
  //
  // Une action ratée ne se fait pas n'importe quand : une fois sa période passée,
  // elle attend la suivante au lieu de s'accumuler en retard.

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Première occurrence d'une période de [months] qui finit au plus tôt à [notBefore].
  /// Renvoie (début, fin) de l'occurrence, ou null si [months] est vide.
  static (DateTime, DateTime)? nextWindow(List<int> months, DateTime notBefore) {
    final runs = monthRuns(months);
    if (runs.isEmpty) return null;
    (DateTime, DateTime)? best;
    for (var y = notBefore.year - 1; y <= notBefore.year + 1; y++) {
      for (final run in runs) {
        final start = DateTime(y, run.first);
        final end = DateTime(y, run.first + run.length, 0); // Dernier jour
        if (end.isBefore(_dateOnly(notBefore))) continue;
        if (best == null || start.isBefore(best.$1)) best = (start, end);
      }
    }
    return best;
  }

  /// Prochain engrais prévu, en tenant compte d'un report (« Pas cette fois ») :
  /// le suivant vient alors un cycle après le report.
  static DateTime fertilizerNext(Plant plant) {
    final next = _dateOnly(plant.nextFertilizingDate);
    final skip = plant.skips[TaskType.fertilizer.name];
    if (skip == null) return next;
    final after = _dateOnly(skip.add(Duration(days: plant.fertilizerFreq)));
    return after.isAfter(next) ? after : next;
  }

  /// Date à partir de laquelle l'engrais est à donner, s'il est à donner [today] ; sinon null.
  /// Pendant le repos de la plante, rien ; un engrais raté avant le repos reprend au réveil.
  static DateTime? fertilizerDue(Plant plant, DateTime today) {
    if (!plant.trackFertilizer || plant.fertilizerFreq <= 0) return null;
    final day = _dateOnly(today);
    final next = fertilizerNext(plant);
    if (next.isAfter(day)) return null;
    // Sans fiche : repos d'hiver par défaut (sinon l'engrais serait proposé tout l'hiver)
    final rest = EncyclopediaService().getData(plant.species)?.winteringMonths ?? EncyclopediaService.defaultRestMonths;
    if (rest.isEmpty) return next;
    if (rest.contains(day.month)) return null; // Au repos
    final growth = [for (var m = 1; m <= 12; m++) if (!rest.contains(m)) m];
    final run = runContaining(growth, day.month)!;
    final start = runStart(run, day.month, day.year);
    return next.isBefore(start) ? start : next;
  }

  /// Date à partir de laquelle le rempotage est à faire, s'il est à faire [today] ; sinon null.
  /// Seulement pendant la période conseillée : raté, il attend la période suivante.
  static DateTime? repotDue(Plant plant, DateTime today) {
    if (!plant.trackRepotting || plant.repottingFreq <= 0) return null;
    final day = _dateOnly(today);
    final next = _dateOnly(plant.nextRepottingDate);
    if (next.isAfter(day)) return null;
    final window = repotWindow(plant, day);
    if (window == null) {
      // Pas de période conseillée : à la date calculée (sauf si reporté depuis)
      final skip = plant.skips[TaskType.repot.name];
      return skip != null && !skip.isBefore(next) ? null : next;
    }
    if (window.$1.isAfter(day)) return null; // Prochaine période pas encore commencée
    return next.isBefore(window.$1) ? window.$1 : next;
  }

  /// Période (début, fin) où le prochain rempotage est à faire, vu depuis [today] ;
  /// null si l'espèce n'a pas de période conseillée.
  static (DateTime, DateTime)? repotWindow(Plant plant, DateTime today) {
    final months = EncyclopediaService().getData(plant.species)?.repottingMonths ?? EncyclopediaService.defaultRepotMonths;
    if (months.isEmpty || months.length == 12) return null;
    final next = _dateOnly(plant.nextRepottingDate);
    final day = _dateOnly(today);
    var window = nextWindow(months, next.isAfter(day) ? next : day);
    // Reporté pendant cette période : ce sera la suivante
    final skip = plant.skips[TaskType.repot.name];
    if (window != null && skip != null && !skip.isBefore(window.$1)) {
      window = nextWindow(months, window.$2.add(const Duration(days: 1)));
    }
    return window;
  }

  static DateTime? _last(LastDone lastDone, Plant plant, String type) => lastDone[plant.id]?[type];

  /// Pas reportée (« Pas cette fois ») pendant l'occurrence de la période qui commence à [start].
  static bool notSkipped(Plant plant, TaskType type, DateTime start) => seasonalDue(plant.skips[type.name], start);

  static const List<String> _monthNames = [
    "janvier", "février", "mars", "avril", "mai", "juin",
    "juillet", "août", "septembre", "octobre", "novembre", "décembre",
  ];

  /// « jusqu'en octobre », ou « en mars » pour une période d'un seul mois.
  static String periodText(List<int> run) =>
      run.length == 1 ? "En ${_monthNames[run.first - 1]}" : "Jusqu'en ${_monthNames[run.last - 1]}";

  // --- PROCHAINE FOIS, POUR LA FICHE ---
  // Jamais une date passée : « à faire » pendant la période, sinon le début de la prochaine.

  /// Décale [d] au premier jour hors du repos d'hiver de la plante.
  static DateTime _afterRest(Plant plant, DateTime d) {
    final rest = EncyclopediaService().getData(plant.species)?.winteringMonths ?? EncyclopediaService.defaultRestMonths;
    if (rest.isEmpty || rest.length >= 12) return d;
    var day = d;
    while (rest.contains(day.month)) {
      day = DateTime(day.year, day.month + 1, 1);
    }
    return day;
  }

  static NextCare? nextFertilizer(Plant plant, DateTime today) {
    if (!plant.trackFertilizer || plant.fertilizerFreq <= 0) return null;
    final day = _dateOnly(today);
    final due = fertilizerDue(plant, day);
    if (due != null) return NextCare(due, now: true);
    final next = fertilizerNext(plant);
    // Pas dû alors que la date est passée : c'est le repos, il reprendra au réveil
    return NextCare(_afterRest(plant, next.isAfter(day) ? next : day), now: false);
  }

  static NextCare? nextRepot(Plant plant, DateTime today) {
    if (!plant.trackRepotting || plant.repottingFreq <= 0) return null;
    final day = _dateOnly(today);
    final window = repotWindow(plant, day);
    final due = repotDue(plant, day);
    if (due != null) return NextCare(due, now: true, until: window?.$2);
    if (window != null) return NextCare(window.$1, now: false, until: window.$2);
    return NextCare(_dateOnly(plant.nextRepottingDate), now: false);
  }

  /// Prochaine taille selon la fréquence, la dernière taille ([lastPruned]) et un éventuel report.
  static NextCare? nextPrune(Plant plant, DateTime today, DateTime? lastPruned) {
    final months = EncyclopediaService().getData(plant.species)?.pruningMonths ?? const <int>[];
    if (months.isEmpty || plant.pruneEveryYears <= 0) return null;
    final day = _dateOnly(today);
    for (var i = 0; i < 12 * 6; i++) {
      final m = DateTime(day.year, day.month + i);
      final run = runContaining(months, m.month);
      if (run == null) continue;
      final start = runStart(run, m.month, m.year);
      if (seasonalDue(lastPruned, start, everyYears: plant.pruneEveryYears) && notSkipped(plant, TaskType.prune, start)) {
        final end = DateTime(start.year, start.month + run.length, 0);
        return NextCare(start, now: !start.isAfter(day), until: end);
      }
    }
    return null;
  }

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
        if (run != null && notSkipped(plant, TaskType.sow, runStart(run, month, year))) {
          tasks.add(CalendarTask(plant: plant, type: TaskType.sow, title: "Semis", subtitle: periodText(run)));
        }
        continue;
      }

      // Mise en terre : potager, pas encore en terre
      if (plant.location == 'Potager' && plant.lifecycleStage != 'planted') {
        final run = runContaining(data.plantingMonths, month);
        if (run != null && notSkipped(plant, TaskType.planting, runStart(run, month, year))) {
          tasks.add(CalendarTask(plant: plant, type: TaskType.planting, title: "Mise en pleine terre", subtitle: periodText(run)));
        }
      }

      // Récolte : en terre, pas encore notée pour cette période
      if (plant.lifecycleStage == 'planted' && !plant.harvestOff) {
        final run = runContaining(data.harvestMonths, month);
        if (run != null &&
            seasonalDue(_last(lastDone, plant, 'harvest'), runStart(run, month, year)) &&
            notSkipped(plant, TaskType.harvest, runStart(run, month, year))) {
          tasks.add(CalendarTask(plant: plant, type: TaskType.harvest, title: "Récolte", subtitle: periodText(run)));
        }
      }

      // Taille : selon la fréquence de la plante (tous les N ans)
      final prune = runContaining(data.pruningMonths, month);
      if (prune != null &&
          seasonalDue(_last(lastDone, plant, 'prune'), runStart(prune, month, year), everyYears: plant.pruneEveryYears) &&
          notSkipped(plant, TaskType.prune, runStart(prune, month, year))) {
        tasks.add(CalendarTask(plant: plant, type: TaskType.prune, title: "Taille", subtitle: periodText(prune)));
      }

      // Période de rempotage : celle où le prochain rempotage tombe (une période ratée ne compte plus)
      if (plant.trackRepotting && plant.repottingFreq > 0) {
        final run = runContaining(data.repottingMonths, month);
        final window = repotWindow(plant, _today());
        if (run != null && window != null && !window.$1.isAfter(endOfMonth) && !window.$2.isBefore(DateTime(year, month))) {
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
      if (plant.trackFertilizer && plant.fertilizerFreq > 0 && _inMonth(fertilizerNext(plant), month, year)) {
        tasks.add(CalendarTask(
          plant: plant,
          type: TaskType.fertilizer,
          title: "Apport d'engrais",
          subtitle: "Pour soutenir la croissance.",
          specificDate: fertilizerNext(plant),
        ));
      }
      // Rempotage daté, si l'espèce n'a pas de période conseillée
      if (plant.trackRepotting &&
          plant.repottingFreq > 0 &&
          !seasonalRepot.contains(plant.id) &&
          repotWindow(plant, _today()) == null &&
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
      // Engrais et rempotage : aujourd'hui, selon la saison (un retard d'avant le repos ou
      // d'une période passée ne compte plus) ; les autres jours, à la date prévue
      final fert = isToday ? fertilizerDue(plant, day) : (plant.trackFertilizer && plant.fertilizerFreq > 0 && dueOn(fertilizerNext(plant)) ? fertilizerNext(plant) : null);
      if (fert != null) {
        tasks.add(CalendarTask(
          plant: plant,
          type: TaskType.fertilizer,
          title: "Engrais",
          subtitle: isToday ? when(fert) : "Prévu ce jour",
          specificDate: fert,
        ));
      }
      final repot = isToday ? repotDue(plant, day) : (dueOn(plant.nextRepottingDate) && repotWindow(plant, now) == null && plant.trackRepotting && plant.repottingFreq > 0 ? plant.nextRepottingDate : null);
      if (repot != null) {
        tasks.add(CalendarTask(
          plant: plant,
          type: TaskType.repot,
          title: "Rempotage",
          subtitle: isToday ? when(repot) : "Prévu ce jour",
          specificDate: repot,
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
        if (!notSkipped(plant, type, start)) continue; // « Pas cette fois »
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
        final window = repotWindow(plant, _today());
        if (window != null) {
          // La période où il tombe (une période déjà passée ne compte plus)
          addRuns(plant, data.repottingMonths, TaskType.repot, "Rempotage", due: (run, start) => start == window.$1);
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
        if (!plant.harvestOff) addRuns(plant, data.harvestMonths, TaskType.harvest, "Récoltes",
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

  static DateTime _today() => _dateOnly(DateTime.now());

  bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  static bool _inMonth(DateTime d, int month, int year) => d.month == month && d.year == year;
}

/// Prochaine fois qu'un soin est à faire : maintenant ([now], jusqu'à [until]) ou à partir de [date].
class NextCare {
  final DateTime date;
  final bool now;
  final DateTime? until;

  const NextCare(this.date, {required this.now, this.until});
}
