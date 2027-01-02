/*
* Service pour gérer les préférences utilisateur.
* Utilise le package shared_preferences.
*/

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';

class PreferencesService {
  static const String keyNotifyWater = 'notify_water';
  static const String keyNotifyFertilizer = 'notify_fertilizer';
  static const String keyNotifyRepot = 'notify_repot';
  static const String keyNotifHour = 'notif_hour';
  static const String keyNotifMinute = 'notif_minute';

  // Sauvegarder
  Future<void> setBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  // Lire (par défaut true)
  Future<bool> getBool(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(key) ?? true; // Par défaut, tout est activé
  }

  Future<TimeOfDay> getNotificationTime() async {
    final prefs = await SharedPreferences.getInstance();
    final h = prefs.getInt(keyNotifHour) ?? 9;
    final m = prefs.getInt(keyNotifMinute) ?? 0;
    return TimeOfDay(hour: h, minute: m);
  }

  Future<void> setNotificationTime(TimeOfDay time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(keyNotifHour, time.hour);
    await prefs.setInt(keyNotifMinute, time.minute);
  }

  // --- MODE VACANCES ---
  // Dates de départ et de retour : les rappels sont en pause entre les deux
  // (le jour du retour, ils reprennent).
  static const String keyHolidayStart = 'holiday_start';
  static const String keyHolidayEnd = 'holiday_end';

  Future<DateTimeRange?> getHoliday() async {
    final prefs = await SharedPreferences.getInstance();
    final start = DateTime.tryParse(prefs.getString(keyHolidayStart) ?? '');
    final end = DateTime.tryParse(prefs.getString(keyHolidayEnd) ?? '');
    if (start == null || end == null || end.isBefore(start)) return null;
    return DateTimeRange(start: start, end: end);
  }

  Future<void> setHoliday(DateTimeRange? range) async {
    final prefs = await SharedPreferences.getInstance();
    if (range == null) {
      await prefs.remove(keyHolidayStart);
      await prefs.remove(keyHolidayEnd);
    } else {
      String day(DateTime d) => DateTime(d.year, d.month, d.day).toIso8601String();
      await prefs.setString(keyHolidayStart, day(range.start));
      await prefs.setString(keyHolidayEnd, day(range.end));
    }
  }
}

/// Le jour [day] tombe-t-il pendant l'absence (du départ inclus au retour exclu) ?
bool isAway(DateTimeRange? holiday, DateTime day) {
  if (holiday == null) return false;
  final d = DateTime(day.year, day.month, day.day);
  return !d.isBefore(holiday.start) && d.isBefore(holiday.end);
}
