import 'package:abrj_iraq/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('no LTE/NR still shows positively scoped GSM/WCDMA data status', (tester) async {
    const radio = MethodChannel('com.abrjiraq/tower');
    const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
    final channel = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var snapshot=<String,dynamic>{'cellAvailable':false,'carrier':null,'networkType':null,
      'activeDataSubscriptionId':7,'dataSubscriptionVerified':false,'dataNetworkStatusVerified':true,
      'dataCarrier':'Asiacell','dataNetworkType':'2G GSM'};
    channel.setMockMethodCallHandler(permissions,(c) async => c.method=='checkPermissionStatus'?1:null);
    channel.setMockMethodCallHandler(radio,(c) async {
      if(c.method=='getCellData')return snapshot;
      if(c.method=='getNeighborCells'||c.method=='getSimCards')return [];
      return null;
    });
    addTearDown(() {channel.setMockMethodCallHandler(permissions,null);channel.setMockMethodCallHandler(radio,null);});
    await tester.pumpWidget(const MyApp());
    final dynamic state=tester.state(find.byType(MapScreen));
    Future<void> refresh() async {await tester.runAsync(() async {await state.getSignal().timeout(const Duration(seconds:5));});await tester.pump();}
    await refresh();
    expect(state.cellData,contains('Asiacell'));
    expect(state.cellData,contains('2G GSM'));
    expect(state.latestCellSnapshot,isNull);
    snapshot={...snapshot,'dataNetworkType':'3G WCDMA'};
    await refresh();
    expect(state.cellData,contains('3G WCDMA'));
    expect(state.readingHistory,isEmpty);
    snapshot={...snapshot,'dataNetworkStatusVerified':false,'activeDataSubscriptionId':-1};
    await refresh();
    expect(state.cellData,isNot(contains('Asiacell')));
    expect(state.cellData,isNot(contains('3G WCDMA')));
  });
}
