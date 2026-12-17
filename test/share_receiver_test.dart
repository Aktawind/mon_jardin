import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/data/database_service.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/services/photo_storage.dart';
import 'package:mon_jardin/services/share_receiver.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Plant plant(String id, {String? cover}) => Plant(
      id: id,
      name: id,
      species: 'Monstera',
      location: 'Intérieur',
      photoPath: cover,
      dateAdded: DateTime(2024),
      waterFrequencySummer: 7,
      waterFrequencyWinter: 7,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory shared;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Une base par fichier de test : les fichiers tournent en parallèle sur GitHub
    await databaseFactory.setDatabasesPath(Directory.systemTemp.createTempSync('seve_db').path);
  });

  setUp(() async {
    await DatabaseService().close().catchError((_) {});
    final path = p.join(await getDatabasesPath(), 'mon_jardin.db');
    if (File(path).existsSync()) File(path).deleteSync();
    PhotoStorage.initWith(Directory.systemTemp.createTempSync('seve_photos').path);
    shared = Directory.systemTemp.createTempSync('seve_shared');
  });

  tearDown(() async => DatabaseService().close());

  List<String> sharedFiles(int n) => [
        for (var i = 0; i < n; i++) (File(p.join(shared.path, 'img$i.jpg'))..writeAsBytesSync([1, 2, 3])).path,
      ];

  test('les photos partagées rejoignent l\'album ; la première devient la couverture si besoin', () async {
    final db = DatabaseService();
    await db.insertPlant(plant('pepette'));
    final files = sharedFiles(3);

    final progress = <int>[];
    final count = await ShareReceiver.addToPlant(plant('pepette'), files, onProgress: (d, _) => progress.add(d));

    expect(count, 3);
    expect(progress.last, 3);
    final photos = await db.getPhotosForPlant('pepette');
    expect(photos, hasLength(3));
    for (final photo in photos) {
      expect(PhotoStorage.file(photo.path).existsSync(), isTrue);
    }
    // Pas de couverture avant : la première photo partagée la devient
    final saved = (await db.getPlants()).single;
    expect(saved.photoPath, isNotNull);
    expect(photos.map((e) => e.path), contains(saved.photoPath));
    // Les copies temporaires sont supprimées
    expect(files.where((f) => File(f).existsSync()), isEmpty);
  });

  test('la couverture existante est gardée, sauf si on le demande', () async {
    final db = DatabaseService();
    await db.insertPlant(plant('ficus', cover: 'ancienne.jpg'));

    await ShareReceiver.addToPlant(plant('ficus', cover: 'ancienne.jpg'), sharedFiles(1));
    expect((await db.getPlants()).single.photoPath, 'ancienne.jpg');

    await ShareReceiver.addToPlant(plant('ficus', cover: 'ancienne.jpg'), sharedFiles(1), makeCover: true);
    expect((await db.getPlants()).single.photoPath, isNot('ancienne.jpg'));
    expect(await db.getPhotosForPlant('ficus'), hasLength(2));
  });
}
