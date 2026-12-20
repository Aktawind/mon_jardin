import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../photo_storage.dart';
import 'drive_remote.dart';
import 'sync_remote.dart';

/// Ce qui se synchronise : une plante, une ligne du journal, une photo de
/// l'album (ses informations), et les fichiers photo eux-mêmes.
enum SyncKind {
  plant('plants', 'plants', 'id'),
  event('events', 'events', 'uid'),
  photo('photos', 'plant_photos', 'id'),
  media('media', '', '');

  const SyncKind(this.folder, this.table, this.key);

  /// Dossier distant.
  final String folder;

  /// Table locale et sa colonne d'identifiant (celle qui voyage).
  final String table;
  final String key;

  String path(String id) => this == media ? '$folder/$id' : '$folder/$id.json';

  /// `plants/<id>.json` → (plant, id). `null` pour ce qui n'est pas un élément
  /// (historique…).
  static (SyncKind, String)? parse(String path) {
    final slash = path.indexOf('/');
    if (slash < 0) return null;
    final folder = path.substring(0, slash);
    final name = path.substring(slash + 1);
    for (final kind in values) {
      if (kind.folder != folder) continue;
      if (kind == media) return (kind, name);
      if (!name.endsWith('.json')) return null;
      return (kind, name.substring(0, name.length - 5));
    }
    return null;
  }

  /// Les éléments, dans l'ordre où ils s'appliquent (les plantes d'abord).
  static const data = [plant, photo, event];
}

/// Un élément modifié des deux côtés depuis la dernière synchro. La version la
/// plus récente a été gardée ; l'autre est dans [historyPath] (dossier
/// distant), jamais perdue.
class SyncConflict {
  const SyncConflict({
    required this.kind,
    required this.id,
    required this.title,
    required this.localWon,
    required this.historyPath,
  });

  final SyncKind kind;
  final String id;
  final String title;

  /// `true` : la version de cet appareil a été gardée.
  final bool localWon;
  final String historyPath;
}

/// Le résultat d'une synchro.
class SyncReport {
  int uploaded = 0;
  int downloaded = 0;
  int deletedRemote = 0;
  int deletedLocal = 0;
  int photosDownloaded = 0;
  final List<SyncConflict> conflicts = [];
  final List<String> errors = [];

  bool get ok => errors.isEmpty;

  /// Les données de l'appareil ont changé : écrans et rappels à rafraîchir.
  bool get changedLocal =>
      downloaded > 0 || deletedLocal > 0 || photosDownloaded > 0 || conflicts.any((c) => !c.localWon);
}

/// Synchronise la base de l'appareil avec un dossier distant.
///
/// Chaque ligne porte sa date de modification (`updated_at`, tenue par la
/// base elle-même). `sync_entries` note, pour chaque élément, la date qu'il
/// avait à la dernière synchro : un élément dont la date a changé depuis est
/// « à envoyer ».
///
/// - **Réception** : seuls les fichiers modifiés depuis le dernier jeton sont
///   lus. Un élément non modifié ici est simplement remplacé.
/// - **Envoi** : les éléments modifiés, en parallèle ; les photos d'abord, une
///   seule fois chacune.
/// - **Conflit** : modifié des deux côtés, la modification la plus récente
///   l'emporte, élément par élément ; l'autre version va dans `history/`.
/// - **Suppression** : un élément supprimé ici (connu à la dernière synchro,
///   absent maintenant) est supprimé du dossier, et inversement ; une
///   modification faite depuis l'emporte sur la suppression.
class SyncEngine {
  SyncEngine({
    required Database database,
    required SyncRemote remote,
    File Function(String name)? photoFile,
    DateTime Function()? now,
  })  : _db = database,
        _remote = remote,
        _photoFile = photoFile ?? PhotoStorage.file,
        _now = now ?? DateTime.now;

  final Database _db;
  final SyncRemote _remote;
  final File Function(String name) _photoFile;
  final DateTime Function() _now;

  static const _tokenKey = 'changes_token';
  static const _lastSyncKey = 'last_sync';

  /// Les versions de nos propres envois, pour ne pas les relire.
  final Map<String, String> _own = {};

  /// Les colonnes de chaque table (un élément venu d'une version plus récente
  /// peut en avoir d'autres : elles sont ignorées).
  final Map<String, Set<String>> _columns = {};

  /// Fichiers lus ou envoyés en même temps.
  static const _parallel = 6;

  void Function(int done, int total)? _onProgress;
  int _done = 0;
  int _total = 0;

  void _plan(int count) {
    if (count == 0) return;
    _total += count;
    _onProgress?.call(_done, _total);
  }

