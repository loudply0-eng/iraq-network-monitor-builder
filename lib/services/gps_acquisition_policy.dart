import 'tower_gps_freshness.dart';

/// Automatic reads refresh an expired fix, but failed attempts back off.
/// Explicit user actions may bypass failure backoff, never reuse a stale fix.
class GpsAcquisitionPolicy {
  static const failureBackoff = Duration(seconds: 15);
  DateTime? _lastFailureAt;

  bool shouldRead(DateTime? fixAt, DateTime now, {bool explicit = false}) {
    if (explicit) return true;
    if (isTowerGpsFresh(fixAt, now)) return false;
    final lastFailure = _lastFailureAt;
    if (lastFailure == null) return true;
    final elapsed = now.difference(lastFailure);
    return elapsed >= failureBackoff || elapsed < Duration.zero;
  }

  void recordFailure(DateTime now) => _lastFailureAt = now;
  void recordSuccess() => _lastFailureAt = null;
}
