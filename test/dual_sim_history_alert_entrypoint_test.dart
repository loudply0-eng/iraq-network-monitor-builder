import 'package:abrj_iraq/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('unscoped cell remains a labeled history record, not a data-SIM alert or band', (tester) async {
    const radio = MethodChannel('com.abrjiraq/tower');
    const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    final channel = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var sample = <String,dynamic>{
      'cellAvailable':true,'radioTech':'LTE','mcc':418,'mnc':5,'tac':123,'cellId':1,
      'subscriptionId':7,'activeDataSubscriptionId':7,'dataSubscriptionVerified':true,
      'sampleTimestampNanos':1000,'sampleAgeMillis':10,'rsrp':-90,'band':'B3',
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
    expect(state.latestBand,'B3');
    expect(state.lastObservedCellId,'1');
    expect(state.readingHistory.first['dataSubscriptionVerified'],true);
    sample = {...sample,'cellId':2,'subscriptionId':-1,'dataSubscriptionVerified':false,'band':'B7','sampleTimestampNanos':2000};
    await refresh();
    expect(state.latestBand,isNull);
    expect(state.lastObservedCellId,isNull);
    expect(state.readingHistory.first['cellId'],2);
    expect(state.readingHistory.first['subscriptionId'],isNull);
    expect(state.readingHistory.first['dataSubscriptionVerified'],false);
    expect(state.readingHistory[1]['cellId'],1);
    expect(state.cellData,contains('القياس غير منسوب لشريحة بيانات مؤكدة'));
    sample = {...sample,'cellId':3,'subscriptionId':8,'activeDataSubscriptionId':8,'dataSubscriptionVerified':true,'band':'B20','sampleTimestampNanos':3000};
    await refresh();
    expect(state.lastObservedCellId,'3');
    expect(state.latestBand,'B20');
  });
}
