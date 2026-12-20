import 'dart:convert';
/*
* Modèle pour une plante individuelle.
* Contient les informations de base, les fréquences de soin, ainsi que les dates de suivi (dernier arrosage, etc.).
* Intègre aussi des champs issus de l'encyclopédie pour un meilleur suivi.
*/

import '../services/encyclopedia_service.dart';
import 'plant_status.dart';

class Plant {
  final String id;
  final String name;
  final String species;
  final String location;
  final String? room;
  final String? photoPath;
  
  // Arrosage
  final int waterFrequencySummer;
  final int waterFrequencyWinter;
  
  // Nouveaux champs encyclopédiques
  final String? lightLevel;       
  final String? temperatureInfo;  
  final String? humidityPref;     
  final String? soilType;        
  final String? pruningInfo;     
  final String? careInfo;
  final String? generalInfo;
  
  // Fertilisation
  final int fertilizerFreq;      // Jours (ex: 15 ou 30). 0 si pas besoin.
  
  // Rempotage
  final int repottingFreq;       // Mois (ex: 12, 24).
  
  // Suivi temporel
  final DateTime dateAdded;
  final DateTime? lastWatered;
  final DateTime? lastFertilized;
  final DateTime? lastRepotted;  // Date du dernier rempotage (ou achat)

  final String lifecycleStage;  // 'seed' (graine), 'seedling' (semis), 'planted' (en place)
  final bool trackWatering;     // true = on gère, false = on ignore (ex: arbre dehors)
  final bool trackRepotting;    // true = on gère
  final bool trackFertilizer;   // true = on gère
  final bool waterCustom;       // true = fréquence propre à la plante (prioritaire sur l'encyclopédie)

  // Fin de vie (2.4) : morte, donnée, culture terminée. 'alive' sinon.
  final PlantStatus status;
  final DateTime? statusDate;
  final String? statusNote;

  // Taille : tous les N ans (1 = chaque année, 0 = jamais). Base v11.
  final int pruneEveryYears;

  // « Pas cette fois » : date du dernier report de chaque action ({ 'prune': date }). Base v12.
  final Map<String, DateTime> skips;

  // « Ne plus proposer » la récolte (arbre d'ornement dont on ne cueille pas les fruits). Base v12.
  final bool harvestOff;

  Plant({
    required this.id,
    required this.name,
    required this.species,
    required this.location,
    this.room,
    this.photoPath,
    this.waterFrequencySummer = 7,
    this.waterFrequencyWinter = 14,
    this.lightLevel,
    this.temperatureInfo,
    this.humidityPref,
    this.soilType,
    this.pruningInfo,
    this.careInfo,
    this.generalInfo,
    this.fertilizerFreq = 30, // Par défaut 1 mois
    this.repottingFreq = 24,  // Par défaut 2 ans
    required this.dateAdded,
    this.lastWatered,
    this.lastFertilized,
    this.lastRepotted,
    this.lifecycleStage = 'planted', // Par défaut, c'est une plante en pot
    this.trackWatering = true,       // Par défaut, on veut des notifs
    this.trackRepotting = true,
    this.trackFertilizer = true,
    this.waterCustom = false,
    this.status = PlantStatus.alive,
    this.statusDate,
    this.statusNote,
    this.pruneEveryYears = 1,
    this.skips = const {},
    this.harvestOff = false,
  });

  /// La plante n'est plus suivie (morte, donnée, culture terminée).
  bool get isArchived => status != PlantStatus.alive;

   bool get _isWinter {
    final month = DateTime.now().month;
    return month >= 10 || month <= 3;
  }

  // Fréquence d'arrosage pour une saison donnée.
  // Priorité : fréquence propre à la plante (réglée par le curseur ou "terre humide/sèche")
  // > encyclopédie > valeurs enregistrées.
  int seasonFrequency({required bool winter}) {
    if (!waterCustom) {
      final data = EncyclopediaService().getData(species);
      if (data != null) return winter ? data.waterWinter : data.waterSummer;
    }
    return winter ? waterFrequencyWinter : waterFrequencySummer;
  }

  // Fréquence utilisée aujourd'hui (selon la saison)
  int get effectiveWaterFrequency => seasonFrequency(winter: _isWinter);

  DateTime get nextWateringDate {
    // Si la fréquence est 0 (ou négative), on renvoie une date très lointaine
    // Cela signifie "Pas besoin d'arroser"
    if (effectiveWaterFrequency <= 0) return DateTime(2100);

    if (lastWatered == null) return dateAdded;
    return lastWatered!.add(Duration(days: effectiveWaterFrequency));
  }
  
