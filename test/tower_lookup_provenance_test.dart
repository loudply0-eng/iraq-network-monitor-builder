import 'dart:async';

import 'package:abrj_iraq/main.dart';
// Match existing app widgets on this pinned Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('tower panel uses band from same verified cell observation', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    final dynamic state = tester.state(find.byType(MapScreen));
    state.connectedTowerPosition = const LatLng(33.0, 44.0);
    state.latestActualGpsPosition = const LatLng(33.001, 44.0);
    state.latestActualGpsAt = DateTime.now();
    state.latestBand = 'B3'; // prior ordinary reading
    final verified = <String, dynamic>{
      'cellId': 42,
      'band': 'B78',
      'radioTech': '5G NR',
    };
    state.latestCellSnapshot = verified;
    // Also runs on exact prior QA45 where the dedicated verified field is absent.
    try {
      state.connectedTowerVerifiedSnapshot = verified;
    } on NoSuchMethodError {
      /* prior */
    }
    await tester.tap(find.text('الخريطة'));
    await tester.pump();
    final panel = find.textContaining('الخلية: 42');
    expect(panel, findsOneWidget);
    expect(
      tester.widget<Text>(panel).data,
      contains('B78'),
      reason: 'verified identity and band must be paired',
    );
    expect(tester.widget<Text>(panel).data, isNot(contains('B3')));
  });

  testWidgets('unknown verified band and expired GPS never reuse old fields', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    final dynamic state = tester.state(find.byType(MapScreen));
    state.connectedTowerPosition = const LatLng(33.0, 44.0);
    state.latestActualGpsPosition = const LatLng(33.001, 44.0);
    state.latestActualGpsAt = DateTime.now().subtract(
      const Duration(seconds: 31),
    );
    state.latestBand = 'B3';
    state.latestCellSnapshot = <String, dynamic>{'cellId': 42, 'band': 'B3'};
    state.connectedTowerVerifiedSnapshot = <String, dynamic>{'cellId': 42};
    await tester.tap(find.text('الخريطة'));
    await tester.pump();
    final panel = find.textContaining('الخلية: 42');
    expect(panel, findsOneWidget);
    final text = tester.widget<Text>(panel).data;
    expect(text, contains('GPS غير حديث'));
    expect(text, isNot(contains('B3')));
    expect(state.connectedTowerDistanceMeters, isNull);
    expect(
      tester
          .widgetList<PolylineLayer>(find.byType(PolylineLayer))
          .every((l) => l.polylines.every((p) => p.points.length != 2)),
      isTrue,
    );
  });

  testWidgets('manual lookup acquires actual GPS after delayed key setup', (
    tester,
  ) async {
    const cell = MethodChannel('com.abrjiraq/tower');
    const permissions = MethodChannel(
      'flutter.baseflow.com/permissions/methods',
    );
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final key = Completer<String>();
    var gpsReads = 0, keyReads = 0, freshReads = 0;
    messenger.setMockMethodCallHandler(
      permissions,
      (c) async => c.method == 'checkPermissionStatus' ? 1 : null,
    );
    messenger.setMockMethodCallHandler(gps, (c) async {
      if (c.method == 'getCurrentPosition') {
        gpsReads++;
        return {
          'latitude': 33.001,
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
          'cellAvailable': false,
          'lteAvailable': false,
          'networkType': '4G',
        };
      if (c.method == 'getCellDatabaseApiKey') {
        keyReads++;
        return key.future;
      }
      if (c.method == 'getFreshLookupCellData') {
        freshReads++;
        return {'cellAvailable': false};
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
    expect(keyReads, 1);
    final beforeKey = gpsReads;
    key.complete('fixture-local-key');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      beforeKey,
      0,
      reason: 'do not use GPS acquired before a potentially long key setup',
    );
    expect(gpsReads, 1);
    expect(freshReads, 1);
  });
}
