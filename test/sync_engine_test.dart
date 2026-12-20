import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/data/database_service.dart';
import 'package:mon_jardin/services/sync/sync_engine.dart';
import 'package:mon_jardin/services/sync/sync_remote.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Un dossier distant en mémoire, avec son journal de changements.
class FakeRemote implements SyncRemote {
  final Map<String, (Uint8List, String)> files = {};
  final List<RemoteChange> log = [];
  int _version = 0;
  int reads = 0;

  @override
  Future<RemoteChanges> changes(String? token) async {
    if (token == null) {
      return RemoteChanges([
        for (final MapEntry(:key, :value) in files.entries) RemoteChange(key, version: value.$2),
      ], '${log.length}');
    }
    return RemoteChanges(log.sublist(int.parse(token)), '${log.length}');
  }

  @override
  Future<Uint8List> read(String path) async {
    reads++;
    final file = files[path];
    if (file == null) throw StateError('absent : $path');
    return file.$1;
  }

  @override
  Future<String> write(String path, Uint8List bytes) async {
    final version = '${++_version}';
    files[path] = (bytes, version);
    log.add(RemoteChange(path, version: version));
    return version;
  }

  @override
  Future<void> delete(String path) async {
    if (files.remove(path) == null) return;
    log.add(RemoteChange(path, deleted: true));
  }
}

/// Un appareil : sa base et son dossier de photos.
class Device {
  Device(this.db, this.photos, FakeRemote remote)
      : engine = SyncEngine(database: db, remote: remote, photoFile: (n) => File(p.join(photos.path, n)));

  final Database db;
  final Directory photos;
  final SyncEngine engine;

  Future<SyncReport> sync() async {
    final report = await engine.sync();
    expect(report.errors, isEmpty);
    return report;
  }

  Future<Map<String, Object?>?> plant(String id) async {
    final rows = await db.query('plants', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> rename(String id, String name) =>
      db.update('plants', {'name': name}, where: 'id = ?', whereArgs: [id]);
}

void main() {
  late Directory tmp;
  late FakeRemote remote;
  late Device a;
  late Device b;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('seve_sync');
    remote = FakeRemote();
    Future<Device> device(String name) async {
      final photos = Directory(p.join(tmp.path, '$name-photos'))..createSync();
      return Device(await DatabaseService.openAt(p.join(tmp.path, '$name.db')), photos, remote);
    }

    a = await device('a');
    b = await device('b');
  });

  tearDown(() async {
    await a.db.close();
    await b.db.close();
    tmp.deleteSync(recursive: true);
  });

  Future<void> addPlant(Device d, String id, {String? photo}) async {
    await d.db.insert('plants', {'id': id, 'name': id, 'species': 'Monstera', 'photo_path': photo});
    if (photo != null) {
      File(p.join(d.photos.path, photo)).writeAsBytesSync([1, 2, 3]);
      await d.db.insert('plant_photos', {'id': 'ph-$id', 'plant_id': id, 'path': photo, 'date': '2026-01-01'});
    }
  }

  test('la base date chaque modification et numérote le journal', () async {
    await addPlant(a, 'm');
    final created = (await a.plant('m'))!['updated_at'] as int;
    expect(created, greaterThan(0));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await a.rename('m', 'Monstera du salon');
    expect((await a.plant('m'))!['updated_at'] as int, greaterThan(created));

    await a.db.insert('events', {'plant_id': 'm', 'type': 'water', 'date': '2026-01-02'});
    final event = (await a.db.query('events')).single;
    expect(event['uid'], isA<String>());
    expect(event['updated_at'], isA<int>());
  });

