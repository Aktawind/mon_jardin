import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/ui/screens/plant_detail_screen.dart';

void main() {
  test('durée passée avec la plante', () {
    expect(durationText(DateTime(2024, 1, 10), DateTime(2026, 4, 12)), 'après 2 ans et 3 mois avec toi');
    expect(durationText(DateTime(2024, 1, 10), DateTime(2025, 1, 10)), 'après 1 an avec toi');
    expect(durationText(DateTime(2024, 1, 10), DateTime(2024, 6, 9)), 'après 4 mois avec toi');
    expect(durationText(DateTime(2024, 1, 10), DateTime(2024, 1, 22)), 'après 12 jours avec toi');
    expect(durationText(DateTime(2024, 1, 10), DateTime(2024, 1, 10)), 'le jour même de son arrivée');
  });
}
