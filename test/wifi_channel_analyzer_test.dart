import 'package:abrj_iraq/services/wifi_channel_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WifiChannelAnalyzer', () {
    test('recommends a less occupied 2.4 GHz channel without mutating inputs', () {
      final networks = <Map<String, dynamic>>[
        <String, dynamic>{
          'band': WifiChannelAnalyzer.band24Ghz,
          'channel': 1,
          'frequencyMhz': 2412,
          'channelWidthMhz': 20,
          'levelDbm': -45,
        },
      ];

      expect(
        WifiChannelAnalyzer.recommendChannel(
          networks: networks,
          band: WifiChannelAnalyzer.band24Ghz,
        ),
        6,
      );
      expect(networks.single['channel'], 1);
    });

    test('uses observed channel width when estimating 5 GHz overlap', () {
      final narrow = <Map<String, dynamic>>[
        <String, dynamic>{
          'band': WifiChannelAnalyzer.band5Ghz,
          'channel': 36,
          'frequencyMhz': 5180,
          'channelWidthMhz': 20,
          'levelDbm': -50,
        },
      ];
      final wide = <Map<String, dynamic>>[
        <String, dynamic>{
          'band': WifiChannelAnalyzer.band5Ghz,
          'channel': 36,
          'frequencyMhz': 5180,
          'channelWidthMhz': 80,
          'levelDbm': -50,
        },
      ];

      final narrowRecommendation = WifiChannelAnalyzer.recommendChannel(
        networks: narrow,
        band: WifiChannelAnalyzer.band5Ghz,
      );
      final wideRecommendation = WifiChannelAnalyzer.recommendChannel(
        networks: wide,
        band: WifiChannelAnalyzer.band5Ghz,
      );

      expect(narrowRecommendation, 40);
      expect(wideRecommendation, 149);
    });

    test('provides a 6 GHz PSC recommendation when 6 GHz networks are visible', () {
      final networks = <Map<String, dynamic>>[
        <String, dynamic>{
          'band': WifiChannelAnalyzer.band6Ghz,
          'channel': 5,
          'frequencyMhz': 5975,
          'channelWidthMhz': 20,
          'levelDbm': -55,
        },
      ];

      expect(
        WifiChannelAnalyzer.recommendChannel(
          networks: networks,
          band: WifiChannelAnalyzer.band6Ghz,
        ),
        21,
      );
    });

    test('returns null when the requested band has no valid scan results', () {
      expect(
        WifiChannelAnalyzer.recommendChannel(
          networks: <Map<String, dynamic>>[
            <String, dynamic>{'band': WifiChannelAnalyzer.band24Ghz, 'channel': 1},
          ],
          band: WifiChannelAnalyzer.band6Ghz,
        ),
        isNull,
      );
      expect(
        WifiChannelAnalyzer.recommendChannel(
          networks: const <Map<String, dynamic>>[],
          band: '60 GHz',
        ),
        isNull,
      );
    });

    test('uses deterministic lower-channel selection when every option is clear', () {
      final networks = <Map<String, dynamic>>[
        <String, dynamic>{
          'band': WifiChannelAnalyzer.band5Ghz,
          'channel': 36,
          'frequencyMhz': 5180,
          'channelWidthMhz': 20,
          'levelDbm': -40,
        },
      ];

      expect(
        WifiChannelAnalyzer.recommendChannel(
          networks: networks,
          band: WifiChannelAnalyzer.band5Ghz,
        ),
        40,
      );
    });
  });
}
