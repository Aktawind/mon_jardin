import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/models/enums.dart';
import 'package:mon_jardin/services/encyclopedia_service.dart';
import 'package:mon_jardin/services/plant_match_maker.dart';

// Guide d'achat, sur le vrai fichier de l'encyclopédie.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => EncyclopediaService().load());

  List<String> find(PlantMatchCriteria c) => PlantMatchMaker().findMatches(c).map((p) => p.species).toList();

  test('potager : les arbres fruitiers sont proposés', () {
    final r = find(PlantMatchCriteria()
      ..category = PlantCategory.vegetable
      ..vegType = VegetableType.fruitTree);
    expect(r, containsAll(['Pommier', 'Cerisier', 'Figuier']));
  });

  test('potager débutant : les légumes faciles, même arrosés souvent', () {
    final r = find(PlantMatchCriteria()
      ..category = PlantCategory.vegetable
      ..lowMaintenance = true);
    expect(r, containsAll(['Tomate', 'Radis', 'Salade']));
  });

  test("potager : le gel de l'hiver n'écarte pas les cultures d'été", () {
    final r = find(PlantMatchCriteria()
      ..category = PlantCategory.vegetable
      ..minTemp = TemperatureTolerance.hardy);
    expect(r, contains('Tomate'));
    expect(r, isNot(contains('Citronnier')));
  });

  test('animaux : aucune plante même légèrement toxique', () {
    final r = PlantMatchMaker().findMatches(PlantMatchCriteria()
      ..category = PlantCategory.indoor
      ..petSafe = true);
    expect(r, isNotEmpty);
    expect(r.every((p) => p.toxicity == Toxicity.none), isTrue);
  });

  test('intérieur au sol : pas seulement les arbustes', () {
    final r = find(PlantMatchCriteria()
      ..category = PlantCategory.indoor
      ..shape = PlantHeight.shrub);
    expect(r, containsAll(['Ficus Lyrata', 'Monstera Deliciosa']));
    expect(r, isNot(contains('Pothos')));
  });

  test('intérieur lumière tamisée : plantes de mi-ombre et voisines', () {
    final r = find(PlantMatchCriteria()
      ..category = PlantCategory.indoor
      ..light = LightLevel.partial);
    expect(r, contains('Pothos'));
    expect(r, isNot(contains('Aloe Vera')));
  });
}
