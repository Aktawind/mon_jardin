/*
* Thème de l'appli : clair, sombre, ou selon le téléphone (Paramètres → Apparence).
*/

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _seed = Color.fromARGB(255, 69, 187, 163); // Vert d'eau
const _secondary = Color.fromARGB(255, 243, 190, 179); // Rose pâle

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: _seed,
    brightness: brightness,
    // Le rose pâle reste lisible en clair ; en sombre, on laisse le schéma choisir
    secondary: dark ? null : _secondary,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    // Sans couleur : le titre prend celle de la barre (foregroundColor)
    appBarTheme: const AppBarTheme(
      centerTitle: true,
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
    ),
  );
}

/// Choix du thème, gardé entre deux lancements.
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController._() : super(ThemeMode.system);
  static final ThemeController instance = ThemeController._();

  static const _key = 'theme_mode';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    value = ThemeMode.values.firstWhere((m) => m.name == prefs.getString(_key), orElse: () => ThemeMode.system);
  }

  Future<void> set(ThemeMode mode) async {
    value = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, mode.name);
  }
}

/// Couleurs qui suivent le thème, pour remplacer les gris et teintes écrits en dur.
extension AppColors on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// Texte secondaire (ex-gris 600/700).
  Color get muted => colors.onSurfaceVariant;

  /// Texte ou icône discrets (ex-gris 400/500).
  Color get faint => colors.outline;

  /// Fond discret (ex-gris 100 à 300).
  Color get subtle => colors.surfaceContainerHighest;

  /// Fond teinté d'une couleur (ex-shade 50/100).
  Color tint(MaterialColor c) =>
      isDark ? Color.alphaBlend(c.withValues(alpha: 0.22), colors.surface) : c.shade100;

  /// Fond très léger d'une couleur (ex-shade 50).
  Color tintLight(MaterialColor c) =>
      isDark ? Color.alphaBlend(c.withValues(alpha: 0.14), colors.surface) : c.shade50;

  /// Texte ou icône posés sur [tint] (ex-shade 800/900).
  Color onTint(MaterialColor c) => isDark ? c.shade200 : c.shade800;

  /// Couleur d'accent lisible sur le fond (ex-shade 700, ou la couleur pure pour du texte).
  Color accent(MaterialColor c) => isDark ? c.shade300 : c.shade700;
}

extension AppBarColors on BuildContext {
  /// Barre de titre colorée en clair ; en sombre, une barre sombre (moins éblouissante).
  Color get barBg => isDark ? colors.surfaceContainer : colors.primary;
  Color get onBar => isDark ? colors.onSurface : colors.onPrimary;
}
