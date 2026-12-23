import 'dart:async';

import 'package:abrj_iraq/services/serving_cell_lookup_guard.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _cell(int id, {String radio = 'LTE'}) => {
      'cellAvailable': true,
      'mcc': 418,
      'mnc': 20,
      'tac': 123,
      'cellId': id,
      'radioTech': radio,
    };

void main() {
  test('same-cell refresh preserves an in-flight result', () async {
    final guard = ServingCellLookupGuard()..observe(_cell(1));
    final ticket = guard.generation;
    final result = Completer<void>();
    final mayApply = result.future.then((_) => guard.isCurrent(ticket));
    expect(guard.observe({..._cell(1, radio: '4G'), 'rsrp': -111}), isFalse);
    result.complete();
    expect(await mayApply, isTrue);
  });

  test('A to B to A does not resurrect the obsolete lookup', () async {
    final guard = ServingCellLookupGuard()..observe(_cell(1));
    final ticket = guard.generation;
    final result = Completer<void>();
    final mayApply = result.future.then((_) => guard.isCurrent(ticket));
    expect(guard.observe(_cell(2)), isTrue);
    expect(guard.observe(_cell(1)), isTrue);
    result.complete();
    expect(await mayApply, isFalse);
    expect(guard.isCurrent(guard.generation), isTrue);
  });

  test('missing identity and radio changes invalidate the old lookup', () {
    final guard = ServingCellLookupGuard()..observe(_cell(1));
    final lte = guard.generation;
    expect(guard.observe(_cell(1, radio: 'NR')), isTrue);
    expect(guard.isCurrent(lte), isFalse);
    final nr = guard.generation;
    expect(guard.observe(null), isTrue);
    expect(guard.isCurrent(nr), isFalse);
    expect(guard.observe({..._cell(1), 'tac': null}), isFalse);
  });
}
