/*
* Mode vacances : conseils avant de partir et consignes pour la personne qui
* passe, calculés à partir de la fréquence d'arrosage de chaque plante (celle
* de sa fiche, selon la saison) et de la date de son dernier arrosage.
*
* Convention : on part le jour `start` (après avoir arrosé ce qui doit
* l'être) et on rentre le jour `end` (on s'occupe alors de tout soi-même).
*/

import 'package:intl/intl.dart';
import '../models/plant.dart';
import '../models/enums.dart';
import 'encyclopedia_service.dart';

class HolidayAdvice {
  final Plant plant;
  final String preparation; // À faire avant de partir (pour moi)
  final String instruction; // À faire pendant l'absence (pour la personne qui passe)
  final List<DateTime> waterDates; // Jours où il faut arroser pendant l'absence

  HolidayAdvice(this.plant, this.preparation, this.instruction, {this.waterDates = const []});

  /// Quelqu'un doit-il passer pour cette plante ?
  bool get needsVisit => waterDates.isNotEmpty;
}

class HolidayService {
  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Même saison que la fiche de la plante : hiver d'octobre à mars.
  static bool _winter(DateTime d) => d.month >= 10 || d.month <= 3;

  /// « les 12, 16 et 20 août », « le 3 juillet », « les 30 juillet et 3 août ».
  static String datesText(List<DateTime> dates) {
    if (dates.isEmpty) return '';
    final sameMonth = dates.every((d) => d.month == dates.first.month && d.year == dates.first.year);
    final parts = [
      for (var i = 0; i < dates.length; i++)
        sameMonth && i < dates.length - 1
            ? DateFormat('d', 'fr_FR').format(dates[i])
            : DateFormat('d MMMM', 'fr_FR').format(dates[i]),
    ];
    final joined = parts.length == 1 ? parts.first : '${parts.sublist(0, parts.length - 1).join(', ')} et ${parts.last}';
    return dates.length == 1 ? 'le $joined' : 'les $joined';
  }

  static int _freqOrder(int freq) => freq <= 0 ? 1 << 30 : freq;

  List<HolidayAdvice> generateAdvice(List<Plant> plants, DateTime start, DateTime end) {
    final from = _day(start);
    final to = _day(end);
    final days = to.difference(from).inDays;
    final mid = from.add(Duration(days: days ~/ 2));
    final summer = mid.month >= 6 && mid.month <= 8;
    final results = <HolidayAdvice>[];
    final winter = _winter(mid);

    // Les plus assoiffées d'abord : leurs jours de passage servent aux autres,
    // qu'on arrose un peu plus tôt plutôt que de faire venir quelqu'un un jour de plus.
    final visits = <DateTime>{};
    final ordered = [...plants]
      ..sort((a, b) => _freqOrder(a.seasonFrequency(winter: winter)).compareTo(_freqOrder(b.seasonFrequency(winter: winter))));

    for (final plant in ordered) {
      if (plant.isArchived || plant.lifecycleStage == 'seed') continue;
      final data = EncyclopediaService().getData(plant.species);
      final outside = plant.location != 'Intérieur';
      final potager = plant.location == 'Potager';
      final prep = <String>[];
      final instr = <String>[];
      var dates = <DateTime>[];

      final freq = plant.seasonFrequency(winter: winter);
      if (!plant.trackWatering && !potager) {
        if (outside && summer) instr.add("Arroser seulement en cas de canicule.");
      } else if (freq <= 0) {
        instr.add("Pas d'arrosage : elle est au repos.");
      } else {
        // Prochain arrosage prévu (en tenant compte du dernier arrosage réel)
        final last = plant.lastWatered == null ? null : _day(plant.lastWatered!.toLocal());
        final next = last == null ? from : last.add(Duration(days: freq));
        if (!next.isAfter(to)) {
          // Déjà à moitié sèche au départ : on l'arrose avant de partir, ce qui
          // recale le calendrier (moins de passages) ; sinon, on garde sa date.
          var d = next;
          if (!next.isAfter(from.add(Duration(days: freq ~/ 2)))) {
            prep.add("Arroser juste avant de partir.");
            d = from.add(Duration(days: freq));
          }
          final early = freq >= 6 ? 2 : (freq >= 3 ? 1 : 0); // avance tolérée
          while (d.isBefore(to)) {
            final shared = visits.where((v) => !v.isAfter(d) && d.difference(v).inDays <= early && v.isAfter(from));
            if (shared.isNotEmpty) d = shared.reduce((a, b) => a.isAfter(b) ? a : b);
            dates.add(d);
            visits.add(d);
            d = d.add(Duration(days: freq));
          }
        }
        if (dates.isEmpty) {
          instr.add("Rien à faire : elle tient jusqu'à votre retour.");
        } else {
          final rain = outside ? " (inutile s'il a bien plu)" : "";
          instr.add(dates.length <= 6
              ? "Arroser ${datesText(dates)}$rain."
              : "Arroser tous les $freq jours, soit ${dates.length} fois$rain.");
          if (!outside && dates.length <= 2) {
            prep.add("Si personne ne peut passer : soucoupe de billes d'argile mouillées, mèche ou cône d'arrosage pour tenir jusqu'au retour.");
          }
        }
      }

      // Préparation selon le lieu et la saison
      if (potager) {
        prep.add("Pailler généreusement le pied et récolter ce qui est mûr.");
        final months = {for (var d = from; !d.isAfter(to); d = d.add(const Duration(days: 1))) d.month};
        if (data != null && data.harvestMonths.any(months.contains) && dates.isNotEmpty) {
          instr.add("Récolter ce qui est mûr à chaque passage.");
        }
      } else if (!outside) {
        if (summer && days >= 5) prep.add("L'éloigner un peu de la fenêtre : elle boira moins.");
        if (data?.humidity == HumidityNeed.high) prep.add("La regrouper avec les autres plantes pour garder l'air humide.");
      } else if (summer && days >= 5 && dates.isNotEmpty) {
        prep.add("Si elle est en pot : la mettre à mi-ombre et pailler.");
      }

      results.add(HolidayAdvice(plant, prep.join(' '), instr.join(' '), waterDates: dates));
    }
    return results;
  }
}
