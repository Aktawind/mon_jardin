import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/services/plant_list_query.dart';

final today = DateTime.now();

Plant p(String id, {
  String name = '',
  String species = 'Inconnue',
  String? room,
  int freq = 7,
  int wateredDaysAgo = 0,
  bool track = true,
  String stage = 'planted',
  DateTime? added,
}) =>
    Plant(
      id: id,
      name: name,
      species: species,
      location: 'Intérieur',
      room: room,
      dateAdded: added ?? DateTime(2024, 1, 1),
      lastWatered: today.subtract(Duration(days: wateredDaysAgo)),
      waterFrequencySummer: freq,
      waterFrequencyWinter: freq,
      waterCustom: true,
      trackWatering: track,
      lifecycleStage: stage,
    );

List<String> ids(List<Plant> plants) => plants.map((e) => e.id).toList();

void main() {
  setUp(() => EncyclopediaService().setDataForTest([]));

  final plants = [
    p('ficus', name: 'Ficus', room: 'Salon', wateredDaysAgo: 2, added: DateTime(2023)),
    p('eden', name: 'Éden', room: 'Chambre', wateredDaysAgo: 9, added: DateTime(2025)),
    p('aloe', name: 'aloe', species: 'Aloe vera', wateredDaysAgo: 7, added: DateTime(2024)),
    p('olivier', name: 'Olivier', room: 'Salon', track: false, added: DateTime(2022)),
  ];

  test('tri par soif : les plus assoiffées d\'abord, non suivies à la fin', () {
    expect(ids(applyQuery(plants, const PlantFilter(), PlantSort.thirst)), ['eden', 'aloe', 'ficus', 'olivier']);
  });

  test('tri par nom sans tenir compte des accents ni des majuscules', () {
    expect(ids(applyQuery(plants, const PlantFilter(), PlantSort.name)), ['aloe', 'eden', 'ficus', 'olivier']);
  });

  test('tri par pièce : « Sans pièce » à la fin', () {
    expect(ids(applyQuery(plants, const PlantFilter(), PlantSort.room)), ['eden', 'ficus', 'olivier', 'aloe']);
    expect(roomsIn(plants), ['Chambre', 'Salon', noRoomLabel]);
  });

  test('tri par date d\'ajout', () {
    expect(ids(applyQuery(plants, const PlantFilter(), PlantSort.newest)), ['eden', 'aloe', 'ficus', 'olivier']);
    expect(ids(applyQuery(plants, const PlantFilter(), PlantSort.oldest)), ['olivier', 'ficus', 'aloe', 'eden']);
  });

  test('recherche sur le nom, l\'espèce et la pièce, sans accents', () {
    expect(ids(applyQuery(plants, const PlantFilter(query: 'eden'), PlantSort.name)), ['eden']);
    expect(ids(applyQuery(plants, const PlantFilter(query: 'VERA'), PlantSort.name)), ['aloe']);
    expect(ids(applyQuery(plants, const PlantFilter(query: 'salon fic'), PlantSort.name)), ['ficus']);
  });

  test('filtres pièce, soif et étape', () {
    expect(ids(applyQuery(plants, const PlantFilter(rooms: {'Salon'}), PlantSort.name)), ['ficus', 'olivier']);
    expect(ids(applyQuery(plants, const PlantFilter(rooms: {noRoomLabel}), PlantSort.name)), ['aloe']);
    expect(ids(applyQuery(plants, const PlantFilter(onlyThirsty: true), PlantSort.name)), ['aloe', 'eden']);

    final potager = [p('tomate', stage: 'seed', wateredDaysAgo: 30), p('radis', stage: 'planted')];
    expect(ids(applyQuery(potager, const PlantFilter(stages: {'seed'}), PlantSort.name)), ['tomate']);
    // Une graine ne réclame pas d'eau
    expect(applyQuery(potager, const PlantFilter(onlyThirsty: true), PlantSort.name), isEmpty);
  });

  test('libellé d\'arrosage', () {
    expect(wateringLabel(plants[1]), 'Soif depuis 2 j');
    expect(wateringLabel(plants[2]), "À arroser aujourd'hui");
    expect(wateringLabel(plants[0]), 'Arrosage dans 5 j');
    expect(wateringLabel(plants[3]), isNull);
  });
}
