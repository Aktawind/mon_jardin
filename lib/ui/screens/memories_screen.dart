/*
* « Souvenirs » : les plantes mortes, données ou dont la culture est terminée.
* Elles gardent leurs photos et leur journal ; on peut les ramener parmi les vivantes,
* les replanter (potager) ou les supprimer définitivement depuis leur fiche.
*/

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:intl/intl.dart';
import '../../data/database_service.dart';
import '../../models/plant.dart';
import '../../models/plant_status.dart';
import '../../services/photo_storage.dart';
import '../common/main_drawer.dart';
import 'plant_detail_screen.dart';

class MemoriesScreen extends StatefulWidget {
  const MemoriesScreen({super.key});

  @override
  State<MemoriesScreen> createState() => _MemoriesScreenState();
}

class _MemoriesScreenState extends State<MemoriesScreen> {
  List<Plant>? _plants;
  PlantStatus? _filter; // null = toutes

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final plants = await DatabaseService().getArchivedPlants();
    if (mounted) setState(() => _plants = plants);
  }

  @override
  Widget build(BuildContext context) {
    final all = _plants;
    final statuses = all == null ? <PlantStatus>{} : all.map((p) => p.status).toSet();
    final shown = all?.where((p) => _filter == null || p.status == _filter).toList();

    return Scaffold(
      drawer: const MainDrawer(currentIndex: 6),
      appBar: AppBar(
        title: const Text("Souvenirs"),
        actions: [
          if (statuses.length > 1)
            PopupMenuButton<PlantStatus?>(
              icon: Badge(isLabelVisible: _filter != null, smallSize: 8, child: const Icon(Icons.filter_list)),
              tooltip: "Filtrer",
              onSelected: (s) => setState(() => _filter = s),
              itemBuilder: (_) => [
                CheckedPopupMenuItem(value: null, checked: _filter == null, child: const Text("Toutes")),
                for (final status in PlantStatus.values.where(statuses.contains))
                  CheckedPopupMenuItem(value: status, checked: _filter == status, child: Text(status.label)),
              ],
            ),
        ],
      ),
      body: shown == null
          ? const Center(child: CircularProgressIndicator())
          : shown.isEmpty
              ? _buildEmpty()
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: shown.length,
                  itemBuilder: (_, i) => _buildCard(shown[i]),
                ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.local_florist_outlined, size: 64, color: context.subtle),
            const SizedBox(height: 16),
            Text(
              "Aucun souvenir pour l'instant.\n\nQuand une plante meurt, est donnée ou qu'une culture se termine, "
              "choisis « Fin de vie » dans sa fiche : elle arrivera ici avec ses photos et son journal.",
              textAlign: TextAlign.center,
              style: TextStyle(color: context.faint),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(Plant plant) {
    final status = plant.status;
    final date = plant.statusDate;
    final when = date == null ? status.label : "${status.label} le ${DateFormat('d MMM yyyy', 'fr_FR').format(date)}";
    final note = plant.statusNote;

    Widget avatar = CircleAvatar(
      radius: 25,
      backgroundColor: context.subtle,
      backgroundImage: plant.photoPath != null
          ? ResizeImage(FileImage(PhotoStorage.file(plant.photoPath!)), width: 150)
          : null,
      child: plant.photoPath == null ? Icon(Icons.spa, color: context.faint) : null,
    );
    // Les plantes mortes en noir et blanc, discrètement
    if (status == PlantStatus.dead) {
      avatar = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0, 0, 0, 1, 0,
        ]),
        child: avatar,
      );
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: Hero(tag: plant.id, child: avatar),
        title: Text(plant.displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(status.icon, size: 14, color: context.accent(status.color)),
                const SizedBox(width: 4),
                Flexible(child: Text(when, style: TextStyle(color: context.onTint(status.color), fontSize: 13))),
              ],
            ),
            if (date != null)
              Text(durationText(plant.dateAdded, date), style: TextStyle(color: context.muted, fontSize: 12)),
            if (note != null && note.isNotEmpty)
              Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 13)),
          ],
        ),
        isThreeLine: true,
        onTap: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => PlantDetailScreen(plant: plant)));
          await _load(); // Ramenée, replantée ou supprimée
        },
      ),
    );
  }
}
