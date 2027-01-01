/*
* Album photo d'une plante.
* - Ajout depuis l'appareil photo ou la galerie (plusieurs photos d'un coup),
*   datées avec la date de prise de vue (EXIF) et compressées.
* - Grille avec date modifiable et badge sur la photo de couverture.
* - Visionneuse plein écran : balayage, couverture, date, note, suppression.
*/

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../data/database_service.dart';
import '../../models/plant.dart';
import '../../models/plant_photo.dart';
import '../../services/photo_import.dart';
import '../../services/photo_storage.dart';

class PhotoGalleryScreen extends StatefulWidget {
  final Plant plant;

  const PhotoGalleryScreen({super.key, required this.plant});

  @override
  State<PhotoGalleryScreen> createState() => _PhotoGalleryScreenState();
}

class _PhotoGalleryScreenState extends State<PhotoGalleryScreen> {
  List<PlantPhoto>? _photos;
  String? _cover;
  // Progression d'un import multiple (null = pas d'import en cours)
  ({int done, int total})? _progress;

  @override
  void initState() {
    super.initState();
    _cover = widget.plant.photoPath == null ? null : PhotoStorage.nameOf(widget.plant.photoPath!);
    _load();
  }

  Future<void> _load() async {
    final db = DatabaseService();
    final photos = await db.getPhotosForPlant(widget.plant.id);
    final fresh = await db.getPlant(widget.plant.id);
    final plant = fresh == null ? const <Plant>[] : [fresh];
    if (!mounted) return;
    setState(() {
      _photos = photos;
      if (plant.isNotEmpty) {
        final path = plant.first.photoPath;
        _cover = path == null ? null : PhotoStorage.nameOf(path);
      }
    });
  }

  bool _isCover(PlantPhoto photo) => _cover != null && PhotoStorage.nameOf(photo.path) == _cover;

  // --- AJOUT ---

