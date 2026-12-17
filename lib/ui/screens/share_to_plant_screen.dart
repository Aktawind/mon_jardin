/*
* Écran ouvert après « Partager → Sève » depuis la galerie :
* on choisit la plante, et les photos rejoignent son album.
*/

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../data/database_service.dart';
import '../../models/plant.dart';
import '../../services/photo_storage.dart';
import '../../services/plant_list_query.dart';
import '../../services/share_receiver.dart';
import 'photo_gallery_screen.dart';

class ShareToPlantScreen extends StatefulWidget {
  final List<String> paths;
  final int unreadable; // Photos qu'Android n'a pas pu nous transmettre
  // Sève a été ouverte juste pour ce partage : à la fin, on revient à la galerie
  final bool closeWhenDone;

  const ShareToPlantScreen({
    super.key,
    required this.paths,
    this.unreadable = 0,
    this.closeWhenDone = false,
  });

  @override
  State<ShareToPlantScreen> createState() => _ShareToPlantScreenState();
}

class _ShareToPlantScreenState extends State<ShareToPlantScreen> {
  final _search = TextEditingController();
  List<Plant>? _plants;
  bool _makeCover = false;
  ({int done, int total})? _progress;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    DatabaseService().getPlants().then((plants) {
      if (mounted) setState(() => _plants = plants);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    // Abandon : on ne laisse pas traîner les copies temporaires
    if (!_saved) ShareReceiver.discard(widget.paths);
    super.dispose();
  }

  void _leave() {
    if (widget.closeWhenDone) {
      SystemNavigator.pop(); // Retour à l'application qui a partagé
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _addTo(Plant plant) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _progress = (done: 0, total: widget.paths.length));
    final count = await ShareReceiver.addToPlant(
      plant,
      widget.paths,
      makeCover: _makeCover,
      onProgress: (done, total) {
        if (mounted) setState(() => _progress = (done: done, total: total));
      },
    );
    _saved = true;
    if (!mounted) return;
    setState(() => _progress = null);

    final what = count > 1 ? "$count photos ajoutées" : "Photo ajoutée";
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: Colors.green, size: 40),
        title: Text("$what à ${plant.displayName}"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'album'), child: const Text("Voir l'album")),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'back'),
            child: Text(widget.closeWhenDone ? "Retour à la galerie" : "Terminé"),
          ),
        ],
      ),
    );
    if (!mounted) return;

    if (choice == 'album') {
      final fresh = (await DatabaseService().getPlants()).where((p) => p.id == plant.id);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => PhotoGalleryScreen(plant: fresh.isNotEmpty ? fresh.first : plant),
      ));
    } else {
      _leave();
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.paths.length;
    return PopScope(
      canPop: _progress == null, // Pas d'abandon en plein enregistrement
      onPopInvokedWithResult: (didPop, _) {
        // Abandon d'un partage reçu au lancement : on revient directement à la galerie
        if (didPop && widget.closeWhenDone && !_saved) SystemNavigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(count > 1 ? "Ajouter $count photos à…" : "Ajouter la photo à…"),
          bottom: _progress == null
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(4),
                  child: LinearProgressIndicator(
                    value: _progress!.total == 0 ? null : _progress!.done / _progress!.total,
                  ),
                ),
        ),
        body: AbsorbPointer(
          absorbing: _progress != null,
          child: Column(
            children: [
              _buildPreview(),
              if (widget.unreadable > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    "${widget.unreadable} photo(s) n'ont pas pu être lues et seront ignorées.",
                    style: TextStyle(color: Colors.orange[800], fontSize: 13),
                  ),
                ),
              SwitchListTile(
                dense: true,
                title: Text(count > 1 ? "La première devient la photo de couverture" : "En faire la photo de couverture"),
                value: _makeCover,
                onChanged: (v) => setState(() => _makeCover = v),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: "Rechercher une plante",
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    filled: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  ),
                  onChanged: (_) => setState(() {}),
                  onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
                ),
              ),
              Expanded(child: _buildPlants()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview() {
    return SizedBox(
      height: 110,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(12),
        itemCount: widget.paths.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.file(
            File(widget.paths[i]),
            width: 86,
            height: 86,
            fit: BoxFit.cover,
            cacheWidth: 240,
            errorBuilder: (_, __, ___) => Container(
              width: 86,
              color: Colors.grey[200],
              child: const Icon(Icons.image, color: Colors.grey),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlants() {
    final all = _plants;
    if (all == null) return const Center(child: CircularProgressIndicator());
    if (all.isEmpty) {
      return Center(
        child: Text("Aucune plante pour l'instant.", style: TextStyle(color: Colors.grey[500])),
      );
    }
    final plants = applyQuery(all, PlantFilter(query: _search.text), PlantSort.name);
    if (plants.isEmpty) {
      return Center(child: Text("Aucune plante ne correspond.", style: TextStyle(color: Colors.grey[500])));
    }

    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: plants.length,
      itemBuilder: (_, i) {
        final plant = plants[i];
        final room = roomOf(plant);
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: Colors.green[50],
            backgroundImage: plant.photoPath != null
                ? ResizeImage(FileImage(PhotoStorage.file(plant.photoPath!)), width: 120)
                : null,
            child: plant.photoPath == null ? Icon(Icons.spa, color: Colors.green[300]) : null,
          ),
          title: Text(plant.displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(room == noRoomLabel ? plant.location : "${plant.location} · $room"),
          trailing: const Icon(Icons.add_photo_alternate_outlined),
          onTap: () => _addTo(plant),
        );
      },
    );
  }
}
