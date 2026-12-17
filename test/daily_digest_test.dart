import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/models/plant_status.dart';
import 'package:mon_jardin/services/daily_digest.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';

// Un mardi (pas de rappel hebdomadaire)
final tuesday = DateTime(2026, 6, 16);
final sunday = DateTime(2026, 6, 21);

Plant plant(String name, {
  int waterDaysAgo = 0,
  int freq = 7,
  bool trackWater = true,
  String stage = 'planted',
  DateTime? lastFertilized,
  int fertFreq = 0,
  PlantStatus status = PlantStatus.alive,
}) =>
    Plant(
      id: name,
      name: name,
      species: 'Inconnue',
      location: 'Intérieur',
      dateAdded: DateTime(2020),
      lastWatered: tuesday.subtract(Duration(days: waterDaysAgo)),
      waterFrequencySummer: freq,
      waterFrequencyWinter: freq,
      waterCustom: true,
      trackWatering: trackWater,
      lifecycleStage: stage,
      fertilizerFreq: fertFreq,
      lastFertilized: lastFertilized,
      trackRepotting: false,
      status: status,
    );

List<String> names(List<DigestEntry> e) => e.map((x) => x.plant.name).toList();

void main() {
  setUp(() => EncyclopediaService().setDataForTest([]));

  final plants = [
    plant('Monstera', waterDaysAgo: 7), // dû aujourd'hui
    plant('Pothos', waterDaysAgo: 7),
    plant('Calathea', waterDaysAgo: 10), // 3 j de retard
    plant('Ficus', waterDaysAgo: 2), // pas encore
    plant('Olivier', waterDaysAgo: 30, trackWater: false), // non suivi
    plant('Tomate', waterDaysAgo: 30, stage: 'seed'), // graine
    plant('Fougère', waterDaysAgo: 30, status: PlantStatus.dead), // souvenir
  ];

  test('arrosages du jour et retards, sans les plantes non suivies ni les souvenirs', () {
    final d = buildDigest(plants, tuesday);
    expect(names(d.water), ['Calathea', 'Monstera', 'Pothos']);
    expect(d.water.first.daysLate, 3);
    expect(d.title, "🌿 3 soins aujourd'hui");
    expect(d.summary, '💧 Monstera, Pothos + 1 en attente');
    expect(d.lines, ['💧 Arroser : Calathea (3 j de retard), Monstera, Pothos']);
  });

  test('les jours suivants, les retards s\'accumulent (rien n\'a été fait)', () {
    final d = buildDigest(plants, tuesday.add(const Duration(days: 5)));
    expect(names(d.water), ['Calathea', 'Monstera', 'Pothos', 'Ficus']);
    expect(d.water.last.daysLate, 0); // Ficus : dû ce jour-là
  });

  test('un type de rappel coupé disparaît', () {
    expect(buildDigest(plants, tuesday, water: false).isEmpty, isTrue);
  });

  test('engrais en retard : rappelé le jour prévu puis le dimanche seulement', () {
    final p = [plant('Ficus', waterDaysAgo: 0, fertFreq: 30, lastFertilized: tuesday.subtract(const Duration(days: 32)))];
    expect(buildDigest(p, tuesday).fertilizer, isEmpty); // 2 j de retard, mardi
    final d = buildDigest(p, sunday);
    expect(names(d.fertilizer), ['Ficus']);
    expect(d.summary, '1 en attente');

    final dueToday = [plant('Ficus', waterDaysAgo: 0, fertFreq: 30, lastFertilized: tuesday.subtract(const Duration(days: 30)))];
    expect(buildDigest(dueToday, tuesday).summary, '🌱 Ficus');
  });

  test('liste longue raccourcie dans la ligne repliée', () {
    final many = [for (final n in ['A', 'B', 'C', 'D', 'E']) plant(n, waterDaysAgo: 7)];
    expect(buildDigest(many, tuesday).summary, '💧 A, B, C…');
  });

  test('rien à faire : résumé vide', () {
    final d = buildDigest([plant('Ficus', waterDaysAgo: 1)], tuesday);
    expect(d.isEmpty, isTrue);
  });
}
