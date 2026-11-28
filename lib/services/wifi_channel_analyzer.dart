/// Estimates Wi-Fi channel congestion from the scan results supplied by Android.
///
/// This is a planning aid, not a spectrum analyzer: it cannot see non-Wi-Fi
/// interference, hidden networks, or networks omitted by Android scan throttling.
class WifiChannelAnalyzer {
  WifiChannelAnalyzer._();

  static const String band24Ghz = '2.4 GHz';
  static const String band5Ghz = '5 GHz';
  static const String band6Ghz = '6 GHz';

  static const List<int> _channels24Ghz = <int>[1, 6, 11];
  // Iraqi CMC WAS bands (Decision 122/q/2025):
  // 5150–5350, 5470–5725 and 5725–5875 MHz.
  // Channel 144 is excluded because a 20 MHz channel centred at 5720 MHz
  // would extend beyond the 5725 MHz upper edge of the 5470–5725 allocation.
  static const List<int> _channels5Ghz = <int>[
    36, 40, 44, 48, 52, 56, 60, 64,
    100, 104, 108, 112, 116, 120, 124, 128, 132, 136, 140,
    149, 153, 157, 161, 165, 169, 173,
  ];

  /// Preferred Scanning Channels (PSC) in the 6 GHz band.
  /// The router's country code and hardware still determine legal availability.
  // Iraqi CMC permits 5945–6425 MHz for indoor WAS use. Keep PSC choices
  // inside that allocation (channel 85 is the last PSC in this range).
  static const List<int> _channels6Ghz = <int>[5, 21, 37, 53, 69, 85];

  static int? recommendChannel({
    required Iterable<Map<String, dynamic>> networks,
    required String band,
  }) {
    final candidates = _candidatesFor(band);
    if (candidates.isEmpty) return null;

    final observations = networks
        .where((network) => network['band']?.toString() == band)
        .map(_readObservation)
        .whereType<_WifiObservation>()
        .toList(growable: false);
    if (observations.isEmpty) return null;

    var bestChannel = candidates.first;
    var bestScore = double.infinity;
    for (final candidate in candidates) {
      final candidateFrequency = _frequencyFor(band, candidate);
      if (candidateFrequency == null) continue;

      var score = 0.0;
      for (final observation in observations) {
        final signalWeight =
            (1 + (observation.signalDbm + 100).clamp(0, 60) / 20).toDouble();
        for (final centerFrequency in observation.centerFrequenciesMhz) {
          final distanceMhz =
              (centerFrequency - candidateFrequency).abs();
          final overlapMhz =
              ((20 + observation.channelWidthMhz) / 2) - distanceMhz;
          if (overlapMhz <= 0) continue;

          final overlapRatio =
              (overlapMhz / 20).clamp(0.0, 1.0).toDouble();
          score += overlapRatio * signalWeight;
        }
      }

      if (score < bestScore ||
          (score == bestScore && candidate < bestChannel)) {
        bestScore = score;
        bestChannel = candidate;
      }
    }
    return bestChannel;
  }

  /// Returns the recommendation candidates allowed by this Iraq-focused profile.
  /// The returned values are immutable constant lists.
  static List<int> supportedChannelsForBand(String band) => _candidatesFor(band);

  /// 5 GHz channels in the 5250–5725 MHz ranges may require DFS.
  static bool requiresDfs(int channel) => channel >= 52 && channel <= 140;

  /// The Iraqi CMC explicitly requires DFS and TPC in 5470–5725 MHz.
  static bool requiresTpc(int channel) => channel >= 100 && channel <= 140;

  static List<int> _candidatesFor(String band) => switch (band) {
        band24Ghz => _channels24Ghz,
        band5Ghz => _channels5Ghz,
        band6Ghz => _channels6Ghz,
        _ => const <int>[],
      };

  static int? _frequencyFor(String band, int channel) => switch (band) {
        band24Ghz => channel == 14 ? 2484 : 2407 + 5 * channel,
        band5Ghz => 5000 + 5 * channel,
        band6Ghz => 5950 + 5 * channel,
        _ => null,
      };

  static _WifiObservation? _readObservation(Map<String, dynamic> network) {
    final band = network['band']?.toString();
    if (band == null || (band != band24Ghz &&
        band != band5Ghz && band != band6Ghz)) {
      return null;
    }

    final rawFrequency = network['frequencyMhz'];
    final rawChannel = network['channel'];
    final primaryFrequency = rawFrequency is num
        ? rawFrequency.toInt()
        : rawChannel is num
            ? _frequencyFor(band, rawChannel.toInt())
            : null;
    if (primaryFrequency == null || primaryFrequency <= 0) return null;

    // Android's frequency is the primary 20 MHz centre. For wider channels,
    // centerFreq0/centerFreq1 identify the actual occupied channel segments.
    final rawCenters = network['centerFrequenciesMhz'];
    final centers = rawCenters is List
        ? rawCenters.whereType<num>().map((value) => value.toInt())
            .where((value) => value > 0).toList(growable: false)
        : const <int>[];
    final rawSingleCenter = network['centerFrequencyMhz'];
    final centerFrequencies = centers.isNotEmpty
        ? centers
        : rawSingleCenter is num && rawSingleCenter.toInt() > 0
            ? <int>[rawSingleCenter.toInt()]
            : <int>[primaryFrequency];

    final rawWidth = network['channelWidthMhz'];
    final width = rawWidth is num ? rawWidth.toInt() : 20;
    final normalizedWidth =
        const <int>{20, 40, 80, 160, 320}.contains(width) ? width : 20;

    final rawSignal = network['levelDbm'];
    final signal = rawSignal is num ? rawSignal.toInt() : -80;
    return _WifiObservation(
      centerFrequenciesMhz: centerFrequencies,
      channelWidthMhz: normalizedWidth,
      signalDbm: signal.clamp(-100, -40).toInt(),
    );
  }
}

class _WifiObservation {
  const _WifiObservation({
    required this.centerFrequenciesMhz,
    required this.channelWidthMhz,
    required this.signalDbm,
  });

  final List<int> centerFrequenciesMhz;
  final int channelWidthMhz;
  final int signalDbm;
}
