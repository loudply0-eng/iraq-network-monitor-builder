import 'package:abrj_iraq/services/wifi_network_metadata.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WifiNetworkMetadata.standardLabel', () {
    test('identifies legacy, Wi-Fi 4, 5, 6 and 7 standards', () {
      expect(WifiNetworkMetadata.standardLabel(1, '2.4 GHz'), '802.11 a/b/g');
      expect(WifiNetworkMetadata.standardLabel(4, '2.4 GHz'), 'Wi-Fi 4 (802.11n)');
      expect(WifiNetworkMetadata.standardLabel(5, '5 GHz'), 'Wi-Fi 5 (802.11ac)');
      expect(WifiNetworkMetadata.standardLabel(6, '5 GHz'), 'Wi-Fi 6 (802.11ax)');
      expect(WifiNetworkMetadata.standardLabel(8, '6 GHz'), 'Wi-Fi 7 (802.11be)');
    });

    test('distinguishes Wi-Fi 6E from Wi-Fi 6 using the scan band', () {
      expect(
        WifiNetworkMetadata.standardLabel(6, '6 GHz'),
        'Wi-Fi 6E (802.11ax)',
      );
      expect(
        WifiNetworkMetadata.standardLabel(6, '5 GHz'),
        'Wi-Fi 6 (802.11ax)',
      );
    });

    test('returns an explicit unavailable label for old Android or unknown standards', () {
      expect(WifiNetworkMetadata.standardLabel(0, '2.4 GHz'), 'المعيار غير متاح');
      expect(WifiNetworkMetadata.standardLabel(null, '5 GHz', english: true),
          'Standard unavailable');
      expect(WifiNetworkMetadata.standardLabel(999, '5 GHz'), 'المعيار غير متاح');
    });

    test('labels WiGig separately from Wi-Fi generations', () {
      expect(WifiNetworkMetadata.standardLabel(7, '60 GHz'), 'WiGig (802.11ad)');
    });
  });

  group('WifiNetworkMetadata.securityLabel', () {
    test('identifies WPA3 personal and enterprise networks', () {
      expect(
        WifiNetworkMetadata.securityLabel('[WPA3-SAE-CCMP][ESS]'),
        'WPA3 شخصي',
      );
      expect(
        WifiNetworkMetadata.securityLabel('[WPA3-EAP-SUITE-B-192][ESS]'),
        'WPA3 مؤسسي',
      );
    });

    test('identifies WPA2 and mixed WPA2/WPA3 transition networks', () {
      expect(
        WifiNetworkMetadata.securityLabel('[WPA2-PSK-CCMP][ESS]'),
        'WPA2 شخصي',
      );
      expect(
        WifiNetworkMetadata.securityLabel('[WPA2-PSK+SAE-CCMP][ESS]'),
        'WPA2/WPA3 مختلط',
      );
      expect(
        WifiNetworkMetadata.securityLabel('[WPA2-EAP-CCMP][ESS]'),
        'WPA2 مؤسسي',
      );
    });

    test('does not mistake legacy WPA-PSK for WPA2', () {
      expect(
        WifiNetworkMetadata.securityLabel('[WPA-PSK-TKIP][ESS]'),
        'WPA قديم',
      );
    });

    test('identifies OWE, WEP and open networks distinctly', () {
      expect(
        WifiNetworkMetadata.securityLabel('[OWE_TRANSITION][ESS]'),
        'مفتوح محسن (OWE)',
      );
      expect(
        WifiNetworkMetadata.securityLabel('[WEP][ESS]'),
        'WEP (حماية ضعيفة)',
      );
      expect(WifiNetworkMetadata.securityLabel('[ESS]'), 'شبكة مفتوحة');
    });

    test('does not invent security details when capabilities are missing', () {
      expect(WifiNetworkMetadata.securityLabel(''), 'الحماية غير متاحة');
      expect(WifiNetworkMetadata.securityLabel('[UNKNOWN]'), 'الحماية غير معروفة');
    });

    test('supports English security labels', () {
      expect(
        WifiNetworkMetadata.securityLabel('[WPA3-SAE-CCMP][ESS]', english: true),
        'WPA3-Personal',
      );
    });
  });
}
