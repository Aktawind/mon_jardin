import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/models/flowering.dart';

void main() {
  test('périodes qui passent le nouvel an', () {
    expect(floweringRuns([11, 12, 1, 2]), [
      [11, 12, 1, 2]
    ]);
    expect(floweringRuns([4, 5, 9]), [
      [4, 5],
      [9]
    ]);
  });

  test('texte près de la photo', () {
    expect(floweringSummary([], DateTime(2027, 5, 1)), isNull);
    expect(floweringSummary([4, 5, 6], DateTime(2027, 5, 1)), "En fleurs jusqu'en juin");
    expect(floweringSummary([4, 5, 6], DateTime(2027, 6, 1)), 'En fleurs ce mois-ci');
    expect(floweringSummary([4, 5, 6], DateTime(2027, 1, 1)), 'Floraison : avril à juin');
    expect(floweringSummary([11, 12, 1, 2], DateTime(2027, 1, 2)), "En fleurs jusqu'en février");
    expect(floweringSummary([4, 5, 8, 9], DateTime(2027, 7, 1)), 'Floraison : avril à mai et août à septembre');
  });
}
