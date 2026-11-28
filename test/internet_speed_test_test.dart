import 'package:abrj_iraq/services/internet_speed_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InternetSpeedTestProfile', () {
    test('keeps the maximum transfer amount visible and bounded', () {
      expect(InternetSpeedTestProfile.quick.maximumTransferBytes,
          7 * 1024 * 1024);
      expect(InternetSpeedTestProfile.standard.maximumTransferBytes,
          30 * 1024 * 1024);
      expect(InternetSpeedTestProfile.detailed.maximumTransferBytes,
          75 * 1024 * 1024);
    });
  });

  group('InternetSpeedTestMath', () {
    test('converts bytes and elapsed time to decimal Mbps', () {
      expect(
        InternetSpeedTestMath.megabitsPerSecond(
          1024 * 1024,
          const Duration(seconds: 1),
        ),
        closeTo(8.388608, 0.000001),
      );
      expect(
        InternetSpeedTestMath.megabitsPerSecond(
          1024 * 1024,
          const Duration(seconds: 2),
        ),
        closeTo(4.194304, 0.000001),
      );
    });

    test('returns the median latency rather than an outlier-sensitive mean', () {
      expect(InternetSpeedTestMath.median([20, 21, 22, 23, 400]), 22);
      expect(InternetSpeedTestMath.median([10, 20, 30, 40]), 25);
    });

    test('calculates mean absolute variation across adjacent samples', () {
      expect(
        InternetSpeedTestMath.averageAbsoluteVariation([30, 50, 40]),
        15,
      );
      expect(
        InternetSpeedTestMath.averageAbsoluteVariation([30]),
        0,
      );
      expect(
        InternetSpeedTestMath.averageAbsoluteVariation(<double>[]),
        0,
      );
    });

    test('does not invent a speed for zero or negative durations', () {
      expect(
        InternetSpeedTestMath.megabitsPerSecond(
          1024,
          Duration.zero,
        ),
        0,
      );
      expect(
        () => InternetSpeedTestMath.megabitsPerSecond(-1, const Duration(seconds: 1)),
        throwsArgumentError,
      );
    });
  });
}
