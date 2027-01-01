import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/plant_species_data.dart';

/// La photo d'une fiche de l'encyclopédie, avec de quoi créditer son auteur.
class EncyclopediaPhoto {
  const EncyclopediaPhoto({required this.file, required this.author, required this.license, required this.fileName});

  final File file;
  final String author;
  final String license;

  /// Nom du fichier sur Wikimedia Commons.
  final String fileName;

  String get credit => [
        if (author.isNotEmpty) author,
        if (license.isNotEmpty) license,
        'Wikimedia Commons',
      ].join(' · ');
}

/// Photos des fiches, prises dans l'article Wikipédia de la plante (photo
/// principale, hébergée sur Wikimedia Commons avec son auteur et sa licence).
///
/// Téléchargées depuis le téléphone à la première ouverture d'une fiche, puis
/// gardées sur l'appareil : l'encyclopédie reste utilisable hors connexion.
class EncyclopediaPhotos {
  EncyclopediaPhotos._();

  static final EncyclopediaPhotos instance = EncyclopediaPhotos._();

  /// Pour les tests.
  http.Client client = http.Client();
  Directory? directory;

  static const _userAgent = 'Seve/3.1 (https://github.com/Aktawind/mon_jardin)';

  /// Une fiche sans photo trouvée n'est recherchée à nouveau qu'après ce délai.
  static const _retryAfter = Duration(days: 30);

  final Map<String, Future<EncyclopediaPhoto?>> _loading = {};
  final Map<String, EncyclopediaPhoto?> _memory = {};

