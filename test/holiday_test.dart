import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mon_jardin/models/plant.dart';
import 'package:mon_jardin/services/holiday_service.dart';
import 'package:mon_jardin/services/preferences_service.dart';

// Mode vacances : arrosages calculés d'après la fréquence de chaque plante.
Plant plant(String name, int summer, {DateTime? lastWatered, String location = 'Intérieur', int winter = 14}) => Plant(
      id: name,
      name: name,
      species: 'Espèce inconnue $name', // pas dans l'encyclopédie : fréquences de la plante
      location: location,
      dateAdded: DateTime(2026),
      waterFrequencySummer: summer,
      waterFrequencyWinter: winter,
      waterCustom: true,
      lastWatered: lastWatered,
    );

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  // Départ le 1er août, retour le 15 (14 nuits), en été
  final start = DateTime(2027, 8, 1), end = DateTime(2027, 8, 15);
  HolidayAdvice advise(Plant p) => HolidayService().generateAdvice([p], start, end).single;

  test("une plante assoiffée : arrosée au départ puis tous les 4 jours", () {
    final a = advise(plant('Fougère', 4, lastWatered: DateTime(2027, 7, 30)));
    expect(a.preparation, contains('Arroser juste avant de partir'));
    expect(a.waterDates, [DateTime(2027, 8, 5), DateTime(2027, 8, 9), DateTime(2027, 8, 13)]);
    expect(a.instruction, 'Arroser les 5, 9 et 13 août.');
  });

  test("un cactus tient jusqu'au retour", () {
    final a = advise(plant('Cactus', 21, lastWatered: DateTime(2027, 7, 31)));
    expect(a.needsVisit, isFalse);
    expect(a.preparation, isNot(contains('Arroser')));
    expect(a.instruction, contains('Rien à faire'));
  });

  test("arrosée récemment : on garde sa date, sans arroser au départ", () {
    final a = advise(plant('Ficus', 10, lastWatered: DateTime(2027, 7, 31)));
    expect(a.preparation, isNot(contains('Arroser juste')));
    expect(a.waterDates, [DateTime(2027, 8, 10)]);
  });

  test("dehors : inutile s'il a plu ; au repos : pas d'arrosage", () {
    expect(advise(plant('Rosier', 7, location: 'Extérieur')).instruction, contains("s'il a bien plu"));
    final winter = HolidayService().generateAdvice([plant('Cactus', 14, winter: 0)], DateTime(2027, 1, 2), DateTime(2027, 1, 20)).single;
    expect(winter.instruction, contains('repos'));
  });

  test('les passages sont regroupés (arrosage 1 ou 2 jours plus tôt)', () {
    final all = HolidayService().generateAdvice([
      plant('Ficus', 10, lastWatered: DateTime(2027, 7, 26)), // arrosé au départ, prévu le 11 → avec la fougère le 9
      plant('Fougère', 4, lastWatered: DateTime(2027, 7, 30)), // 5, 9, 13 août
      plant('Pilea', 7, lastWatered: DateTime(2027, 8, 1)), // prévu le 8 : le passage du 5 est trop tôt (3 jours)
    ], start, end);
    final byName = {for (final a in all) a.plant.name: a.waterDates};
    expect(byName['Fougère'], [DateTime(2027, 8, 5), DateTime(2027, 8, 9), DateTime(2027, 8, 13)]);
    expect(byName['Ficus'], [DateTime(2027, 8, 9)]);
    expect(byName['Pilea'], [DateTime(2027, 8, 8)]);
  });

  test('dates sur deux mois', () {
    expect(HolidayService.datesText([DateTime(2027, 7, 30), DateTime(2027, 8, 3)]), 'les 30 juillet et 3 août');
    expect(HolidayService.datesText([DateTime(2027, 8, 3)]), 'le 3 août');
  });

  test('rappels en pause du départ (inclus) au retour (exclu)', () {
    final h = DateTimeRange(start: start, end: end);
    expect(isAway(h, DateTime(2027, 7, 31)), isFalse);
    expect(isAway(h, DateTime(2027, 8, 1, 9)), isTrue);
    expect(isAway(h, DateTime(2027, 8, 14)), isTrue);
    expect(isAway(h, DateTime(2027, 8, 15)), isFalse);
    expect(isAway(null, DateTime(2027, 8, 5)), isFalse);
  });
}