  test('une plante, son journal et sa photo passent d\'un appareil à l\'autre', () async {
    await addPlant(a, 'm', photo: 'm.jpg');
    await a.db.insert('events', {'plant_id': 'm', 'type': 'water', 'date': '2026-01-02'});
    final sent = await a.sync();
    expect(sent.uploaded, 4); // photo, plante, album, journal

    final got = await b.sync();
    expect(got.downloaded, 3);
    expect(got.photosDownloaded, 1);
    expect((await b.plant('m'))!['name'], 'm');
    expect((await b.db.query('events')).single['type'], 'water');
    expect(File(p.join(b.photos.path, 'm.jpg')).readAsBytesSync(), [1, 2, 3]);

    // Rien de neuf : rien ne bouge, et rien n'est relu.
    remote.reads = 0;
    final again = await b.sync();
    expect(again.uploaded + again.downloaded, 0);
    expect(remote.reads, 0);
  });

  test('une modification revient sur l\'autre appareil', () async {
    await addPlant(a, 'm');
    await a.sync();
    await b.sync();
    await b.rename('m', 'Mona');
    await b.sync();
    final report = await a.sync();
    expect(report.downloaded, 1);
    expect((await a.plant('m'))!['name'], 'Mona');
    // A n'a rien à renvoyer.
    expect((await a.sync()).uploaded, 0);
  });

  test('modifiée des deux côtés : la plus récente gagne, l\'autre est gardée', () async {
    await addPlant(a, 'm');
    await a.sync();
    await b.sync();
    await a.rename('m', 'Version A');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await b.rename('m', 'Version B');
    await a.sync();
    final report = await b.sync();
    expect(report.conflicts.single.localWon, isTrue);
    expect(remote.files.keys.where((k) => k.startsWith('history/')), hasLength(1));
    await a.sync();
    expect((await a.plant('m'))!['name'], 'Version B');
    expect((await b.plant('m'))!['name'], 'Version B');
  });

  test('une plante supprimée disparaît aussi de l\'autre appareil, avec sa photo', () async {
    await addPlant(a, 'm', photo: 'm.jpg');
    await a.sync();
    await b.sync();
    await a.db.delete('plant_photos');
    await a.db.delete('plants', where: 'id = ?', whereArgs: ['m']);
    final sent = await a.sync();
    expect(sent.deletedRemote, 2);
    expect(remote.files.keys.where((k) => !k.startsWith('history/')), isEmpty);

    final got = await b.sync();
    expect(got.deletedLocal, 2);
    expect(await b.plant('m'), isNull);
    expect(File(p.join(b.photos.path, 'm.jpg')).existsSync(), isFalse);
  });

  test('chaque appareil garde ses plantes : elles s\'additionnent', () async {
    await addPlant(a, 'a1');
    await addPlant(b, 'b1');
    await a.sync();
    await b.sync();
    await a.sync();
    expect(await a.plant('b1'), isNotNull);
    expect(await b.plant('a1'), isNotNull);
  });

  test('une base de la 2.9 est préparée pour la synchro', () async {
    final path = p.join(tmp.path, 'old.db');
    final old = await openDatabase(path, version: 12, onCreate: (db, _) async {
      await db.execute('CREATE TABLE plants(id TEXT PRIMARY KEY, name TEXT, species TEXT, photo_path TEXT)');
      await db.execute('CREATE TABLE events(id INTEGER PRIMARY KEY AUTOINCREMENT, plant_id TEXT, type TEXT, date TEXT, note TEXT)');
      await db.execute('CREATE TABLE plant_photos(id TEXT PRIMARY KEY, plant_id TEXT, path TEXT, date TEXT, note TEXT)');
      await db.insert('plants', {'id': 'm', 'name': 'Monstera'});
      await db.insert('events', {'plant_id': 'm', 'type': 'water', 'date': '2026-01-01'});
      await db.insert('events', {'plant_id': 'm', 'type': 'water', 'date': '2026-01-08'});
    });
    await old.close();

    final db = await DatabaseService.openAt(path);
    final events = await db.query('events');
    expect(events.map((e) => e['uid']).toSet(), hasLength(2));
    expect((await db.query('plants')).single['updated_at'], isA<int>());
    final device = Device(db, Directory(tmp.path), remote);
    expect((await device.sync()).uploaded, 3);
    await db.close();
  });
}
