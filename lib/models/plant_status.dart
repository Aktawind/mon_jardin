/*
* Fin de vie d'une plante : morte, donnée, ou culture terminée (potager).
* Une plante qui n'est plus « vivante » quitte les listes, le calendrier et les
* notifications, mais garde ses photos et son journal (écran « Souvenirs »).
*/

import 'package:flutter/material.dart';

enum PlantStatus {
  alive('alive', 'Vivante', 'Vivante', Icons.spa, Colors.green),
  dead('dead', 'Morte', 'Morte', Icons.sentiment_dissatisfied, Colors.brown),
  given('given', 'Donnée', 'Donnée', Icons.card_giftcard, Colors.pink),
  finished('finished', 'Culture terminée', 'Terminée', Icons.agriculture, Colors.orange);

  final String code; // Valeur en base
  final String label;
  final String shortLabel;
  final IconData icon;
  final MaterialColor color;
  const PlantStatus(this.code, this.label, this.shortLabel, this.icon, this.color);

  static PlantStatus fromCode(String? code) =>
      PlantStatus.values.firstWhere((s) => s.code == code, orElse: () => PlantStatus.alive);

  /// Choix proposés pour une plante de ce lieu (la culture terminée concerne le potager).
  static List<PlantStatus> endChoices(String location) => [
        if (location == 'Potager') PlantStatus.finished,
        PlantStatus.dead,
        PlantStatus.given,
      ];
}
