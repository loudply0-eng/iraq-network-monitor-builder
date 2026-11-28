import 'package:abrj_iraq/services/wifi_scan_freshness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WifiScanFreshness.classify', () {
    test('reports disabled Wi-Fi before interpreting scan flags', () {
      expect(
        WifiScanFreshness.classify(
          wifiEnabled: false,
          scanRequested: false,
          scanCompleted: false,
          scanResultsUpdated: false,
        ),
        WifiScanOutcome.wifiDisabled,
      );
    });

    test('distinguishes a rejected or throttled scan from fresh results', () {
      expect(
        WifiScanFreshness.classify(
          wifiEnabled: true,
          scanRequested: false,
          scanCompleted: false,
          scanResultsUpdated: false,
        ),
        WifiScanOutcome.throttled,
      );
    });

    test('marks a completed scan with updated results as fresh', () {
      expect(
        WifiScanFreshness.classify(
          wifiEnabled: true,
          scanRequested: true,
          scanCompleted: true,
          scanResultsUpdated: true,
        ),
        WifiScanOutcome.fresh,
      );
    });

    test('distinguishes completed scans that returned unchanged results', () {
      expect(
        WifiScanFreshness.classify(
          wifiEnabled: true,
          scanRequested: true,
          scanCompleted: true,
          scanResultsUpdated: false,
        ),
        WifiScanOutcome.completedUnchanged,
      );
    });

    test('does not describe a timeout as a successful scan', () {
      expect(
        WifiScanFreshness.classify(
          wifiEnabled: true,
          scanRequested: true,
          scanCompleted: false,
          scanResultsUpdated: false,
        ),
        WifiScanOutcome.timedOut,
      );
    });
  });

  group('WifiScanFreshness.describe', () {
    test('shows cached or unconfirmed wording when Android cannot refresh', () {
      expect(
        WifiScanFreshness.describe(WifiScanOutcome.throttled),
        contains('قد تكون مخزنة'),
      );
      expect(
        WifiScanFreshness.describe(WifiScanOutcome.timedOut),
        contains('غير مؤكدة'),
      );
    });

    test('provides English status messages', () {
      expect(
        WifiScanFreshness.describe(WifiScanOutcome.fresh, english: true),
        contains('fresh Wi-Fi scan'),
      );
      expect(
        WifiScanFreshness.describe(WifiScanOutcome.completedUnchanged, english: true),
        contains('not updated'),
      );
    });
  });
}
