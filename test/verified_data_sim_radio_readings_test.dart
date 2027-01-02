import 'package:abrj_iraq/services/registered_radio_readings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, Object?> sample({String radio = '4G LTE'}) {
    final reading = <String, Object?>{
      'cellAvailable': true, 'subscriptionId': 2,
      'sampleTimestampNanos': 1000000000, 'radioTech': radio,
      'rsrp': -92, 'rsrq': -12, 'sinr': 9, 'band': 'B3',
    };
    return {
      ...reading, 'activeDataSubscriptionId': 2,
      'dataSubscriptionVerified': true, 'sampleAgeMillis': 100,
      'registeredReadings': [Map<String, Object?>.from(reading)],
    };
  }

  test('accepts precisely matching LTE or NR data-SIM reading', () {
    expect(parseVerifiedDataSimRadioReadings(sample()).single.radio, '4G LTE');
    expect(parseVerifiedDataSimRadioReadings(sample(radio: '5G NR')).single.radio, '5G NR');
  });

  test('rejects unavailable, unverified, stale, or changed data SIM snapshot', () {
    for (final value in [
      {'cellAvailable': false},
      {'dataSubscriptionVerified': false},
      {'dataSubscriptionVerified': 'true'},
      {'activeDataSubscriptionId': 3},
      {'subscriptionId': '2'},
      {'subscriptionId': -1},
      {'sampleTimestampNanos': 0},
      {'sampleAgeMillis': -1},
      {'sampleAgeMillis': 30001},
      {'sampleAgeMillis': null},
    ]) {
      final data = {...sample(), ...value};
      expect(parseVerifiedDataSimRadioReadings(data), isEmpty, reason: '$value');
    }
  });

  test('rejects legacy, ambiguous multiple, and malformed nested readings', () {
    final data = sample();
    final row = (data['registeredReadings'] as List).single as Map;
    expect(parseVerifiedDataSimRadioReadings({...data, 'registeredReadings': null}), isEmpty);
    expect(parseVerifiedDataSimRadioReadings({...data, 'registeredReadings': [row, row]}), isEmpty);
    expect(parseVerifiedDataSimRadioReadings({...data, 'registeredReadings': ['invalid']}), isEmpty);
    for (final value in [
      {'cellAvailable': false},
      {'subscriptionId': 3},
      {'sampleTimestampNanos': 999},
      {'radioTech': '5G NR'},
      {'rsrp': -70},
      {'rsrq': -5},
      {'sinr': 10},
      {'band': 'B7'},
    ]) {
      final nested = {...row, ...value};
      expect(parseVerifiedDataSimRadioReadings({...data, 'registeredReadings': [nested]}), isEmpty,
          reason: '$value');
    }
  });

  test('never fabricates an NR reading based on NSA network status', () {
    expect(parseVerifiedDataSimRadioReadings({
      ...sample(), 'networkType': '5G NSA',
    }).single.radio, '4G LTE');
    expect(parseVerifiedDataSimRadioReadings(sample(radio: '5G NSA')), isEmpty);
  });
}
