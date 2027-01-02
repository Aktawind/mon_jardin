import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/ui/screens/doctor_plant_screen.dart';

// Arbre du Docteur Plante : fichiers réels de assets/diagnostic.
void main() {
  final files = <String, Map<String, dynamic>>{};
  for (final f in Directory('assets/diagnostic').listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last.replaceAll('.json', '');
    files[name] = (jsonDecode(f.readAsStringSync())['nodes'] as Map).cast<String, dynamic>();
  }

  test('aucun lien cassé, tout est atteignable depuis le début', () {
    final seen = <String>{};
    final todo = [('root', 'start')];
    while (todo.isNotEmpty) {
      final (file, node) = todo.removeLast();
      if (!seen.add('$file:$node')) continue;
      final n = files[file]?[node] as Map<String, dynamic>?;
      expect(n, isNotNull, reason: 'lien vers $file:$node');
      for (final c in (n!['choices'] as List? ?? const [])) {
        todo.add(((c['target_file'] as String?) ?? file, c['target_node'] as String));
      }
    }
    for (final e in files.entries) {
      for (final id in e.value.keys) {
        expect(seen, contains('${e.key}:$id'), reason: 'nœud jamais atteint');
      }
    }
  });

  test("chaque question mène quelque part, aucun code interne n'est affiché", () {
    for (final e in files.entries) {
      for (final MapEntry(key: id, value: n) in e.value.entries) {
        final text = jsonEncode(n);
        expect(RegExp(r"'[a-z]+_[a-z_]+'").hasMatch(text), isFalse, reason: '${e.key}:$id');
        if (n['type'] == 'solution') {
          for (final k in ['title', 'description', 'advice']) {
            expect((n[k] as String).trim(), isNotEmpty, reason: '${e.key}:$id $k');
          }
          expect(['low', 'medium', 'high'], contains(n['severity']));
        } else {
          expect((n['choices'] as List).length, greaterThanOrEqualTo(2), reason: '${e.key}:$id');
        }
      }
    }
  });

  test('les ravageurs et maladies courants sont couverts', () {
    final titles = files.values.expand((f) => f.values).map((n) => '${n['title'] ?? ''}').join(' | ');
    for (final t in ['Mouches du terreau', 'Thrips', 'Cloque du pêcher', 'Mildiou de la tomate', 'Pyrale du buis', 'Oïdium', 'Fonte des semis']) {
      expect(titles, contains(t));
    }
  });

  testWidgets('une consultation, puis retour à la question précédente', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: DoctorPlantScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Les feuilles 🍂'));
    await tester.pumpAndSettle();
    expect(find.text('Quel est le symptôme principal ?'), findsOneWidget);
    await tester.tap(find.text('Revenir à la question précédente'));
    await tester.pumpAndSettle();
    expect(find.text('Quel est le symptôme principal ?'), findsNothing);
    expect(find.text('Les feuilles 🍂'), findsOneWidget); // à nouveau un choix
  });
}
