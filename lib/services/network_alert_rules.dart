/// Pure rules for deciding when a falling cellular RSRP reading is alert-worthy.
class NetworkAlertRules {
  NetworkAlertRules._();

  static const int minRsrpThresholdDbm = -120;
  static const int maxRsrpThresholdDbm = -90;
  static const int defaultRsrpThresholdDbm = -110;
  static const int hysteresisDb = 5;

  /// The UI selects thresholds in 5 dB increments.
  static const int rsrpThresholdSteps =
      (maxRsrpThresholdDbm - minRsrpThresholdDbm) ~/ 5;

  static int clampThreshold(int value) =>
      value.clamp(minRsrpThresholdDbm, maxRsrpThresholdDbm).toInt();

  /// Avoids alerts for small fluctuations around the selected threshold.
  ///
  /// A new alert is raised only when the previous reading was more than
  /// [hysteresisDb] stronger than the threshold and the current reading has
  /// reached the threshold or dropped below it.
  static bool shouldNotifyForRsrpDrop({
    required int? previousRsrp,
    required int? currentRsrp,
    required int thresholdDbm,
  }) {
    if (previousRsrp == null || currentRsrp == null) return false;
    final threshold = clampThreshold(thresholdDbm);
    return previousRsrp > threshold + hysteresisDb &&
        currentRsrp <= threshold;
  }
}


// Stateful hysteresis: a strong reading arms the alert until a later weak
// reading. Intermediate samples must not erase that strong baseline.
class RsrpAlertTracker {
  Object? _scope;
  int? _threshold;
  bool _armed = false;
  bool _pending = false;

  void reset() {
    _scope = null;
    _threshold = null;
    _armed = false;
    _pending = false;
  }

  // Only compare observations of a live, identified serving cell. Changing the
  // radio or carrier resets the baseline instead of comparing LTE with SS-RSRP.
  static Object? scopeForCell(Map<String, dynamic> data) {
    final cell = data['cellId'];
    final radio = data['radioTech']?.toString().trim() ?? '';
    if (data['cellAvailable'] != true || cell is! int || cell < 0 ||
        radio.isEmpty) {
      return null;
    }
    return (radio, data['mcc'], data['mnc'], data['carrier']?.toString(), cell);
  }

  bool observe({
    required Object? scope,
    required int? currentRsrp,
    required int thresholdDbm,
    required bool enabled,
  }) {
    if (!enabled || scope == null || currentRsrp == null ||
        currentRsrp < -160 || currentRsrp > -20) {
      reset();
      return false;
    }
    final threshold = NetworkAlertRules.clampThreshold(thresholdDbm);
    if (_scope != scope || _threshold != threshold) {
      reset();
      _scope = scope;
      _threshold = threshold;
    }

    if (currentRsrp > threshold) {
      _pending = false;
      if (currentRsrp > threshold + NetworkAlertRules.hysteresisDb) {
        _armed = true;
      }
      return false;
    }

    if (_armed) _pending = true;
    return _pending;
  }

  // A queued weak-signal event survives the UI's global notification cooldown,
  // as long as new samples remain weak. Consume it only when an attempt occurs.
  void markNotificationAttempted() {
    if (!_pending) return;
    _pending = false;
    _armed = false;
  }
}
