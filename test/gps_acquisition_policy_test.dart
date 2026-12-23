import 'package:abrj_iraq/services/gps_acquisition_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 23, 10);
  test('reuse a fresh fix and refresh immediately at expiry', () {
    final p = GpsAcquisitionPolicy();
    expect(
      p.shouldRead(now.subtract(const Duration(seconds: 29)), now),
      isFalse,
    );
    expect(
      p.shouldRead(now.subtract(const Duration(seconds: 30)), now),
      isTrue,
    );
    expect(
      p.shouldRead(now.subtract(const Duration(seconds: 40)), now),
      isTrue,
    );
    expect(p.shouldRead(null, now), isTrue);
  });
  test(
    'failed automatic attempts back off but explicit request may bypass',
    () {
      final p = GpsAcquisitionPolicy()..recordFailure(now);
      expect(p.shouldRead(null, now.add(const Duration(seconds: 10))), isFalse);
      expect(p.shouldRead(null, now.add(const Duration(seconds: 15))), isTrue);
      expect(
        p.shouldRead(null, now.add(const Duration(seconds: 1)), explicit: true),
        isTrue,
      );
      expect(p.shouldRead(now, now.add(const Duration(seconds: 1))), isFalse);
      p.recordSuccess();
      expect(p.shouldRead(null, now.add(const Duration(seconds: 1))), isTrue);
    },
  );
}
