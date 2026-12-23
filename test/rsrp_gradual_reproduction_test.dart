import 'package:abrj_iraq/services/network_alert_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late RsrpAlertTracker tracker;
  setUp(() => tracker = RsrpAlertTracker());
  bool observe(int? value, {Object? scope = 'a', int threshold = -110,
      bool enabled = true}) => tracker.observe(
        scope: scope, currentRsrp: value, thresholdDbm: threshold,
        enabled: enabled);

  test('gradual drop alerts exactly at actual threshold', () {
    for (final value in [-100, -102, -104, -106, -108, -109]) {
      expect(observe(value), isFalse);
    }
    expect(observe(-110), isTrue);
    tracker.markNotificationAttempted();
    expect(observe(-115), isFalse);
  });
  test('repeated threshold oscillation does not rearm until >5 dB recovery', () {
    expect(observe(-100), isFalse);
    expect(observe(-111), isTrue);
    tracker.markNotificationAttempted();
    for (final value in [-109, -105, -110, -114]) {
      expect(observe(value), isFalse);
    }
    expect(observe(-104), isFalse);
    expect(observe(-108), isFalse);
    expect(observe(-112), isTrue);
  });
  test('pending alert survives cooldown, cancels after recovery', () {
    expect(observe(-100), isFalse);
    expect(observe(-110), isTrue);
    expect(observe(-112), isTrue);
    expect(observe(-107), isFalse);
    expect(observe(-111), isTrue);
    tracker.markNotificationAttempted();
    expect(observe(-120), isFalse);
  });
  test('unknown measurement clears pending and old strong baseline', () {
    expect(observe(-100), isFalse);
    expect(observe(-111), isTrue);
    expect(observe(null), isFalse);
    expect(observe(-111), isFalse);
    expect(observe(2147483647), isFalse);
    expect(observe(-500), isFalse);
    expect(observe(-130), isFalse);
  });
  test('initial weak reading does not masquerade as a drop', () {
    expect(observe(-120), isFalse);
    expect(observe(-125), isFalse);
  });
  test('new scope, threshold, disable and explicit reset clear history', () {
    expect(observe(-100), isFalse);
    expect(observe(-120, scope: 'b'), isFalse);
    expect(observe(-100, scope: 'b'), isFalse);
    expect(observe(-120, scope: 'b', threshold: -115), isFalse);
    expect(observe(-100), isFalse);
    expect(observe(-110, enabled: false), isFalse);
    expect(observe(-120), isFalse);
    expect(observe(-100), isFalse);
    tracker.reset();
    expect(observe(-120), isFalse);
    expect(observe(-100), isFalse);
    expect(observe(-120, scope: null), isFalse);
    expect(observe(-120), isFalse);
  });
  test('scope includes live cell, radio, PLMN and excludes absent cell', () {
    final data = <String, dynamic>{
      'cellAvailable': true, 'cellId': 123, 'radioTech': '4G LTE',
      'mcc': 418, 'mnc': 20, 'carrier': 'test',
    };
    final a = RsrpAlertTracker.scopeForCell(data);
    expect(a, isNotNull);
    expect(RsrpAlertTracker.scopeForCell({...data}), a);
    expect(RsrpAlertTracker.scopeForCell({...data, 'radioTech': '5G NR'}), isNot(a));
    expect(RsrpAlertTracker.scopeForCell({...data, 'mnc': 5}), isNot(a));
    expect(RsrpAlertTracker.scopeForCell({...data, 'cellId': 99}), isNot(a));
    expect(RsrpAlertTracker.scopeForCell({...data, 'cellAvailable': false}), isNull);
    expect(RsrpAlertTracker.scopeForCell({...data, 'cellId': null}), isNull);
    expect(RsrpAlertTracker.scopeForCell({...data, 'cellId': -1}), isNull);
  });
}
