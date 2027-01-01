import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// La version publiée n'a que le manifeste principal (celui de debug ajoute
// Internet pour les outils de développement) : sans cette ligne, ni la
// synchro ni les photos de l'encyclopédie ne fonctionnent.
void main() {
  test('la version publiée peut utiliser Internet', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android.permission.INTERNET'));
  });
}
