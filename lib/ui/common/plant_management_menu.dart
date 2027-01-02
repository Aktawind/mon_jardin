/*
* Widget pour le menu de gestion d'une plante.
* Permet d'accéder aux actions principales : modifier, supprimer, voir l'album photo, voir l'historique.
* Utilise des ListTile pour une interface utilisateur claire.
*/

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../models/plant.dart';

class PlantManagementMenu extends StatelessWidget {
  final Plant plant;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onHistory;
  final VoidCallback onAlbum;
  final VoidCallback onEncyclopedia;
  final VoidCallback? onDoctor;
  final VoidCallback onEndOfLife; // Morte, donnée, culture terminée
  final VoidCallback onRestore; // Annuler une fin de vie
  final VoidCallback onReplant; // Nouvelle culture de la même plante

  const PlantManagementMenu({
    super.key,
    required this.plant,
    required this.onEdit,
    required this.onDelete,
    required this.onHistory,
    required this.onAlbum,
    required this.onEncyclopedia,
    this.onDoctor,
    required this.onEndOfLife,
    required this.onRestore,
    required this.onReplant,
  });

  Widget _item(BuildContext context, IconData icon, Color color, String text, VoidCallback action) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(text),
      onTap: () {
        Navigator.pop(context);
        action();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [          
            ListTile(
              leading: const Icon(Icons.menu_book, color: Colors.blueGrey),
              title: const Text("Fiche encyclopédique"),
              onTap: () {
                Navigator.pop(context);
                onEncyclopedia();
              },
            ),
            if (onDoctor != null && !plant.isArchived)
              ListTile(
                leading: const Icon(Icons.medical_services, color: Colors.blueGrey),
                title: const Text("Docteur Plante"),
                subtitle: const Text("Un souci ? Diagnostic noté dans le journal"),
                onTap: () {
                  Navigator.pop(context);
                  onDoctor!();
                },
              ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.blueGrey),
              title: const Text("Album Photo"),
              onTap: () {
                Navigator.pop(context);
                onAlbum();
              },
            ),
            ListTile(
              leading: const Icon(Icons.history, color: Colors.blueGrey),
              title: const Text("Journal des actions"),
              onTap: () {
                Navigator.pop(context);
                onHistory();
              },
            ),
            const Divider(),
            if (!plant.isArchived)
              _item(context, Icons.sentiment_dissatisfied, Colors.brown,
                  plant.location == 'Potager' ? "Fin de culture / fin de vie" : "Fin de vie (morte, donnée…)", onEndOfLife),
            if (plant.isArchived)
              _item(context, Icons.undo, Colors.green, "Ramener parmi mes plantes", onRestore),
            if (plant.location == 'Potager')
              _item(context, Icons.replay, Colors.green, "Replanter l'an prochain", onReplant),
            ListTile(
              leading: Icon(Icons.edit, color: context.muted),
              title: const Text("Modifier la fiche"),
              onTap: () {
                Navigator.pop(context);
                onEdit();
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.redAccent),
              title: Text(
                plant.isArchived ? "Supprimer définitivement" : "Supprimer la plante",
                style: const TextStyle(color: Colors.redAccent),
              ),
              onTap: () {
                Navigator.pop(context);
                onDelete();
              },
            ),
          ],
        ),
      ),
    );
  }
}