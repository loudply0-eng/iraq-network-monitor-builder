import 'dart:async';

import 'package:abrj_iraq/services/serving_cell_read_gate.dart';
import 'package:abrj_iraq/services/serving_cell_lookup_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> cell(int id) => {
    'cellAvailable': true,
    'mcc': '418',
    'mnc': '05',
    'tac': '123',
    'cellId': id,
    'radioTech': 'LTE',
  };
  test('same-kind regular reads coalesce without exhausting radio', () async {
    final gate = ServingCellReadGate();
    final pending = Completer<void>();
    var calls = 0;
    Future<void> read() {
      calls++;
      return pending.future;
    }

    final a = gate.runSignal(read);
    final b = gate.runSignal(read);
    expect(identical(a, b), isTrue);
    expect(calls, 1);
    pending.complete();
    await Future.wait([a, b]);
    await gate.runSignal(read);
    expect(calls, 2);
  });
  test('manual lookup waits existing read then gets a new identity', () async {
    final gate = ServingCellReadGate();
    final guard = ServingCellLookupGuard()..observe(cell(1));
    final pending = Completer<void>();
    final old = gate.runSignal(() async {
      await pending.future;
      guard.observe(cell(1));
    });
    var lookupCalls = 0;
    final manual = gate.refreshSignal(() async {
      lookupCalls++;
      guard.observe(cell(2));
    });
    expect(lookupCalls, 0);
    pending.complete();
    await old;
    await manual;
    expect(lookupCalls, 1);
    expect(guard.generation, 2);
  });
  test(
    'manual lookup without in-flight always reads despite cached cell',
    () async {
      final gate = ServingCellReadGate();
      final guard = ServingCellLookupGuard()..observe(cell(1));
      final oldGeneration = guard.generation;
      await gate.refreshSignal(() async {
        guard.observe(cell(3));
      });
      expect(guard.isCurrent(oldGeneration), isFalse);
    },
  );
  test(
    'a full signal read never coalesces with a lookup identity-only read',
    () async {
      final gate = ServingCellReadGate();
      final pending = Completer<void>();
      final identity = gate.refreshIdentity(() => pending.future);
      var signalCalls = 0;
      final signal = gate.runSignal(() async {
        signalCalls++;
      });
      expect(signalCalls, 0);
      pending.complete();
      await Future.wait([identity, signal]);
      expect(signalCalls, 1);
    },
  );
  test(
    'required fresh read failure is observable and later reads recover',
    () async {
      final gate = ServingCellReadGate();
      await expectLater(
        gate.refreshSignal(() async => throw StateError('unavailable')),
        throwsStateError,
      );
      var calls = 0;
      await gate.refreshSignal(() async {
        calls++;
      });
      expect(calls, 1);
    },
  );
  test(
    'in-flight failed read cannot silently authorize an identity refresh',
    () async {
      final gate = ServingCellReadGate();
      final pending = Completer<void>();
      final old = gate.runSignal(() => pending.future);
      var calls = 0;
      final refresh = gate.refreshIdentity(() async {
        calls++;
      });
      final a = expectLater(old, throwsStateError);
      final b = expectLater(refresh, throwsStateError);
      pending.completeError(StateError('unavailable'));
      await Future.wait([a, b]);
      expect(calls, 0);
    },
  );
  test(
    'handover during GPS/key setup and before response invalidates lookup',
    () async {
      final gate = ServingCellReadGate();
      final guard = ServingCellLookupGuard()..observe(cell(1));
      final generation = guard.generation;
      await gate.refreshIdentity(() async {
        guard.observe(cell(2));
      });
      expect(guard.isCurrent(generation), isFalse);
      final next = guard.generation;
      await gate.refreshIdentity(() async {
        guard.observe(cell(2));
      });
      expect(guard.isCurrent(next), isTrue);
      await gate.refreshIdentity(() async {
        guard.observe(null);
      });
      expect(guard.isCurrent(next), isFalse);
    },
  );
}
