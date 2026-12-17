import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/data/database_service.dart';
import 'package:mon_jardin/models/plant_event.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/models/plant_photo.dart';
import 'package:mon_jardin/models/plant_status.dart';
import 'package:mon_jardin/services/photo_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Schéma de la base en v2.0.0 (version 7), tel que créé par l'ancienne application.
Future<void> createV7(String path) async {
  final db = await databaseFactory.openDatabase(path,
      options: OpenDatabaseOptions(
        version: 7,
        onCreate: (db, _) async {
          await db.execute('''CREATE TABLE plants(
            id TEXT PRIMARY KEY, name TEXT, species TEXT, location TEXT, room TEXT, photo_path TEXT,
            water_freq_summer INTEGER, water_freq_winter INTEGER, light_level TEXT, temperature_info TEXT,
            humidity_pref TEXT, soil_type TEXT, fertilizer_freq INTEGER, last_fertilized TEXT,
            repotting_freq INTEGER, last_repotted TEXT, pruning_info TEXT, care_info TEXT, general_info TEXT,
            date_added TEXT, last_watered TEXT, lifecycle_stage TEXT, track_watering INTEGER,
            track_repotting INTEGER, track_fertilizer INTEGER)''');
          await db.execute('CREATE TABLE events(id INTEGER PRIMARY KEY AUTOINCREMENT, plant_id TEXT, type TEXT, date TEXT, note TEXT)');
          await db.execute('CREATE TABLE plant_photos(id TEXT PRIMARY KEY, plant_id TEXT, path TEXT, date TEXT, note TEXT)');
        },
      ));
  const oldDir = '/data/user/0/com.example.mon_jardin/app_flutter';
  await db.insert('plants', {
    'id': 'in', 'name': 'Pépette', 'species': 'Monstera', 'location': 'Intérieur',
    'photo_path': '$oldDir/cover.jpg', 'date_added': '2024-01-01T00:00:00.000', 'track_watering': 1,
  });
  await db.insert('plants', {
    'id': 'out', 'name': '', 'species': 'Tilleul', 'location': 'Extérieur',
    'date_added': '2024-01-01T00:00:00.000', 'track_watering': 1,
  });
  await db.insert('plant_photos', {
    'id': 'ph1', 'plant_id': 'in', 'path': '$oldDir/album.jpg', 'date': '2024-05-01T00:00:00.000',
  });
  await db.insert('events', {'plant_id': 'deleted-plant', 'type': 'water', 'date': '2024-01-01T00:00:00.000'});
  await db.close();
}