  // --- CALCUL INTELLIGENT FERTILISATION ---
  DateTime get nextFertilizingDate {
    // 1. Si fréquence 0, jamais
    if (fertilizerFreq <= 0) return DateTime(2100);

    // 2. Date théorique (Dernière fois + fréquence)
    // Si jamais fait, on dit 2 semaines après l'ajout
    DateTime baseDate = lastFertilized != null 
        ? lastFertilized!.add(Duration(days: fertilizerFreq))
        : dateAdded.add(const Duration(days: 14));

    // 3. Correction selon l'Encyclopédie (Hivernage)
    final speciesData = EncyclopediaService().getData(species);
    
    // Si on a des infos sur l'hivernage
    final rest = speciesData?.winteringMonths ?? EncyclopediaService.defaultRestMonths;
    if (rest.isNotEmpty && rest.length < 12) {
      // Tant que la date tombe pendant le repos, on repousse au mois suivant
      while (rest.contains(baseDate.month)) {
        // On passe au 1er du mois suivant
        // ex: Si on est le 15 Décembre et que Décembre est repos -> 1er Janvier
        // Si Janvier est aussi repos -> 1er Février...
        baseDate = DateTime(baseDate.year, baseDate.month + 1, 1);
      }
    }
    
    return baseDate;
  }

  // --- CALCUL INTELLIGENT REMPOTAGE ---
  DateTime get nextRepottingDate {
    if (repottingFreq <= 0) return DateTime(2100);

    // 1. Date théorique (ex: Date d'achat + 24 mois)
    DateTime baseDate = (lastRepotted ?? dateAdded);
    DateTime targetDate = DateTime(baseDate.year, baseDate.month + repottingFreq, baseDate.day);

    // 2. Correction selon l'Encyclopédie (Période idéale)
    final speciesData = EncyclopediaService().getData(species);

    if (speciesData != null && speciesData.repottingMonths.isNotEmpty) {
      // Tant que le mois cible N'EST PAS dans la liste idéale, on avance
      // ex: Si théorique = Novembre, mais idéal = [Mars, Avril]
      // -> On avance jusqu'à Mars de l'année suivante.
      
      // Sécurité anti-boucle infinie : on s'arrête si on a fait plus de 12 mois de recherche
      int safetyCounter = 0;
      while (!speciesData.repottingMonths.contains(targetDate.month) && safetyCounter < 12) {
        targetDate = DateTime(targetDate.year, targetDate.month + 1, 1);
        safetyCounter++;
      }
    }

    return targetDate;
  }

  // Jours restants
  int get daysUntilWatering {
    if (effectiveWaterFrequency <= 0) return 999; 
    
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    
    // On convertit en heure locale (.toLocal()) 
    // AVANT de prendre l'année/mois/jour pour être raccord avec le téléphone
    final nextLocal = nextWateringDate.toLocal(); 
    
    final next = DateTime(nextLocal.year, nextLocal.month, nextLocal.day);
    
    return next.difference(today).inDays;
  }

  // LOGIQUE D'AFFICHAGE DU NOM
  // Si le nom est différent de l'espèce (surnom) -> "Pépette"
  // Sinon -> "Monstera"
  String get displayName {
    if (name.isEmpty) return species;
    return name;
  }

  Plant copyWith({
    String? name,
    String? location,
    String? room,
    String? photoPath,
    String? lifecycleStage,
    bool? trackWatering,
    bool? trackFertilizer,
    bool? trackRepotting,
    PlantStatus? status,
    DateTime? statusDate,
    String? statusNote,
    int? pruneEveryYears,
    Map<String, DateTime>? skips,
    bool? harvestOff,
  }) {
    return Plant(
      id: id,
      name: name ?? this.name,
      species: species,
      location: location ?? this.location,
      room: room ?? this.room,
      photoPath: photoPath ?? this.photoPath,
      waterFrequencySummer: waterFrequencySummer,
      waterFrequencyWinter: waterFrequencyWinter,
      lightLevel: lightLevel,
      temperatureInfo: temperatureInfo,
      humidityPref: humidityPref,
      soilType: soilType,
      pruningInfo: pruningInfo,
      careInfo: careInfo,
      generalInfo: generalInfo,
      fertilizerFreq: fertilizerFreq,
      repottingFreq: repottingFreq,
      dateAdded: dateAdded,
      lastWatered: lastWatered,
      lastFertilized: lastFertilized,
      lastRepotted: lastRepotted,
      lifecycleStage: lifecycleStage ?? this.lifecycleStage,
      trackWatering: trackWatering ?? this.trackWatering,
      trackFertilizer: trackFertilizer ?? this.trackFertilizer,
      trackRepotting: trackRepotting ?? this.trackRepotting,
      waterCustom: waterCustom,
      status: status ?? this.status,
      statusDate: statusDate ?? this.statusDate,
      statusNote: statusNote ?? this.statusNote,
      pruneEveryYears: pruneEveryYears ?? this.pruneEveryYears,
      skips: skips ?? this.skips,
      harvestOff: harvestOff ?? this.harvestOff,
    );
  }

