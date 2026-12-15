import 'package:flutter_test/flutter_test.dart';
import 'package:mon_jardin/services/photo_import.dart';

void main() {
  test('date EXIF lue correctement', () {
    expect(PhotoImport.parseExifDate('2023:06:14 18:42:05'), DateTime(2023, 6, 14, 18, 42, 5));
  });

  test('dates EXIF absentes ou invalides ignorées', () {
    expect(PhotoImport.parseExifDate(null), isNull);
    expect(PhotoImport.parseExifDate(''), isNull);
    expect(PhotoImport.parseExifDate('0000:00:00 00:00:00'), isNull);
    expect(PhotoImport.parseExifDate('1980:01:01 00:00:00'), isNull);
    expect(PhotoImport.parseExifDate('2999:01:01 00:00:00'), isNull);
  });
}