  void _step() {
    _done++;
    _onProgress?.call(_done, _total);
  }

  static Future<void> _forEach<T>(List<T> items, Future<void> Function(T item) task) async {
    var next = 0;
    Future<void> worker() async {
      while (next < items.length) {
        await task(items[next++]);
      }
    }

    await Future.wait([for (var i = 0; i < _parallel && i < items.length; i++) worker()]);
  }

  /// Oublie tout ce qu'on sait du dossier distant (autre compte, sauvegarde
  /// restaurée) : la prochaine synchro relit tout et renvoie ce qui manque.
  /// Les données de l'appareil ne sont pas touchées.
  static Future<void> reset(Database db) async {
    await db.delete('sync_entries');
    await db.delete('sync_settings');
  }

  Future<DateTime?> lastSync() async {
    final value = await _setting(_lastSyncKey);
    return value == null ? null : DateTime.tryParse(value);
  }

  /// Une synchro complète : réception, photos manquantes, envoi, puis
  /// relecture pour avancer le jeton au-delà de nos propres envois.
  Future<SyncReport> sync({void Function(int done, int total)? onProgress}) async {
    final report = SyncReport();
    _own.clear();
    _onProgress = onProgress;
    _done = 0;
    _total = 0;
    try {
      if (!await _pull(report)) return report;
      await _pullPhotos(report);
      final sent = await _push(report);
      if (report.ok && sent > 0) await _pull(report);
      if (report.ok) await _setSetting(_lastSyncKey, _now().toUtc().toIso8601String());
    } on Object catch (error) {
      report.errors.add('$error');
    }
    return report;
  }

  // ---------------------------------------------------------------- réception

  /// `false` si la réception a échoué : on n'envoie alors rien, pour ne pas
  /// écraser une version distante qu'on n'a pas pu lire.
  Future<bool> _pull(SyncReport report) async {
    RemoteChanges changes;
    try {
      changes = await _remote.changes(await _setting(_tokenKey));
    } on ChangesTokenExpired {
      changes = await _remote.changes(null);
    }
    final before = report.errors.length;
    final wanted = [
      for (final change in changes.items)
        if (SyncKind.parse(change.path) case (final kind, final id)?
            when kind != SyncKind.media && (change.deleted || _own[change.path] != change.version))
          (change, kind, id),
    ];
    _plan(wanted.length);
    for (final kind in SyncKind.data) {
      await _forEach([for (final item in wanted) if (item.$2 == kind) item], (item) async {
        final (change, kind, id) = item;
        try {
          if (change.deleted) {
            await _applyRemoteDelete(kind, id, report);
          } else {
            await _applyRemote(kind, id, await _remote.read(change.path), report);
          }
        } on Object catch (error) {
          report.errors.add('${change.path} : $error');
        }
        _step();
      });
    }
    if (report.errors.length > before) return false;
    await _setSetting(_tokenKey, changes.token);
    return true;
  }

  Future<void> _applyRemote(SyncKind kind, String id, Uint8List bytes, SyncReport report) async {
    final remote = _decode(bytes);
    final remoteStamp = _stampOf(remote);
    final local = await _load(kind, id);
    final synced = await _synced(kind, id);

    if (local == null) {
      // Supprimé ici depuis la dernière synchro (la suppression part au
      // prochain envoi), sauf si la version distante est plus récente.
      if (synced != null && remoteStamp <= synced) return;
      await _store(kind, id, remote, report);
      return;
    }
    final localStamp = _stampOf(local);
    final dirty = synced == null || localStamp != synced;
    if (!dirty) {
      if (remoteStamp > localStamp) await _store(kind, id, remote, report);
      return;
    }

    // Modifié ici depuis la dernière synchro.
    if (_sameContent(kind, local, remote)) {
      await _store(kind, id, remote, report, count: false);
      return;
    }
    final localWon = localStamp > remoteStamp;
    final loser = localWon ? bytes : _encode(kind, local);
    final historyPath = 'history/${kind.folder}-$id-${localWon ? remoteStamp : localStamp}.json';
    await _remote.write(historyPath, loser);
    report.conflicts.add(SyncConflict(
      kind: kind,
      id: id,
      title: await _titleOf(kind, localWon ? local : remote),
      localWon: localWon,
      historyPath: historyPath,
    ));
    if (!localWon) await _store(kind, id, remote, report);
  }

