import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('native no-cell path retains network status separately from cell attribution', () {
    final native = File('android/app/src/main/kotlin/com/example/abrj_iraq/MainActivity.kt').readAsStringSync();
    expect(native, contains('"cellAvailable" to false'));
    expect(native, contains('OrdinaryCellProvenance.networkStatusScope('));
    expect(native, contains('"dataNetworkStatusVerified" to statusVerified'));
    expect(native, contains('"dataCarrier" to if (statusVerified) dataCarrier else null'));
    expect(native, contains('"dataNetworkType" to if (statusVerified) dataNetwork else null'));
    expect(native, contains('"dataSubscriptionVerified" to attributed'));
    expect(native, contains('"carrier" to if (attributed) snapshot["carrier"] else null'));
    expect(native, contains('"networkType" to if (attributed) snapshot["networkType"] else null'));
  });
}
