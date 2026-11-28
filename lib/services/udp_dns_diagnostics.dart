import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

class UdpDnsEndpoint {
  const UdpDnsEndpoint({
    required this.labelAr,
    required this.labelEn,
    required this.host,
  });

  final String labelAr;
  final String labelEn;
  final String host;

  String label(bool english) => english ? labelEn : labelAr;
}

class UdpDnsProbeSample {
  const UdpDnsProbeSample({
    this.responseTime,
    this.responseCode,
  });

  final Duration? responseTime;
  final int? responseCode;

  bool get received => responseTime != null && responseCode != null;

  factory UdpDnsProbeSample.noResponse() => const UdpDnsProbeSample();
}

class UdpDnsEndpointStats {
  const UdpDnsEndpointStats({
    required this.attempts,
    required this.responses,
    required this.unanswered,
    required this.dnsErrors,
    required this.minimumResponseMs,
    required this.maximumResponseMs,
    required this.averageResponseMs,
    required this.responseLossPercent,
  });

  final int attempts;
  final int responses;
  final int unanswered;
  final int dnsErrors;
  final double? minimumResponseMs;
  final double? maximumResponseMs;
  final double? averageResponseMs;
  final double? responseLossPercent;
}

class UdpDnsEndpointResult {
  const UdpDnsEndpointResult({
    required this.endpoint,
    required this.stats,
  });

  final UdpDnsEndpoint endpoint;
  final UdpDnsEndpointStats stats;
}

class UdpDnsDiagnosticsMath {
  UdpDnsDiagnosticsMath._();

  static UdpDnsEndpointStats summarize(Iterable<UdpDnsProbeSample> samples) {
    final all = samples.toList(growable: false);
    final received = all.where((sample) => sample.received).toList(growable: false);
    final times = received
        .map((sample) => sample.responseTime!.inMicroseconds / 1000)
        .toList(growable: false);
    final unanswered = all.length - received.length;
    final totalTime = times.fold<double>(0, (total, value) => total + value);

    return UdpDnsEndpointStats(
      attempts: all.length,
      responses: received.length,
      unanswered: unanswered,
      dnsErrors: received.where((sample) => sample.responseCode != 0).length,
      minimumResponseMs: times.isEmpty ? null : times.reduce((a, b) => a < b ? a : b),
      maximumResponseMs: times.isEmpty ? null : times.reduce((a, b) => a > b ? a : b),
      averageResponseMs: times.isEmpty ? null : totalTime / times.length,
      responseLossPercent: all.isEmpty ? null : unanswered * 100 / all.length,
    );
  }
}

class UdpDnsDiagnosticsCancelled implements Exception {
  const UdpDnsDiagnosticsCancelled();
}

class UdpDnsDiagnostics {
  UdpDnsDiagnostics._();

  static const List<UdpDnsEndpoint> endpoints = <UdpDnsEndpoint>[
    UdpDnsEndpoint(
      labelAr: 'Cloudflare DNS',
      labelEn: 'Cloudflare DNS',
      host: '1.1.1.1',
    ),
    UdpDnsEndpoint(
      labelAr: 'Google DNS',
      labelEn: 'Google DNS',
      host: '8.8.8.8',
    ),
    UdpDnsEndpoint(
      labelAr: 'Quad9 DNS',
      labelEn: 'Quad9 DNS',
      host: '9.9.9.9',
    ),
  ];

  static const int attemptsPerEndpoint = 8;
  static const Duration responseTimeout = Duration(milliseconds: 1200);
  static const Duration intervalBetweenAttempts = Duration(milliseconds: 180);
  static const String queryDomain = 'example.com';

  static int _lastTransactionId = DateTime.now().microsecondsSinceEpoch & 0xffff;

  static int nextTransactionId() {
    _lastTransactionId = (_lastTransactionId + 1) & 0xffff;
    return _lastTransactionId;
  }

  static Uint8List buildQuery(int transactionId, {String domain = queryDomain}) {
    if (transactionId < 0 || transactionId > 0xffff) {
      throw ArgumentError.value(transactionId, 'transactionId', 'Must fit in 16 bits.');
    }

    final labels = domain.split('.');
    if (labels.isEmpty ||
        labels.any((label) =>
            label.isEmpty ||
            label.length > 63 ||
            label.codeUnits.any((code) => code > 0x7f))) {
      throw ArgumentError.value(domain, 'domain', 'Must be a valid ASCII DNS name.');
    }

    final header = Uint8List(12);
    final headerData = ByteData.sublistView(header);
    headerData.setUint16(0, transactionId);
    headerData.setUint16(2, 0x0100); // Standard query with recursion desired.
    headerData.setUint16(4, 1); // One question.

    final builder = BytesBuilder(copy: false)..add(header);
    for (final label in labels) {
      final bytes = label.codeUnits;
      builder.addByte(bytes.length);
      builder.add(bytes);
    }
    builder.add(const <int>[0, 0, 1, 0, 1]); // Root, A, IN.
    return builder.takeBytes();
  }

  /// Returns the DNS response code only for a matching standard response.
  /// A non-zero response code is still a received UDP/DNS response, not loss.
  static int? parseResponse(Uint8List packet, int expectedTransactionId) {
    if (packet.length < 12) return null;
    final data = ByteData.sublistView(packet);
    if (data.getUint16(0) != expectedTransactionId) return null;

    final flags = data.getUint16(2);
    if ((flags & 0x8000) == 0) return null; // QR must identify a response.
    if ((flags & 0x7800) != 0) return null; // Only standard queries are tested.
    return flags & 0x000f;
  }
}