  Future<void> _store(SyncKind kind, String id, Map<String, Object?> remote, SyncReport report,
      {bool count = true}) async {
    final columns = await _columnsOf(kind.table);
    final row = <String, Object?>{
      for (final entry in remote.entries)
        if (columns.contains(entry.key) && !(kind == SyncKind.event && entry.key == 'id')) entry.key: entry.value,
    }..[kind.key] = id;
    final changed = await _db.update(kind.table, row, where: '${kind.key} = ?', whereArgs: [id]);
    if (changed == 0) await _db.insert(kind.table, row);
    await _markSynced(kind, id, _stampOf(remote));
    if (count) report.downloaded++;
  }

  Future<void> _applyRemoteDelete(SyncKind kind, String id, SyncReport report) async {
    final local = await _load(kind, id);
    final synced = await _synced(kind, id);
    if (local == null) {
      await _forget(kind, id);
      return;
    }
    // Modifié ici depuis : la modification l'emporte (elle sera renvoyée).
    if (synced == null || _stampOf(local) != synced) return;
    await _db.delete(kind.table, where: '${kind.key} = ?', whereArgs: [id]);
    await _forget(kind, id);
    for (final name in _photosIn(kind, local)) {
      await _deleteFileIfUnused(name);
    }
    report.deletedLocal++;
  }

  /// Les fichiers photo utilisés par les plantes et les albums, mais absents
  /// de l'appareil : téléchargés après les données (l'appli est utilisable
  /// pendant ce temps). Une photo pas encore envoyée par l'autre appareil
  /// sera là à une prochaine synchro.
  Future<void> _pullPhotos(SyncReport report) async {
    final missing = [
      for (final name in await _usedPhotos())
        if (!_photoFile(name).existsSync()) name,
    ];
    _plan(missing.length);
    await _forEach(missing, (name) async {
      try {
        final bytes = await _remote.read(SyncKind.media.path(name));
        final file = _photoFile(name);
        final partial = File('${file.path}.part');
        await partial.writeAsBytes(bytes, flush: true);
        await partial.rename(file.path);
        await _markSynced(SyncKind.media, name, null);
        report.photosDownloaded++;
      } on StateError {
        // Pas encore dans le dossier distant.
      } on Object catch (error) {
        report.errors.add('${SyncKind.media.path(name)} : $error');
      }
      _step();
    });
  }

  // -------------------------------------------------------------------- envoi

  Future<int> _push(SyncReport report) async {
    var sent = 0;

    // Les photos d'abord : un appareil qui reçoit une plante trouve sa photo.
    final used = await _usedPhotos();
    final mediaEntries = await _entries(SyncKind.media);
    final newPhotos = [
      for (final name in used)
        if (!mediaEntries.containsKey(name) && _photoFile(name).existsSync()) name,
    ];
    final unusedPhotos = [
      for (final name in mediaEntries.keys)
        if (!used.contains(name)) name,
    ];
    _plan(newPhotos.length + unusedPhotos.length);
    await _forEach(newPhotos, (name) async {
      try {
        final path = SyncKind.media.path(name);
        _own[path] = await _remote.write(path, await _photoFile(name).readAsBytes());
        await _markSynced(SyncKind.media, name, null);
        sent++;
        report.uploaded++;
      } on Object catch (error) {
        report.errors.add('${SyncKind.media.path(name)} : $error');
      }
      _step();
    });
    await _forEach(unusedPhotos, (name) async {
      try {
        await _remote.delete(SyncKind.media.path(name));
        await _forget(SyncKind.media, name);
        sent++;
      } on Object catch (error) {
        report.errors.add('${SyncKind.media.path(name)} : $error');
      }
      _step();
    });

    for (final kind in SyncKind.data) {
      final stamps = await _stamps(kind);
      final entries = await _entries(kind);
      final dirty = [
        for (final MapEntry(key: id, value: stamp) in stamps.entries)
          if (entries[id] != stamp || !entries.containsKey(id)) id,
      ];
      final gone = [
        for (final id in entries.keys)
          if (!stamps.containsKey(id)) id,
      ];
      _plan(dirty.length + gone.length);

      await _forEach(dirty, (id) async {
        try {
          final row = await _load(kind, id);
          if (row != null) {
            final path = kind.path(id);
            _own[path] = await _remote.write(path, _encode(kind, row));
            await _markSynced(kind, id, _stampOf(row));
            sent++;
            report.uploaded++;
          }
        } on Object catch (error) {
          report.errors.add('${kind.path(id)} : $error');
        }
        _step();
      });

      await _forEach(gone, (id) async {
        try {
          await _remote.delete(kind.path(id));
          await _forget(kind, id);
          sent++;
          report.deletedRemote++;
        } on Object catch (error) {
          report.errors.add('${kind.path(id)} : $error');
        }
        _step();
      });
    }
    return sent;
  }

