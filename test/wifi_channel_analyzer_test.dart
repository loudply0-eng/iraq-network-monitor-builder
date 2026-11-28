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
      // If Android omits centerFreq0, the analyzer falls back to the primary frequency.
      expect(wideRecommendation, 48);
    });

    test('uses the wide-channel centre instead of the primary 20 MHz frequency', () {
      final networks = <Map<String, dynamic>>[
        <String, dynamic>{
          'band': WifiChannelAnalyzer.band5Ghz,
          'channel': 36,
          'frequencyMhz': 5180,
          'centerFrequencyMhz': 5210,
          'channelWidthMhz': 80,
          'levelDbm': -50,
        },
      ];

      expect(
        WifiChannelAnalyzer.recommendChannel(
          networks: networks,
          band: WifiChannelAnalyzer.band5Ghz,
        ),
        52,
      );
    });

    test('models 80+80 MHz as two independent 80 MHz channel segments', () {
      final networks = <Map<String, dynamic>>[
        <String, dynamic>{
          'band': WifiChannelAnalyzer.band5Ghz,
          'channel': 36,
          'frequencyMhz': 5180,
          'centerFrequenciesMhz': <int>[5200, 5745],
          'channelWidthMhz': 80,
          'levelDbm': -50,
        },
      ];

      expect(
        WifiChannelAnalyzer.recommendChannel(
          networks: networks,
          band: WifiChannelAnalyzer.band5Ghz,
        ),
        36,
      );
    });

    test('accounts for 320 MHz Wi-Fi 7 channels in 6 GHz', () {
      final networks = <Map<String, dynamic>>[
        <String, dynamic>{
          'band': WifiChannelAnalyzer.band6Ghz,
          'channel': 5,
          'frequencyMhz': 5975,
          'centerFrequencyMhz': 6105,
          'channelWidthMhz': 320,
          'levelDbm': -50,
        },
      ];

      expect(
        WifiChannelAnalyzer.recommendChannel(
          networks: networks,
          band: WifiChannelAnalyzer.band6Ghz,
        ),
        69,
      );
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

    test('limits 6 GHz PSC suggestions to Iraq CMC indoor allocation', () {
      expect(
        WifiChannelAnalyzer.supportedChannelsForBand(
          WifiChannelAnalyzer.band6Ghz,
        ),
        <int>[5, 21, 37, 53, 69, 85],
      );
    });

    test('covers Iraqi 5 GHz WAS channel ranges and DFS/TPC flags', () {
      final channels = WifiChannelAnalyzer.supportedChannelsForBand(
        WifiChannelAnalyzer.band5Ghz,
      );

      expect(channels, containsAll(<int>[36, 52, 64, 100, 140, 149, 173]));
      expect(channels, isNot(contains(144)));
      expect(WifiChannelAnalyzer.requiresDfs(48), isFalse);
      expect(WifiChannelAnalyzer.requiresDfs(52), isTrue);
      expect(WifiChannelAnalyzer.requiresDfs(100), isTrue);
      expect(WifiChannelAnalyzer.requiresTpc(100), isTrue);
      expect(WifiChannelAnalyzer.requiresTpc(149), isFalse);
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
