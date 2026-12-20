import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../data/database_service.dart';
import '../notification_service.dart';
import '../photo_storage.dart';
import 'background_sync.dart';
import 'drive_auth.dart';
import 'drive_remote.dart';
import 'network_errors.dart';
import 'sync_engine.dart';
import 'sync_gate.dart';

/// [offline] : la dernière synchro n'a pas trouvé de réseau (elle reprend
/// toute seule).
enum SyncPhase { off, idle, syncing, error, offline, signInRequired }

/// Les clés des préférences de synchro, partagées avec l'arrière-plan.
abstract final class SyncPrefs {
  static const enabled = 'sync_enabled';
  static const email = 'sync_email';
  static const name = 'sync_name';

  /// Le compte dont l'appareil connaît le dossier. Gardé à la déconnexion :
  /// se reconnecter au même compte reprend où on en était.
  static const account = 'sync_account';
  static const lastSync = 'sync_last';

  /// L'arrière-plan a reçu des changements : écrans et rappels à rafraîchir.
  static const pendingRefresh = 'sync_pending_refresh';
}

/// Nom du dossier dans Google Drive.
const syncFolderName = 'Sève';

/// Pilote la synchronisation : à l'ouverture, quelques secondes après une
/// modification, au retour dans l'application, en tirant un écran vers le
/// bas, et en arrière-plan (toutes les heures).
class SyncController extends ChangeNotifier with WidgetsBindingObserver {
  SyncController._();

  static final SyncController instance = SyncController._();

  /// Augmente quand des données reçues ont changé l'appareil : les écrans qui
  /// l'écoutent se rechargent.
  final ValueNotifier<int> dataVersion = ValueNotifier(0);

  SyncPhase phase = SyncPhase.off;
  String? email;
  String name = '';
  DateTime? lastSync;
  String? error;
  bool connectFailed = false;
  int lastConflicts = 0;
  int lastUploaded = 0;
  int lastDownloaded = 0;
  int progressDone = 0;
  int progressTotal = 0;

  bool get enabled => phase != SyncPhase.off;
  bool get syncing => phase == SyncPhase.syncing;

  DriveAuth auth = GoogleDriveAuth();

  static const _afterChange = Duration(seconds: 5);
  static const _offlineRetry = Duration(minutes: 2);
  static const _atStartup = Duration(seconds: 2);
  static const _minBetweenResumes = Duration(seconds: 30);
  static const _stuckAfter = Duration(minutes: 3);
  static const _watchEvery = Duration(seconds: 3);

  SharedPreferences? _prefs;
  Timer? _timer;
  Timer? _watch;
  int? _knownChanges;
  DriveRemote? _folder;
  bool _running = false;
  bool _again = false;
  int _runId = 0;
  DateTime _lastProgress = DateTime.now();
  Completer<void>? _current;
  static final _gateOwner = 'app-${DateTime.now().microsecondsSinceEpoch}';

  /// Au démarrage de l'application.
  Future<void> start() async {
    final prefs = _prefs = await SharedPreferences.getInstance();
    WidgetsBinding.instance.addObserver(this);
    if (prefs.getBool(SyncPrefs.enabled) != true) return;
    phase = SyncPhase.idle;
    email = prefs.getString(SyncPrefs.email);
    name = prefs.getString(SyncPrefs.name) ?? '';
    lastSync = DateTime.tryParse(prefs.getString(SyncPrefs.lastSync) ?? '')?.toLocal();
    notifyListeners();
    _watchChanges();
    _schedule(_atStartup);
    unawaited(BackgroundSync.schedule());
  }

