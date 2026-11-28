import 'package:abrj_iraq/services/wifi_security_advisor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WifiSecurityAdvisor.evaluate', () {
    test('classifies WPA3 personal and enterprise as strong', () {
      expect(
        WifiSecurityAdvisor.evaluate('[WPA3-SAE-CCMP][ESS]').level,
        WifiSecurityLevel.strong,
      );
      expect(
        WifiSecurityAdvisor.evaluate('[WPA3-EAP-SUITE-B-192][ESS]').level,
        WifiSecurityLevel.strong,
      );
    });

    test('classifies WPA2 personal and enterprise as protected', () {
      expect(
        WifiSecurityAdvisor.evaluate('[WPA2-PSK-CCMP][ESS]').level,
        WifiSecurityLevel.protected,
      );
      expect(
        WifiSecurityAdvisor.evaluate('[WPA2-EAP-CCMP][ESS]').level,
        WifiSecurityLevel.protected,
      );
    });

    test('marks WPA2/WPA3 transition mode separately', () {
      final assessment =
          WifiSecurityAdvisor.evaluate('[WPA2-PSK+SAE-CCMP][ESS]');
      expect(assessment.level, WifiSecurityLevel.transition);
      expect(assessment.recommendation(), contains('WPA3'));
    });

    test('marks WEP, legacy WPA and TKIP as weak', () {
      for (final capabilities in <String>[
        '[WEP][ESS]',
        '[WPA-PSK-TKIP][ESS]',
        '[WPA2-PSK-TKIP][ESS]',
      ]) {
        expect(
          WifiSecurityAdvisor.evaluate(capabilities).level,
          WifiSecurityLevel.legacyWeak,
          reason: capabilities,
        );
      }
    });

    test('weak cipher takes precedence when mixed with a newer mode', () {
      expect(
        WifiSecurityAdvisor.evaluate('[WPA3-SAE-TKIP][ESS]').level,
        WifiSecurityLevel.legacyWeak,
      );
    });

    test('distinguishes OWE enhanced open from a completely open network', () {
      expect(
        WifiSecurityAdvisor.evaluate('[OWE_TRANSITION][ESS]').level,
        WifiSecurityLevel.enhancedOpen,
      );
      expect(
        WifiSecurityAdvisor.evaluate('[ESS]').level,
        WifiSecurityLevel.open,
      );
    });

    test('does not guess when capability data is missing or unrecognized', () {
      expect(WifiSecurityAdvisor.evaluate('').level, WifiSecurityLevel.unknown);
      expect(
        WifiSecurityAdvisor.evaluate('[UNKNOWN]').level,
        WifiSecurityLevel.unknown,
      );
    });

    test('provides localized labels and safe recommendations', () {
      final assessment = WifiSecurityAdvisor.evaluate('[ESS]');
      expect(assessment.label(), 'شبكة مفتوحة بلا حماية لاسلكية');
      expect(assessment.label(english: true), 'Open Wi-Fi network');
      expect(assessment.recommendation(english: true), contains('HTTPS'));
    });
  });
}
