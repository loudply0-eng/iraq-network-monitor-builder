import 'package:abrj_iraq/services/verified_lookup_cell.dart';
import 'package:abrj_iraq/services/serving_cell_lookup_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final good = <String, dynamic>{
    'cellAvailable': true,
    'freshnessVerified': true,
    'sampleTimestampNanos': 123456789,
    'subscriptionId': 7,
    'mcc': '418',
    'mnc': '05',
    'tac': '123',
    'cellId': 7,
    'radioTech': 'LTE',
  };
  test('only exact native verified lookup sample accepted', () {
    expect(verifiedLookupCell(good), good);
    for (final entry in <MapEntry<String, dynamic>>[
      const MapEntry('freshnessVerified', null),
      const MapEntry('freshnessVerified', false),
      const MapEntry('cellAvailable', false),
      const MapEntry('sampleTimestampNanos', 0),
      const MapEntry('sampleTimestampNanos', -1),
      const MapEntry('sampleTimestampNanos', '123'),
      const MapEntry('subscriptionId', -1),
      const MapEntry('subscriptionId', null),
    ]) {
      expect(
        () => verifiedLookupCell({...good, entry.key: entry.value}),
        throwsFormatException,
      );
    }
    expect(() => verifiedLookupCell(null), throwsFormatException);
  });
  test('active SIM change invalidates identical registered radio identity', () {
    final g = ServingCellLookupGuard()..observe(good);
    final generation = g.generation;
    expect(g.observe({...good, 'sampleTimestampNanos': 234567890}), isFalse);
    expect(g.isCurrent(generation), isTrue);
    expect(g.observe({...good, 'subscriptionId': 8}), isTrue);
    expect(g.isCurrent(generation), isFalse);
  });
  test('immutable observation cannot be reused after cached-read generation change', () {
    final source = {...good, 'band': 'B78'};
    final g = ServingCellLookupGuard()..observe(source);
    final observation = VerifiedLookupObservation(source, g.generation);
    source['band'] = 'B3';
    expect(observation.cell['band'], 'B78');
    expect(observation.matches(g.generation), isTrue);
    g.observe({...good, 'cellId': 999});
    expect(observation.matches(g.generation), isFalse);
  });
}