  /// Connexion à Google, puis première synchro.
  Future<void> connect() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    try {
      final account = await auth.signIn();
      _abandonRun();
      // Un autre compte a un autre dossier : on relit tout.
      if (prefs.getString(SyncPrefs.account) != account.email) {
        await SyncEngine.reset(await DatabaseService().database);
        await prefs.setString(SyncPrefs.account, account.email);
      }
      await prefs.setBool(SyncPrefs.enabled, true);
      await prefs.setString(SyncPrefs.email, account.email);
      await prefs.setString(SyncPrefs.name, account.name);
      phase = SyncPhase.idle;
      email = account.email;
      name = account.name;
      error = null;
      connectFailed = false;
      notifyListeners();
      _watchChanges();
      unawaited(BackgroundSync.schedule());
      unawaited(syncNow());
    } on GoogleSignInException catch (e) {
      debugPrint('Connexion Google : ${e.code.name} ${e.description}');
      error = '${e.code.name} ${e.description ?? ''}'.trim();
      connectFailed = true;
      notifyListeners();
    } on Object catch (e) {
      error = '$e';
      connectFailed = true;
      notifyListeners();
    }
  }

  /// Se déconnecte. Les plantes de l'appareil et le dossier Drive restent.
  Future<void> disconnect() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    _timer?.cancel();
    _watch?.cancel();
    _abandonRun();
    unawaited(BackgroundSync.cancel());
    await prefs.setBool(SyncPrefs.enabled, false);
    await prefs.remove(SyncPrefs.email);
    await prefs.remove(SyncPrefs.name);
    try {
      await auth.signOut();
    } on Object {
      // Déjà déconnecté.
    }
    phase = SyncPhase.off;
    email = null;
    name = '';
    error = null;
    notifyListeners();
  }

  void _abandonRun() {
    _runId++;
    _running = false;
    _again = false;
    _folder = null;
    _current?.complete();
    _current = null;
  }

  /// Synchronise maintenant et attend la fin (tirer vers le bas). Si une
  /// synchro travaille déjà, attend celle-là.
  Future<void> syncNow() async {
    if (!enabled) return;
    if (_running) {
      if (DateTime.now().difference(_lastProgress) < _stuckAfter) {
        _again = true;
        await _current?.future;
        return;
      }
      debugPrint('Synchro : la précédente ne répond plus, on repart.');
    }
    final gate = SyncGate(File(p.join(PhotoStorage.directory, SyncGate.fileName)), owner: _gateOwner);
    if (!gate.tryAcquire()) {
      // La synchro d'arrière-plan travaille : on repasse un peu plus tard.
      _schedule(const Duration(seconds: 30));
      return;
    }
    final run = ++_runId;
    final done = _current = Completer<void>();
    _running = true;
    _lastProgress = DateTime.now();
    _timer?.cancel();
    phase = SyncPhase.syncing;
    error = null;
    progressDone = 0;
    progressTotal = 0;
    notifyListeners();
    try {
      final db = await DatabaseService().database;
      final report = await SyncEngine(database: db, remote: _folderFor(db)).sync(onProgress: (d, t) {
        if (run != _runId) return;
        _lastProgress = DateTime.now();
        gate.touch();
        progressDone = d;
        progressTotal = t;
        notifyListeners();
      });
      if (run != _runId) return;
      if (report.changedLocal) await _refreshApp();
      if (report.ok) {
        phase = SyncPhase.idle;
        lastSync = DateTime.now();
        lastConflicts = report.conflicts.length;
        lastUploaded = report.uploaded + report.deletedRemote;
        lastDownloaded = report.downloaded + report.deletedLocal + report.photosDownloaded;
        unawaited(_prefs?.setString(SyncPrefs.lastSync, DateTime.now().toUtc().toIso8601String()));
      } else {
        final signIn = report.errors.any((e) => e.contains('DriveSignInRequired'));
        final offline = !signIn && report.errors.every(isNetworkError);
        if (offline) {
          phase = SyncPhase.offline;
          _schedule(_offlineRetry);
        } else {
          for (final e in report.errors.take(5)) {
            debugPrint('Synchro : $e');
          }
          phase = signIn ? SyncPhase.signInRequired : SyncPhase.error;
          error = report.errors.first;
        }
      }
      _knownChanges = await _totalChanges(db);
    } on Object catch (e) {
      if (run == _runId) {
        final offline = isNetworkError(e);
        phase = offline ? SyncPhase.offline : SyncPhase.error;
        error = offline ? null : '$e';
        if (offline) _schedule(_offlineRetry);
      }
    } finally {
      gate.release();
      if (run == _runId) {
        _running = false;
        notifyListeners();
        if (_again) {
          _again = false;
          _schedule(_afterChange);
        }
      }
      if (!done.isCompleted) done.complete();
    }
  }

  /// Des données reçues : écrans rechargés, rappels recalculés.
  Future<void> _refreshApp() async {
    dataVersion.value++;
    try {
      await NotificationService().rescheduleAll();
    } on Object catch (e) {
      debugPrint('Rappels après synchro : $e');
    }
  }

  DriveRemote _folderFor(Database db) =>
      _folder ??= DriveRemote(auth: auth, folderName: syncFolderName, cache: SyncSettingsStore(db));

  /// Met le dossier Drive à la corbeille, puis arrête la synchro.
  Future<void> deleteDriveData() async {
    final db = await DatabaseService().database;
    await _folderFor(db).deleteAll();
    await SyncEngine.reset(db);
    await _prefs?.remove(SyncPrefs.account);
    await disconnect();
  }

  /// Sauvegarde restaurée : tout est relu et renvoyé.
  Future<void> afterRestore() async {
    await SyncEngine.reset(await DatabaseService().database);
    _abandonRun();
    if (enabled) _schedule(const Duration(seconds: 1));
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(syncNow()));
  }

  // ------------------------------------------------- modifications locales

  /// Toute écriture dans la base (quel que soit l'écran) est vue ici : la
  /// base compte ses modifications ; une synchro part peu après.
  void _watchChanges() {
    _watch?.cancel();
    _watch = Timer.periodic(_watchEvery, (_) async {
      if (!enabled || _running) return;
      final db = await DatabaseService().database;
      final count = await _totalChanges(db);
      final known = _knownChanges;
      _knownChanges = count;
      if (known != null && count != known) _schedule(_afterChange);
    });
  }

  static Future<int> _totalChanges(Database db) async =>
      Sqflite.firstIntValue(await db.rawQuery('SELECT total_changes()')) ?? 0;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!enabled) return;
    if (state == AppLifecycleState.resumed) {
      _watchChanges();
      unawaited(_afterBackground());
      final last = lastSync;
      final stuck = _running && DateTime.now().difference(_lastProgress) > _stuckAfter;
      if (stuck || (!_running && (last == null || DateTime.now().difference(last) > _minBetweenResumes))) {
        _schedule(const Duration(seconds: 1));
      }
    } else if (state == AppLifecycleState.paused) {
      _watch?.cancel();
    }
  }

  /// La synchro d'arrière-plan a pu modifier la base pendant l'absence.
  Future<void> _afterBackground() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.reload();
    if (prefs.getBool(SyncPrefs.pendingRefresh) == true) {
      await prefs.remove(SyncPrefs.pendingRefresh);
      await _refreshApp();
    }
    lastSync = DateTime.tryParse(prefs.getString(SyncPrefs.lastSync) ?? '')?.toLocal() ?? lastSync;
    notifyListeners();
  }

  /// Message d'erreur lisible.
  static String describe(Object error) {
    if (error is DriveSignInRequired) return 'Connexion Google à refaire';
    return '$error';
  }
}
