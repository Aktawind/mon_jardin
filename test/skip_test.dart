import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/models/calendar_task.dart';
import 'package:mon_jardin/models/enums.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/models/plant_species_data.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/services/task_service.dart';

// « Pas cette fois » et « Ne plus proposer ».

PlantSpeciesData maple() => const PlantSpeciesData(
      species: 'Erable du Japon',
      synonyms: ['Acer palmatum'],
      category: PlantCategory.outdoor,
      cycle: PlantCycle.perennial,
      difficulty: Difficulty.medium,
      light: LightLevel.partial,
      humidity: HumidityNeed.medium,
      temperature: TemperatureTolerance.hardy,
      toxicity: Toxicity.none,
      waterSummer: 7,
      waterWinter: 15,
      fertilizeFreq: 30,
      repotFreq: 48,
      pruningMonths: [11, 12],
      harvestMonths: [9, 10],
      repottingMonths: [3, 4],
      winteringMonths: [11, 12, 1, 2],
      soilInfo: '',
      pruningInfo: '',
      careInfo: '',
      generalInfo: '',
    );

Plant plant({Map<String, DateTime> skips = const {}, bool harvestOff = false, String species = 'Erable du Japon'}) => Plant(
      id: 'e',
      name: 'Érable',
      species: species,
      location: 'Extérieur',
      dateAdded: DateTime(2020),
      trackWatering: false,
      fertilizerFreq: 30,
      repottingFreq: 48,
      lastFertilized: DateTime(2026, 3, 1),
      lastRepotted: DateTime(2022, 4, 1),
      skips: skips,
      harvestOff: harvestOff,
    );

List<TaskType> types(List<CalendarTask> tasks) => tasks.map((t) => t.type).toList();

void main() {
  setUp(() => EncyclopediaService().setDataForTest([maple()]));

  test('taille « pas cette fois » : disparaît jusqu\'à la période suivante', () {
    final service = TaskService();
    expect(types(service.seasonalTasks([plant()], 12, 2026)), contains(TaskType.prune));
    final skipped = plant(skips: {'prune': DateTime(2026, 12, 20)});
    expect(types(service.seasonalTasks([skipped], 12, 2026)), isNot(contains(TaskType.prune)));
    expect(types(service.seasonalTasks([skipped], 11, 2027)), contains(TaskType.prune)); // L'an prochain
    // Vue Année : pas en 2026, de retour en 2027
    expect(service.getTasksForYear([skipped], 2026)[11]!.map((t) => t.type), isNot(contains(TaskType.prune)));
    expect(service.getTasksForYear([skipped], 2027)[11]!.map((t) => t.type), contains(TaskType.prune));
  });

  test('récolte « ne plus proposer »', () {
    final service = TaskService();
    expect(types(service.seasonalTasks([plant()], 9, 2027)), contains(TaskType.harvest));
    expect(types(service.seasonalTasks([plant(harvestOff: true)], 9, 2027)), isNot(contains(TaskType.harvest)));
  });

  test('engrais « pas cette fois » : revient un cycle plus tard', () {
    final p = plant(); // Prévu le 31 mars
    expect(TaskService.fertilizerDue(p, DateTime(2026, 4, 5)), DateTime(2026, 3, 31));
    final skipped = plant(skips: {'fertilizer': DateTime(2026, 4, 5)});
    expect(TaskService.fertilizerDue(skipped, DateTime(2026, 4, 5)), isNull);
    expect(TaskService.fertilizerDue(skipped, DateTime(2026, 5, 5)), DateTime(2026, 5, 5));
  });

  test('rempotage « pas cette fois » : période suivante', () {
    final p = plant(); // Dû en avril 2026
    expect(TaskService.repotDue(p, DateTime(2026, 4, 10)), isNotNull);
    final skipped = plant(skips: {'repot': DateTime(2026, 4, 10)});
    expect(TaskService.repotDue(skipped, DateTime(2026, 4, 20)), isNull);
    expect(TaskService.repotWindow(skipped, DateTime(2026, 4, 20))!.$1, DateTime(2027, 3));
  });

  test('les reports sont enregistrés avec la plante', () {
    final p = plant(skips: {'prune': DateTime(2026, 12, 20)}, harvestOff: true);
    final back = Plant.fromMap(p.toMap());
    expect(back.skips, {'prune': DateTime(2026, 12, 20)});
    expect(back.harvestOff, isTrue);
    expect(Plant.fromMap({...p.toMap(), 'skips': null, 'harvest_off': null}).skips, isEmpty);
  });

  test('fiche trouvée par un autre nom ; sans fiche, pas d\'engrais en hiver', () {
    expect(EncyclopediaService().getData('acer palmatum')?.species, 'Erable du Japon');
    final unknown = plant(species: 'Plante mystère');
    expect(TaskService.fertilizerDue(unknown, DateTime(2026, 12, 20)), isNull);
    expect(TaskService.fertilizerDue(unknown, DateTime(2027, 3, 10)), isNotNull);
  });

  test('fiche : jamais une date passée, « à faire » ou début de la prochaine période', () {
    // Engrais en retard depuis mars, mais on est en décembre (repos) : reprise en mars
    final p = plant(); // Engrais prévu le 31 mars 2026
    final fert = TaskService.nextFertilizer(p, DateTime(2026, 12, 20))!;
    expect(fert.now, isFalse);
    expect(fert.date, DateTime(2027, 3, 1));
    expect(TaskService.nextFertilizer(p, DateTime(2026, 6, 1))!.now, isTrue);

    // Rempotage dû en avril 2026, raté : prochaine période en mars 2027
    final repot = TaskService.nextRepot(p, DateTime(2026, 12, 20))!;
    expect((repot.now, repot.date), (false, DateTime(2027, 3)));

    // Taille en novembre-décembre : à faire maintenant ; taillée ou reportée → l'hiver prochain
    expect(TaskService.nextPrune(p, DateTime(2026, 12, 20), null)!.now, isTrue);
    expect(TaskService.nextPrune(p, DateTime(2026, 12, 20), DateTime(2026, 11, 15))!.date, DateTime(2027, 11));
    final skipped = plant(skips: {'prune': DateTime(2026, 12, 20)});
    expect(TaskService.nextPrune(skipped, DateTime(2026, 12, 20), null)!.date, DateTime(2027, 11));
    expect(TaskService.nextPrune(plant().copyWith(pruneEveryYears: 0), DateTime(2026, 12, 20), null), isNull);
  });
}
