import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Proportions (largeur / hauteur) des photos, lues une fois puis mémorisées.
/// L'image décodée est la même que celle affichée (même `FileImage`) : rien
/// n'est décodé deux fois.
class PhotoAspect {
  static final _futures = <String, Future<double?>>{};
  static final _values = <String, double>{};

  static double? cached(File? file) => file == null ? null : _values[file.path];

  static Future<double?> of(File? file) {
    if (file == null) return Future.value(null);
    return _futures.putIfAbsent(file.path, () {
      final done = Completer<double?>();
      final stream = FileImage(file).resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          final aspect = info.image.width / info.image.height;
          _values[file.path] = aspect;
          if (!done.isCompleted) done.complete(aspect);
          stream.removeListener(listener);
        },
        onError: (_, _) {
          _futures.remove(file.path);
          if (!done.isCompleted) done.complete(null);
          stream.removeListener(listener);
        },
      );
      stream.addListener(listener);
      return done.future;
    });
  }
}

/// Grand écran (tablette) : photo à gauche et infos à droite.
bool isWideLayout(BuildContext context) => MediaQuery.sizeOf(context).width >= 600;

/// Proportions retenues pour l'affichage : celles de la photo, entre un
/// portrait 3:4 et un paysage 4:3 (au-delà on recadre un peu), 4:3 sans photo.
double displayAspect(double? aspect) => (aspect ?? 4 / 3).clamp(3 / 4, 4 / 3);

/// L'en-tête d'une fiche, sous forme de slivers :
/// - téléphone : la photo sur toute la largeur, à la hauteur qui suit ses
///   proportions (portrait plus haut, paysage plus bas), qui se replie ;
/// - tablette : une barre simple, puis la photo à gauche et [side] à droite.
List<Widget> photoHeaderSlivers(
  BuildContext context, {
  required String title,
  required Widget photo,
  required double? aspect,
  required Widget side,
  Widget? leading,
  List<Widget>? actions,
  Color? background,
}) {
  final size = MediaQuery.sizeOf(context);
  final bg = background ?? Theme.of(context).colorScheme.primary;
  final ratio = displayAspect(aspect);
  if (!isWideLayout(context)) {
    return [
      SliverAppBar(
        expandedHeight: math.min(size.width / ratio, size.height * 0.6),
        pinned: true,
        backgroundColor: bg,
        foregroundColor: Colors.white,
        leading: leading,
        actions: actions,
        flexibleSpace: FlexibleSpaceBar(
          title: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              shadows: [Shadow(color: Colors.black45, blurRadius: 10)],
            ),
          ),
          background: photo,
        ),
      ),
    ];
  }
  final width = math.min(size.width * 0.42, 380.0);
  return [
    SliverAppBar(
      pinned: true,
      backgroundColor: bg,
      foregroundColor: Colors.white,
      leading: leading,
      actions: actions,
      title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
    ),
    SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(width: width, height: width / ratio, child: photo),
            ),
            const SizedBox(width: 24),
            Expanded(child: side),
          ],
        ),
      ),
    ),
  ];
}
