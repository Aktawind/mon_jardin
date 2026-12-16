import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/data/database_service.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/services/photo_storage.dart';
import 'package:mon_jardin/services/plant_list_query.dart';
import 'package:mon_jardin/ui/screens/my_plants_screen.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Plant plant(String id, String name, String room, int wateredDaysAgo) => Plant(
      id: id,
      name: name,
      species: 'Espèce $name',
      location: 'Intérieur',
      room: room,
      dateAdded: DateTime(2024),
      lastWatered: DateTime.now().subtract(Duration(days: wateredDaysAgo)),
      waterFrequencySummer: 7,
      waterFrequencyWinter: 7,
      waterCustom: true,
      trackWatering: true,
    );

List<String> visibleNames(WidgetTester tester) => tester
    .widgetList<ListTile>(find.byType(ListTile))
    .map((t) => (t.title as Text).data!)
    .toList();

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('accueil : recherche, filtre « À arroser », tri par nom', (tester) async {
    SharedPreferences.setMockInitialValues({});
    EncyclopediaService().setDataForTest([]);
    await tester.runAsync(() async {
      PhotoStorage.initWith(Directory.systemTemp.createTempSync('seve_ui').path);
      final path = p.join(await getDatabasesPath(), 'mon_jardin.db');
      await DatabaseService().close().catchError((_) {});
      if (File(path).existsSync()) File(path).deleteSync();
      final db = DatabaseService();
      await db.insertPlant(plant('a', 'Ficus', 'Salon', 2));
      await db.insertPlant(plant('b', 'Calathea', 'Chambre', 10));
      await db.insertPlant(plant('c', 'Begonia', 'Salon', 7));
    });

    await tester.pumpWidget(const MaterialApp(home: MyPlantsScreen()));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }

    // Tri par défaut : la plus assoiffée en tête
    expect(visibleNames(tester), ['Calathea', 'Begonia', 'Ficus']);
    expect(find.text('Soif depuis 3 j'), findsOneWidget);

    // Filtre « À arroser »
    await tester.tap(find.text('À arroser (2)'));
    await tester.pump();
    expect(visibleNames(tester), ['Calathea', 'Begonia']);
    expect(find.text('2 sur 3'), findsOneWidget);

    // Tout afficher, puis recherche
    await tester.tap(find.text('Tout afficher'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'salon');
    await tester.pump();
    expect(visibleNames(tester), ['Begonia', 'Ficus']);

    // Tri par nom
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.byIcon(Icons.sort));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckedPopupMenuItem<PlantSort>, 'Nom (A → Z)'));
    await tester.pumpAndSettle();
    expect(visibleNames(tester), ['Begonia', 'Calathea', 'Ficus']);
    // Le tri choisi est mémorisé
    await tester.runAsync(() async {
      expect((await SharedPreferences.getInstance()).getString('home_sort'), 'name');
    });

    await tester.runAsync(() => DatabaseService().close());
  });
}
