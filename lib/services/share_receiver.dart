/*
* Photos partagées vers Sève depuis une autre application (Galerie → Partager → Sève).
* Le côté Android (MainActivity.kt) copie les images dans le cache ; ici on ouvre l'écran
* de choix de la plante, puis on range les photos dans son album.
*/

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../data/database_service.dart';
import '../models/plant.dart';
import '../models/plant_photo.dart';
import '../ui/screens/share_to_plant_screen.dart';
import 'photo_import.dart';

class ShareReceiver {
  static const _channel = MethodChannel('io.github.aktawind.seve/share');

  /// À appeler une fois l'application affichée.
  static Future<void> start(GlobalKey<NavigatorState> navigator) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') await _open(navigator, call.arguments);
    });
    try {
      final initial = await _channel.invokeMethod<Object?>('ready');
      if (initial != null) await _open(navigator, initial);
    } on MissingPluginException {
      // Pas sur Android (tests) : rien à faire
    } catch (e) {
      debugPrint("Partage : $e");
    }
  }

  static Future<void> _open(GlobalKey<NavigatorState> navigator, Object? arguments) async {
    if (arguments is! Map) return;
    final paths = List<String>.from(arguments['paths'] as List? ?? const []);
    final closeWhenDone = arguments['closeWhenDone'] == true;
    final received = arguments['received'] as int? ?? paths.length;

    // Le navigateur peut ne pas être encore construit au tout premier lancement
    for (var i = 0; i < 20 && navigator.currentState == null; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    final nav = navigator.currentState;
    if (nav == null) return;

    if (paths.isEmpty) {
      ScaffoldMessenger.maybeOf(nav.context)?.showSnackBar(
        const SnackBar(content: Text("Impossible de lire la photo partagée.")),
      );
      return;
    }

    await nav.push(MaterialPageRoute(
      builder: (_) => ShareToPlantScreen(
        paths: paths,
        unreadable: received - paths.length,
        closeWhenDone: closeWhenDone,
      ),
    ));
  }

  /// Range des photos (fichiers temporaires) dans l'album d'une plante.
  /// Chaque photo est datée de sa prise de vue et compressée, comme un import depuis l'album.
  /// La première devient la couverture si [makeCover] ou si la plante n'en a pas.
  /// Renvoie le nombre de photos ajoutées.
  static Future<int> addToPlant(
    Plant plant,
    List<String> paths, {
    bool makeCover = false,
    void Function(int done, int total)? onProgress,
  }) async {
    final db = DatabaseService();
    final added = <ImportedPhoto>[];
    for (var i = 0; i < paths.length; i++) {
      onProgress?.call(i, paths.length);
      final source = File(paths[i]);
      if (!await source.exists()) continue;
      final photo = await PhotoImport.importFile(source);
      await db.addPhoto(PlantPhoto(
        id: const Uuid().v4(),
        plantId: plant.id,
        path: photo.name,
        date: photo.takenAt ?? DateTime.now(),
        note: '',
      ));
      added.add(photo);
    }
    onProgress?.call(paths.length, paths.length);

    if (added.isNotEmpty && (makeCover || plant.photoPath == null)) {
      await db.setCover(plant.id, added.first.name);
    }
    await discard(paths);
    return added.length;
  }

  /// Supprime les copies temporaires.
  static Future<void> discard(List<String> paths) async {
    for (final path in paths) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }
}
