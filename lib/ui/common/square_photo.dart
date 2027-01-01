import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Hauteur de l'en-tête photo d'une fiche : un carré sur toute la largeur du
/// téléphone ; sur un grand écran (tablette), plafonnée pour laisser voir la
/// fiche, la photo restant carrée au centre.
double squareHeaderHeight(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return math.min(size.width, size.height * 0.55);
}

/// Fond d'en-tête : la photo recadrée en carré, centrée. Si l'écran est plus
/// large que haut, les côtés reprennent la couleur de la barre.
class SquarePhoto extends StatelessWidget {
  const SquarePhoto({super.key, required this.image, required this.background});

  final Widget image;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: background,
      child: Center(child: AspectRatio(aspectRatio: 1, child: image)),
    );
  }
}
