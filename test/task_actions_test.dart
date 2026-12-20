import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mon_jardin/data/database_service.dart';
import 'package:mon_jardin/models/calendar_task.dart';
import 'package:mon_jardin/models/enums.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/models/plant_species_data.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/services/photo_storage.dart';
import 'package:mon_jardin/services/task_actions.dart';
import 'package:mon_jardin/ui/screens/calendar_screen.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

PlantSpeciesData rosier() => PlantSpeciesData(
      species: 'Rosier',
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
      pruningMonths: List.generate(12, (i) => i + 1), // Toute l'année : visible quel que soit le mois du test
      soilInfo: '',
      pruningInfo: '',
      careInfo: '',
      generalInfo: '',
    );

Plant rose() => Plant(
      id: 'rose',
      name: 'Rose',
      species: 'Rosier',
      location: 'Extérieur',
      dateAdded: DateTime(2020),
      trackWatering: false,
      trackFertilizer: false,
      trackRepotting: false,
    );

Future<void> resetDb() async {
  PhotoStorage.initWith(Directory.systemTemp.createTempSync('seve_ui').path);
  final path = p.join(await getDatabasesPath(), 'mon_jardin.db');
  await DatabaseService().close().catchError((_) {});
  if (File(path).existsSync()) File(path).deleteSync();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR', null);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Une base par fichier de test : les fichiers tournent en parallèle sur GitHub
    await databaseFactory.setDatabasesPath(Directory.systemTemp.createTempSync('seve_db').path);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EncyclopediaService().setDataForTest([rosier()]);
  });

  test('« Fait » : semis et mise en terre font avancer le stade, la taille va au journal', () async {
    await resetDb();
    final db = DatabaseService();
    final tomate = Plant(id: 'tomate', name: 'Tomate', species: 'Tomate', location: 'Potager', dateAdded: DateTime(2025), lifecycleStage: 'seed');
    await db.insertPlant(tomate);
    await db.insertPlant(rose());

    await TaskActions.complete(CalendarTask(plant: tomate, type: TaskType.sow, title: '', subtitle: ''));
    expect((await db.getPlant('tomate'))!.lifecycleStage, 'seedling');
    await TaskActions.complete(CalendarTask(plant: tomate, type: TaskType.planting, title: '', subtitle: ''));
    expect((await db.getPlant('tomate'))!.lifecycleStage, 'planted');

    await TaskActions.complete(CalendarTask(plant: rose(), type: TaskType.prune, title: '', subtitle: ''));
    final last = await db.getLastEventDates();
    expect(last['rose']!['prune'], isNotNull);
    expect(last['tomate']!.keys, containsAll(['sow', 'planting']));
    await db.close();
  });

  testWidgets('calendrier, vue mois : « Taillée » demande la prochaine fois et retire la tâche', (tester) async {
    await tester.runAsync(() async {
      await resetDb();
      await DatabaseService().insertPlant(rose());
    });

    await tester.pumpWidget(const MaterialApp(home: CalendarScreen()));
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await settle();
    await tester.tap(find.text('Mois'));
    await settle();
    expect(find.text('Rose'), findsOneWidget);

    await tester.tap(find.byTooltip('Taillée'));
    await settle();
    expect(find.text('Tous les 2 ans'), findsOneWidget);
    await tester.tap(find.text('Tous les 2 ans'));
    // Base, rappels puis rechargement : on attend (plus lent sur GitHub)
    for (var i = 0; i < 30 && find.text('Rose').evaluate().isNotEmpty; i++) {
      await settle();
    }

    expect(find.text('Rose'), findsNothing); // Faite : disparaît du mois
    final saved = await tester.runAsync(() => DatabaseService().getPlant('rose'));
    expect(saved!.pruneEveryYears, 2);
    await tester.runAsync(() => DatabaseService().close());
  });
}
