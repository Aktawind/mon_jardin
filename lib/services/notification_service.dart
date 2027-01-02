/*
* Service pour gérer les notifications locales.
* Utilise le package flutter_local_notifications.
* Permet de programmer des rappels pour l'entretien des plantes.
*/

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz; 
import '../models/plant.dart';
import 'preferences_service.dart';
import 'package:flutter/material.dart';
import '../data/database_service.dart';
import 'daily_digest.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    // 1. On charge la base de données des fuseaux horaires
    tz.initializeTimeZones();
    
    // 2. ON FORCE LE FUSEAU HORAIRE (C'est la clé du problème)
    // Pour une appli perso, on peut mettre 'Europe/Paris' en dur.
    try {
      tz.setLocalLocation(tz.getLocation('Europe/Paris'));
    } catch (e) {
      // Fallback par sécurité
      tz.setLocalLocation(tz.getLocation('UTC'));
    }

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings();

    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsDarwin,
    );

    await flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      // Notification touchée pendant que l'application tourne
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == digestPayload) onDigestTapped?.call();
      },
    );
  }

  Future<void> requestPermissions() async {
    final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    await androidImplementation?.requestNotificationsPermission();
  }

  // --- RÉSUMÉ QUOTIDIEN (2.5) ---
  // Une seule notification par jour, à l'heure choisie, qui regroupe tous les soins.
  // L'application ne tourne pas en arrière-plan : on prépare d'avance les résumés des
  // prochains jours, et on les recalcule à chaque changement (arrosage, fiche, réglages,
  // ouverture de l'application).

  static const int digestDays = 14;
  static const int _digestBaseId = 7000;
  static const String digestPayload = 'digest';

  /// Appelée quand on touche la notification (ouvre l'écran « Aujourd'hui »).
  VoidCallback? onDigestTapped;

  // Une seule reprogrammation à la fois ; les demandes reçues pendant ce temps sont regroupées.
  Future<void>? _running;
  bool _again = false;

  // Appelée partout où une plante change : on recalcule le résumé des prochains jours.
  Future<void> scheduleAllNotifications(Plant plant) => rescheduleAll();

  // Plante supprimée ou archivée : elle disparaît des prochains résumés.
  Future<void> cancelAllNotifications(Plant plant) => rescheduleAll();

  Future<void> rescheduleAll() async {
    if (_running != null) {
      _again = true;
      return _running;
    }
    _running = _rescheduleLoop();
    try {
      await _running;
    } finally {
      _running = null;
    }
  }

  Future<void> _rescheduleLoop() async {
    do {
      _again = false;
      try {
        await _scheduleDigests();
      } catch (e) {
        debugPrint("Programmation des rappels impossible : $e");
      }
    } while (_again);
  }

  Future<DailyDigest> digestFor(DateTime day, {bool full = false}) async {
    final prefs = PreferencesService();
    final plants = await DatabaseService().getPlants();
    final lastDone = await DatabaseService().getLastEventDates();
    return buildDigest(
      plants,
      day,
      lastDone: lastDone,
      water: await prefs.getBool(PreferencesService.keyNotifyWater),
      fertilizer: await prefs.getBool(PreferencesService.keyNotifyFertilizer),
      repot: await prefs.getBool(PreferencesService.keyNotifyRepot),
      full: full,
    );
  }

  Future<void> _scheduleDigests() async {
    // On n'annule que les rappels en attente : une notification déjà affichée reste visible.
    // (Retire aussi les anciens rappels plante par plante des versions précédentes.)
    final pending = await flutterLocalNotificationsPlugin.pendingNotificationRequests();
    for (final request in pending) {
      await flutterLocalNotificationsPlugin.cancel(request.id);
    }

    final prefs = PreferencesService();
    final water = await prefs.getBool(PreferencesService.keyNotifyWater);
    final fertilizer = await prefs.getBool(PreferencesService.keyNotifyFertilizer);
    final repot = await prefs.getBool(PreferencesService.keyNotifyRepot);
    final time = await prefs.getNotificationTime();
    final holiday = await prefs.getHoliday();
    final plants = await DatabaseService().getPlants();
    final lastDone = await DatabaseService().getLastEventDates();

    final now = tz.TZDateTime.now(tz.local);
    var count = 0;
    for (var i = 0; i < digestDays; i++) {
      final day = DateTime(now.year, now.month, now.day + i);
      final at = tz.TZDateTime(tz.local, day.year, day.month, day.day, time.hour, time.minute);
      if (!at.isAfter(now)) continue; // Heure du jour déjà passée
      if (isAway(holiday, day)) continue; // En vacances : rappels en pause

      final digest = buildDigest(plants, day, water: water, fertilizer: fertilizer, repot: repot, lastDone: lastDone);
      if (digest.isEmpty) continue;

      await flutterLocalNotificationsPlugin.zonedSchedule(
        _digestBaseId + i,
        digest.title,
        digest.summary,
        at,
        _digestDetails(digest),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        payload: digestPayload,
      );
      count++;
    }
    debugPrint("Résumés quotidiens programmés : $count");
  }

  NotificationDetails _digestDetails(DailyDigest digest) => NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_digest',
          'Résumé du jour',
          channelDescription: 'Une notification par jour avec les soins à faire',
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(
            digest.lines.join('\n'),
            contentTitle: digest.title,
            summaryText: digest.lateCount > 0 ? "${digest.lateCount} en attente" : null,
          ),
        ),
        iOS: const DarwinNotificationDetails(),
      );

  /// Paramètres → « Voir un exemple » : affiche tout de suite le résumé d'aujourd'hui.
  Future<bool> showTodayNow() async {
    final digest = await digestFor(DateTime.now(), full: true);
    if (digest.isEmpty) return false;
    await flutterLocalNotificationsPlugin.show(
      _digestBaseId - 1,
      digest.title,
      digest.summary,
      _digestDetails(digest),
      payload: digestPayload,
    );
    return true;
  }

  /// L'application a-t-elle été ouverte en touchant le résumé ?
  Future<bool> launchedFromDigest() async {
    final details = await flutterLocalNotificationsPlugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp == true &&
        details?.notificationResponse?.payload == digestPayload;
  }
}
