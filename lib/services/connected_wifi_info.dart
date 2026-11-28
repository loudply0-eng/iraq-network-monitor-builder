/// Parsed connection details for the currently active Wi-Fi network.
///
/// Link rates describe the negotiated Wi-Fi radio link, not measured internet
/// throughput. Missing or sentinel platform values are represented as null.
class ConnectedWifiInfo {
  const ConnectedWifiInfo({
    required this.connected,
    this.ssid,
    this.band,
    this.frequencyMhz,
    this.channel,
    this.rssiDbm,
    this.linkSpeedMbps,
    this.txLinkSpeedMbps,
    this.rxLinkSpeedMbps,
    this.wifiStandardCode,
    this.gatewayAddress,
  });

  final bool connected;
  final String? ssid;
  final String? band;
  final int? frequencyMhz;
  final int? channel;
  final int? rssiDbm;
  final int? linkSpeedMbps;
  final int? txLinkSpeedMbps;
  final int? rxLinkSpeedMbps;
  final int? wifiStandardCode;
  final String? gatewayAddress;

  factory ConnectedWifiInfo.fromPlatform(Object? raw) {
    if (raw is! Map) {
      return const ConnectedWifiInfo(connected: false);
    }

    String? readText(Object? value) {
      if (value is! String) return null;
      final text = value.trim();
      return text.isEmpty ? null : text;
    }

    int? readPositiveInt(Object? value) {
      if (value is! num || !value.isFinite) return null;
      final parsed = value.toInt();
      return parsed > 0 && parsed == value ? parsed : null;
    }

    int? readRssi(Object? value) {
      if (value is! num || !value.isFinite) return null;
      final parsed = value.toInt();
      return parsed == value && parsed >= -126 && parsed <= 0 ? parsed : null;
    }

    final rawSsid = readText(raw['ssid']);
    final ssid = rawSsid == null ||
            rawSsid == '<unknown ssid>' ||
            rawSsid.toUpperCase() == 'UNKNOWN_SSID'
        ? null
        : rawSsid.replaceAllMapped(
            RegExp(r'^"(.*)"

    return ConnectedWifiInfo(
      connected: raw['connected'] == true,
      ssid: ssid,
      band: readText(raw['band']),
      frequencyMhz: readPositiveInt(raw['frequencyMhz']),
      channel: readPositiveInt(raw['channel']),
      rssiDbm: readRssi(raw['rssiDbm']),
      linkSpeedMbps: readPositiveInt(raw['linkSpeedMbps']),
      txLinkSpeedMbps: readPositiveInt(raw['txLinkSpeedMbps']),
      rxLinkSpeedMbps: readPositiveInt(raw['rxLinkSpeedMbps']),
      wifiStandardCode: readPositiveInt(raw['wifiStandardCode']),
      gatewayAddress: readText(raw['gatewayAddress']),
    );
  }
}
),
            (match) => match.group(1) ?? rawSsid,
          );

    return ConnectedWifiInfo(
      connected: raw['connected'] == true,
      ssid: ssid,
      band: readText(raw['band']),
      frequencyMhz: readPositiveInt(raw['frequencyMhz']),
      channel: readPositiveInt(raw['channel']),
      rssiDbm: readRssi(raw['rssiDbm']),
      linkSpeedMbps: readPositiveInt(raw['linkSpeedMbps']),
      txLinkSpeedMbps: readPositiveInt(raw['txLinkSpeedMbps']),
      rxLinkSpeedMbps: readPositiveInt(raw['rxLinkSpeedMbps']),
      wifiStandardCode: readPositiveInt(raw['wifiStandardCode']),
      gatewayAddress: readText(raw['gatewayAddress']),
    );
  }
}
