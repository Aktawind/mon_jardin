import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/models/enums.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/models/plant_species_data.dart';
import 'package:mon_jardin/services/daily_digest.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/services/task_service.dart';

// Une action ratée attend sa période suivante au lieu de s'accumuler en retard.

PlantSpeciesData olive() => const PlantSpeciesData(
      species: 'Olivier',
      category: PlantCategory.outdoor,
      cycle: PlantCycle.perennial,
      difficulty: Difficulty.easy,
      light: LightLevel.direct,
      humidity: HumidityNeed.low,
      temperature: TemperatureTolerance.semiHardy,
      toxicity: Toxicity.none,
      waterSummer: 7,
      waterWinter: 15,
      fertilizeFreq: 30,
      repotFreq: 36,
      pruningMonths: [3, 4],
      repottingMonths: [3, 4, 5],
      winteringMonths: [11, 12, 1, 2],
      soilInfo: '',
      pruningInfo: '',
      careInfo: '',
      generalInfo: '',
    );

Plant plant({DateTime? lastFertilized, DateTime? lastRepotted}) => Plant(
      id: 'o',
      name: 'Olivier',
      species: 'Olivier',
      location: 'Extérieur',
      dateAdded: DateTime(2020),
      trackWatering: false,
      fertilizerFreq: 30,
      repottingFreq: 36,
      lastFertilized: lastFertilized,
      lastRepotted: lastRepotted,
    );

void main() {
  setUp(() => EncyclopediaService().setDataForTest([olive()]));

  test('engrais : rien pendant le repos, un engrais raté reprend au réveil', () {
    final p = plant(lastFertilized: DateTime(2026, 9, 1)); // Prévu le 1er octobre
    expect(TaskService.fertilizerDue(p, DateTime(2026, 10, 5)), DateTime(2026, 10, 1));
    expect(TaskService.fertilizerDue(p, DateTime(2026, 12, 19)), isNull); // Repos
    // Mars : à faire, compté depuis le réveil et non depuis octobre
    expect(TaskService.fertilizerDue(p, DateTime(2027, 3, 10)), DateTime(2027, 3, 1));
  });

  test('rempotage : seulement pendant sa période ; raté, il attend la suivante', () {
    final p = plant(lastRepotted: DateTime(2023, 4, 1)); // Prévu en avril 2026
    expect(TaskService.repotDue(p, DateTime(2026, 4, 20)), DateTime(2026, 4, 1));
    expect(TaskService.repotDue(p, DateTime(2026, 12, 19)), isNull); // Période passée
    expect(TaskService.repotWindow(p, DateTime(2026, 12, 19))!.$1, DateTime(2027, 3));
    expect(TaskService.repotDue(p, DateTime(2027, 3, 15)), DateTime(2027, 3, 1));
  });

  test('résumé du jour : en décembre, ni engrais ni rempotage en retard pour l\'olivier', () {
    final p = plant(lastFertilized: DateTime(2024, 2, 1), lastRepotted: DateTime(2022, 3, 1));
    final dec = buildDigest([p], DateTime(2026, 12, 19), full: true);
    expect(dec.fertilizer, isEmpty);
    expect(dec.repot, isEmpty);
    expect(dec.monthTasks, isEmpty); // Taille en mars-avril seulement

    final march = buildDigest([p], DateTime(2027, 3, 6), full: true); // Un samedi
    expect(march.fertilizer.single.daysLate, 5);
    expect(march.repot.single.daysLate, 5);
    expect(march.monthTasks.map((t) => monthTaskVerb(t.type)), ['tailler']);
  });

  test('« Aujourd\'hui » montre tout, la notification rappelle les retards le dimanche', () {
    final p = plant(lastFertilized: DateTime(2027, 2, 1)); // Prévu au réveil, le 1er mars
    final saturday = DateTime(2027, 3, 6);
    expect(buildDigest([p], saturday).fertilizer, isEmpty);
    expect(buildDigest([p], saturday, full: true).fertilizer, hasLength(1));
    expect(buildDigest([p], DateTime(2027, 3, 7)).fertilizer, hasLength(1)); // Dimanche
  });
}
