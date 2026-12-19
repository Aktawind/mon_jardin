/*
* Fenêtre « Fin de vie » : morte, donnée, ou culture terminée (potager), avec date et note.
* La plante quitte les listes, le calendrier et les rappels, mais garde ses photos et son
* journal : on la retrouve dans « Souvenirs ».
*/

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:intl/intl.dart';
import '../../data/database_service.dart';
import '../../models/plant.dart';
import '../../models/plant_status.dart';
import '../../services/notification_service.dart';

/// Ouvre la fenêtre et enregistre le choix. Renvoie true si la plante a été archivée.
Future<bool> showEndOfLifeSheet(BuildContext context, Plant plant, {PlantStatus? initial}) async {
  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true, // Le clavier (note) ne doit pas cacher le bouton
    builder: (_) => _EndOfLifeSheet(plant: plant, initial: initial),
  );
  return done == true;
}

class _EndOfLifeSheet extends StatefulWidget {
  final Plant plant;
  final PlantStatus? initial;

  const _EndOfLifeSheet({required this.plant, this.initial});

  @override
  State<_EndOfLifeSheet> createState() => _EndOfLifeSheetState();
}

class _EndOfLifeSheetState extends State<_EndOfLifeSheet> {
  late final List<PlantStatus> _choices = PlantStatus.endChoices(widget.plant.location);
  late PlantStatus _status = widget.initial ?? _choices.first;
  DateTime _date = DateTime.now();
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String get _hint => switch (_status) {
        PlantStatus.dead => "Ex : trop arrosée, coup de froid…",
        PlantStatus.given => "Ex : à Mamie, à Julie…",
        PlantStatus.finished => "Ex : belle récolte, 4 kg de tomates",
        PlantStatus.alive => "",
      };

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: widget.plant.dateAdded.isBefore(DateTime(1990)) ? DateTime(1990) : widget.plant.dateAdded,
      lastDate: DateTime.now(),
      locale: const Locale("fr", "FR"),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await DatabaseService().archivePlant(widget.plant.id, _status, _date, _note.text);
    try {
      await NotificationService().cancelAllNotifications(widget.plant);
    } catch (_) {
      // Les rappels seront de toute façon recalculés au prochain lancement
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.plant.displayName;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Fin de vie de $name", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                "Elle quitte tes listes et tes rappels, mais tu gardes ses photos et son journal dans « Souvenirs ».",
                style: TextStyle(color: context.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  for (final status in _choices)
                    ChoiceChip(
                      avatar: Icon(status.icon, size: 18, color: status.color),
                      label: Text(status.label),
                      selected: _status == status,
                      onSelected: (_) => setState(() => _status = status),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event),
                title: Text(DateFormat('d MMMM yyyy', 'fr_FR').format(_date)),
                trailing: const Icon(Icons.edit_calendar),
                onTap: _pickDate,
              ),
              TextField(
                controller: _note,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: "Note (facultatif)",
                  hintText: _hint,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.pop(context, false),
                    child: const Text("Annuler"),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: const Text("Confirmer"),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
