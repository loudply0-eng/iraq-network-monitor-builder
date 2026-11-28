import 'dart:typed_data';

import 'package:abrj_iraq/services/udp_dns_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UdpDnsDiagnostics DNS wire format', () {
    test('builds a standard recursive A query with one question', () {
      final query = UdpDnsDiagnostics.buildQuery(0x1234);
      final header = ByteData.sublistView(query);

      expect(header.getUint16(0), 0x1234);
      expect(header.getUint16(2), 0x0100);
      expect(header.getUint16(4), 1);
      expect(query.sublist(12), <int>[
        7, 101, 120, 97, 109, 112, 108, 101,
        3, 99, 111, 109, 0,
        0, 1, 0, 1,
      ]);
    });

    test('rejects invalid transaction IDs and malformed domain labels', () {
      expect(() => UdpDnsDiagnostics.buildQuery(-1), throwsArgumentError);
      expect(() => UdpDnsDiagnostics.buildQuery(65536), throwsArgumentError);
      expect(
        () => UdpDnsDiagnostics.buildQuery(1, domain: 'example..com'),
        throwsArgumentError,
      );
      expect(
        () => UdpDnsDiagnostics.buildQuery(1, domain: 'a' * 64),
        throwsArgumentError,
      );
    });

    test('accepts matching standard DNS responses including DNS error codes', () {
      final response = UdpDnsDiagnostics.buildQuery(0x1234);
      final header = ByteData.sublistView(response);
      header.setUint16(2, 0x8180);

      expect(UdpDnsDiagnostics.parseResponse(response, 0x1234), 0);

      header.setUint16(2, 0x8182);
      expect(UdpDnsDiagnostics.parseResponse(response, 0x1234), 2);
    });

    test('rejects mismatched IDs, query packets and short responses', () {
      final response = UdpDnsDiagnostics.buildQuery(0x1234);
      expect(UdpDnsDiagnostics.parseResponse(response, 0x1234), isNull);
      expect(UdpDnsDiagnostics.parseResponse(response, 0x4321), isNull);
      expect(
        UdpDnsDiagnostics.parseResponse(Uint8List(11), 0x1234),
        isNull,
      );
    });
  });

  group('UdpDnsDiagnosticsMath.summarize', () {
    test('counts missing replies separately from DNS error responses', () {
      final result = UdpDnsDiagnosticsMath.summarize(<UdpDnsProbeSample>[
        UdpDnsProbeSample(
          responseTime: const Duration(milliseconds: 10),
          responseCode: 0,
        ),
        UdpDnsProbeSample(
          responseTime: const Duration(milliseconds: 30),
          responseCode: 2,
        ),
        UdpDnsProbeSample.noResponse(),
        UdpDnsProbeSample(
          responseTime: const Duration(milliseconds: 20),
          responseCode: 0,
        ),
      ]);

      expect(result.attempts, 4);
      expect(result.responses, 3);
      expect(result.unanswered, 1);
      expect(result.dnsErrors, 1);
      expect(result.responseLossPercent, 25);
      expect(result.minimumResponseMs, 10);
      expect(result.maximumResponseMs, 30);
      expect(result.averageResponseMs, 20);
    });

    test('returns 100 percent unanswered and no latency when no server replies', () {
      final result = UdpDnsDiagnosticsMath.summarize(
        List<UdpDnsProbeSample>.filled(
          3,
          UdpDnsProbeSample.noResponse(),
        ),
      );

      expect(result.attempts, 3);
      expect(result.responses, 0);
      expect(result.unanswered, 3);
      expect(result.responseLossPercent, 100);
      expect(result.minimumResponseMs, isNull);
      expect(result.maximumResponseMs, isNull);
      expect(result.averageResponseMs, isNull);
    });

    test('does not invent a loss percentage when there were no attempts', () {
      final result = UdpDnsDiagnosticsMath.summarize(<UdpDnsProbeSample>[]);

      expect(result.responseLossPercent, isNull);
      expect(result.averageResponseMs, isNull);
    });
  });

  test('uses three distinct well-known DNS resolvers', () {
    expect(
      UdpDnsDiagnostics.endpoints.map((endpoint) => endpoint.host).toSet(),
      {'1.1.1.1', '8.8.8.8', '9.9.9.9'},
    );
    expect(UdpDnsDiagnostics.attemptsPerEndpoint, 8);
  });
}