  factory Plant.fromMap(Map<String, dynamic> map) {
    return Plant(
      id: map['id'],
      name: map['name'],
      species: map['species'],
      location: map['location'],
      room: map['room'],
      photoPath: map['photo_path'],
      waterFrequencySummer: map['water_freq_summer'] ?? 7,
      waterFrequencyWinter: map['water_freq_winter'] ?? 14,
      // Mapping V3
      lightLevel: map['light_level'],
      temperatureInfo: map['temperature_info'],
      humidityPref: map['humidity_pref'],
      soilType: map['soil_type'],
      pruningInfo: map['pruning_info'],
      fertilizerFreq: map['fertilizer_freq'] ?? 30,
      repottingFreq: map['repotting_freq'] ?? 24,
      // Mapping V4
      dateAdded: DateTime.parse(map['date_added']),
      lastWatered: map['last_watered'] != null ? DateTime.parse(map['last_watered']) : null,
      lastFertilized: map['last_fertilized'] != null ? DateTime.parse(map['last_fertilized']) : null,
      lastRepotted: map['last_repotted'] != null ? DateTime.parse(map['last_repotted']) : null,
      // Mapping V5
      lifecycleStage: map['lifecycle_stage'] ?? 'planted',
      trackWatering: map['track_watering'] == 0 ? false : true,
      trackFertilizer: map['track_fertilizer'] == 0 ? false : true,
      trackRepotting: map['track_repotting'] == 0 ? false : true,
      //Mapping V6
      careInfo: map['care_info'],
      generalInfo: map['general_info'],
      // Mapping V8
      waterCustom: map['water_custom'] == 1,
      // Mapping V10
      status: PlantStatus.fromCode(map['status']),
      statusDate: map['status_date'] != null ? DateTime.tryParse(map['status_date']) : null,
      statusNote: map['status_note'],
      // Mapping V11
      pruneEveryYears: map['prune_every'] ?? 1,
      skips: _decodeSkips(map['skips']),
      harvestOff: map['harvest_off'] == 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'species': species,
      'location': location,
      'room': room,
      'photo_path': photoPath,
      'water_freq_summer': waterFrequencySummer,
      'water_freq_winter': waterFrequencyWinter,
      // Mapping V3
      'light_level': lightLevel,
      'temperature_info': temperatureInfo,
      'humidity_pref': humidityPref,
      'soil_type': soilType,
      'pruning_info': pruningInfo,
      'care_info': careInfo,
      'general_info': generalInfo,
      'fertilizer_freq': fertilizerFreq,
      'repotting_freq': repottingFreq,
      // Mapping V4
      'date_added': dateAdded.toIso8601String(),
      'last_watered': lastWatered?.toIso8601String(),
      'last_fertilized': lastFertilized?.toIso8601String(),
      'last_repotted': lastRepotted?.toIso8601String(),
      // Mapping V5
      'lifecycle_stage': lifecycleStage,
      'track_watering': trackWatering ? 1 : 0,
      'track_fertilizer': trackFertilizer ? 1 : 0,
      'track_repotting': trackRepotting ? 1 : 0,
      // Mapping V8
      'water_custom': waterCustom ? 1 : 0,
      // Mapping V10
      'status': status.code,
      'status_date': statusDate?.toIso8601String(),
      'status_note': statusNote,
      // Mapping V11
      'prune_every': pruneEveryYears,
      'skips': skips.isEmpty ? null : jsonEncode({for (final e in skips.entries) e.key: e.value.toIso8601String()}),
      'harvest_off': harvestOff ? 1 : 0,
    };
  }

  static Map<String, DateTime> _decodeSkips(Object? raw) {
    if (raw is! String || raw.isEmpty) return const {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in map.entries)
          if (DateTime.tryParse(e.value.toString()) != null) e.key: DateTime.parse(e.value.toString()),
      };
    } catch (_) {
      return const {};
    }
  }
}
