import 'package:abrj_iraq/main.dart';
// Match app widgets on pinned Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets(
    'fresh GPS is reused; failure backs off; explicit map tap renews',
    (tester) async {
      const cell = MethodChannel('com.abrjiraq/tower');
      const permissions = MethodChannel(
        'flutter.baseflow.com/permissions/methods',
      );
      const gps = MethodChannel('flutter.baseflow.com/geolocator');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var gpsReads = 0, signalReads = 0;
      var failGps = true;
      messenger.setMockMethodCallHandler(
        permissions,
        (c) async => c.method == 'checkPermissionStatus' ? 1 : null,
      );
      messenger.setMockMethodCallHandler(gps, (c) async {
        if (c.method == 'getCurrentPosition') {
          gpsReads++;
          if (failGps) throw PlatformException(code: 'FIXTURE_GPS_UNAVAILABLE');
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
        if (c.method == 'getCellData') {
          signalReads++;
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
        }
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
        const Duration(seconds: 10),
      );
      await tester.runAsync(() async {
        await state.getSignal().timeout(const Duration(seconds: 5));
      });
      await tester.pump();
      expect(gpsReads, 0, reason: 'fresh fix reused');
      expect(state.readingHistory.first['latitude'], 33.001);
      state.latestActualGpsAt = DateTime.now().subtract(
        const Duration(seconds: 40),
      );
      await tester.runAsync(() async {
        await state.getSignal().timeout(const Duration(seconds: 5));
      });
      await tester.pump();
      expect(gpsReads, 1, reason: 'expired fix refresh attempted');
      expect(state.readingHistory.first['latitude'], isNull);
      await tester.runAsync(() async {
        await state.getSignal().timeout(const Duration(seconds: 5));
      });
      await tester.pump();
      expect(gpsReads, 1, reason: 'automatic failure backoff');
      final beforeSignal = signalReads;
      failGps = false;
      await tester.tap(find.text('الخريطة'));
      await tester.pump();
      final locationButton = find.byWidgetPredicate(
        (w) => w is FloatingActionButton && w.heroTag == 'map_current_location',
      );
      expect(locationButton, findsOneWidget);
      tester.widget<FloatingActionButton>(locationButton).onPressed!();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
        gpsReads,
        2,
        reason: 'explicit location bypasses automatic GPS backoff',
      );
      expect(
        signalReads,
        beforeSignal,
        reason: 'map location action independent of signal refresh',
      );
      expect(state.freshActualGpsPosition.latitude, 33.002);
    },
  );
}
