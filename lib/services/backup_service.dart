/*
* Ce fichier gère la création et la restauration des sauvegardes.
* Une sauvegarde est un fichier ZIP contenant :
* - La base de données SQLite (mon_jardin.db)
* - Toutes les photos des plantes (couvertures et albums)
* - Les réglages (preferences.json : rappels, heure des notifications)
*
* La restauration accepte aussi les sauvegardes des anciennes versions
* (y compris celles faites avec l'ancien identifiant d'application) :
* les photos sont retrouvées par leur nom de fichier.
*/

import 'dart:convert';
import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import '../data/database_service.dart';
import 'notification_service.dart';
import 'photo_storage.dart';
import 'preferences_service.dart';

const _dbName = 'mon_jardin.db';
const _prefsName = 'preferences.json';

/// Ce qu'on a retrouvé après une restauration.
class ImportReport {
  final int plants;
  final int events;
  final int albumPhotos;
  final int photoFiles;
  final List<String> missingPhotos; // Noms des photos référencées mais absentes du ZIP
  final bool settingsRestored;

  ImportReport({
    required this.plants,
    required this.events,
    required this.albumPhotos,
    required this.photoFiles,
    required this.missingPhotos,
    required this.settingsRestored,
  });
}

class BackupService {
  static const _prefKeys = [
    PreferencesService.keyNotifyWater,
    PreferencesService.keyNotifyFertilizer,
    PreferencesService.keyNotifyRepot,
    PreferencesService.keyNotifHour,
    PreferencesService.keyNotifMinute,
  ];

  // Etape 1 : Créer le fichier ZIP (Méthode privée réutilisable)
  Future<String> _createZipFile() async {
    final archive = Archive();

    // A. Base de données (on vide un éventuel journal avant de la copier)
    final db = await DatabaseService().database;
    try {
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {}
    final dbFile = File(p.join(await getDatabasesPath(), _dbName));
    if (await dbFile.exists()) {
      final bytes = await dbFile.readAsBytes();
      archive.addFile(ArchiveFile(_dbName, bytes.length, bytes));
    }

    // B. Photos (tous les formats)
    final appDir = Directory(PhotoStorage.directory);
    for (final entity in appDir.listSync()) {
      if (entity is File && PhotoStorage.isImage(entity.path)) {
        final bytes = await entity.readAsBytes();
        archive.addFile(ArchiveFile(p.basename(entity.path), bytes.length, bytes));
      }
    }

    // C. Réglages
    final prefs = await SharedPreferences.getInstance();
    final settings = <String, Object?>{for (final k in _prefKeys) k: prefs.get(k)};
    final settingsBytes = utf8.encode(jsonEncode(settings));
    archive.addFile(ArchiveFile(_prefsName, settingsBytes.length, settingsBytes));

    // D. Ecriture du ZIP
    final tempDir = await getTemporaryDirectory();
    final zipPath = p.join(tempDir.path, 'seve_backup.zip');
    final encodedZip = ZipEncoder().encode(archive);
    if (encodedZip == null) {
      throw Exception("L'encodage de la sauvegarde a échoué.");
    }
    await File(zipPath).writeAsBytes(encodedZip, flush: true);
    return zipPath;
  }

  // OPTION A : Partager (Mail, Drive, WhatsApp...)
  Future<void> exportViaShare() async {
    final zipPath = await _createZipFile();
    await Share.shareXFiles([XFile(zipPath)], text: 'Ma sauvegarde Sève 🌱');
  }

  // OPTION B : Enregistrer sur le téléphone (Téléchargements...)
  Future<bool> exportToDevice() async {
    final zipPath = await _createZipFile();
    final now = DateTime.now();
    final params = SaveFileDialogParams(
      sourceFilePath: zipPath,
      fileName: 'sauvegarde_seve_${now.year}_${now.month}_${now.day}.zip',
    );

    try {
      final filePath = await FlutterFileDialog.saveFile(params: params);
      return filePath != null; // Renvoie true si l'utilisateur a sauvegardé
    } catch (e) {
      debugPrint("Erreur de sauvegarde locale : $e");
      return false;
    }
  }

  // Restauration complète : remplace toutes les données actuelles.
  Future<ImportReport> importData(String zipPath) async {
    final archive = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());

    final dbEntry = archive.files.where((f) => f.isFile && p.basename(f.name) == _dbName);
    if (dbEntry.isEmpty) {
      throw Exception("Ce fichier n'est pas une sauvegarde Sève (base de données introuvable).");
    }

    // 1. On ferme la base avant de la remplacer
    await DatabaseService().close();

    final dbFolder = await getDatabasesPath();
    final dbPath = p.join(dbFolder, _dbName);
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final f = File('$dbPath$suffix');
      if (await f.exists()) await f.delete();
    }
    await File(dbPath).writeAsBytes(dbEntry.first.content as List<int>, flush: true);

    // 2. Photos et réglages
    int photoFiles = 0;
    bool settingsRestored = false;
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final filename = p.basename(file.name);
      if (PhotoStorage.isImage(filename)) {
        await File(p.join(PhotoStorage.directory, filename)).writeAsBytes(file.content as List<int>, flush: true);
        photoFiles++;
      } else if (filename == _prefsName) {
        settingsRestored = await _restoreSettings(utf8.decode(file.content as List<int>));
      }
    }

    // 3. Réouverture : les migrations s'appliquent (chemins de photos -> noms de fichiers)
    final db = await DatabaseService().database;
    await DatabaseService().cleanOrphans();

    // 4. Bilan
    final plants = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM plants')) ?? 0;
    final events = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM events')) ?? 0;
    final albumPhotos = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM plant_photos')) ?? 0;

    final referenced = <String>{
      for (final r in await db.query('plants', columns: ['photo_path'], where: 'photo_path IS NOT NULL'))
        PhotoStorage.nameOf(r['photo_path'] as String),
      for (final r in await db.query('plant_photos', columns: ['path']))
        PhotoStorage.nameOf(r['path'] as String),
    }..removeWhere((name) => name.isEmpty);
    final missing = <String>[];
    for (final name in referenced) {
      if (!await PhotoStorage.file(name).exists()) missing.add(name);
    }

    // 5. Les rappels repartent avec les données restaurées
    try {
      await NotificationService().rescheduleAll();
    } catch (e) {
      debugPrint("Reprogrammation des rappels impossible : $e");
    }

    return ImportReport(
      plants: plants,
      events: events,
      albumPhotos: albumPhotos,
      photoFiles: photoFiles,
      missingPhotos: missing,
      settingsRestored: settingsRestored,
    );
  }

  Future<bool> _restoreSettings(String json) async {
    try {
      final data = jsonDecode(json) as Map<String, dynamic>;
      final prefs = await SharedPreferences.getInstance();
      for (final key in _prefKeys) {
        final value = data[key];
        if (value is bool) await prefs.setBool(key, value);
        if (value is int) await prefs.setInt(key, value);
      }
      return true;
    } catch (e) {
      debugPrint("Réglages illisibles dans la sauvegarde : $e");
      return false;
    }
  }
}
