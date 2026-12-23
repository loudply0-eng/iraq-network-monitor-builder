import 'package:abrj_iraq/main.dart';
// Match the existing app widget import on its pinned Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('manual lookup reads radio even with a cached snapshot', (
    tester,
  ) async {
    const channel = MethodChannel('com.abrjiraq/tower');
    const permissions = MethodChannel(
      'flutter.baseflow.com/permissions/methods',
    );
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    var reads = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissions, (call) async {
      if (call.method == 'checkPermissionStatus') return 1;
      return null;
    });
    messenger.setMockMethodCallHandler(gps, (call) async {
      if (call.method == 'getCurrentPosition') {
        throw PlatformException(code: 'FIXTURE_NO_GPS');
      }
      return null;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getCellData') {
        reads++;
        return {
          'cellAvailable': false,
          'lteAvailable': false,
          'networkType': '4G',
        };
      }
      if (call.method == 'getNeighborCells' || call.method == 'getSimCards') {
        return [];
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(permissions, null);
      messenger.setMockMethodCallHandler(gps, null);
    });
    await tester.pumpWidget(const MyApp());
    final dynamic state = tester.state(find.byType(MapScreen));
    state.latestCellSnapshot = <String, dynamic>{
      'cellAvailable': true,
      'mcc': '418',
      'mnc': '05',
      'tac': '123',
      'cellId': 1,
      'radioTech': 'LTE',
    };
    await tester.tap(find.text('الخريطة'));
    await tester.pump();
    final finder = find.widgetWithText(FilledButton, 'حدد البرج المتصل');
    expect(finder, findsOneWidget);
    final before = reads;
    tester.widget<FilledButton>(finder).onPressed!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      reads,
      greaterThan(before),
      reason: 'manual lookup must obtain a fresh local cell reading',
    );
    expect(
      state.latestCellSnapshot,
      isNull,
      reason: 'unavailable current cell cannot reuse cached identity',
    );
  });

  testWidgets('actual map state derives distance from current GPS', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    final dynamic state = tester.state(find.byType(MapScreen));
    state.connectedTowerPosition = const LatLng(33.0, 44.0);
    state.latestActualGpsPosition = const LatLng(33.001, 44.0);
    state.latestActualGpsAt = DateTime.now();
    expect(state.connectedTowerDistanceMeters, closeTo(111, 3));
    state.latestActualGpsPosition = const LatLng(33.010, 44.0);
    expect(state.connectedTowerDistanceMeters, closeTo(1112, 10));
    state.latestActualGpsPosition = null;
    expect(state.connectedTowerDistanceMeters, isNull);
  });
}
