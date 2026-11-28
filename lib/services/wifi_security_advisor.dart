enum WifiSecurityLevel {
  strong,
  protected,
  transition,
  legacyWeak,
  enhancedOpen,
  open,
  unknown,
}

class WifiSecurityAssessment {
  const WifiSecurityAssessment({
    required this.level,
    required this.arabicLabel,
    required this.englishLabel,
    required this.arabicRecommendation,
    required this.englishRecommendation,
  });

  final WifiSecurityLevel level;
  final String arabicLabel;
  final String englishLabel;
  final String arabicRecommendation;
  final String englishRecommendation;

  String label({bool english = false}) =>
      english ? englishLabel : arabicLabel;

  String recommendation({bool english = false}) =>
      english ? englishRecommendation : arabicRecommendation;
}

/// Conservative assessment of security modes advertised in Android scan data.
///
/// This does not audit router configuration or prove that a connection is safe.
/// It only interprets the capability string reported for a discovered access point.
class WifiSecurityAdvisor {
  WifiSecurityAdvisor._();

  static const WifiSecurityAssessment _strong = WifiSecurityAssessment(
    level: WifiSecurityLevel.strong,
    arabicLabel: 'حماية قوية',
    englishLabel: 'Strong protection',
    arabicRecommendation: 'حافظ على كلمة مرور قوية',
    englishRecommendation: 'Keep a strong passphrase',
  );

  static const WifiSecurityAssessment _protected = WifiSecurityAssessment(
    level: WifiSecurityLevel.protected,
    arabicLabel: 'حماية مناسبة',
    englishLabel: 'Protected',
    arabicRecommendation: 'فضّل تشفير AES/CCMP',
    englishRecommendation: 'Prefer AES/CCMP encryption',
  );

  static const WifiSecurityAssessment _transition = WifiSecurityAssessment(
    level: WifiSecurityLevel.transition,
    arabicLabel: 'وضع توافق WPA2/WPA3',
    englishLabel: 'WPA2/WPA3 transition',
    arabicRecommendation: 'استخدم WPA3 فقط إذا كانت أجهزتك تدعمه',
    englishRecommendation: 'Use WPA3-only when all devices support it',
  );

  static const WifiSecurityAssessment _legacyWeak = WifiSecurityAssessment(
    level: WifiSecurityLevel.legacyWeak,
    arabicLabel: 'حماية ضعيفة أو قديمة',
    englishLabel: 'Weak or legacy security',
    arabicRecommendation: 'حدّث الراوتر إلى WPA2-AES أو WPA3',
    englishRecommendation: 'Upgrade the router to WPA2-AES or WPA3',
  );

  static const WifiSecurityAssessment _enhancedOpen = WifiSecurityAssessment(
    level: WifiSecurityLevel.enhancedOpen,
    arabicLabel: 'شبكة مفتوحة مشفّرة (OWE)',
    englishLabel: 'Enhanced Open (OWE)',
    arabicRecommendation: 'يوفر OWE تشفيراً دون مصادقة بكلمة مرور',
    englishRecommendation: 'OWE encrypts traffic without password authentication',
  );

  static const WifiSecurityAssessment _open = WifiSecurityAssessment(
    level: WifiSecurityLevel.open,
    arabicLabel: 'شبكة مفتوحة بلا حماية لاسلكية',
    englishLabel: 'Open Wi-Fi network',
    arabicRecommendation: 'استخدم HTTPS وتجنب الوثوق بالشبكة',
    englishRecommendation: 'Use HTTPS and do not trust the hotspot',
  );

  static const WifiSecurityAssessment _unknown = WifiSecurityAssessment(
    level: WifiSecurityLevel.unknown,
    arabicLabel: 'الحماية غير معروفة',
    englishLabel: 'Security unknown',
    arabicRecommendation: 'نتائج المسح لا تكفي لتقييم الحماية',
    englishRecommendation: 'Scan data is insufficient to assess security',
  );

  static WifiSecurityAssessment evaluate(String capabilities) {
    final value = capabilities.trim().toUpperCase();
    if (value.isEmpty) return _unknown;

    final hasWpa2 = value.contains('WPA2');
    final hasWpa3 = value.contains('WPA3') || value.contains('SAE');
    final hasOwe = value.contains('OWE');

    // Legacy ciphers and WEP take precedence even if another mode is also
    // advertised; the access point may still permit the weaker option.
    if (value.contains('WEP') ||
        value.contains('TKIP') ||
        (value.contains('WPA') && !hasWpa2 && !hasWpa3 && !hasOwe)) {
      return _legacyWeak;
    }

    if (hasOwe) return _enhancedOpen;
    if (hasWpa2 && hasWpa3) return _transition;
    if (hasWpa3) return _strong;
    if (hasWpa2) return _protected;
    if (value.contains('ESS')) return _open;
    return _unknown;
  }
}
