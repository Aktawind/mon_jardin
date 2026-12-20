/*
* « Fait » sur une tâche du calendrier : on enregistre l'action dans le journal
* (et on met à jour la plante), puis on recalcule les rappels.
*/

import '../data/database_service.dart';
import '../models/calendar_task.dart';
import '../models/plant.dart';
import '../models/plant_event.dart';
import 'notification_service.dart';

class TaskActions {
  /// Marque la tâche comme faite aujourd'hui. Renvoie le message à afficher.
  static Future<String> complete(CalendarTask task) async {
    final db = DatabaseService();
    // Version à jour de la plante (l'écran a pu en garder une ancienne copie)
    final plant = await db.getPlant(task.plant.id) ?? task.plant;
    final now = DateTime.now();
    String message;

    switch (task.type) {
      case TaskType.water:
        await db.updatePlantWatering(plant.id);
        message = "${plant.displayName} a été arrosée 💧";
      case TaskType.fertilizer:
        await db.updatePlantFertilizing(plant.id);
        message = "Engrais noté pour ${plant.displayName} 🌱";
      case TaskType.repot:
        await db.updatePlantRepotting(plant.id);
        message = "Rempotage noté pour ${plant.displayName} 🪴";
      case TaskType.prune:
        await db.logEvent(PlantEvent(plantId: plant.id, type: 'prune', date: now));
        message = "Taille notée pour ${plant.displayName} ✂️";
      case TaskType.harvest:
        await db.logEvent(PlantEvent(plantId: plant.id, type: 'harvest', date: now));
        message = "Récolte notée pour ${plant.displayName} 🧺";
      case TaskType.sow:
        // Semé : la graine passe au stade Semis (comme dans la fiche)
        await db.updatePlant(plant.copyWith(lifecycleStage: 'seedling'));
        await db.logEvent(PlantEvent(plantId: plant.id, type: 'sow', date: now, note: "Changement de stade : seedling"));
        message = "${plant.displayName} est semée 🌱";
      case TaskType.planting:
        await db.updatePlant(plant.copyWith(lifecycleStage: 'planted'));
        await db.logEvent(PlantEvent(plantId: plant.id, type: 'planting', date: now, note: "Changement de stade : planted"));
        message = "${plant.displayName} est en pleine terre 🌿";
      case TaskType.wintering:
        await db.logEvent(PlantEvent(plantId: plant.id, type: 'wintering', date: now));
        message = "Hivernage noté pour ${plant.displayName}";
    }

    try {
      await NotificationService().rescheduleAll();
    } catch (_) {}
    return message;
  }

  /// « Pas cette fois » : la tâche disparaît jusqu'à sa prochaine période (ou, pour l'engrais,
  /// jusqu'au cycle suivant). Renvoie le message et de quoi annuler.
  static Future<(String, Future<void> Function())> skip(CalendarTask task) async {
    final db = DatabaseService();
    final plant = await db.getPlant(task.plant.id) ?? task.plant;
    final skips = {...plant.skips, task.type.name: DateTime.now()};
    await db.updatePlant(plant.copyWith(skips: skips));
    await _reschedule();
    final message = task.type == TaskType.fertilizer
        ? "Engrais reporté au prochain cycle pour ${plant.displayName}"
        : "${_noun(task.type)} reporté${_feminine(task.type) ? 'e' : ''} à la prochaine période pour ${plant.displayName}";
    return (message, () => _restore(plant));
  }

  /// Peut-on arrêter complètement les rappels de ce type ? (Pas le semis ni la mise en terre :
  /// ils font avancer le cycle de la plante.)
  static bool canStop(TaskType type) =>
      const {TaskType.prune, TaskType.harvest, TaskType.fertilizer, TaskType.repot}.contains(type);

  /// « Ne plus proposer » : plus aucun rappel de ce type pour cette plante.
  /// Réversible depuis la fiche (taille, récolte) ou la modification de la plante (engrais, rempotage).
  static Future<(String, Future<void> Function())> stop(CalendarTask task) async {
    final db = DatabaseService();
    final plant = await db.getPlant(task.plant.id) ?? task.plant;
    final updated = switch (task.type) {
      TaskType.prune => plant.copyWith(pruneEveryYears: 0),
      TaskType.harvest => plant.copyWith(harvestOff: true),
      TaskType.fertilizer => plant.copyWith(trackFertilizer: false),
      TaskType.repot => plant.copyWith(trackRepotting: false),
      _ => plant,
    };
    await db.updatePlant(updated);
    await _reschedule();
    final where = switch (task.type) {
      TaskType.prune || TaskType.harvest => "réactivable dans sa fiche",
      _ => "réactivable en modifiant la plante",
    };
    return ("Plus de rappel « ${_noun(task.type).toLowerCase()} » pour ${plant.displayName} ($where)", () => _restore(plant));
  }

  static Future<void> _restore(Plant plant) async {
    await DatabaseService().updatePlant(plant);
    await _reschedule();
  }

  static Future<void> _reschedule() async {
    try {
      await NotificationService().rescheduleAll();
    } catch (_) {}
  }

  static String _noun(TaskType type) => switch (type) {
        TaskType.water => "Arrosage",
        TaskType.fertilizer => "Engrais",
        TaskType.repot => "Rempotage",
        TaskType.prune => "Taille",
        TaskType.harvest => "Récolte",
        TaskType.sow => "Semis",
        TaskType.planting => "Mise en terre",
        TaskType.wintering => "Hivernage",
      };

  static bool _feminine(TaskType type) => const {TaskType.prune, TaskType.harvest, TaskType.planting}.contains(type);

  /// Libellé du bouton « Fait » selon le type de tâche.
  static String doneLabel(TaskType type) => switch (type) {
        TaskType.water => "Arrosée",
        TaskType.fertilizer => "Engrais mis",
        TaskType.repot => "Rempotée",
        TaskType.prune => "Taillée",
        TaskType.harvest => "Récoltée",
        TaskType.sow => "Semée",
        TaskType.planting => "Mise en terre",
        TaskType.wintering => "Fait",
      };
}

/// Choix proposés pour la fréquence de taille.
const Map<int, String> pruneFrequencies = {
  1: "Chaque année",
  2: "Tous les 2 ans",
  3: "Tous les 3 ans",
  4: "Tous les 4 ans",
  5: "Tous les 5 ans",
  0: "Jamais (pas de rappel)",
};
