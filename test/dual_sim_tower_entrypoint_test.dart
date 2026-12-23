import 'package:abrj_iraq/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('ambiguous all-radio refresh cannot remove verified tower', (tester) async {
    const radio = MethodChannel('com.abrjiraq/tower');
    const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    final channel = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var sample = <String,dynamic>{
      'cellAvailable':true,'radioTech':'LTE','mcc':418,'mnc':5,'tac':123,'cellId':1,
      'subscriptionId':7,'activeDataSubscriptionId':7,'dataSubscriptionVerified':true,
      'sampleTimestampNanos':1000,'sampleAgeMillis':10,'rsrp':-90,
    };
    channel.setMockMethodCallHandler(permissions,(c) async => c.method == 'checkPermissionStatus' ? 1 : null);
    channel.setMockMethodCallHandler(gps,(c) async => throw PlatformException(code:'NO_GPS'));
    channel.setMockMethodCallHandler(radio,(c) async {
      if(c.method == 'getCellData') return sample;
      if(c.method == 'getNeighborCells' || c.method == 'getSimCards') return [];
      return null;
    });
    addTearDown(() { for(final c in [radio,permissions,gps]) {channel.setMockMethodCallHandler(c,null);} });
    await tester.pumpWidget(const MyApp());
    final dynamic state = tester.state(find.byType(MapScreen));
    Future<void> refresh() async {
      await tester.runAsync(() async { await state.getSignal().timeout(const Duration(seconds:5)); });
      await tester.pump();
    }
    await refresh();
    state.connectedTowerPosition = const LatLng(33,44);
    state.connectedTowerVerifiedSnapshot = Map<String,dynamic>.from(sample);
    sample = {...sample,'cellId':2,'subscriptionId':-1,'dataSubscriptionVerified':false};
    await refresh();
    expect(state.connectedTowerPosition, isNotNull, reason:'unscoped other SIM is not a handover');
    sample = {...sample,'cellId':99,'subscriptionId':7,'dataSubscriptionVerified':true,'sampleTimestampNanos':999};
    await refresh();
    expect(state.connectedTowerPosition,isNotNull,reason:'older cached observation cannot invalidate a newer identity');
    sample = {...sample,'activeDataSubscriptionId':8,'dataSubscriptionVerified':false};
    await refresh();
    expect(state.connectedTowerPosition,isNull,reason:'confirmed active data subscription switch invalidates');
  });
}
