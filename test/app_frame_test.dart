import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/main.dart';

void main() {
  testWidgets('le bas des listes reste au-dessus de la barre Android', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(bottom: 144); // Barre de navigation : 48 dp
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      builder: appFrame,
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24), // Comme l'écran « Aujourd'hui »
          children: [for (var i = 0; i < 40; i++) SizedBox(height: 60, child: Text('Ligne $i'))],
        ),
      ),
    ));
    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pumpAndSettle();

    final last = tester.getRect(find.text('Ligne 39'));
    expect(last.bottom, lessThanOrEqualTo(800 - 48)); // Écran de 800 dp, barre de 48 dp
  });
}
