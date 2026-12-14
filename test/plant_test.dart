import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/models/enums.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/models/plant_species_data.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/services/photo_storage.dart';
import 'package:mon_jardin/services/task_service.dart';

PlantSpeciesData species(String name, {int summer = 7, int winter = 15}) => PlantSpeciesData(
      species: name,
      category: PlantCategory.indoor,
      cycle: PlantCycle.perennial,
      difficulty: Difficulty.easy,
      light: LightLevel.brightInd,
      humidity: HumidityNeed.medium,
      temperature: TemperatureTolerance.frostTender,
      toxicity: Toxicity.none,
      waterSummer: summer,
      waterWinter: winter,
      fertilizeFreq: 30,
      repotFreq: 24,
      soilInfo: '',
      pruningInfo: '',
      careInfo: '',
      generalInfo: '',
    );

Plant plant({
  String speciesName = 'Monstera',
  bool custom = false,
  int summer = 3,
  int winter = 4,
  bool trackWatering = true,
  String location = 'Intérieur',
  DateTime? lastWatered,
}) =>
    Plant(
      id: 'p1',
      name: '',
      species: speciesName,
      location: location,
      dateAdded: DateTime(2024, 1, 1),
      lastWatered: lastWatered,
      waterFrequencySummer: summer,
      waterFrequencyWinter: winter,
      waterCustom: custom,
      trackWatering: trackWatering,
    );

void main() {
  setUp(() => EncyclopediaService().setDataForTest([species('Monstera', summer: 7, winter: 15)]));

  group('Fréquence d\'arrosage', () {
    test('suit l\'encyclopédie tant qu\'elle n\'a pas été ajustée', () {
      final p = plant();
      expect(p.seasonFrequency(winter: false), 7);
      expect(p.seasonFrequency(winter: true), 15);
    });

    test('une fréquence ajustée passe avant l\'encyclopédie', () {
      final p = plant(custom: true);
      expect(p.seasonFrequency(winter: false), 3);
      expect(p.seasonFrequency(winter: true), 4);
    });

    test('espèce inconnue : on garde les valeurs de la plante', () {
      final p = plant(speciesName: 'Plante mystère');
      expect(p.seasonFrequency(winter: false), 3);
    });
  });

  group('Actions en attente', () {
    final longAgo = DateTime.now().subtract(const Duration(days: 90));

    test('une plante suivie en retard apparaît', () {
      final tasks = TaskService().getOverdueTasks([plant(lastWatered: longAgo)]);
      expect(tasks, hasLength(1));
    });

    test('une plante d\'extérieur non suivie ne réclame rien', () {
      final p = plant(lastWatered: longAgo, trackWatering: false, location: 'Extérieur');
      expect(TaskService().getOverdueTasks([p]), isEmpty);
    });
  });

  test('copyWith conserve les réglages de suivi', () {
    final p = Plant(
      id: 'x',
      name: '',
      species: 'Tomate',
      location: 'Potager',
      dateAdded: DateTime(2024),
      trackRepotting: false,
      lifecycleStage: 'seed',
    );
    final next = p.copyWith(lifecycleStage: 'seedling');
    expect(next.trackRepotting, isFalse);
    expect(next.lifecycleStage, 'seedling');
  });

  group('Photos', () {
    test('un ancien chemin complet est ramené au nom du fichier', () {
      expect(
        PhotoStorage.nameOf('/data/user/0/com.example.mon_jardin/app_flutter/abc.jpg'),
        'abc.jpg',
      );
      expect(PhotoStorage.nameOf('abc.jpg'), 'abc.jpg');
    });

    test('tous les formats de photo sont reconnus', () {
      for (final name in ['a.jpg', 'b.JPEG', 'c.png', 'd.webp', 'e.heic']) {
        expect(PhotoStorage.isImage(name), isTrue, reason: name);
      }
      expect(PhotoStorage.isImage('mon_jardin.db'), isFalse);
    });
  });

  test('le feuillage semi-persistant est reconnu', () {
    final data = PlantSpeciesData.fromJson({
      'species': 'Test',
      'category': 'outdoor',
      'cycle': 'perennial',
      'difficulty': 'easy',
      'light': 'direct',
      'humidity': 'medium',
      'temperature': 'hardy',
      'toxicity': 'none',
      'foliage': 'semi_evergreen',
    });
    expect(data.persistence, LeafPersistence.semiEvergreen);
  });
}
