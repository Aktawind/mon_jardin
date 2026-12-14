/*
* Stockage des photos des plantes.
* La base ne garde que le NOM du fichier (ex: "3f2a....jpg"), jamais le chemin complet :
* le dossier de l'application change d'un téléphone à l'autre (et quand l'identifiant
* de l'application change), le nom, lui, reste valable.
* Les anciennes données (chemins complets) restent lisibles : on n'utilise que le nom.
*/

import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

class PhotoStorage {
  static String? _directory;

  /// Extensions reconnues comme photos (sauvegarde, restauration, nettoyage).
  static const imageExtensions = {'.jpg', '.jpeg', '.png', '.webp', '.heic', '.heif', '.gif', '.bmp'};

  static Future<void> init() async {
    _directory = (await getApplicationDocumentsDirectory()).path;
  }

  /// Pour les tests.
  static void initWith(String directory) => _directory = directory;

  static String get directory {
    final dir = _directory;
    if (dir == null) throw StateError('PhotoStorage.init() doit être appelé au démarrage');
    return dir;
  }

  static bool isImage(String path) => imageExtensions.contains(p.extension(path).toLowerCase());

  /// Le nom du fichier, qu'on lui donne un nom ou un ancien chemin complet.
  static String nameOf(String stored) => p.basename(stored);

  /// Le fichier correspondant à une valeur stockée en base (nom ou ancien chemin).
  static File file(String stored) => File(p.join(directory, nameOf(stored)));

  /// Copie une photo dans le dossier de l'application sous un nom unique.
  /// Renvoie le nom à enregistrer en base.
  static Future<String> save(File source) async {
    var extension = p.extension(source.path).toLowerCase();
    if (extension.isEmpty) extension = '.jpg';
    final name = '${const Uuid().v4()}$extension';
    await source.copy(p.join(directory, name));
    return name;
  }

  /// Supprime le fichier d'une photo (sans erreur s'il n'existe plus).
  static Future<void> delete(String? stored) async {
    if (stored == null || stored.isEmpty) return;
    try {
      final f = file(stored);
      if (await f.exists()) await f.delete();
    } catch (_) {
      // Un fichier impossible à supprimer ne doit jamais bloquer l'application.
    }
  }
}
