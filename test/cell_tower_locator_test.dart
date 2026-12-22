import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abrj_iraq/services/cell_tower_locator.dart';

void main() {
  group('CellTowerLocator privacy', () {
    const key = 'SYNTHETIC_SECRET_MARKER';
    const cell = {'mcc':418,'mnc':20,'tac':12,'cellId':42,'radioTech':'LTE'};
    CellTowerLocator locator(Future<http.Response> Function(http.Request) handler) =>
        CellTowerLocator(clientFactory: () => MockClient(handler));
    Future<String> failure(CellTowerLocator instance) async {
      try {
        await instance.lookup(apiKey:key, cell:cell);
      } on CellTowerLookupException catch (error) {
        return error.message;
      }
      throw StateError('Expected lookup failure');
    }

    test('redacts network errors containing query credentials', () async {
      final result = await failure(locator((request) async {
        throw http.ClientException('synthetic failure', request.url);
      }));
      expect(result, isNot(contains(key)));
      expect(result, isNot(contains('key=')));
    });
    test('redacts API supplied error message', () async {
      final result = await failure(locator((request) async =>
        http.Response(jsonEncode({'stat':'fail','message':key}), 200, request:request)));
      expect(result, isNot(contains(key)));
    });
    test('preserves useful HTTP status without credentials', () async {
      final result = await failure(locator((request) async => http.Response('{}', 401, request:request)));
      expect(result, contains('401'));
      expect(result, isNot(contains(key)));
    });
    test('rejects nonfinite server coordinates safely', () async {
      final result = await failure(locator((request) async => http.Response('{"lat":"NaN","lon":44.2}', 200, request:request)));
      expect(result, isNot(contains(key)));
    });
    test('valid and missing mocked location responses remain supported', () async {
      final valid = await locator((request) async => http.Response('{"lat":33.1,"lon":44.2}',200,request:request)).lookup(apiKey:key,cell:cell);
      expect(valid?.latitude,33.1);
      final missing = await locator((request) async => http.Response('{}',200,request:request)).lookup(apiKey:key,cell:cell);
      expect(missing,isNull);
    });
  });
  group('CellTowerLocation', () {
    test('parses OpenCelliD coordinates and metadata', () {
      final tower = CellTowerLocation.fromJson({
        'lat': 33.3152,
        'lon': 44.3661,
        'range': 1200,
        'samples': 18,
        'radio': 'LTE',
        'cellid': 123456,
      });

      expect(tower.latitude, 33.3152);
      expect(tower.longitude, 44.3661);
      expect(tower.rangeMeters, 1200);
      expect(tower.samples, 18);
      expect(tower.radio, 'LTE');
      expect(tower.cellId, '123456');
    });

    test('rejects invalid coordinates instead of plotting them', () {
      for (final invalid in [
        {'lat':100,'lon':44},
        {'lat':'NaN','lon':44},
        {'lat':33,'lon':'NaN'},
        {'lat':'Infinity','lon':44},
        {'lat':33,'lon':190},
      ]) {
        expect(() => CellTowerLocation.fromJson(invalid),throwsFormatException);
      }
    });
  });
}
