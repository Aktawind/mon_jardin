import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/ui/screens/sync_screen.dart';

void main() {
  testWidgets('sans compte : présentation et bouton de connexion', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SyncScreen()));
    expect(find.text('Tes plantes sur tous tes appareils'), findsOneWidget);
    expect(find.text('Se connecter à Google Drive'), findsOneWidget);
  });
}