  Future<Directory> _dir() async {
    final dir = directory ??= Directory(p.join((await getApplicationSupportDirectory()).path, 'encyclopedia'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static String keyOf(PlantSpeciesData data) =>
      (data.latin.isNotEmpty ? data.latin : data.species).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

  /// La photo déjà sur l'appareil, sans rien télécharger (listes).
  EncyclopediaPhoto? cached(PlantSpeciesData data) => _memory[keyOf(data)];

  /// La photo de la fiche : sur l'appareil, sinon téléchargée. `null` si
  /// aucune photo n'est trouvée ou sans réseau.
  Future<EncyclopediaPhoto?> photoFor(PlantSpeciesData data) {
    final key = keyOf(data);
    if (_memory.containsKey(key) && _memory[key] != null) return Future.value(_memory[key]);
    return _loading[key] ??= _load(data, key).whenComplete(() {
      // Un bloc : une flèche renverrait ce même Future, qui s'attendrait lui-même.
      _loading.remove(key);
    });
  }

  Future<EncyclopediaPhoto?> _load(PlantSpeciesData data, String key) async {
    final dir = await _dir();
    final image = File(p.join(dir.path, '$key.jpg'));
    final meta = File(p.join(dir.path, '$key.json'));
    try {
      if (meta.existsSync()) {
        final info = (jsonDecode(await meta.readAsString()) as Map).cast<String, Object?>();
        if (info['none'] == true) {
          final when = DateTime.tryParse('${info['date']}');
          if (when != null && DateTime.now().difference(when) < _retryAfter) return _memory[key] = null;
        } else if (image.existsSync()) {
          return _memory[key] = EncyclopediaPhoto(
            file: image,
            author: '${info['author'] ?? ''}',
            license: '${info['license'] ?? ''}',
            fileName: '${info['file'] ?? ''}',
          );
        }
      }

      // Sans réseau : pas de nouvel essai avant quelques minutes (liste qui défile)
      final failed = _failedAt;
      if (failed != null && DateTime.now().difference(failed) < const Duration(minutes: 5)) return null;

      // Pas plus de quelques téléchargements à la fois (liste qui défile)
      while (_active >= _maxActive) {
        await (_slot ??= Completer<void>()).future;
      }
      _active++;
      try {
        return _memory[key] = await _download(data, image, meta);
      } finally {
        _active--;
        final slot = _slot;
        _slot = null;
        slot?.complete();
      }
    } on Object catch (error) {
      // Pas de réseau, Wikipédia indisponible : on réessaiera plus tard.
      _failedAt = DateTime.now();
      debugPrint('Photo de ${data.species} : $error');
      return null;
    }
  }

  int _active = 0;
  DateTime? _failedAt;
  Completer<void>? _slot;
  static const _maxActive = 4;

  Future<EncyclopediaPhoto?> _download(PlantSpeciesData data, File image, File meta) async {
    {
      final found = await _find([if (data.latin.isNotEmpty) data.latin, data.species]);
      if (found == null) {
        await meta.writeAsString(jsonEncode({'none': true, 'date': DateTime.now().toIso8601String()}));
        return null;
      }
      final (thumbUrl, fileName) = found;
      final bytes = await _get(Uri.parse(thumbUrl));
      final credits = await _credits(fileName);
      final partial = File('${image.path}.part');
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(image.path);
      await meta.writeAsString(jsonEncode({'file': fileName, 'author': credits.$1, 'license': credits.$2}));
      return EncyclopediaPhoto(file: image, author: credits.$1, license: credits.$2, fileName: fileName);
    }
  }

  /// L'image principale de l'article Wikipédia (français) du premier titre
  /// qui en a une : (adresse de la miniature, nom du fichier sur Commons).
  Future<(String, String)?> _find(List<String> titles) async {
    for (final title in titles) {
      final json = await _json(Uri.https('fr.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'formatversion': '2',
        'redirects': '1',
        'prop': 'pageimages',
        'piprop': 'thumbnail|name',
        'pithumbsize': '600',
        'titles': title,
      }));
      final pages = ((json['query'] as Map?)?['pages'] as List?) ?? const [];
      for (final page in pages.cast<Map>()) {
        final thumb = (page['thumbnail'] as Map?)?['source'] as String?;
        final name = page['pageimage'] as String?;
        if (thumb != null && name != null) return (thumb, name);
      }
    }
    return null;
  }

  /// Auteur et licence du fichier, depuis Wikimedia Commons.
  Future<(String, String)> _credits(String fileName) async {
    try {
      final json = await _json(Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'formatversion': '2',
        'prop': 'imageinfo',
        'iiprop': 'extmetadata',
        'iiextmetadatafilter': 'Artist|LicenseShortName',
        'titles': 'File:$fileName',
      }));
      final pages = ((json['query'] as Map?)?['pages'] as List?) ?? const [];
      final info = ((pages.firstOrNull as Map?)?['imageinfo'] as List?)?.firstOrNull as Map?;
      final metadata = (info?['extmetadata'] as Map?) ?? const {};
      String value(String name) => '${(metadata[name] as Map?)?['value'] ?? ''}';
      return (plainText(value('Artist')), plainText(value('LicenseShortName')));
    } on Object {
      return ('', '');
    }
  }

  /// Le texte d'un champ HTML de Commons (auteur souvent sous forme de lien).
  static String plainText(String html) => html
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Future<Map<String, Object?>> _json(Uri uri) async =>
      (jsonDecode(utf8.decode(await _get(uri))) as Map).cast<String, Object?>();

  Future<List<int>> _get(Uri uri) async {
    final response = await client
        .get(uri, headers: {'User-Agent': _userAgent, 'Api-User-Agent': _userAgent})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw HttpException('${response.statusCode}', uri: uri);
    return response.bodyBytes;
  }

  /// Au démarrage : met en mémoire les photos déjà téléchargées (pour les
  /// listes), sans rien télécharger.
  Future<void> warmUp(Iterable<PlantSpeciesData> all) async {
    try {
      final dir = await _dir();
      for (final data in all) {
        final key = keyOf(data);
        final image = File(p.join(dir.path, '$key.jpg'));
        final meta = File(p.join(dir.path, '$key.json'));
        if (!image.existsSync() || !meta.existsSync()) continue;
        final info = (jsonDecode(meta.readAsStringSync()) as Map).cast<String, Object?>();
        _memory[key] = EncyclopediaPhoto(
          file: image,
          author: '${info['author'] ?? ''}',
          license: '${info['license'] ?? ''}',
          fileName: '${info['file'] ?? ''}',
        );
      }
    } on Object catch (error) {
      debugPrint('Photos de l\'encyclopédie : $error');
    }
  }
}
