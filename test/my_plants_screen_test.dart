import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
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
  setUpAll(() async {
    await initializeDateFormatting('fr_FR', null);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Une base par fichier de test : les fichiers tournent en parallèle sur GitHub
    await databaseFactory.setDatabasesPath(Directory.systemTemp.createTempSync('seve_db').path);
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

    // Filtre « À arroser », via le menu Filtrer
    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'À arroser seulement (2)'));
    await tester.pumpAndSettle();
    expect(visibleNames(tester), ['Calathea', 'Begonia']);
    expect(find.text('2 sur 3'), findsOneWidget);

    // Tout afficher, puis recherche
    await tester.tap(find.text('Tout afficher'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'salon');
    await tester.pump();
    expect(visibleNames(tester), ['Begonia', 'Ficus']);

    // Ouvrir une plante puis revenir : le curseur ne revient pas dans la recherche (pas de clavier)
    final field = find.byType(EditableText);
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    await tester.tap(find.text('Ficus'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isFalse);
    expect(visibleNames(tester), ['Begonia', 'Ficus']); // La recherche, elle, est gardée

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
