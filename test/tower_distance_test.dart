import 'package:abrj_iraq/services/tower_distance.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const tower = LatLng(33.0, 44.0);
  test('missing endpoint cannot display a stale distance', () {
    expect(approximateTowerDistance(null, tower), isNull);
    expect(approximateTowerDistance(tower, null), isNull);
  });
  test(
    'current GPS changes update distance without changing retained tower',
    () {
      const near = LatLng(33.001, 44.0);
      const far = LatLng(33.010, 44.0);
      expect(approximateTowerDistance(near, tower), closeTo(111, 3));
      expect(approximateTowerDistance(far, tower), closeTo(1112, 10));
      expect(approximateTowerDistance(tower, tower), 0);
    },
  );
}