void main() {
  late String dbPath;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Une base par fichier de test : les fichiers tournent en parallèle sur GitHub
    await databaseFactory.setDatabasesPath(Directory.systemTemp.createTempSync('seve_db').path);
  });

  setUp(() async {
    await DatabaseService().close().catchError((_) {});
    dbPath = p.join(await getDatabasesPath(), 'mon_jardin.db');
    final f = File(dbPath);
    if (await f.exists()) await f.delete();
    PhotoStorage.initWith(Directory.systemTemp.createTempSync('seve_photos').path);
  });

  tearDown(() async => DatabaseService().close());

  test('migration v7 -> v8 : photos, plantes d\'extérieur, fréquence', () async {
    await createV7(dbPath);
    final db = await DatabaseService().database;

    final plants = {for (final r in await db.query('plants')) r['id']: r};
    expect(plants['in']!['photo_path'], 'cover.jpg');
    expect(plants['in']!['track_watering'], 1);
    expect(plants['out']!['track_watering'], 0);
    expect(plants['in']!['water_custom'], 0);
    // v10 : toutes les plantes existantes sont vivantes
    expect(plants['in']!['status'], 'alive');
    expect(await DatabaseService().getPlants(), hasLength(2));

    // v9 : la couverture rejoint l'album, datée de l'ajout de la plante (pas d'EXIF ici)
    final photos = {for (final r in await db.query('plant_photos')) r['path']: r};
    expect(photos.keys, unorderedEquals(['album.jpg', 'cover.jpg']));
    expect(photos['cover.jpg']!['plant_id'], 'in');
    expect(photos['cover.jpg']!['date'], '2024-01-01T00:00:00.000');

    await DatabaseService().cleanOrphans();
    expect(await db.query('events'), isEmpty);
  });

  test('le journal garde tout l\'historique', () async {
    await createV7(dbPath);
    final service = DatabaseService();
    for (var i = 0; i < 25; i++) {
      await service.logEvent(PlantEvent(plantId: 'in', type: 'water', date: DateTime(2024, 1, 1).add(Duration(days: i))));
    }
    for (var i = 0; i < 5; i++) {
      await service.logEvent(PlantEvent(plantId: 'in', type: 'repot', date: DateTime(2020 + i)));
    }
    final events = await service.getEventsForPlant('in');
    expect(events.where((e) => e.type == 'water'), hasLength(25));
    expect(events.where((e) => e.type == 'repot'), hasLength(5));
  });

  test('supprimer une plante supprime son journal, son album et ses fichiers', () async {
    await createV7(dbPath);
    final service = DatabaseService();
    final cover = PhotoStorage.file('cover.jpg')..writeAsStringSync('x');
    final album = PhotoStorage.file('album.jpg')..writeAsStringSync('x');
    await service.logEvent(PlantEvent(plantId: 'in', type: 'water', date: DateTime(2024)));

    await service.deletePlant('in');

    final db = await service.database;
    expect(await db.query('events', where: "plant_id = 'in'"), isEmpty);
    expect(await db.query('plant_photos'), isEmpty);
    expect(cover.existsSync(), isFalse);
    expect(album.existsSync(), isFalse);
  });

  test('supprimer la couverture : la photo la plus récente prend sa place', () async {
    await createV7(dbPath);
    final service = DatabaseService();
    final cover = PhotoStorage.file('cover.jpg')..writeAsStringSync('x');
    final album = PhotoStorage.file('album.jpg')..writeAsStringSync('x');
    final db = await service.database;
    final coverRow = (await db.query('plant_photos', where: "path = 'cover.jpg'")).single;

    await service.deletePhoto(coverRow['id'] as String);

    final plant = (await db.query('plants', where: "id = 'in'")).single;
    expect(plant['photo_path'], 'album.jpg');
    expect(cover.existsSync(), isFalse);
    expect(album.existsSync(), isTrue);

    // Puis la dernière photo : plus de couverture
    await service.deletePhoto('ph1');
    expect((await db.query('plants', where: "id = 'in'")).single['photo_path'], isNull);
    expect(album.existsSync(), isFalse);
  });

  test('choisir la couverture et ne pas dupliquer une photo', () async {
    await createV7(dbPath);
    final service = DatabaseService();
    final db = await service.database;
    await service.setCover('in', 'album.jpg');
    expect((await db.query('plants', where: "id = 'in'")).single['photo_path'], 'album.jpg');

    final before = (await db.query('plant_photos')).length;
    await service.addPhotoIfMissing(PlantPhoto(id: 'x', plantId: 'in', path: 'album.jpg', date: DateTime(2024)));
    expect(await db.query('plant_photos'), hasLength(before));
  });

  test('fin de vie : la plante quitte les listes mais garde album et journal', () async {
    await createV7(dbPath);
    final service = DatabaseService();
    final db = await service.database;

    await service.archivePlant('in', PlantStatus.dead, DateTime(2026, 3, 3), '  trop arrosée ');

    expect((await service.getPlants()).map((p) => p.id), ['out']);
    final archived = await service.getArchivedPlants();
    expect(archived.single.id, 'in');
    expect(archived.single.status, PlantStatus.dead);
    expect(archived.single.statusDate, DateTime(2026, 3, 3));
    expect(archived.single.statusNote, 'trop arrosée');
    expect(archived.single.isArchived, isTrue);
    expect(await service.getPhotosForPlant('in'), isNotEmpty);
    final events = await service.getEventsForPlant('in');
    expect(events.single.type, 'end');
    expect(events.single.note, 'Morte : trop arrosée');

    // Modifier la fiche (toMap complet) ne la ramène pas à la vie
    final plant = (await service.getPlant('in'))!;
    await service.updatePlant(plant.copyWith(name: 'Pépette II'));
    expect((await service.getPlant('in'))!.status, PlantStatus.dead);

    // Erreur : on la ramène
    await service.restorePlant('in');
    expect((await service.getPlants()).map((p) => p.id), containsAll(['in', 'out']));
    expect(await service.getArchivedPlants(), isEmpty);
    expect(await db.query('events', where: "type = 'end'"), isEmpty);
  });

  test('replanter : nouvelle fiche au stade Graine, l\'ancienne garde ses souvenirs', () async {
    final service = DatabaseService();
    final tomate = Plant(
      id: 'tomate', name: 'Cœur de bœuf', species: 'Tomate', location: 'Potager', room: 'Carré 1',
      dateAdded: DateTime(2025, 3, 1), lastWatered: DateTime(2025, 9, 1), photoPath: 'tomate.jpg',
      lifecycleStage: 'planted', waterCustom: true, waterFrequencySummer: 2,
    );
    await service.insertPlant(tomate);
    await service.archivePlant('tomate', PlantStatus.finished, DateTime(2025, 10, 1), null);

    final fresh = await service.replant((await service.getPlant('tomate'))!);

    expect(fresh.id, isNot('tomate'));
    expect(fresh.lifecycleStage, 'seed');
    expect(fresh.status, PlantStatus.alive);
    expect(fresh.photoPath, isNull);
    expect(fresh.lastWatered, isNull);
    expect(fresh.room, 'Carré 1');
    expect(fresh.waterFrequencySummer, 2);
    expect((await service.getPlants()).single.id, fresh.id);
    expect((await service.getArchivedPlants()).single.id, 'tomate');
  });
}
