import 'package:abrj_iraq/services/tower_gps_freshness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 23, 9);
  test('GPS fix age must be actual, bounded and never future', () {
    expect(isTowerGpsFresh(now, now), isTrue);
    expect(
      isTowerGpsFresh(now.subtract(const Duration(seconds: 29)), now),
      isTrue,
    );
    expect(
      isTowerGpsFresh(now.subtract(const Duration(seconds: 30)), now),
      isFalse,
    );
    expect(
      isTowerGpsFresh(now.subtract(const Duration(minutes: 5)), now),
      isFalse,
    );
    expect(
      isTowerGpsFresh(now.add(const Duration(milliseconds: 1)), now),
      isFalse,
    );
    expect(isTowerGpsFresh(null, now), isFalse);
  });
}
