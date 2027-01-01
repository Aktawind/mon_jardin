import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mon_jardin/models/enums.dart';
import 'package:mon_jardin/models/plant_species_data.dart';
import 'package:mon_jardin/services/encyclopedia_photos.dart';

PlantSpeciesData species(String name, String latin) => PlantSpeciesData(
      species: name,
      latin: latin,
      category: PlantCategory.outdoor,
      cycle: PlantCycle.perennial,
      difficulty: Difficulty.easy,
      light: LightLevel.direct,
      humidity: HumidityNeed.low,
      temperature: TemperatureTolerance.hardy,
      toxicity: Toxicity.none,
      waterSummer: 7,
      waterWinter: 15,
      fertilizeFreq: 30,
      repotFreq: 0,
      soilInfo: '',
      pruningInfo: '',
      careInfo: '',
      generalInfo: '',
    );

void main() {
  late Directory dir;
  late List<Uri> calls;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('seve_photos');
    calls = [];
    final photos = EncyclopediaPhotos.instance..directory = dir;
    photos.client = MockClient((request) async {
      calls.add(request.url);
      final url = request.url;
      if (url.host == 'fr.wikipedia.org') {
        final title = url.queryParameters['titles'];
        final pages = title == 'Olea europaea'
            ? [
                {'title': 'Olivier', 'pageimage': 'Olivier.jpg', 'thumbnail': {'source': 'https://upload.wikimedia.org/olivier-600.jpg'}}
              ]
            : [
                {'title': title, 'missing': true}
              ];
        return http.Response(jsonEncode({'query': {'pages': pages}}), 200);
      }
      if (url.host == 'commons.wikimedia.org') {
        return http.Response(
            jsonEncode({
              'query': {
                'pages': [
                  {
                    'imageinfo': [
                      {
                        'extmetadata': {
                          'Artist': {'value': '<a href="//commons.wikimedia.org/wiki/User:Jean">Jean Dupont</a>'},
                          'LicenseShortName': {'value': 'CC BY-SA 4.0'},
                        }
                      }
                    ]
                  }
                ]
              }
            }),
            200);
      }
      return http.Response.bytes([1, 2, 3], 200);
    });
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('photo trouvée par le nom latin, créditée, puis gardée sur l\'appareil', () async {
    final olive = species('Olivier', 'Olea europaea');
    final photo = await EncyclopediaPhotos.instance.photoFor(olive);
    expect(photo, isNotNull);
    expect(photo!.file.readAsBytesSync(), [1, 2, 3]);
    expect(photo.credit, 'Jean Dupont · CC BY-SA 4.0 · Wikimedia Commons');
    expect(EncyclopediaPhotos.instance.cached(olive)?.fileName, 'Olivier.jpg');

    calls.clear();
    await EncyclopediaPhotos.instance.photoFor(olive);
    expect(calls, isEmpty);
  });

  test('sans photo : rien, et pas de nouvelle recherche à chaque ouverture', () async {
    final unknown = species('Plante inconnue', 'Planta ignota');
    expect(await EncyclopediaPhotos.instance.photoFor(unknown), isNull);
    expect(calls.length, 2); // nom latin, puis nom français
    calls.clear();
    expect(await EncyclopediaPhotos.instance.photoFor(unknown), isNull);
    expect(calls, isEmpty);
  });
}
