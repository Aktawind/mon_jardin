/*
* Import d'une photo (appareil photo ou galerie) :
* 1. Lecture de la date de prise de vue dans les métadonnées EXIF de l'original.
* 2. Compression (1600 px sur le petit côté, JPEG qualité 85) : nette pour suivre
*    l'évolution, mais légère pour le téléphone et la future synchronisation.
*    Les métadonnées (dont la localisation GPS) ne sont pas conservées.
* 3. Enregistrement dans le dossier de l'application sous un nom unique.
*/

import 'dart:io';
import 'package:exif/exif.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'photo_storage.dart';

class ImportedPhoto {
  final String name;        // Nom du fichier à enregistrer en base
  final DateTime? takenAt;  // Date de prise de vue (null si inconnue)

  const ImportedPhoto(this.name, this.takenAt);
}

class PhotoImport {
  static const int minSide = 1600;
  static const int quality = 85;

  final ImagePicker _picker = ImagePicker();

  /// Prend une photo avec l'appareil.
  Future<ImportedPhoto?> fromCamera() async {
    final file = await _picker.pickImage(source: ImageSource.camera, requestFullMetadata: true);
    if (file == null) return null;
    final imported = await importFile(File(file.path));
    // Une photo prise à l'instant : la date du jour si l'EXIF est absent
    return ImportedPhoto(imported.name, imported.takenAt ?? DateTime.now());
  }

  /// Choisit une seule photo dans la galerie.
  Future<ImportedPhoto?> fromGallery() async {
    final file = await _picker.pickImage(source: ImageSource.gallery, requestFullMetadata: true);
    if (file == null) return null;
    return importFile(File(file.path));
  }

  /// Choisit plusieurs photos dans la galerie. [onProgress] reçoit (faites, total).
  Future<List<ImportedPhoto>> fromGalleryMultiple({void Function(int done, int total)? onProgress}) async {
    final files = await _picker.pickMultiImage(requestFullMetadata: true);
    final results = <ImportedPhoto>[];
    for (var i = 0; i < files.length; i++) {
      onProgress?.call(i, files.length);
      results.add(await importFile(File(files[i].path)));
    }
    onProgress?.call(files.length, files.length);
    return results;
  }

  /// Lit la date, compresse et enregistre une photo.
  static Future<ImportedPhoto> importFile(File source) async {
    final takenAt = await readTakenDate(source);
    final name = '${const Uuid().v4()}.jpg';
    final target = p.join(PhotoStorage.directory, name);

    XFile? compressed;
    try {
      compressed = await FlutterImageCompress.compressAndGetFile(
        source.path,
        target,
        minWidth: minSide,
        minHeight: minSide,
        quality: quality,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
    } catch (e) {
      debugPrint("Compression impossible, copie de l'original : $e");
    }

    if (compressed == null) {
      // Format non pris en charge par la compression : on garde l'original tel quel
      var extension = p.extension(source.path).toLowerCase();
      if (extension.isEmpty) extension = '.jpg';
      final fallbackName = '${p.basenameWithoutExtension(name)}$extension';
      await source.copy(p.join(PhotoStorage.directory, fallbackName));
      return ImportedPhoto(fallbackName, takenAt);
    }
    return ImportedPhoto(name, takenAt);
  }

  /// Date de prise de vue lue dans les métadonnées EXIF, ou null.
  static Future<DateTime?> readTakenDate(File file) async {
    try {
      final tags = await readExifFromBytes(await file.readAsBytes());
      for (final key in const ['EXIF DateTimeOriginal', 'EXIF DateTimeDigitized', 'Image DateTime']) {
        final date = parseExifDate(tags[key]?.printable);
        if (date != null) return date;
      }
    } catch (e) {
      debugPrint("EXIF illisible : $e");
    }
    return null;
  }

  /// "2024:05:12 14:33:10" -> DateTime(2024, 5, 12, 14, 33, 10). Null si invalide.
  @visibleForTesting
  static DateTime? parseExifDate(String? value) {
    if (value == null) return null;
    final m = RegExp(r'^(\d{4}):(\d{2}):(\d{2})[ T](\d{2}):(\d{2}):(\d{2})').firstMatch(value.trim());
    if (m == null) return null;
    final parts = [for (var i = 1; i <= 6; i++) int.parse(m.group(i)!)];
    if (parts[0] < 1990 || parts[1] < 1 || parts[1] > 12 || parts[2] < 1 || parts[2] > 31) return null;
    final date = DateTime(parts[0], parts[1], parts[2], parts[3], parts[4], parts[5]);
    // Une date dans le futur est une horloge d'appareil mal réglée
    if (date.isAfter(DateTime.now().add(const Duration(days: 1)))) return null;
    return date;
  }
}
