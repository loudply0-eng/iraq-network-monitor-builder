import 'package:abrj_iraq/main.dart';
// Match the existing Flutter SDK app import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('manual lookup cannot use cached native identity as fresh', (
    tester,
  ) async {
    const cellChannel = MethodChannel('com.abrjiraq/tower');
    const permissions = MethodChannel(
      'flutter.baseflow.com/permissions/methods',
    );
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var freshReads = 0;
    final cached = <String, dynamic>{
      'cellAvailable': true,
      'mcc': '418',
      'mnc': '05',
      'tac': '123',
      'cellId': 1,
      'radioTech': 'LTE',
      'sampleTimestampNanos': 1234,
      'subscriptionId': 7,
    };
    messenger.setMockMethodCallHandler(
      permissions,
      (c) async => c.method == 'checkPermissionStatus' ? 1 : null,
    );
    messenger.setMockMethodCallHandler(gps, (c) async {
      if (c.method == 'getCurrentPosition') {
        return {'latitude': 33.001, 'longitude': 44.0, 'accuracy': 3.0};
      }
      return null;
    });
    messenger.setMockMethodCallHandler(cellChannel, (c) async {
      if (c.method == 'getCellData') {
        return {
          'cellAvailable': false,
          'lteAvailable': false,
          'networkType': '4G',
        };
      }
      if (c.method == 'getFreshLookupCellData') {
        freshReads++;
        // A cached response with no verification must not authorize HTTP lookup.
        return cached;
      }
      if (c.method == 'getCellDatabaseApiKey') return 'mock-local-only-key';
      if (c.method == 'getNeighborCells' || c.method == 'getSimCards')
        return [];
      return null;
    });
    addTearDown(() {
      for (final c in [cellChannel, permissions, gps]) {
        messenger.setMockMethodCallHandler(c, null);
      }
    });
    await tester.pumpWidget(const MyApp());
    final dynamic state = tester.state(find.byType(MapScreen));
    state.latestCellSnapshot = cached;
    await tester.tap(find.text('الخريطة'));
    await tester.pump();
    tester
        .widget<FilledButton>(
          find.widgetWithText(FilledButton, 'حدد البرج المتصل'),
        )
        .onPressed!();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      freshReads,
      1,
      reason: 'manual lookup must call explicit native timestamp-verified API',
    );
    expect(state.latestCellSnapshot, isNull);
    expect(state.connectedTowerPosition, isNull);
    expect(state.towerLookupStatus.toString(), contains('لم يؤكد المودم'));
  });

  testWidgets(
    'historical map selection cannot change live connected-tower distance or line',
    (tester) async {
      await tester.pumpWidget(const MyApp());
      final dynamic state = tester.state(find.byType(MapScreen));
      const actual = LatLng(33.001, 44.0);
      const historical = LatLng(33.010, 44.0);
      const tower = LatLng(33.0, 44.0);
      state.connectedTowerPosition = tower;
      state.currentPosition = actual;
      // Test can also run against the exact prior app where this field did not exist.
      try {
        state.latestActualGpsPosition = actual;
        state.latestActualGpsAt = DateTime.now();
      } on NoSuchMethodError {
        /* prior source */
      }
      expect(state.connectedTowerDistanceMeters, closeTo(111, 3));
      state.readingHistory.add(<String, dynamic>{
        'latitude': historical.latitude,
        'longitude': historical.longitude,
        'time': '2026-12-23T01:00:00.000Z',
        'carrier': 'Fixture',
        'radioTech': 'LTE',
        'cellId': 42,
        'rsrp': -90,
        'pci': 1,
      });
      await tester.tap(find.text('السجل'));
      await tester.pump();
      final button = find.byTooltip('عرض على الخريطة');
      expect(button, findsOneWidget);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(
        state.currentPosition.latitude,
        closeTo(historical.latitude, 0.000001),
      );
      expect(
        state.connectedTowerDistanceMeters,
        closeTo(111, 3),
        reason: 'history focus is not actual GPS',
      );
      final layers = tester
          .widgetList<PolylineLayer>(find.byType(PolylineLayer))
          .toList();
      expect(
        layers.any(
          (l) => l.polylines.any(
            (p) =>
                p.points.length == 2 &&
                p.points.first == actual &&
                p.points.last == tower,
          ),
        ),
        isTrue,
      );
      state.latestActualGpsPosition = null;
      expect(state.connectedTowerDistanceMeters, isNull);
    },
  );
}