  Future<void> _addPhotos() async {
    final source = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text("Prendre une photo"),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text("Choisir dans la galerie"),
              subtitle: const Text("Plusieurs photos possibles"),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final import = PhotoImport();
    List<ImportedPhoto> imported;
    if (source == 'camera') {
      final photo = await import.fromCamera();
      imported = photo == null ? [] : [photo];
    } else {
      imported = await import.fromGalleryMultiple(
        onProgress: (done, total) {
          if (mounted) setState(() => _progress = (done: done, total: total));
        },
      );
    }
    if (mounted) setState(() => _progress = null);
    if (imported.isEmpty) return;

    final db = DatabaseService();
    for (final photo in imported) {
      await db.addPhoto(PlantPhoto(
        id: const Uuid().v4(),
        plantId: widget.plant.id,
        path: photo.name,
        date: photo.takenAt ?? DateTime.now(),
        note: '',
      ));
    }
    // Première photo de l'album sans couverture : elle devient la couverture
    if (_cover == null) {
      await db.setCover(widget.plant.id, imported.first.name);
    }
    await _load();

    if (mounted && imported.length > 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("${imported.length} photos ajoutées")),
      );
    }
  }

  // --- MODIFICATIONS ---

  Future<bool> _confirmDelete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Supprimer ?"),
        content: const Text("Cette photo sera effacée de l'album."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Annuler")),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Supprimer", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    return confirm == true;
  }

  Future<void> _delete(PlantPhoto photo) async {
    await DatabaseService().deletePhoto(photo.id);
    await _load();
  }

  Future<DateTime?> _pickDate(BuildContext ctx, DateTime initial) {
    final now = DateTime.now();
    return showDatePicker(
      context: ctx,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(1990),
      lastDate: now,
      locale: const Locale("fr", "FR"),
    );
  }

  Future<PlantPhoto?> _changeDate(BuildContext ctx, PlantPhoto photo) async {
    final picked = await _pickDate(ctx, photo.date);
    if (picked == null) return null;
    // On garde l'heure d'origine pour conserver l'ordre dans une même journée
    final date = DateTime(picked.year, picked.month, picked.day, photo.date.hour, photo.date.minute);
    final updated = photo.copyWith(date: date);
    await DatabaseService().updatePhoto(updated);
    await _load();
    return updated;
  }

  Future<PlantPhoto?> _editNote(BuildContext ctx, PlantPhoto photo) async {
    final controller = TextEditingController(text: photo.note ?? '');
    final note = await showDialog<String>(
      context: ctx,
      builder: (dCtx) => AlertDialog(
        title: const Text("Note"),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(hintText: "Ex : première fleur !"),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text("Annuler")),
          TextButton(onPressed: () => Navigator.pop(dCtx, controller.text.trim()), child: const Text("Enregistrer")),
        ],
      ),
    );
    controller.dispose();
    if (note == null) return null;
    final updated = photo.copyWith(note: note);
    await DatabaseService().updatePhoto(updated);
    await _load();
    return updated;
  }

  Future<void> _setCover(PlantPhoto photo) async {
    await DatabaseService().setCover(widget.plant.id, photo.path);
    await _load();
  }

  void _openViewer(int index) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _PhotoViewer(
          photos: _photos!,
          initialIndex: index,
          isCover: _isCover,
          onSetCover: _setCover,
          onChangeDate: _changeDate,
          onEditNote: _editNote,
          confirmDelete: _confirmDelete,
          onDelete: _delete,
        ),
      ),
    );
  }

  // --- AFFICHAGE ---

  @override
  Widget build(BuildContext context) {
    final photos = _photos;
    return Scaffold(
      appBar: AppBar(
        title: Text("Album de ${widget.plant.displayName}"),
        backgroundColor: Theme.of(context).colorScheme.secondary,
        bottom: _progress == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(4),
                child: LinearProgressIndicator(
                  value: _progress!.total == 0 ? null : _progress!.done / _progress!.total,
                ),
              ),
      ),
      body: photos == null
          ? const Center(child: CircularProgressIndicator())
          : photos.isEmpty
              ? _buildEmpty()
              : _buildGrid(photos),
      floatingActionButton: FloatingActionButton(
        onPressed: _progress == null ? _addPhotos : null,
        child: _progress == null
            ? const Icon(Icons.add_a_photo)
            : Text("${_progress!.done}/${_progress!.total}", style: const TextStyle(fontSize: 12)),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.photo_library_outlined, size: 64, color: context.subtle),
          const SizedBox(height: 16),
          Text("Aucune photo pour l'instant.", style: TextStyle(color: context.muted)),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _addPhotos,
            icon: const Icon(Icons.add_a_photo),
            label: const Text("Ajouter la première"),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(List<PlantPhoto> photos) {
    // Vignettes décodées à la taille d'affichage : beaucoup moins de mémoire
    final thumbWidth = (MediaQuery.sizeOf(context).width / 2 * MediaQuery.devicePixelRatioOf(context)).round();
    // Vignette carrée + ligne de date (environ 40 px) sous la photo
    final cell = (MediaQuery.sizeOf(context).width - 16 - 8) / 2;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 88),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisExtent: cell + 40 * MediaQuery.textScalerOf(context).scale(1),
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: photos.length,
      itemBuilder: (context, index) {
        final photo = photos[index];
        return Card(
          elevation: 2,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _openViewer(index),
                  onLongPress: () => _setCover(photo),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.file(
                        PhotoStorage.file(photo.path),
                        fit: BoxFit.cover,
                        cacheWidth: thumbWidth,
                        errorBuilder: (_, __, ___) => Container(
                          color: context.subtle,
                          child: Icon(Icons.broken_image, color: context.muted),
                        ),
                      ),
                      if (_isCover(photo))
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: context.muted,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.star, size: 14, color: Colors.amber),
                                SizedBox(width: 4),
                                Text("Couverture", style: TextStyle(color: Colors.white, fontSize: 11)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              InkWell(
                onTap: () => _changeDate(context, photo),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        DateFormat('d MMM yyyy', 'fr_FR').format(photo.date),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.edit_calendar, size: 14, color: context.muted),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// --- VISIONNEUSE PLEIN ÉCRAN ---

class _PhotoViewer extends StatefulWidget {
  final List<PlantPhoto> photos;
  final int initialIndex;
  final bool Function(PlantPhoto) isCover;
  final Future<void> Function(PlantPhoto) onSetCover;
  final Future<PlantPhoto?> Function(BuildContext, PlantPhoto) onChangeDate;
  final Future<PlantPhoto?> Function(BuildContext, PlantPhoto) onEditNote;
  final Future<bool> Function() confirmDelete;
  final Future<void> Function(PlantPhoto) onDelete;

  const _PhotoViewer({
    required this.photos,
    required this.initialIndex,
    required this.isCover,
    required this.onSetCover,
    required this.onChangeDate,
    required this.onEditNote,
    required this.confirmDelete,
    required this.onDelete,
  });

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final List<PlantPhoto> _photos = List.of(widget.photos);
  late final PageController _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  PlantPhoto get _current => _photos[_index];

  void _replace(PlantPhoto? updated) {
    if (updated == null || !mounted) return;
    setState(() => _photos[_index] = updated);
  }

  Future<void> _delete() async {
    // On confirme AVANT de supprimer ou de fermer
    if (!await widget.confirmDelete()) return;
    final photo = _current;
    await widget.onDelete(photo);
    if (!mounted) return;
    if (_photos.length == 1) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _photos.removeAt(_index);
      if (_index >= _photos.length) _index = _photos.length - 1;
    });
  }

  Future<void> _setCover() async {
    await widget.onSetCover(_current);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Photo de couverture mise à jour")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = _current;
    final cover = widget.isCover(photo);
    final note = photo.note;
    return Scaffold(
      backgroundColor: context.colors.onSurface,
      appBar: AppBar(
        backgroundColor: context.colors.onSurface,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(DateFormat('d MMMM yyyy', 'fr_FR').format(photo.date), style: const TextStyle(fontSize: 16)),
            Text("${_index + 1} / ${_photos.length}", style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(cover ? Icons.star : Icons.star_border, color: cover ? Colors.amber : null),
            tooltip: cover ? "Photo de couverture" : "Définir comme couverture",
            onPressed: cover ? null : _setCover,
          ),
          IconButton(
            icon: const Icon(Icons.edit_calendar),
            tooltip: "Changer la date",
            onPressed: () async => _replace(await widget.onChangeDate(context, photo)),
          ),
          IconButton(
            icon: const Icon(Icons.edit_note),
            tooltip: "Note",
            onPressed: () async => _replace(await widget.onEditNote(context, photo)),
          ),
          IconButton(
            icon: const Icon(Icons.delete),
            tooltip: "Supprimer",
            onPressed: _delete,
          ),
        ],
      ),
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: _photos.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => InteractiveViewer(
              child: Center(
                child: Image.file(
                  PhotoStorage.file(_photos[i].path),
                  errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white54, size: 64),
                ),
              ),
            ),
          ),
          if (note != null && note.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: context.muted,
                padding: const EdgeInsets.all(16),
                child: SafeArea(
                  top: false,
                  child: Text(note, style: const TextStyle(color: Colors.white, fontSize: 15)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
