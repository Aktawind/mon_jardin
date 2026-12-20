import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/ui/screens/plant_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR', null);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Une base par fichier de test : les fichiers tournent en parallèle sur GitHub
    await databaseFactory.setDatabasesPath(Directory.systemTemp.createTempSync('seve_db').path);
  });

  // Arrosage, engrais, rempotage et taille sur la même ligne, même sur un petit téléphone
  for (final width in [320.0, 360.0]) {
    testWidgets('fiche : les 4 pastilles tiennent sur $width dp', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() => EncyclopediaService().load());
      tester.view.physicalSize = Size(width * 3, 2000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final plant = Plant(id: 'e', name: 'Érable', species: 'Erable du Japon', location: 'Extérieur', dateAdded: DateTime(2024));
      await tester.pumpWidget(MaterialApp(home: PlantDetailScreen(plant: plant)));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Rempotage'), findsOneWidget);
      expect(find.text('Taille'), findsWidgets);
    });
  }
}
