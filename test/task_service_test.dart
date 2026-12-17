import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/models/calendar_task.dart';
import 'package:mon_jardin/models/enums.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/models/plant_species_data.dart';
import 'package:mon_jardin/services/daily_digest.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/services/task_service.dart';

PlantSpeciesData species(String name, {
  List<int> pruning = const [],
  List<int> sowing = const [],
  List<int> harvest = const [],
  List<int> repotting = const [],
}) =>
    PlantSpeciesData(
      species: name,
      category: PlantCategory.outdoor,
      cycle: PlantCycle.perennial,
      difficulty: Difficulty.easy,
      light: LightLevel.brightInd,
      humidity: HumidityNeed.medium,
      temperature: TemperatureTolerance.frostTender,
      toxicity: Toxicity.none,
      waterSummer: 7,
      waterWinter: 15,
      fertilizeFreq: 0,
      repotFreq: 0,
      pruningMonths: pruning,
      sowingMonths: sowing,
      harvestMonths: harvest,
      repottingMonths: repotting,
      soilInfo: '',
      pruningInfo: '',
      careInfo: '',
      generalInfo: '',
    );

Plant plant(String id, String speciesName, {int pruneEvery = 1, String stage = 'planted', String location = 'Extérieur'}) => Plant(
      id: id,
      name: id,
      species: speciesName,
      location: location,
      dateAdded: DateTime(2020),
      trackWatering: false,
      trackFertilizer: false,
      trackRepotting: false,
      lifecycleStage: stage,
      pruneEveryYears: pruneEvery,
    );

List<String> typesOf(List<CalendarTask> tasks, String id) =>
    tasks.where((t) => t.plant.id == id).map((t) => t.type.name).toList();

void main() {
  group('Périodes', () {
    test('découpage en périodes, y compris à cheval sur l\'année', () {
      expect(TaskService.monthRuns([2, 3, 9, 10]), [[2, 3], [9, 10]]);
      expect(TaskService.monthRuns([1, 2, 11, 12]), [[11, 12, 1, 2]]);
      expect(TaskService.monthRuns([5]), [[5]]);
      expect(TaskService.monthRuns([]), isEmpty);
      expect(TaskService.monthRuns(List.generate(12, (i) => i + 1)).single, hasLength(12));
    });

    test('début de la période en cours', () {
      expect(TaskService.runStart([11, 12, 1, 2], 1, 2026), DateTime(2025, 11));
      expect(TaskService.runStart([11, 12, 1, 2], 12, 2026), DateTime(2026, 11));
      expect(TaskService.runStart([2, 3], 3, 2026), DateTime(2026, 2));
    });

    test('fait pendant la période ou moins de N ans avant : pas à faire', () {
      final start = DateTime(2026, 2);
      expect(TaskService.seasonalDue(null, start), isTrue);
      expect(TaskService.seasonalDue(DateTime(2026, 2, 10), start), isFalse); // Fait cette fois-ci
      expect(TaskService.seasonalDue(DateTime(2025, 3, 1), start), isTrue); // L'an dernier
      expect(TaskService.seasonalDue(DateTime(2025, 3, 1), start, everyYears: 2), isFalse); // Une année sur deux
      expect(TaskService.seasonalDue(DateTime(2024, 3, 1), start, everyYears: 2), isTrue);
      expect(TaskService.seasonalDue(null, start, everyYears: 0), isFalse); // Jamais
    });
  });

  group('Calendrier', () {
    setUp(() => EncyclopediaService().setDataForTest([
          species('Rosier', pruning: [2, 3, 9, 10]),
          species('Glycine', pruning: [11, 12, 1, 2]),
          species('Tomate', sowing: [3, 4], harvest: [7, 8, 9]),
        ]));

    test('taille faite : disparaît du mois, revient à la période suivante', () {
      final plants = [plant('rosier', 'Rosier')];
      final lastDone = {'rosier': {'prune': DateTime(2026, 2, 15)}};
      expect(typesOf(TaskService().seasonalTasks(plants, 3, 2026, lastDone: lastDone), 'rosier'), isEmpty);
      expect(typesOf(TaskService().seasonalTasks(plants, 9, 2026, lastDone: lastDone), 'rosier'), ['prune']);
      expect(typesOf(TaskService().seasonalTasks(plants, 3, 2026), 'rosier'), ['prune']); // Jamais faite
    });

    test('taille tous les 2 ans', () {
      final plants = [plant('glycine', 'Glycine', pruneEvery: 2)];
      final lastDone = {'glycine': {'prune': DateTime(2025, 1, 10)}}; // Période nov. 2024 → fév. 2025
      expect(TaskService().seasonalTasks(plants, 12, 2025, lastDone: lastDone), isEmpty);
      expect(typesOf(TaskService().seasonalTasks(plants, 12, 2026, lastDone: lastDone), 'glycine'), ['prune']);
      expect(TaskService().seasonalTasks([plant('g2', 'Glycine', pruneEvery: 0)], 12, 2026), isEmpty);
    });

    test('vue année : une ligne par période, au bon mois de début', () {
      final year = TaskService().getTasksForYear([plant('rosier', 'Rosier'), plant('glycine', 'Glycine')], 2027);
      expect(typesOf(year[2]!, 'rosier'), ['prune']);
      expect(year[2]!.firstWhere((t) => t.plant.id == 'rosier').subtitle, 'Jusqu\'en mars');
      expect(typesOf(year[9]!, 'rosier'), ['prune']);
      expect(typesOf(year[11]!, 'glycine'), ['prune']);
      expect(year[11]!.single.subtitle, 'Jusqu\'en février');
      expect(typesOf(year[1]!, 'glycine'), isEmpty); // Pas de « janvier → décembre »
    });

    test('récolte notée : disparaît pour cette saison', () {
      final plants = [plant('tomate', 'Tomate', location: 'Potager')];
      final lastDone = {'tomate': {'harvest': DateTime(2026, 7, 20)}};
      expect(typesOf(TaskService().seasonalTasks(plants, 8, 2026), 'tomate'), ['harvest']);
      expect(TaskService().seasonalTasks(plants, 8, 2026, lastDone: lastDone), isEmpty);
    });

    test('graine : seulement le semis', () {
      final plants = [plant('tomate', 'Tomate', location: 'Potager', stage: 'seed')];
      expect(typesOf(TaskService().seasonalTasks(plants, 3, 2026), 'tomate'), ['sow']);
      expect(TaskService().seasonalTasks(plants, 8, 2026), isEmpty);
    });

    test('le résumé du jour respecte les tâches déjà faites', () {
      final plants = [plant('rosier', 'Rosier')];
      final sunday = DateTime(2026, 3, 1); // 1er du mois
      expect(buildDigest(plants, sunday).monthTasks, hasLength(1));
      final done = {'rosier': {'prune': DateTime(2026, 2, 20)}};
      expect(buildDigest(plants, sunday, lastDone: done).monthTasks, isEmpty);
    });
  });
}
