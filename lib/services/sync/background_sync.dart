import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../data/database_service.dart';
import '../notification_service.dart';
import '../photo_storage.dart';
import 'drive_auth.dart';
import 'drive_remote.dart';
import 'network_errors.dart';
import 'sync_controller.dart';
import 'sync_engine.dart';
import 'sync_gate.dart';

/// La synchro quand l'application est fermée : une tâche Android
/// (WorkManager) toutes les heures, quand le réseau est là.
abstract final class BackgroundSync {
  static const _uniqueName = 'seve-sync';

  /// Android ne descend pas sous 15 minutes ; une heure suffit pour retrouver
  /// sur un appareil ce qui a été fait sur l'autre.
  static const every = Duration(hours: 1);

  static Future<void> schedule() async {
    if (!Platform.isAndroid) return;
    try {
      await Workmanager().initialize(backgroundDispatcher);
      await Workmanager().registerPeriodicTask(
        _uniqueName,
        'sync',
        frequency: every,
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        backoffPolicy: BackoffPolicy.exponential,
      );
    } on Object catch (error) {
      // La synchro à l'ouverture et après modification reste là.
      debugPrint('Synchro en arrière-plan : $error');
    }
  }

  static Future<void> cancel() async {
    if (!Platform.isAndroid) return;
    try {
      await Workmanager().cancelByUniqueName(_uniqueName);
    } on Object catch (error) {
      debugPrint('Synchro en arrière-plan : annulation impossible : $error');
    }
  }
}

/// Point d'entrée de la tâche d'arrière-plan (appelé par Android).
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      return await runBackgroundSync();
    } on Object catch (error) {
      if (!isNetworkError(error)) debugPrint('Synchro en arrière-plan : $error');
      return false; // Android réessaiera plus tard
    }
  });
}

/// Une synchro sans écran. `true` = pas la peine de réessayer tout de suite.
Future<bool> runBackgroundSync() async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(SyncPrefs.enabled) != true) return true;
  await PhotoStorage.init();
  final gate = SyncGate(
    File(p.join(PhotoStorage.directory, SyncGate.fileName)),
    owner: 'background-${DateTime.now().microsecondsSinceEpoch}',
  );
  // L'application est déjà en train de synchroniser.
  if (!gate.tryAcquire()) return true;
  try {
    final db = await DatabaseService().database;
    final report = await SyncEngine(
      database: db,
      remote: DriveRemote(auth: GoogleDriveAuth(), folderName: syncFolderName, cache: SyncSettingsStore(db)),
    ).sync(onProgress: (_, _) => gate.touch());
    if (report.changedLocal) {
      await prefs.setBool(SyncPrefs.pendingRefresh, true);
      try {
        // Les rappels suivent ce qui a été fait sur l'autre appareil.
        final notifications = NotificationService();
        await notifications.init();
        await notifications.rescheduleAll();
      } on Object catch (error) {
        debugPrint('Rappels après synchro : $error');
      }
    }
    if (!report.ok) {
      // Connexion à refaire : inutile d'insister depuis l'arrière-plan.
      return report.errors.any((e) => e.contains('DriveSignInRequired'));
    }
    await prefs.setString(SyncPrefs.lastSync, DateTime.now().toUtc().toIso8601String());
    return true;
  } finally {
    gate.release();
  }
}
