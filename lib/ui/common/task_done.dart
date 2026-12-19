/*
* Bouton « Fait » des tâches du calendrier, et choix de la fréquence de taille.
*/

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../data/database_service.dart';
import '../../models/calendar_task.dart';
import '../../services/task_actions.dart';

/// Fenêtre « Tailler tous les… ». Renvoie le nombre d'années choisi (0 = jamais), ou null.
Future<int?> showPruneFrequencyDialog(BuildContext context, int current, {String? title}) {
  return showDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(title ?? "Fréquence de taille"),
      children: [
        for (final entry in pruneFrequencies.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, entry.key),
            child: Row(
              children: [
                Icon(
                  entry.key == current ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: entry.key == current ? Theme.of(ctx).colorScheme.primary : context.muted,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Text(entry.value),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Marque une tâche comme faite (avec, pour la taille, le choix de la prochaine fois),
/// affiche un message et appelle [onDone]. Renvoie true si c'est fait.
Future<bool> completeTask(BuildContext context, CalendarTask task, {VoidCallback? onDone}) async {
  if (task.type == TaskType.prune) {
    final years = await showPruneFrequencyDialog(
      context,
      task.plant.pruneEveryYears,
      title: "Taille faite ✂️ Prochaine taille ?",
    );
    if (years == null) return false; // Annulé
    await DatabaseService().setPruneEvery(task.plant.id, years);
  }
  final message = await TaskActions.complete(task);
  onDone?.call();
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
  return true;
}

/// Petit bouton « Fait » à placer en fin de ligne.
class TaskDoneButton extends StatelessWidget {
  final CalendarTask task;
  final VoidCallback onDone;

  const TaskDoneButton({super.key, required this.task, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(Icons.check_circle_outline, color: Theme.of(context).colorScheme.primary),
      tooltip: TaskActions.doneLabel(task.type),
      onPressed: () => completeTask(context, task, onDone: onDone),
    );
  }
}