class UdpDnsDiagnosticsService {
  bool _cancelled = false;
  final Set<RawDatagramSocket> _activeSockets = <RawDatagramSocket>{};
  final Completer<void> _cancelSignal = Completer<void>();

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
    for (final socket in _activeSockets.toList(growable: false)) {
      socket.close();
    }
    _activeSockets.clear();
  }

  void _ensureNotCancelled() {
    if (_cancelled) throw const UdpDnsDiagnosticsCancelled();
  }

  Future<List<UdpDnsEndpointResult>> run({
    void Function(int completed, int total)? onProgress,
  }) async {
    _ensureNotCancelled();
    var completed = 0;
    final total = UdpDnsDiagnostics.endpoints.length *
        UdpDnsDiagnostics.attemptsPerEndpoint;

    void reportProgress() {
      completed++;
      onProgress?.call(completed, total);
    }

    return Future.wait<UdpDnsEndpointResult>(
      UdpDnsDiagnostics.endpoints.map(
        (endpoint) => _runEndpoint(endpoint, reportProgress),
      ),
    );
  }

  Future<UdpDnsEndpointResult> _runEndpoint(
    UdpDnsEndpoint endpoint,
    void Function() reportProgress,
  ) async {
    final samples = <UdpDnsProbeSample>[];
    final pending = <int, Completer<int?>>{};
    RawDatagramSocket? socket;
    StreamSubscription<RawSocketEvent>? subscription;

    try {
      try {
        socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      } catch (_) {
        _ensureNotCancelled();
        for (var attempt = 0; attempt < UdpDnsDiagnostics.attemptsPerEndpoint; attempt++) {
          samples.add(UdpDnsProbeSample.noResponse());
          reportProgress();
        }
        return UdpDnsEndpointResult(
          endpoint: endpoint,
          stats: UdpDnsDiagnosticsMath.summarize(samples),
        );
      }

      _ensureNotCancelled();
      _activeSockets.add(socket);
      final activeSocket = socket;
      subscription = activeSocket.listen(
        (event) {
          if (event != RawSocketEvent.read) return;
          Datagram? datagram;
          while ((datagram = activeSocket.receive()) != null) {
            final packet = datagram!;
            if (packet.port != 53 || packet.address.address != endpoint.host) continue;
            if (packet.data.length < 2) continue;
            final transactionId = (packet.data[0] << 8) | packet.data[1];
            final responseCode = UdpDnsDiagnostics.parseResponse(
              packet.data,
              transactionId,
            );
            if (responseCode == null) continue;
            final waiter = pending.remove(transactionId);
            if (waiter != null && !waiter.isCompleted) {
              waiter.complete(responseCode);
            }
          }
        },
        onError: (Object error) {
          for (final waiter in pending.values) {
            if (!waiter.isCompleted) waiter.complete(null);
          }
          pending.clear();
        },
        onDone: () {
          for (final waiter in pending.values) {
            if (!waiter.isCompleted) waiter.complete(null);
          }
          pending.clear();
        },
      );

      for (var attempt = 0; attempt < UdpDnsDiagnostics.attemptsPerEndpoint; attempt++) {
        _ensureNotCancelled();
        UdpDnsProbeSample sample;
        try {
          sample = await _probe(activeSocket, endpoint, pending);
        } catch (_) {
          _ensureNotCancelled();
          sample = UdpDnsProbeSample.noResponse();
        }
        _ensureNotCancelled();
        samples.add(sample);
        reportProgress();

        if (attempt + 1 < UdpDnsDiagnostics.attemptsPerEndpoint) {
          await Future<void>.delayed(UdpDnsDiagnostics.intervalBetweenAttempts);
          _ensureNotCancelled();
        }
      }
    } finally {
      for (final waiter in pending.values) {
        if (!waiter.isCompleted) waiter.complete(null);
      }
      pending.clear();
      if (subscription != null) await subscription.cancel();
      if (socket != null) {
        _activeSockets.remove(socket);
        socket.close();
      }
    }

    return UdpDnsEndpointResult(
      endpoint: endpoint,
      stats: UdpDnsDiagnosticsMath.summarize(samples),
    );
  }

  Future<UdpDnsProbeSample> _probe(
    RawDatagramSocket socket,
    UdpDnsEndpoint endpoint,
    Map<int, Completer<int?>> pending,
  ) async {
    _ensureNotCancelled();
    final transactionId = UdpDnsDiagnostics.nextTransactionId();
    final query = UdpDnsDiagnostics.buildQuery(transactionId);
    final waiter = Completer<int?>();
    pending[transactionId] = waiter;
    final stopwatch = Stopwatch()..start();

    try {
      final sent = socket.send(query, InternetAddress(endpoint.host), 53);
      if (sent != query.length) return UdpDnsProbeSample.noResponse();

      final responseCode = await Future.any<int?>(<Future<int?>>[
        waiter.future,
        _cancelSignal.future.then<int?>((_) => null),
      ]).timeout(
        UdpDnsDiagnostics.responseTimeout,
        onTimeout: () => null,
      );
      _ensureNotCancelled();
      if (responseCode == null) return UdpDnsProbeSample.noResponse();

      return UdpDnsProbeSample(
        responseTime: stopwatch.elapsed,
        responseCode: responseCode,
      );
    } finally {
      stopwatch.stop();
      pending.remove(transactionId);
    }
  }
}
