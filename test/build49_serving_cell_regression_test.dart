import 'package:abrj_iraq/services/serving_cell_lookup_guard.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> cell({int sim = 7, int id = 12345, String radio = 'LTE'}) => {
  'cellAvailable': true,
  'mcc': 418,
  'mnc': 20,
  'tac': 100,
  'cellId': id,
  'radioTech': radio,
  'subscriptionId': sim,
};

void main() {
  test('SIM switch invalidates pending tower lookup even with identical cell identity', () {
    final guard = ServingCellLookupGuard()..observe(cell());
    final pending = guard.generation;
    expect(guard.observe(cell(sim: 8)), isTrue);
    expect(guard.isCurrent(pending), isFalse);
    expect(guard.observe(cell(sim: 7)), isTrue);
    expect(guard.isCurrent(pending), isFalse);
  });

  test('signal-only changes do not invalidate an otherwise identical serving cell', () {
    final guard = ServingCellLookupGuard()..observe(cell());
    final pending = guard.generation;
    expect(guard.observe({...cell(), 'rsrp': -115, 'sinr': 5}), isFalse);
    expect(guard.isCurrent(pending), isTrue);
  });

  test('unknown and malformed cell provenance never inherits prior identity', () {
    final guard = ServingCellLookupGuard()..observe(cell());
    final pending = guard.generation;
    expect(guard.observe({...cell(), 'tac': '-1'}), isTrue);
    expect(guard.hasIdentity, isFalse);
    expect(guard.isCurrent(pending), isFalse);
    expect(guard.observe({...cell(), 'cellAvailable': false}), isFalse);
    expect(guard.observe(cell()), isTrue);
  });
}
