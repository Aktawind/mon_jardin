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

/// Menu « ⋮ » d'une tâche : « Pas cette fois » et « Ne plus proposer », avec Annuler.
class TaskMoreButton extends StatelessWidget {
  final CalendarTask task;
  final VoidCallback onChanged;

  const TaskMoreButton({super.key, required this.task, required this.onChanged});

  Future<void> _run(BuildContext context, Future<(String, Future<void> Function())> Function(CalendarTask) action) async {
    final messenger = ScaffoldMessenger.of(context);
    final (message, undo) = await action(task);
    onChanged();
    messenger.showSnackBar(SnackBar(
      content: Text(message),
      action: SnackBarAction(label: "Annuler", onPressed: () async {
        await undo();
        onChanged();
      }),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert, color: context.muted),
      tooltip: "Autres choix",
      onSelected: (choice) => _run(context, choice == 'skip' ? TaskActions.skip : TaskActions.stop),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'skip',
          child: ListTile(
            leading: const Icon(Icons.next_plan_outlined),
            title: const Text("Pas cette fois"),
            subtitle: Text(task.type == TaskType.fertilizer ? "Reporter au prochain cycle" : "Reporter à la prochaine période"),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        if (TaskActions.canStop(task.type))
          const PopupMenuItem(
            value: 'stop',
            child: ListTile(
              leading: Icon(Icons.notifications_off_outlined),
              title: Text("Ne plus proposer"),
              subtitle: Text("Pour cette plante"),
              contentPadding: EdgeInsets.zero,
            ),
          ),
      ],
    );
  }
}

/// « Fait » + « ⋮ », à placer en fin de ligne.
class TaskButtons extends StatelessWidget {
  final CalendarTask task;
  final VoidCallback onChanged;

  const TaskButtons({super.key, required this.task, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TaskDoneButton(task: task, onDone: onChanged),
        // L'arrosage se règle depuis la fiche (terre sèche / humide)
        if (task.type != TaskType.water) TaskMoreButton(task: task, onChanged: onChanged),
      ],
    );
  }
}
