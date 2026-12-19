import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/ui/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('le choix Auto / Clair / Sombre est gardé entre deux lancements', () async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController.instance;
    await theme.load();
    expect(theme.value, ThemeMode.system); // Auto par défaut

    await theme.set(ThemeMode.dark);
    theme.value = ThemeMode.light; // Simule un redémarrage
    await theme.load();
    expect(theme.value, ThemeMode.dark);
  });

  testWidgets('les couleurs du thème suivent le mode sombre', (tester) async {
    late Color light, dark;
    for (final b in [Brightness.light, Brightness.dark]) {
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(b),
        home: Builder(builder: (context) {
          if (b == Brightness.light) {
            light = context.tint(Colors.blue);
          } else {
            dark = context.tint(Colors.blue);
          }
          return const SizedBox();
        }),
      ));
      await tester.pumpAndSettle(); // Le changement de thème est animé
    }
    expect(light.computeLuminance(), greaterThan(0.6)); // Pastel clair
    expect(dark.computeLuminance(), lessThan(0.1)); // Fond sombre teinté
  });
}
