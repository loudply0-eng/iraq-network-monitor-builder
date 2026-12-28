import 'package:abrj_iraq/services/registered_radio_readings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, Object?> cell(String radio, Object? sinr, {bool available = true}) => {
    'cellAvailable': available,
    'radioTech': radio,
    'rsrp': -93,
    'rsrq': -12,
    'sinr': sinr,
  };

  test('preserves distinct LTE and NR readings in LTE-first display order', () {
    final readings = parseRegisteredRadioReadings({
      'cellAvailable': true,
      'registeredReadings': [cell('5G NR', 17), cell('4G LTE', 9)],
    });
    expect(readings.map((r) => r.radio), ['4G LTE', '5G NR']);
    expect(readings.map((r) => r.sinr), [9, 17]);
  });

  test('never fabricates NR from NSA or duplicates a radio', () {
    final readings = parseRegisteredRadioReadings({
      'cellAvailable': true,
      'networkType': '5G NSA',
      'registeredReadings': [
        cell('4G LTE', 6), cell('4G LTE', 12), cell('5G NR', 22, available: false),
      ],
    });
    expect(readings.single.radio, '4G LTE');
    expect(readings.single.sinr, 6);
  });

  test('legacy registered single reading and unavailable values are handled', () {
    expect(parseRegisteredRadioReadings(cell('4G LTE', 0)).single.sinr, 0);
    expect(parseRegisteredRadioReadings(cell('5G NR', 2147483647)).single.sinr, isNull);
    expect(parseRegisteredRadioReadings(cell('4G LTE', double.nan)).single.sinr, isNull);
    expect(parseRegisteredRadioReadings(cell('4G LTE', 5, available: false)), isEmpty);
    expect(parseRegisteredRadioReadings({'cellAvailable': true, 'networkType': '5G NSA'}), isEmpty);
  });
  test('ignores malformed reading entries and non-finite signal metrics', () {
    final readings = parseRegisteredRadioReadings({
      'cellAvailable': true,
      'registeredReadings': [
        null,
        'not a cell',
        {'cellAvailable': true, 'radioTech': '5G NSA', 'rsrp': -80},
        {
          'cellAvailable': true,
          'radioTech': '4G LTE',
          'rsrp': double.infinity,
          'rsrq': double.nan,
          'sinr': double.negativeInfinity,
          'band': 3,
        },
      ],
    });
    expect(readings, hasLength(1));
    expect(readings.single.radio, '4G LTE');
    expect(readings.single.rsrp, isNull);
    expect(readings.single.rsrq, isNull);
    expect(readings.single.sinr, isNull);
    expect(readings.single.band, isNull);
  });

  test('rejects nested readings when the parent snapshot is unavailable', () {
    expect(parseRegisteredRadioReadings({
      'cellAvailable': false,
      'registeredReadings': [cell('4G LTE', 10)],
    }), isEmpty);
  });

}