  // ------------------------------------------------------------------- détails

  static int _stampOf(Map<String, Object?> row) => (row['updated_at'] as num?)?.toInt() ?? 0;

  Uint8List _encode(SyncKind kind, Map<String, Object?> row) {
    final map = Map<String, Object?>.of(row);
    if (kind == SyncKind.event) map.remove('id'); // numéro propre à l'appareil
    return Uint8List.fromList(utf8.encode(jsonEncode(map)));
  }

  static Map<String, Object?> _decode(Uint8List bytes) =>
      (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>();

  static bool _sameContent(SyncKind kind, Map<String, Object?> a, Map<String, Object?> b) {
    final keys = {...a.keys, ...b.keys}..removeAll(['updated_at', if (kind == SyncKind.event) 'id']);
    return keys.every((k) => a[k] == b[k]);
  }

  Future<String> _titleOf(SyncKind kind, Map<String, Object?> row) async {
    final plantId = kind == SyncKind.plant ? row['id'] : row['plant_id'];
    final plant = await _db.query('plants', columns: ['name', 'species'], where: 'id = ?', whereArgs: [plantId]);
    if (plant.isEmpty) return kind == SyncKind.plant ? '${row['name'] ?? row['species'] ?? ''}' : '';
    final name = plant.first['name'] as String?;
    return (name == null || name.isEmpty) ? '${plant.first['species'] ?? ''}' : name;
  }

  static Iterable<String> _photosIn(SyncKind kind, Map<String, Object?> row) {
    final value = switch (kind) {
      SyncKind.plant => row['photo_path'],
      SyncKind.photo => row['path'],
      _ => null,
    };
    return value is String && value.isNotEmpty ? [PhotoStorage.nameOf(value)] : const [];
  }

  Future<Set<String>> _usedPhotos() async {
    final rows = await _db.rawQuery(
        "SELECT photo_path AS p FROM plants WHERE photo_path IS NOT NULL AND photo_path != '' "
        "UNION SELECT path AS p FROM plant_photos WHERE path IS NOT NULL AND path != ''");
    return {for (final row in rows) PhotoStorage.nameOf(row['p'] as String)};
  }

  Future<void> _deleteFileIfUnused(String name) async {
    if ((await _usedPhotos()).contains(name)) return;
    try {
      final file = _photoFile(name);
      if (file.existsSync()) await file.delete();
    } on FileSystemException {
      // Sans importance.
    }
  }

  Future<Set<String>> _columnsOf(String table) async => _columns[table] ??= {
        for (final row in await _db.rawQuery('PRAGMA table_info($table)')) row['name'] as String,
      };

  Future<Map<String, Object?>?> _load(SyncKind kind, String id) async {
    final rows = await _db.query(kind.table, where: '${kind.key} = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Map<String, Object?>.of(rows.first);
  }

  Future<Map<String, int>> _stamps(SyncKind kind) async => {
        for (final row in await _db.query(kind.table, columns: [kind.key, 'updated_at']))
          if (row[kind.key] != null) row[kind.key] as String: _stampOf(row),
      };

  Future<int?> _synced(SyncKind kind, String id) async {
    final rows = await _db.query('sync_entries',
        columns: ['synced'], where: 'kind = ? AND id = ?', whereArgs: [kind.name, id]);
    return rows.isEmpty ? null : (rows.first['synced'] as num?)?.toInt() ?? -1;
  }

  Future<Map<String, int?>> _entries(SyncKind kind) async => {
        for (final row in await _db.query('sync_entries', where: 'kind = ?', whereArgs: [kind.name]))
          row['id'] as String: (row['synced'] as num?)?.toInt(),
      };

  Future<void> _markSynced(SyncKind kind, String id, int? stamp) => _db.insert(
      'sync_entries', {'kind': kind.name, 'id': id, 'synced': stamp},
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> _forget(SyncKind kind, String id) =>
      _db.delete('sync_entries', where: 'kind = ? AND id = ?', whereArgs: [kind.name, id]);

  Future<String?> _setting(String key) => SyncSettingsStore(_db).read(key);

  Future<void> _setSetting(String key, String value) => SyncSettingsStore(_db).write(key, value);
}

/// Les réglages de synchro propres à l'appareil, dans la base.
class SyncSettingsStore implements DriveCache {
  SyncSettingsStore(this._db);

  final Database _db;

  @override
  Future<String?> read(String key) async {
    final rows = await _db.query('sync_settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  @override
  Future<void> write(String key, String value) =>
      _db.insert('sync_settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
}
