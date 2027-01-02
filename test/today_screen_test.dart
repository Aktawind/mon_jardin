import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mon_jardin/data/database_service.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/services/photo_storage.dart';
import 'package:mon_jardin/ui/screens/today_screen.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Plant plant(String name, int wateredDaysAgo) => Plant(
      id: name,
      name: name,
      species: 'Inconnue',
      location: 'Intérieur',
      dateAdded: DateTime(2024),
      lastWatered: DateTime.now().subtract(Duration(days: wateredDaysAgo)),
      waterFrequencySummer: 7,
      waterFrequencyWinter: 7,
      waterCustom: true,
      trackFertilizer: false,
      trackRepotting: false,
    );

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR', null);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Une base par fichier de test : les fichiers tournent en parallèle sur GitHub
    await databaseFactory.setDatabasesPath(Directory.systemTemp.createTempSync('seve_db').path);
  });

  testWidgets('Aujourd\'hui : soins du jour et retards ; arroser retire la plante', (tester) async {
    SharedPreferences.setMockInitialValues({});
    EncyclopediaService().setDataForTest([]);
    await tester.runAsync(() async {
      PhotoStorage.initWith(Directory.systemTemp.createTempSync('seve_ui').path);
      final path = p.join(await getDatabasesPath(), 'mon_jardin.db');
      await DatabaseService().close().catchError((_) {});
      if (File(path).existsSync()) File(path).deleteSync();
      final db = DatabaseService();
      await db.insertPlant(plant('Monstera', 7));
      await db.insertPlant(plant('Calathea', 10));
      await db.insertPlant(plant('Ficus', 1));
    });

    await tester.pumpWidget(const MaterialApp(home: TodayScreen()));
    await settle(tester);

    expect(find.text('Arroser'), findsOneWidget);
    expect(find.text('Calathea'), findsOneWidget);
    expect(find.text('En retard de 3 j'), findsOneWidget);
    expect(find.text('Monstera'), findsOneWidget);
    expect(find.text("Prévu aujourd'hui"), findsOneWidget);
    expect(find.text('Ficus'), findsNothing);

    await tester.tap(find.byTooltip('Arroser').first); // Calathea (la plus en retard)
    // Base, rappels puis rechargement : on attend (plus lent sur GitHub)
    for (var i = 0; i < 30 && find.text('Calathea').evaluate().isNotEmpty; i++) {
      await settle(tester);
    }
    expect(find.text('Calathea'), findsNothing);
    expect(find.text('Monstera'), findsOneWidget);

    await tester.runAsync(() => DatabaseService().close());
  });

  testWidgets('Retour de vacances : « Tout remettre au vert » note les arrosages en retard', (tester) async {
    final today = DateTime.now();
    SharedPreferences.setMockInitialValues({
      'holiday_start': DateTime(today.year, today.month, today.day - 12).toIso8601String(),
      'holiday_end': DateTime(today.year, today.month, today.day).toIso8601String(),
    });
    EncyclopediaService().setDataForTest([]);
    await tester.runAsync(() async {
      PhotoStorage.initWith(Directory.systemTemp.createTempSync('seve_ui').path);
      final path = p.join(await getDatabasesPath(), 'mon_jardin.db');
      await DatabaseService().close().catchError((_) {});
      if (File(path).existsSync()) File(path).deleteSync();
      final db = DatabaseService();
      await db.insertPlant(plant('Monstera', 12));
      await db.insertPlant(plant('Calathea', 9));
      await db.insertPlant(plant('Ficus', 1));
    });

    await tester.pumpWidget(const MaterialApp(home: TodayScreen()));
    await settle(tester);

    expect(find.text('Bon retour ! 🌿'), findsOneWidget);
    expect(find.textContaining('2 plantes attendent'), findsOneWidget);
    await tester.tap(find.text('Tout remettre au vert'));
    for (var i = 0; i < 30 && find.text('Calathea').evaluate().isNotEmpty; i++) {
      await settle(tester);
    }
    expect(find.text('Bon retour ! 🌿'), findsNothing);
    expect(find.text('Calathea'), findsNothing);
    expect(find.text('Monstera'), findsNothing);
    expect(find.text("Rien à faire aujourd'hui 🌿"), findsOneWidget);
    expect(await tester.runAsync(() async => (await SharedPreferences.getInstance()).getString('holiday_end')), isNull);

    await tester.runAsync(() => DatabaseService().close());
  });
}
