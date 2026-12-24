import 'dart:async';

enum _ReadKind { signal, identity }

/// Serialize radio reads so a manual tower lookup cannot reuse an older
/// snapshot, and a full signal refresh never coalesces with an identity-only read.
class ServingCellReadGate {
  Future<void>? _active;
  _ReadKind? _kind;

  Future<void> runSignal(Future<void> Function() read) =>
      _run(_ReadKind.signal, read);

  Future<void> refreshSignal(Future<void> Function() read) =>
      _refresh(_ReadKind.signal, read);

  Future<void> refreshIdentity(Future<void> Function() read) =>
      _refresh(_ReadKind.identity, read);

  Future<void> _refresh(_ReadKind kind, Future<void> Function() read) async {
    final active = _active;
    if (active != null) await active;
    await _run(kind, read);
  }

  Future<void> _run(_ReadKind kind, Future<void> Function() read) {
    final active = _active;
    if (active != null) {
      if (_kind == kind) return active;
      return active.then((_) => _run(kind, read));
    }
    final completion = Completer<void>();
    _active = completion.future;
    _kind = kind;
    void clear() {
      _active = null;
      _kind = null;
    }

    unawaited(
      Future<void>.sync(read).then(
        (_) {
          clear();
          completion.complete();
        },
        onError: (Object error, StackTrace stack) {
          clear();
          completion.completeError(error, stack);
        },
      ),
    );
    return completion.future;
  }
}
