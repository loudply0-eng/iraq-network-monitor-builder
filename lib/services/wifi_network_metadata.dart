/// Human-readable Wi-Fi standard and security labels for Android scan results.
///
/// The standard code values match android.net.wifi.ScanResult constants.
class WifiNetworkMetadata {
  WifiNetworkMetadata._();

  static String standardLabel(
    int? standardCode,
    String band, {
    bool english = false,
  }) {
    final isSixGhz = band == '6 GHz';
    return switch (standardCode) {
      1 => '802.11 a/b/g',
      4 => 'Wi-Fi 4 (802.11n)',
      5 => 'Wi-Fi 5 (802.11ac)',
      6 => isSixGhz
          ? 'Wi-Fi 6E (802.11ax)'
          : 'Wi-Fi 6 (802.11ax)',
      7 => 'WiGig (802.11ad)',
      8 => 'Wi-Fi 7 (802.11be)',
      _ => english ? 'Standard unavailable' : 'المعيار غير متاح',
    };
  }

  static String securityLabel(
    String capabilities, {
    bool english = false,
  }) {
    final value = capabilities.toUpperCase();
    if (value.isEmpty) {
      return english ? 'Security unavailable' : 'الحماية غير متاحة';
    }

    final isWpa3 = value.contains('SAE') || value.contains('WPA3');
    // PSK alone does not prove WPA2: legacy WPA-PSK also advertises PSK.
    final isWpa2 = value.contains('WPA2');
    final isEnterprise = value.contains('EAP');

    if (isWpa3 && isWpa2) {
      return english ? 'WPA2/WPA3 transition' : 'WPA2/WPA3 مختلط';
    }
    if (isWpa3 && isEnterprise) {
      return english ? 'WPA3-Enterprise' : 'WPA3 مؤسسي';
    }
    if (isWpa3) {
      return english ? 'WPA3-Personal' : 'WPA3 شخصي';
    }
    if (isWpa2 && isEnterprise) {
      return english ? 'WPA2-Enterprise' : 'WPA2 مؤسسي';
    }
    if (isWpa2) {
      return english ? 'WPA2-Personal' : 'WPA2 شخصي';
    }
    if (value.contains('OWE')) {
      return english ? 'Enhanced Open (OWE)' : 'مفتوح محسن (OWE)';
    }
    if (value.contains('WEP')) {
      return english ? 'WEP (weak security)' : 'WEP (حماية ضعيفة)';
    }
    if (value.contains('WPA')) {
      return english ? 'WPA (legacy)' : 'WPA قديم';
    }
    if (value.contains('ESS')) {
      return english ? 'Open network' : 'شبكة مفتوحة';
    }
    return english ? 'Security unknown' : 'الحماية غير معروفة';
  }
}
