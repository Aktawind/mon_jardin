/*
* Widget pour le menu d'actions rapide sur une plante.
* Permet d'effectuer des actions comme arroser, fertiliser, tailler, rempoter, récolter.
* Permet aussi d'ajuster les observations de terre sèche/humide.
* Utilise des boutons avec icônes pour une interface utilisateur intuitive.
* Affiche des messages de succès via SnackBar.
* Met à jour la base de données locale et reprogramme les notifications.
*/

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../models/plant.dart';
import '../../models/plant_event.dart'; 
import '../../data/database_service.dart';
import '../../services/notification_service.dart';
import 'smart_watering_sheet.dart';

class PlantActionMenu extends StatelessWidget {
  final Plant plant;
  final VoidCallback onSuccess; // Pour rafraichir l'écran parent

  const PlantActionMenu({
    super.key, 
    required this.plant, 
    required this.onSuccess
  });

  // Action générique pour logger et mettre à jour
  Future<void> _performAction(BuildContext context, String type, String successMessage) async {
    Navigator.pop(context); // On ferme le menu tout de suite

    final db = DatabaseService();
    
    // Selon le type, on met à jour la date spécifique dans la table Plant
    if (type == 'water') await db.updatePlantWatering(plant.id);
    if (type == 'fertilizer') await db.updatePlantFertilizing(plant.id);
    if (type == 'repot') await db.updatePlantRepotting(plant.id);
    
    // Pour Taille et Récolte, on logue juste l'événement sans changer de date "future" spécifique
    // (sauf si on ajoute des champs later, mais pour l'instant c'est juste historique)
    if (type == 'prune' || type == 'harvest') {
      await db.logEvent(PlantEvent(
        plantId: plant.id,
        type: type,
        date: DateTime.now(),
      ));
    }

    // On reprogramme les notifs
    // (Astuce : on recharge la plante fraiche pour avoir les nouvelles dates)
    final updatedPlant = await db.getPlant(plant.id);
    try {
      if (updatedPlant != null) await NotificationService().scheduleAllNotifications(updatedPlant);
    } catch (e) {
      // En cas d'erreur de notif, on l'ignore pour ne pas bloquer l'utilisateur
      // (ex: permissions refusées)
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(successMessage),
          backgroundColor: Theme.of(context).colorScheme.primary,
          behavior: SnackBarBehavior.floating, // Plus joli
        ),
      );
    }
    
    onSuccess();
  }

  // L'action "Magique" pour les retards (Anti-Culpabilité)
  Future<void> _resetAll(BuildContext context) async {
    Navigator.pop(context);
    final db = DatabaseService();
    
    // On considère qu'on a arrosé et fertilisé aujourd'hui
    await db.updatePlantWatering(plant.id);
    if (plant.trackFertilizer) {
      await db.updatePlantFertilizing(plant.id);
    }
    
    onSuccess();
    
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Tout est remis au vert ! 🌿")),
      );
    }
  }

  // Nouvelle méthode pour ouvrir l'observation
  void _openObservation(BuildContext context) {
    // On ferme le menu actuel d'abord pour ouvrir le suivant proprement
    Navigator.pop(context);
    
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SmartWateringSheet(
        plant: plant,
        onSuccess: onSuccess,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16), // Padding réduit en hauteur
      decoration: BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea( // Ajout de SafeArea au cas où
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Petit indicateur pour tirer le menu (optionnel mais joli et prend peu de place)
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: context.subtle, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            
            Text(
              "Prendre soin de ${plant.displayName}",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16), // Réduit de 24 à 16

            // 1. ACTIONS RAPIDES
            // On enlève le titre "ACTIONS RAPIDES" pour gagner de la place, c'est implicite avec les icônes
            
            Wrap(
              spacing: 12, // Réduit de 16 à 12
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                _ActionButton(
                  icon: Icons.water_drop,
                  label: "Arroser",
                  color: context.tint(Colors.blue),
                  iconColor: context.onTint(Colors.blue),
                  onTap: () => _performAction(context, 'water', "Plante arrosée ! 💧"),
                ),
                
                if (plant.trackFertilizer)
                  _ActionButton(
                    icon: Icons.science,
                    label: "Engrais", // "Fertiliser" est parfois long, "Engrais" est plus court
                    color: context.tint(Colors.purple),
                    iconColor: context.onTint(Colors.purple),
                    onTap: () => _performAction(context, 'fertilizer', "Miam ! 🧪"),
                  ),

                _ActionButton(
                  icon: Icons.content_cut,
                  label: "Tailler",
                  color: context.tint(Colors.green),
                  iconColor: context.onTint(Colors.green),
                  onTap: () => _performAction(context, 'prune', "Coup de frais ! ✂️"),
                ),

                if (plant.lifecycleStage == 'planted' || plant.location == 'Potager')
                   _ActionButton(
                    icon: Icons.shopping_basket,
                    label: "Récolter",
                    color: context.tint(Colors.orange),
                    iconColor: Colors.deepOrange,
                    onTap: () => _performAction(context, 'harvest', "Bon appétit ! 🍅"),
                  ),

                _ActionButton(
                  icon: Icons.change_circle,
                  label: "Rempoter",
                  color: context.tint(Colors.brown),
                  iconColor: context.onTint(Colors.brown),
                  onTap: () => _performAction(context, 'repot', "Nouvelle maison ! 🪴"),
                ),
              ],
            ),

            const SizedBox(height: 16),
            const Divider(),
            // On enlève le titre "OBSERVATIONS" aussi

            // 2. OBSERVATIONS (Compacté)
            ListTile(
              dense: true, // Rend le ListTile plus compact
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(radius: 16, backgroundColor: context.tintLight(Colors.teal), child: Icon(Icons.touch_app, size: 18, color: Colors.teal)),
              title: const Text("Ajuster (Terre sèche/humide)", style: TextStyle(fontSize: 14)),
              onTap: () => _openObservation(context),
            ),
            
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(radius: 16, backgroundColor: context.subtle, child: Icon(Icons.history, size: 18, color: context.muted)),
              title: const Text("J'ai tout fait sans noter", style: TextStyle(fontSize: 14)),
              onTap: () => _resetAll(context),
            ),
          ],
        ),
      ),
    );
  }
}

// Petit Widget interne pour les boutons carrés
class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon, required this.label, required this.color, required this.iconColor, required this.onTap
  });

  @override
  Widget build(BuildContext context) {
    // Calcul un peu plus serré
    final width = (MediaQuery.of(context).size.width - 48 - 24) / 3; 

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12), 
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(vertical: 12), 
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, size: 28, color: iconColor), 
            const SizedBox(height: 4),
            Text(label, style: TextStyle(color: iconColor, fontWeight: FontWeight.bold, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}