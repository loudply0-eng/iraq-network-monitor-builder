import 'package:abrj_iraq/services/connected_wifi_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ConnectedWifiInfo.fromPlatform', () {
    test('returns disconnected for an invalid platform response', () {
      expect(ConnectedWifiInfo.fromPlatform(null).connected, isFalse);
      expect(ConnectedWifiInfo.fromPlatform('invalid').connected, isFalse);
    });

    test('parses connected Wi-Fi link, radio and gateway details', () {
      final info = ConnectedWifiInfo.fromPlatform(<String, Object?>{
        'connected': true,
        'ssid': '"Office WiFi"',
        'band': '5 GHz',
        'frequencyMhz': 5180,
        'channel': 36,
        'rssiDbm': -54,
        'linkSpeedMbps': 866,
        'txLinkSpeedMbps': 780,
        'rxLinkSpeedMbps': 866,
        'wifiStandardCode': 5,
        'gatewayAddress': '192.168.1.1',
      });

      expect(info.connected, isTrue);
      expect(info.ssid, 'Office WiFi');
      expect(info.band, '5 GHz');
      expect(info.frequencyMhz, 5180);
      expect(info.channel, 36);
      expect(info.rssiDbm, -54);
      expect(info.linkSpeedMbps, 866);
      expect(info.txLinkSpeedMbps, 780);
      expect(info.rxLinkSpeedMbps, 866);
      expect(info.wifiStandardCode, 5);
      expect(info.gatewayAddress, '192.168.1.1');
    });

    test('does not invent hidden or unknown SSIDs', () {
      expect(
        ConnectedWifiInfo.fromPlatform(<String, Object?>{
          'connected': true,
          'ssid': '<unknown ssid>',
        }).ssid,
        isNull,
      );
      expect(
        ConnectedWifiInfo.fromPlatform(<String, Object?>{
          'connected': true,
          'ssid': 'UNKNOWN_SSID',
        }).ssid,
        isNull,
      );
    });

    test('filters Android sentinel and invalid metric values', () {
      final info = ConnectedWifiInfo.fromPlatform(<String, Object?>{
        'connected': true,
        'frequencyMhz': 0,
        'channel': -1,
        'rssiDbm': -127,
        'linkSpeedMbps': -1,
        'txLinkSpeedMbps': 0,
        'rxLinkSpeedMbps': -1,
        'wifiStandardCode': 0,
        'gatewayAddress': '',
      });

      expect(info.connected, isTrue);
      expect(info.frequencyMhz, isNull);
      expect(info.channel, isNull);
      expect(info.rssiDbm, isNull);
      expect(info.linkSpeedMbps, isNull);
      expect(info.txLinkSpeedMbps, isNull);
      expect(info.rxLinkSpeedMbps, isNull);
      expect(info.wifiStandardCode, isNull);
      expect(info.gatewayAddress, isNull);
    });

    test('keeps connected state even when optional radio metrics are absent', () {
      final info = ConnectedWifiInfo.fromPlatform(<String, Object?>{
        'connected': true,
        'ssid': 'Mesh',
      });

      expect(info.connected, isTrue);
      expect(info.ssid, 'Mesh');
      expect(info.txLinkSpeedMbps, isNull);
      expect(info.gatewayAddress, isNull);
    });
  });
}
