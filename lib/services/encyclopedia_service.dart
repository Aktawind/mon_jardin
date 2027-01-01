/*
* Service pour gérer l'encyclopédie des plantes.
* Charge les données depuis un fichier JSON dans les assets.
*/

import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/plant_species_data.dart';
import '../models/enums.dart';
import 'package:flutter/material.dart';

class EncyclopediaService {
  static final EncyclopediaService _instance = EncyclopediaService._internal();
  factory EncyclopediaService() => _instance;
  EncyclopediaService._internal();

  List<PlantSpeciesData> _plants = [];

  Future<void> load() async {
    try {
      final String response = await rootBundle.loadString('assets/plants_data.json');
      final dynamic data = json.decode(response);

      _plants = [];
        data.forEach((key, value) {
          // Si l'ID n'est pas dans l'objet, on peut l'injecter si besoin, 
          // mais PlantSpeciesData n'a pas forcément de champ 'id', juste 'species'.
          _plants.add(PlantSpeciesData.fromJson(value));
        });

      debugPrint("Encyclopédie chargée : ${_plants.length} plantes.");
    } catch (e) {
      debugPrint("Erreur fatale chargement encyclopédie : $e");
    }
  }

  // Recherche
  List<PlantSpeciesData> search(String query) {
  return _plants.where((p) => 
      p.species.toLowerCase().contains(query.toLowerCase()) || 
      p.latin.toLowerCase().contains(query.toLowerCase()) ||
      p.synonyms.any((s) => s.toLowerCase().contains(query.toLowerCase()))
  ).toList();
  }

  // Récupération par catégorie (trié)
  List<PlantSpeciesData> getByCategory(PlantCategory category) {
    final list = _plants.where((p) => p.category == category).toList();
    list.sort((a, b) => a.species.compareTo(b.species));
    return list;
  }

  // Récupération unique
  // Par nom, ou par un autre nom (« Mammillaria » → fiche Cactus)
  PlantSpeciesData? getData(String speciesName) {
    final name = speciesName.trim().toLowerCase();
    if (name.isEmpty) return null;
    for (final p in _plants) {
      if (p.species.toLowerCase() == name) return p;
    }
    for (final p in _plants) {
      if (p.synonyms.any((s) => s.toLowerCase() == name)) return p;
    }
    return null;
  }

  /// Repos d'hiver (pas d'engrais) quand la fiche n'en donne pas : novembre → février.
  static const defaultRestMonths = [11, 12, 1, 2];

  /// Période de rempotage quand la plante n'a pas de fiche : printemps.
  static const defaultRepotMonths = [3, 4, 5];

  // Pour les tests : remplace le contenu de l'encyclopédie
  @visibleForTesting
  void setDataForTest(List<PlantSpeciesData> plants) => _plants = plants;

  // Récupération complète
  List<PlantSpeciesData> getAll() {
    return _plants;
  }
}