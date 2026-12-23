import 'package:abrj_iraq/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('expired GPS must refresh before 60-second old throttle', (
    tester,
  ) async {
    const cell = MethodChannel('com.abrjiraq/tower');
    const permissions = MethodChannel(
      'flutter.baseflow.com/permissions/methods',
    );
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var gpsReads = 0;
    messenger.setMockMethodCallHandler(
      permissions,
      (c) async => c.method == 'checkPermissionStatus' ? 1 : null,
    );
    messenger.setMockMethodCallHandler(gps, (c) async {
      if (c.method == 'getCurrentPosition') {
        gpsReads++;
        return {
          'latitude': 33.002,
          'longitude': 44.0,
          'accuracy': 3.0,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        };
      }
      return null;
    });
    messenger.setMockMethodCallHandler(cell, (c) async {
      if (c.method == 'getCellData')
        return {
          'cellAvailable': true,
          'radioTech': '4G LTE',
          'networkType': '4G LTE',
          'mcc': 418,
          'mnc': 5,
          'tac': 123,
          'cellId': 1,
          'subscriptionId': 7,
            'sampleAgeMillis': 0,
          'rsrp': -90,
          'rsrq': -10,
          'sinr': 10.0,
        };
      if (c.method == 'getNeighborCells' || c.method == 'getSimCards')
        return [];
      return null;
    });
    addTearDown(() {
      for (final c in [cell, gps, permissions]) {
        messenger.setMockMethodCallHandler(c, null);
      }
    });
    await tester.pumpWidget(const MyApp());
    final dynamic state = tester.state(find.byType(MapScreen));
    state.latestActualGpsPosition = const LatLng(33.001, 44.0);
    state.latestActualGpsAt = DateTime.now().subtract(
      const Duration(seconds: 40),
    );
    state.lastGpsSampleAt = state.latestActualGpsAt;
    state.getSignal();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      gpsReads,
      1,
      reason: 'expired fix must refresh before one-minute legacy throttle',
    );
    expect(state.readingHistory.first['latitude'], 33.002);
  });
}
