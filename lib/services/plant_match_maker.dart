/*
* Service pour trouver des plantes correspondant à des critères donnés.
* Utilise les données de l'Encyclopédie.
* Permet de faire du "matching" entre les préférences utilisateur et les plantes disponibles.
*/

import '../models/enums.dart';
import '../models/plant_species_data.dart';
import 'encyclopedia_service.dart';

class PlantMatchCriteria {
  // Les critères peuvent être nuls (pas de préférence)
  PlantCategory? category; // Intérieur / Extérieur / Potager
  LightLevel? light;       // Luminosité dispo
  bool? lowMaintenance;    // Si vrai -> Cherche plantes faciles et peu d'eau
  bool? petSafe;           // Si vrai -> Cherche non toxique
  TemperatureTolerance? minTemp; // Pour l'extérieur (Rusticité)
  FoliageType? aesthetic;   // Fleur ou Vert
  PlantHeight? shape;       // Suspendu ou Sol
  LeafPersistence? persistence; // Type de feuillage
  VegetableType? vegType;   // Type potager
  
  // Constructeur vide par défaut
  PlantMatchCriteria();
}

class PlantMatchMaker {
  
  List<PlantSpeciesData> findMatches(PlantMatchCriteria criteria) {
    // 1. On récupère toute la base
    // (Astuce : on peut ajouter une méthode getAll() dans EncyclopediaService 
    // ou utiliser search('') si getAll n'existe pas)
    List<PlantSpeciesData> allPlants = EncyclopediaService().getAll(); 

    return allPlants.where((p) => _matches(p, criteria)).toList();
  }

  /// Lumière que la plante accepte pour la lumière disponible : la sienne, ou
  /// un cran voisin qui lui convient (mi-ombre dans un endroit lumineux…),
  /// jamais une plante de lumière dans un coin sombre.
  static const _lightOk = {
    LightLevel.low: {LightLevel.low, LightLevel.partial},
    LightLevel.partial: {LightLevel.partial, LightLevel.low},
    LightLevel.brightInd: {LightLevel.brightInd, LightLevel.partial},
    LightLevel.direct: {LightLevel.direct, LightLevel.brightInd},
  };

  bool _matches(PlantSpeciesData p, PlantMatchCriteria c) {
    final fruitTrees = c.category == PlantCategory.vegetable && c.vegType == VegetableType.fruitTree;

    // 1. Catégorie. Les arbres fruitiers sont rangés en extérieur : le potager
    //    les propose quand on demande « Arbre fruitier ».
    if (fruitTrees) {
      if (p.vegType != VegetableType.fruitTree) return false;
    } else if (c.category != null && p.category != c.category) {
      return false;
    }

    // 2. Lumière
    if (c.light != null && !_lightOk[c.light]!.contains(p.light)) return false;

    // 3. Facile : difficulté « Facile » ; hors potager, supporte aussi les
    //    oublis d'arrosage (un légume se doit d'être arrosé souvent).
    if (c.lowMaintenance == true) {
      if (p.difficulty != Difficulty.easy) return false;
      if (c.category != PlantCategory.vegetable && p.waterSummer < 7) return false;
    }

    // 4. Animaux / enfants : aucune toxicité, même légère (irritante)
    if (c.petSafe == true && p.toxicity != Toxicity.none) return false;

    // 5. Hiver : compte pour ce qui reste en place l'hiver (extérieur, arbres
    //    fruitiers, légumes et aromatiques vivaces), pas pour les cultures d'été.
    if (c.minTemp != null) {
      final staysOutside = c.category == PlantCategory.outdoor || fruitTrees || p.cycle == PlantCycle.perennial;
      if (staysOutside && p.temperature.index < c.minTemp!.index) return false;
    }

    // 6. Esthétique (FoliageType)
    if (c.aesthetic != null && p.foliage != c.aesthetic) return false;

    // 7. Forme : en intérieur, « suspendue » = les retombantes, et « au sol /
    //    sur table » tout le reste (les grimpantes s'y dressent sur un tuteur).
    if (c.shape != null) {
      if (c.category == PlantCategory.indoor) {
        final hanging = p.height == PlantHeight.hanging;
        if ((c.shape == PlantHeight.hanging) != hanging) return false;
      } else if (p.height != c.shape) {
        return false;
      }
    }

    // 8. Feuillage (LeafPersistence)
    if (c.persistence != null && p.persistence != c.persistence) return false;

    // 9. Type potager (VegetableType)
    if (c.vegType != null && p.vegType != c.vegType) return false;

    return true;
  }
}
