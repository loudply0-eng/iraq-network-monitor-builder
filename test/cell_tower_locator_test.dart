import 'package:flutter_test/flutter_test.dart';
import 'package:abrj_iraq/services/cell_tower_locator.dart';

void main() {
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
      expect(
        () => CellTowerLocation.fromJson({'lat': 100, 'lon': 44}),
        throwsFormatException,
      );
    });
  });
}
