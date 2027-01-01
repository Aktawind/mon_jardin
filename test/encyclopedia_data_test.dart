import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/models/enums.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';

// Vérifie le vrai fichier de l'encyclopédie.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fiches cactus et plantes grasses, trouvées aussi par un autre nom', () async {
    await EncyclopediaService().load();
    final cactus = EncyclopediaService().getData('Cactus')!;
    expect(cactus.winteringMonths, [11, 12, 1, 2]);
    expect(EncyclopediaService().getData('mammillaria')?.species, 'Cactus');
    expect(EncyclopediaService().getData('Succulente')?.species, 'Plante grasse');
  });

  test('aucune taille proposée tous les mois, et l\'olivier se taille au printemps', () async {
    await EncyclopediaService().load();
    for (final data in EncyclopediaService().getAll()) {
      expect(data.pruningMonths.length, lessThan(12), reason: data.species);
    }
    expect(EncyclopediaService().getData('Olivier')!.pruningMonths, [3, 4]);
  });

  test('plantes courantes ajoutées et autres noms reconnus', () async {
    await EncyclopediaService().load();
    final e = EncyclopediaService();
    for (final name in ['Philodendron', 'Hellébore', 'Brocoli', 'Myrtillier', 'Saintpaulia']) {
      expect(e.getData(name)?.species, name);
    }
    expect(e.getData('Violette africaine')?.species, 'Saintpaulia');
    expect(e.getData('Laurier cerise')?.species, 'Laurier Palme');
    expect(e.getData('Langue de belle-mère')?.species, 'Sansevieria');
    final names = <String>{};
    for (final data in e.getAll()) {
      expect(names.add(data.species.toLowerCase()), isTrue, reason: data.species);
    }
  });

  test('nom latin partout ; plantes proches avec leur propre fiche', () async {
    await EncyclopediaService().load();
    final e = EncyclopediaService();
    for (final data in e.getAll()) {
      expect(data.latin, isNotEmpty, reason: data.species);
    }
    expect(e.getData('Chou-fleur')!.harvestMonths, isNot(contains(1)));
    expect(e.getData('Potimarron')?.species, 'Potimarron');
    expect(e.getData('Butternut')?.species, 'Courge butternut');
    expect(e.getData('Clémentinier')?.species, 'Clémentinier');
    expect(e.getData('Monstera adansonii')?.species, 'Monstera adansonii');
    expect(e.search('Olea').map((d) => d.species), contains('Olivier'));
  });

  test('chaque fiche indique son type de terre', () async {
    final raw = jsonDecode(File('assets/plants_data.json').readAsStringSync()) as Map<String, dynamic>;
    final kinds = SoilKind.values.map((k) => k.name).toSet();
    for (final v in raw.values.cast<Map<String, dynamic>>()) {
      expect(kinds, contains(v['soil_kind']), reason: v['species'] as String);
    }
    await EncyclopediaService().load();
    expect(EncyclopediaService().getData('Orchidée')!.soilKind, SoilKind.orchid);
    expect(EncyclopediaService().getData('Calathea')!.difficulty, Difficulty.hard);
  });
}
