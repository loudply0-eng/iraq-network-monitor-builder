enum WifiScanOutcome {
  wifiDisabled,
  notAccepted,
  fresh,
  completedUnchanged,
  timedOut,
}

class WifiScanFreshness {
  WifiScanFreshness._();

  static WifiScanOutcome classify({
    required bool wifiEnabled,
    required bool scanRequested,
    required bool scanCompleted,
    required bool scanResultsUpdated,
  }) {
    if (!wifiEnabled) return WifiScanOutcome.wifiDisabled;
    if (!scanRequested) return WifiScanOutcome.notAccepted;
    if (!scanCompleted) return WifiScanOutcome.timedOut;
    if (scanResultsUpdated) return WifiScanOutcome.fresh;
    return WifiScanOutcome.completedUnchanged;
  }

  static String describe(WifiScanOutcome outcome, {bool english = false}) {
    return switch (outcome) {
      WifiScanOutcome.wifiDisabled => english
          ? 'Wi-Fi is turned off. Enable it in Android settings.'
          : 'خدمة Wi-Fi متوقفة؛ فعّلها من إعدادات الهاتف.',
      WifiScanOutcome.notAccepted => english
          ? 'Android did not accept a new scan request. Showing the latest results available; they may be cached.'
          : 'أندرويد لم يقبل مسحاً جديداً؛ المعروض آخر نتائج متاحة وقد تكون مخزنة.',
      WifiScanOutcome.fresh => english
          ? 'A fresh Wi-Fi scan completed and Android reported updated results.'
          : 'اكتمل مسح Wi-Fi وأبلغ أندرويد عن نتائج محدثة.',
      WifiScanOutcome.completedUnchanged => english
          ? 'The scan callback arrived, but Android reported that results were not updated. Results may be cached.'
          : 'وصل إشعار اكتمال المسح، لكن أندرويد أفاد أن النتائج لم تتحدث وقد تكون مخزنة.',
      WifiScanOutcome.timedOut => english
          ? 'Timed out waiting for Android scan completion. Showing the latest available results; freshness is unconfirmed.'
          : 'انتهت مهلة انتظار اكتمال المسح؛ المعروض آخر نتائج متاحة وحداثتها غير مؤكدة.',
    };
  }
}
