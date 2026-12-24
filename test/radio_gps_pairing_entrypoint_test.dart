import 'package:abrj_iraq/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('unknown-age and expired radio history never receive a current GPS fix', (tester) async {
    const radio = MethodChannel('com.abrjiraq/tower');
    const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
    final channel = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    int? age;
    channel.setMockMethodCallHandler(permissions,(c) async => c.method == 'checkPermissionStatus' ? 1 : null);
    channel.setMockMethodCallHandler(radio,(c) async {
      if(c.method == 'getCellData') return {
        'cellAvailable':true,'radioTech':'LTE','mcc':418,'mnc':5,'tac':123,'cellId':1,
        'subscriptionId':7,'activeDataSubscriptionId':7,'dataSubscriptionVerified':age!=null,
        'sampleTimestampNanos':1000,'sampleAgeMillis':age,'rsrp':-90,
      };
      if(c.method == 'getNeighborCells' || c.method == 'getSimCards') return [];
      return null;
    });
    addTearDown(() { for(final c in [radio,permissions]) {channel.setMockMethodCallHandler(c,null);} });
    await tester.pumpWidget(const MyApp());
    final dynamic state = tester.state(find.byType(MapScreen));
    Future<void> refresh() async {
      state.latestActualGpsPosition = const LatLng(33.1,44.1);
      state.latestActualGpsAt = DateTime.now();
      await tester.runAsync(() async { await state.getSignal().timeout(const Duration(seconds:5)); });
      await tester.pump();
    }
    await refresh();
    expect(state.readingHistory.first['cellId'],1);
    expect(state.readingHistory.first['latitude'],isNull,reason:'unknown radio sample age cannot establish GPS pairing');
    expect(state.freshActualGpsPosition.latitude,33.1);
    age=31000;
    await refresh();
    expect(state.readingHistory.first['latitude'],isNull);
    age=0;
    await refresh();
    expect(state.readingHistory.first['latitude'],33.1);
    expect(state.readingHistory.first['sampleTime'],isNotNull);
    expect(state.readingHistory.first['gpsTime'],isNotNull);
    expect(state.readingHistory[1]['latitude'],isNull);
    expect(state.readingHistory[2]['latitude'],isNull);
  });
}
