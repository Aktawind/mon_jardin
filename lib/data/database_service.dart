/*
  * Service de gestion de la base de données SQLite
  * Utilise le package sqflite
  * Gère la création, les mises à jour et les opérations CRUD sur les plantes, événements et photos de plantes. 
  * Implémente un singleton pour s'assurer qu'une seule instance de la base de données est ouverte.
*/

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/plant.dart';
import '../models/plant_event.dart';
import '../models/plant_photo.dart';
import 'package:flutter/material.dart';
import '../services/photo_storage.dart';
import '../services/photo_import.dart';
import 'package:uuid/uuid.dart';
import '../models/plant_status.dart';

class DatabaseService {
  // Singleton : on s'assure qu'il n'y a qu'une seule instance de la BDD ouverte
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    return openAt(join(dbPath, fileName));
  }

  static const fileName = 'mon_jardin.db';

  /// Ouvre (et crée ou met à niveau) une base à cet emplacement. Sert aussi
  /// aux tests de synchro, qui simulent deux appareils.
  static Future<Database> openAt(String path) => openDatabase(
        path,
        version: 13,
        onCreate: (db, version) => _instance._onCreate(db, version),
        onUpgrade: (db, oldVersion, newVersion) => _instance._onUpgrade(db, oldVersion, newVersion),
      );

  /// L'instant présent en millisecondes, en SQL.
  static const _nowMs = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";

  /// Synchronisation (v13) : chaque ligne porte sa date de modification
  /// (`updated_at`, en millisecondes), tenue à jour par la base elle-même,
  /// quelle que soit la méthode qui écrit. Une ligne écrite par la synchro
  /// arrive avec sa propre date : elle n'est pas modifiée.
  /// La date ne recule jamais pour une ligne (horloge de l'appareil en retard).
  static Future<void> _createSyncSchema(Database db) async {
    for (final (table, key) in [('plants', 'id'), ('events', 'id'), ('plant_photos', 'id')]) {
      final uid = table == 'events' ? ', uid = COALESCE(uid, lower(hex(randomblob(16))))' : '';
      final insertWhen = table == 'events' ? 'NEW.updated_at IS NULL OR NEW.uid IS NULL' : 'NEW.updated_at IS NULL';
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS ${table}_created AFTER INSERT ON $table
        WHEN $insertWhen
        BEGIN
          UPDATE $table SET updated_at = COALESCE(updated_at, $_nowMs)$uid WHERE $key = NEW.$key;
        END
      ''');
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS ${table}_touched AFTER UPDATE ON $table
        WHEN NEW.updated_at IS OLD.updated_at
        BEGIN
          UPDATE $table SET updated_at = MAX($_nowMs, COALESCE(OLD.updated_at, 0) + 1) WHERE $key = NEW.$key;
        END
      ''');
    }
    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS events_uid ON events(uid)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_entries(
        kind TEXT NOT NULL,
        id TEXT NOT NULL,
        synced INTEGER,
        PRIMARY KEY(kind, id)
      )
    ''');
    await db.execute('CREATE TABLE IF NOT EXISTS sync_settings(key TEXT PRIMARY KEY, value TEXT)');
  }

  // Création initiale des tables (Version 1)
  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE plants(
        id TEXT PRIMARY KEY,
        name TEXT,
        species TEXT,
        location TEXT,
        room TEXT,
        photo_path TEXT,
        water_freq_summer INTEGER,
        water_freq_winter INTEGER,
        light_level TEXT,       
        temperature_info TEXT,  
        humidity_pref TEXT,    
        soil_type TEXT,        
        fertilizer_freq INTEGER,
        last_fertilized TEXT,   
        repotting_freq INTEGER, 
        last_repotted TEXT,     
        pruning_info TEXT,      
        care_info TEXT,
        general_info TEXT,
        date_added TEXT,        
        last_watered TEXT,    
        lifecycle_stage TEXT,
        track_watering INTEGER,
        track_repotting INTEGER,
        track_fertilizer INTEGER,
        water_custom INTEGER DEFAULT 0,
        status TEXT DEFAULT 'alive',
        status_date TEXT,
        status_note TEXT,
        prune_every INTEGER DEFAULT 1,
        skips TEXT,
        harvest_off INTEGER DEFAULT 0,
        updated_at INTEGER
      )
    ''');

    // Création table events
    await db.execute('''
      CREATE TABLE events(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        plant_id TEXT,
        type TEXT,
        date TEXT,
        note TEXT,
        uid TEXT,
        updated_at INTEGER,
        FOREIGN KEY(plant_id) REFERENCES plants(id) ON DELETE CASCADE
      )
    ''');

    // Table Photos (Journal)
    await db.execute('''
      CREATE TABLE plant_photos(
        id TEXT PRIMARY KEY,
        plant_id TEXT,
        path TEXT,
        date TEXT,
        note TEXT,
        updated_at INTEGER,
        FOREIGN KEY(plant_id) REFERENCES plants(id) ON DELETE CASCADE
      )
    ''');
    await _createSyncSchema(db);
  }

  // Gestion des futures mises à jour (ex: passer de V1 à V2)
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute("ALTER TABLE plants ADD COLUMN room TEXT");
    }

    // Migration V2 -> V3 (La grosse mise à jour)
    if (oldVersion < 3) {
      // SQLite ne permet pas d'ajouter plusieurs colonnes en une seule ligne ALTER, il faut les faire une par une
      await db.execute("ALTER TABLE plants ADD COLUMN light_level TEXT");
      await db.execute("ALTER TABLE plants ADD COLUMN temperature_info TEXT");
      await db.execute("ALTER TABLE plants ADD COLUMN humidity_pref TEXT");
      await db.execute("ALTER TABLE plants ADD COLUMN soil_type TEXT");
      await db.execute("ALTER TABLE plants ADD COLUMN fertilizer_freq INTEGER DEFAULT 30"); // Par défaut 1 mois
      await db.execute("ALTER TABLE plants ADD COLUMN repotting_freq INTEGER DEFAULT 24");  // Par défaut 2 ans
      await db.execute("ALTER TABLE plants ADD COLUMN last_repotted TEXT");
      await db.execute("ALTER TABLE plants ADD COLUMN pruning_info TEXT");
    }

    if (oldVersion < 4) {
      await db.execute('''
        CREATE TABLE events(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          plant_id TEXT,
          type TEXT,
          date TEXT,
          note TEXT
        )
      ''');
    }

    if (oldVersion < 5) {
      // 1. Ajout des colonnes
      await db.execute("ALTER TABLE plants ADD COLUMN lifecycle_stage TEXT DEFAULT 'planted'");
      await db.execute("ALTER TABLE plants ADD COLUMN track_watering INTEGER DEFAULT 1");
      await db.execute("ALTER TABLE plants ADD COLUMN track_fertilizer INTEGER DEFAULT 1");
      
      // 2. Création table photos
      await db.execute('''
        CREATE TABLE plant_photos(
          id TEXT PRIMARY KEY,
          plant_id TEXT,
          path TEXT,
          date TEXT,
          note TEXT
        )
      ''');
    }

    if (oldVersion < 6) {
      await db.execute("ALTER TABLE plants ADD COLUMN track_repotting INTEGER DEFAULT 1");
    }

    if (oldVersion < 7) {
      await db.execute("ALTER TABLE plants ADD COLUMN care_info TEXT");
      await db.execute("ALTER TABLE plants ADD COLUMN general_info TEXT");
    }

    if (oldVersion < 8) {
      // Fréquence d'arrosage personnalisée (curseur, "terre humide/sèche").
      // 0 = on suit l'encyclopédie (comportement de la v2.0), 1 = fréquence propre à la plante.
      await db.execute("ALTER TABLE plants ADD COLUMN water_custom INTEGER DEFAULT 0");

      // Les plantes d'extérieur créées avant la v1.4 avaient reçu "suivi de l'arrosage" par défaut.
      await db.execute("UPDATE plants SET track_watering = 0 WHERE location = 'Extérieur'");

      // Photos : on ne garde que le nom du fichier (le dossier de l'app peut changer).
      await _keepFileNamesOnly(db);
    }

    if (oldVersion < 9) {
      // La photo de couverture fait désormais partie de l'album
      await _addCoversToAlbums(db);
    }

    if (oldVersion < 10) {
      // Fin de vie : morte, donnée, culture terminée (écran « Souvenirs »)
      await db.execute("ALTER TABLE plants ADD COLUMN status TEXT DEFAULT 'alive'");
      await db.execute("ALTER TABLE plants ADD COLUMN status_date TEXT");
      await db.execute("ALTER TABLE plants ADD COLUMN status_note TEXT");
    }

    if (oldVersion < 11) {
      // Taille tous les N ans (1 = chaque année, 0 = jamais)
      await db.execute("ALTER TABLE plants ADD COLUMN prune_every INTEGER DEFAULT 1");
    }
    if (oldVersion < 12) {
      // « Pas cette fois » / « Ne plus proposer » la récolte
      await db.execute("ALTER TABLE plants ADD COLUMN skips TEXT");
      await db.execute("ALTER TABLE plants ADD COLUMN harvest_off INTEGER DEFAULT 0");
    }
    if (oldVersion < 13) {
      // Synchronisation : date de modification partout, identifiant unique pour le journal
      await db.execute("ALTER TABLE plants ADD COLUMN updated_at INTEGER");
      await db.execute("ALTER TABLE events ADD COLUMN uid TEXT");
      await db.execute("ALTER TABLE events ADD COLUMN updated_at INTEGER");
      await db.execute("ALTER TABLE plant_photos ADD COLUMN updated_at INTEGER");
      for (final table in ['plants', 'events', 'plant_photos']) {
        await db.execute('UPDATE $table SET updated_at = $_nowMs');
      }
      await db.execute('UPDATE events SET uid = lower(hex(randomblob(16)))');
      await _createSyncSchema(db);
    }
  }

  // Ajoute à l'album chaque couverture qui n'y est pas encore.
  // Date : prise de vue (EXIF) si le fichier la contient, sinon date d'ajout de la plante.
  Future<void> _addCoversToAlbums(Database db) async {
    final plants = await db.query('plants',
        columns: ['id', 'photo_path', 'date_added'], where: "photo_path IS NOT NULL AND photo_path != ''");
    for (final row in plants) {
      final name = PhotoStorage.nameOf(row['photo_path'] as String);
      final existing = await db.query('plant_photos',
          where: 'plant_id = ? AND path = ?', whereArgs: [row['id'], name]);
      if (existing.isNotEmpty) continue;

      DateTime? date;
      try {
        final file = PhotoStorage.file(name);
        if (await file.exists()) date = await PhotoImport.readTakenDate(file);
      } catch (_) {}
      date ??= DateTime.tryParse(row['date_added'] as String? ?? '') ?? DateTime.now();

      await db.insert('plant_photos', {
        'id': const Uuid().v4(),
        'plant_id': row['id'],
        'path': name,
        'date': date.toIso8601String(),
        'note': '',
      });
    }
  }

  // Remplace les chemins complets des photos par leur seul nom de fichier.
  Future<void> _keepFileNamesOnly(Database db) async {
    final plants = await db.query('plants', columns: ['id', 'photo_path'], where: 'photo_path IS NOT NULL');
    for (final row in plants) {
      final stored = row['photo_path'] as String;
      final name = PhotoStorage.nameOf(stored);
      if (name != stored) {
        await db.update('plants', {'photo_path': name}, where: 'id = ?', whereArgs: [row['id']]);
      }
    }
    final photos = await db.query('plant_photos', columns: ['id', 'path']);
    for (final row in photos) {
      final stored = row['path'] as String;
      final name = PhotoStorage.nameOf(stored);
      if (name != stored) {
        await db.update('plant_photos', {'path': name}, where: 'id = ?', whereArgs: [row['id']]);
      }
    }
  }

  // --- Méthodes CRUD de base (Create, Read) ---
  Future<void> insertPlant(Plant plant) async {
    final db = await database;
    await db.insert(
      'plants', 
      plant.toMap(), 
      conflictAlgorithm: ConflictAlgorithm.replace
    );
  }

  // Plantes vivantes : les seules affichées dans les listes, le calendrier et les rappels
  Future<List<Plant>> getPlants() async {
    final db = await database;
    final List<Map<String, dynamic>> maps =
        await db.query('plants', where: "status IS NULL OR status = 'alive'");
    return List.generate(maps.length, (i) => Plant.fromMap(maps[i]));
  }

  // Date de la dernière fois que chaque action a été faite : { plante : { type : date } }
  // Sert au calendrier pour savoir si une tâche de saison est déjà faite.
  Future<Map<String, Map<String, DateTime>>> getLastEventDates() async {
    final db = await database;
    final rows = await db.rawQuery('SELECT plant_id, type, MAX(date) AS last FROM events GROUP BY plant_id, type');
    final result = <String, Map<String, DateTime>>{};
    for (final row in rows) {
      final date = DateTime.tryParse(row['last'] as String? ?? '');
      if (date == null) continue;
      result.putIfAbsent(row['plant_id'] as String, () => {})[row['type'] as String] = date;
    }
    return result;
  }

  // Fréquence de taille d'une plante (tous les N ans, 0 = jamais)
  Future<void> setPruneEvery(String plantId, int years) async {
    final db = await database;
    await db.update('plants', {'prune_every': years}, where: 'id = ?', whereArgs: [plantId]);
  }

  // Une plante, quel que soit son statut (null si elle n'existe plus)
  Future<Plant?> getPlant(String id) async {
    final db = await database;
    final maps = await db.query('plants', where: 'id = ?', whereArgs: [id]);
    return maps.isEmpty ? null : Plant.fromMap(maps.first);
  }

  // Souvenirs : plantes mortes, données ou dont la culture est terminée (les plus récentes d'abord)
  Future<List<Plant>> getArchivedPlants() async {
    final db = await database;
    final maps = await db.query('plants',
        where: "status IS NOT NULL AND status != 'alive'", orderBy: 'status_date DESC');
    return maps.map(Plant.fromMap).toList();
  }

  // Fin de vie d'une plante. Elle garde ses photos et son journal.
  Future<void> archivePlant(String id, PlantStatus status, DateTime date, String? note) async {
    final db = await database;
    final cleanNote = (note == null || note.trim().isEmpty) ? null : note.trim();
    await db.update('plants', {
      'status': status.code,
      'status_date': date.toIso8601String(),
      'status_note': cleanNote,
    }, where: 'id = ?', whereArgs: [id]);
    await logEvent(PlantEvent(
      plantId: id,
      type: 'end',
      date: date,
      note: cleanNote == null ? status.label : '${status.label} : $cleanNote',
    ));
  }

  // Annule une fin de vie (erreur) : la plante revient dans les listes
  Future<void> restorePlant(String id) async {
    final db = await database;
    await db.update('plants', {'status': PlantStatus.alive.code, 'status_date': null, 'status_note': null},
        where: 'id = ?', whereArgs: [id]);
    await db.delete('events', where: "plant_id = ? AND type = 'end'", whereArgs: [id]);
  }

  // « Replanter l'an prochain » : nouvelle fiche, même espèce et réglages, au stade Graine.
  // Photos et journal restent avec l'ancienne culture.
  Future<Plant> replant(Plant old) async {
    final fresh = Plant(
      id: const Uuid().v4(),
      name: old.name,
      species: old.species,
      location: old.location,
      room: old.room,
      waterFrequencySummer: old.waterFrequencySummer,
      waterFrequencyWinter: old.waterFrequencyWinter,
      lightLevel: old.lightLevel,
      temperatureInfo: old.temperatureInfo,
      humidityPref: old.humidityPref,
      soilType: old.soilType,
      pruningInfo: old.pruningInfo,
      careInfo: old.careInfo,
      generalInfo: old.generalInfo,
      fertilizerFreq: old.fertilizerFreq,
      repottingFreq: old.repottingFreq,
      dateAdded: DateTime.now(),
      lifecycleStage: old.location == 'Potager' ? 'seed' : 'planted',
      trackWatering: old.trackWatering,
      trackRepotting: old.trackRepotting,
      trackFertilizer: old.trackFertilizer,
      waterCustom: old.waterCustom,
      pruneEveryYears: old.pruneEveryYears,
      harvestOff: old.harvestOff,
    );
    await insertPlant(fresh);
    return fresh;
  }

  // Valider l'arrosage
  Future<void> updatePlantWatering(String id) async {
    final db = await database;
    final now = DateTime.now();

    // 1. Mise à jour de la plante
    await db.update(
      'plants',
      {'last_watered': now.toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );

    // 2. AJOUT HISTORIQUE   
    await logEvent(PlantEvent(
      plantId: id,
      type: 'water',
      date: now,
    ));
  }

  // Valider la fertilisation
  Future<void> updatePlantFertilizing(String id) async {
    final db = await database;
    final now = DateTime.now();

    await db.update(
      'plants',
      {'last_fertilized': now.toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );

    await logEvent(PlantEvent(
      plantId: id,
      type: 'fertilizer', 
      date: now,
    ));
  }

  // Valider le rempotage
  Future<void> updatePlantRepotting(String id) async {
    final db = await database;
    final now = DateTime.now();

    await db.update(
      'plants',
      {'last_repotted': now.toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );

    await logEvent(PlantEvent(
      plantId: id,
      type: 'repot',
      date: now,
    ));
  }

  // Mettre à jour toutes les infos d'une plante
  Future<void> updatePlant(Plant plant) async {
    final db = await database;
    await db.update(
      'plants',
      plant.toMap(),
      where: 'id = ?',
      whereArgs: [plant.id],
    );
  }

  // Supprimer une plante, avec son journal, son album et les fichiers photo
  Future<void> deletePlant(String id) async {
    final db = await database;
    final plantRows = await db.query('plants', columns: ['photo_path'], where: 'id = ?', whereArgs: [id]);
    final photoRows = await db.query('plant_photos', columns: ['path'], where: 'plant_id = ?', whereArgs: [id]);

    await db.transaction((txn) async {
      await txn.delete('events', where: 'plant_id = ?', whereArgs: [id]);
      await txn.delete('plant_photos', where: 'plant_id = ?', whereArgs: [id]);
      await txn.delete('plants', where: 'id = ?', whereArgs: [id]);
    });

    for (final row in plantRows) {
      await PhotoStorage.delete(row['photo_path'] as String?);
    }
    for (final row in photoRows) {
      await PhotoStorage.delete(row['path'] as String?);
    }
  }

  // Supprime les lignes orphelines laissées par les anciennes versions (plantes supprimées)
  Future<void> cleanOrphans() async {
    final db = await database;
    await db.delete('events', where: 'plant_id NOT IN (SELECT id FROM plants)');
    await db.delete('plant_photos', where: 'plant_id NOT IN (SELECT id FROM plants)');
  }

  // Ajuste la fréquence d'une plante (Apprentissage)
  // daysAdjustment : +1 (ralentir) ou -1 (accélérer)
  Future<void> adjustPlantFrequency(Plant plant, int daysAdjustment) async {
    final db = await database;
    
    // On détermine si on touche à l'été ou l'hiver
    final isWinter = DateTime.now().month >= 10 || DateTime.now().month <= 3;
    
    // On part de la fréquence réellement utilisée (encyclopédie ou fréquence propre)
    int currentFreq = plant.effectiveWaterFrequency;
    if (currentFreq <= 0) currentFreq = isWinter ? plant.waterFrequencyWinter : plant.waterFrequencySummer;
    int newFreq = currentFreq + daysAdjustment;
    
    // Sécurité : pas moins de 1 jour, pas plus de 60 jours (pour éviter les bugs)
    if (newFreq < 1) newFreq = 1;
    if (newFreq > 60) newFreq = 60;

    // On prépare la mise à jour : la plante passe en fréquence personnalisée.
    // L'autre saison reprend la valeur actuellement utilisée (encyclopédie si besoin).
    Map<String, dynamic> updateData = {
      'water_custom': 1,
      'water_freq_summer': plant.seasonFrequency(winter: false),
      'water_freq_winter': plant.seasonFrequency(winter: true),
    };
    if (isWinter) {
      updateData['water_freq_winter'] = newFreq;
    } else {
      updateData['water_freq_summer'] = newFreq;
    }

    await db.update(
      'plants',
      updateData,
      where: 'id = ?',
      whereArgs: [plant.id],
    );

    debugPrint("Apprentissage : Plante ${plant.displayName} ajustée de $currentFreq à $newFreq jours (${isWinter ? 'Hiver' : 'Été'})");
  }

  Future<void> logEvent(PlantEvent event) async {
    final db = await database;
    
    // On garde TOUT l'historique (les versions précédentes n'en gardaient qu'une partie).
    await db.insert('events', event.toMap());
  }

  // Récupérer l'historique d'une plante
  Future<List<PlantEvent>> getEventsForPlant(String plantId) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'events',
      where: 'plant_id = ?',
      whereArgs: [plantId],
      orderBy: 'date DESC', // Du plus récent au plus vieux
    );
    return List.generate(maps.length, (i) => PlantEvent.fromMap(maps[i]));
  }

  // Méthodes CRUD pour les photos
  // Ajouter une photo au journal
  Future<void> addPhoto(PlantPhoto photo) async {
    final db = await database;
    await db.insert('plant_photos', photo.toMap());
  }

  // Récupérer les photos d'une plante (du plus récent au plus vieux)
  Future<List<PlantPhoto>> getPhotosForPlant(String plantId) async {
    final db = await database;
    final maps = await db.query(
      'plant_photos',
      where: 'plant_id = ?',
      whereArgs: [plantId],
      orderBy: 'date DESC',
    );
    return List.generate(maps.length, (i) => PlantPhoto.fromMap(maps[i]));
  }

  // Supprimer une photo de l'album (et son fichier).
  // Si c'était la couverture, la photo la plus récente de l'album prend sa place.
  Future<void> deletePhoto(String photoId) async {
    final db = await database;
    final rows = await db.query('plant_photos', where: 'id = ?', whereArgs: [photoId]);
    if (rows.isEmpty) return;
    final plantId = rows.first['plant_id'] as String;
    final name = PhotoStorage.nameOf(rows.first['path'] as String);
    await db.delete('plant_photos', where: 'id = ?', whereArgs: [photoId]);

    final plant = await db.query('plants', columns: ['photo_path'], where: 'id = ?', whereArgs: [plantId]);
    final cover = plant.isEmpty ? null : plant.first['photo_path'] as String?;
    if (cover != null && PhotoStorage.nameOf(cover) == name) {
      final remaining = await db.query('plant_photos',
          where: 'plant_id = ?', whereArgs: [plantId], orderBy: 'date DESC', limit: 1);
      await db.update('plants', {'photo_path': remaining.isEmpty ? null : remaining.first['path']},
          where: 'id = ?', whereArgs: [plantId]);
    }

    // Le fichier n'est supprimé que si plus rien ne l'utilise
    final stillUsed = await db.query('plant_photos', where: 'path = ?', whereArgs: [name]);
    final stillCover = await db.query('plants', where: 'photo_path = ?', whereArgs: [name]);
    if (stillUsed.isEmpty && stillCover.isEmpty) await PhotoStorage.delete(name);
  }

  // Choisir la photo de couverture d'une plante
  Future<void> setCover(String plantId, String photoName) async {
    final db = await database;
    await db.update('plants', {'photo_path': PhotoStorage.nameOf(photoName)},
        where: 'id = ?', whereArgs: [plantId]);
  }

  // Ajoute une photo à l'album si elle n'y est pas déjà (ex: nouvelle couverture)
  Future<void> addPhotoIfMissing(PlantPhoto photo) async {
    final db = await database;
    final existing = await db.query('plant_photos',
        where: 'plant_id = ? AND path = ?', whereArgs: [photo.plantId, PhotoStorage.nameOf(photo.path)]);
    if (existing.isEmpty) await db.insert('plant_photos', photo.toMap());
  }

  // Supprimer un événement historique
  Future<void> deleteEvent(int eventId) async {
    final db = await database;
    await db.delete('events', where: 'id = ?', whereArgs: [eventId]);
  }

  // Mettre à jour une photo (ex: changer la date)
  Future<void> updatePhoto(PlantPhoto photo) async {
    final db = await database;
    await db.update(
      'plant_photos',
      photo.toMap(),
      where: 'id = ?',
      whereArgs: [photo.id],
    );
  }

  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null; // Important pour forcer la réouverture après
  }
}