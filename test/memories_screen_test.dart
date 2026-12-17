import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mon_jardin/data/database_service.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/models/plant_status.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/services/photo_storage.dart';
import 'package:mon_jardin/ui/screens/memories_screen.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR', null);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Une base par fichier de test : les fichiers tournent en parallèle sur GitHub
    await databaseFactory.setDatabasesPath(Directory.systemTemp.createTempSync('seve_db').path);
  });

  testWidgets('Souvenirs : la plante morte apparaît, sa fiche montre le bandeau sans soins', (tester) async {
    SharedPreferences.setMockInitialValues({});
    EncyclopediaService().setDataForTest([]);
    await tester.runAsync(() async {
      PhotoStorage.initWith(Directory.systemTemp.createTempSync('seve_ui').path);
      final path = p.join(await getDatabasesPath(), 'mon_jardin.db');
      await DatabaseService().close().catchError((_) {});
      if (File(path).existsSync()) File(path).deleteSync();
      final db = DatabaseService();
      await db.insertPlant(Plant(id: 'f', name: 'Fougère', species: 'Fougère de Boston', location: 'Intérieur', dateAdded: DateTime(2024, 1, 10)));
      await db.insertPlant(Plant(id: 'v', name: 'Vivace', species: 'Pothos', location: 'Intérieur', dateAdded: DateTime(2024)));
      await db.archivePlant('f', PlantStatus.dead, DateTime(2026, 4, 12), 'Coup de froid');
    });

    await tester.pumpWidget(const MaterialApp(home: MemoriesScreen()));
    await settle(tester);

    expect(find.text('Fougère'), findsOneWidget);
    expect(find.text('Vivace'), findsNothing); // Les vivantes n'y sont pas
    expect(find.text('Morte le 12 avr. 2026'), findsOneWidget);
    expect(find.text('après 2 ans et 3 mois avec toi'), findsOneWidget);
    expect(find.text('Coup de froid'), findsOneWidget);

    await tester.tap(find.text('Fougère'));
    await settle(tester);

    expect(find.text('Morte le 12 avril 2026'), findsOneWidget);
    expect(find.text('Prendre soin...'), findsNothing); // Plus de soins
    expect(find.text('Besoins actuels'.toUpperCase()), findsNothing);

    await tester.runAsync(() => DatabaseService().close());
  });
}
