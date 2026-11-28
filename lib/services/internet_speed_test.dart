import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

enum InternetSpeedTestStage { latency, download, upload }

enum InternetSpeedTestProfile {
  quick(5 * 1024 * 1024, 2 * 1024 * 1024),
  standard(20 * 1024 * 1024, 10 * 1024 * 1024),
  detailed(50 * 1024 * 1024, 25 * 1024 * 1024);

  const InternetSpeedTestProfile(this.downloadBytes, this.uploadBytes);

  final int downloadBytes;
  final int uploadBytes;

  int get maximumTransferBytes => downloadBytes + uploadBytes;
  double get maximumTransferMiB => maximumTransferBytes / (1024 * 1024);

  String label(bool english) => switch (this) {
        InternetSpeedTestProfile.quick =>
          english ? 'Light · 7 MiB max' : 'خفيف · حد أقصى 7 MiB',
        InternetSpeedTestProfile.standard =>
          english ? 'Standard · 30 MiB max' : 'قياسي · حد أقصى 30 MiB',
        InternetSpeedTestProfile.detailed =>
          english ? 'Detailed · 75 MiB max' : 'مفصل · حد أقصى 75 MiB',
      };
}

class InternetSpeedTestProgress {
  const InternetSpeedTestProgress({
    required this.stage,
    required this.overallProgress,
    required this.completedUnits,
    required this.totalUnits,
    this.transferredBytes,
    this.totalBytes,
    this.currentMbps,
  });

  final InternetSpeedTestStage stage;
  final double overallProgress;
  final int completedUnits;
  final int totalUnits;
  final int? transferredBytes;
  final int? totalBytes;
  final double? currentMbps;
}

class InternetSpeedTestResult {
  const InternetSpeedTestResult({
    required this.httpLatencyMs,
    required this.httpVariationMs,
    required this.downloadMbps,
    required this.uploadMbps,
    required this.downloadedBytes,
    required this.uploadedBytes,
    required this.totalDuration,
  });

  /// Median HTTP GET response time across five requests.
  /// Later requests may reuse HTTPS; this is not ICMP ping.
  final double httpLatencyMs;

  /// Mean absolute difference between adjacent HTTP latency samples.
  /// This is not an ICMP/RFC jitter measurement.
  final double httpVariationMs;

  final double downloadMbps;
  final double uploadMbps;
  final int downloadedBytes;
  final int uploadedBytes;
  final Duration totalDuration;
}

class InternetSpeedTestCancelled implements Exception {
  const InternetSpeedTestCancelled();
}

typedef InternetSpeedProgressCallback = void Function(
  InternetSpeedTestProgress progress,
);

class _TransferMeasurement {
  const _TransferMeasurement(this.bytes, this.duration);

  final int bytes;
  final Duration duration;
}

class InternetSpeedTestService {
  InternetSpeedTestService({HttpClient Function()? clientFactory})
      : _clientFactory = clientFactory ?? HttpClient.new;

  static const String providerName = 'Cloudflare';
  static const String _host = 'speed.cloudflare.com';
  static const Duration _requestTimeout = Duration(seconds: 45);
  static const Duration _idleTimeout = Duration(seconds: 30);
  static const int _latencySamples = 5;
  static const int _uploadChunkBytes = 256 * 1024;

  final HttpClient Function() _clientFactory;
  HttpClient? _client;
  bool _cancelled = false;
  bool _running = false;

  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  void _ensureNotCancelled() {
    if (_cancelled) throw const InternetSpeedTestCancelled();
  }

  static Uri _downloadUri(int bytes) => Uri.https(
        _host,
        '/__down',
        <String, String>{
          'bytes': '$bytes',
          'cacheBust': DateTime.now().microsecondsSinceEpoch.toString(),
        },
      );

  static Uri _uploadUri() => Uri.https(_host, '/__up');

  Future<void> _ensureSuccess(HttpClientResponse response, String phase) async {
    if (response.statusCode < HttpStatus.ok ||
        response.statusCode >= HttpStatus.multipleChoices) {
      final status = response.statusCode;
      await response.drain<void>();
      throw HttpException('$phase failed with HTTP $status');
    }
  }

  Future<double> _measureHttpLatency(HttpClient client) async {
    _ensureNotCancelled();
    final stopwatch = Stopwatch()..start();
    final request = await client.getUrl(_downloadUri(0)).timeout(_requestTimeout);
    request.followRedirects = true;
    request.maxRedirects = 3;
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache, no-store');
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    final response = await request.close().timeout(_requestTimeout);
    await _ensureSuccess(response, 'HTTP latency');
    await response.drain<void>().timeout(_idleTimeout);
    stopwatch.stop();
    return stopwatch.elapsedMicroseconds / 1000.0;
  }

  Future<_TransferMeasurement> _download(
    HttpClient client,
    int expectedBytes,
    InternetSpeedProgressCallback onProgress,
  ) async {
    _ensureNotCancelled();
    final request = await client.getUrl(_downloadUri(expectedBytes)).timeout(_requestTimeout);
    request.followRedirects = true;
    request.maxRedirects = 3;
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache, no-store');
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');

    final response = await request.close().timeout(_requestTimeout);
    await _ensureSuccess(response, 'Download');

    var receivedBytes = 0;
    final stopwatch = Stopwatch()..start();
    await for (final chunk in response.timeout(_idleTimeout)) {
      _ensureNotCancelled();
      receivedBytes += chunk.length;
      final elapsed = stopwatch.elapsed;
      onProgress(InternetSpeedTestProgress(
        stage: InternetSpeedTestStage.download,
        overallProgress:
            (0.15 + 0.45 * (receivedBytes / expectedBytes).clamp(0.0, 1.0)).toDouble(),
        completedUnits: receivedBytes.clamp(0, expectedBytes).toInt(),
        totalUnits: expectedBytes,
        transferredBytes: receivedBytes,
        totalBytes: expectedBytes,
        currentMbps: InternetSpeedTestMath.megabitsPerSecond(
          receivedBytes,
          elapsed,
        ),
      ));
    }
    stopwatch.stop();

    if (receivedBytes != expectedBytes) {
      throw HttpException(
        'Download size mismatch: expected $expectedBytes bytes, received $receivedBytes',
      );
    }
    if (stopwatch.elapsedMicroseconds <= 0) {
      throw const HttpException('Download duration was too short to measure');
    }
    return _TransferMeasurement(receivedBytes, stopwatch.elapsed);
  }

  Future<_TransferMeasurement> _upload(
    HttpClient client,
    int expectedBytes,
    InternetSpeedProgressCallback onProgress,
  ) async {
    _ensureNotCancelled();
    final request = await client.postUrl(_uploadUri()).timeout(_requestTimeout);
    request.followRedirects = false;
    request.contentLength = expectedBytes;
    request.headers.set(HttpHeaders.contentTypeHeader, 'application/octet-stream');
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache, no-store');
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');

    final payload = Uint8List(_uploadChunkBytes);
    final random = Random.secure();
    for (var index = 0; index < payload.length; index++) {
      payload[index] = random.nextInt(256);
    }

    var sentBytes = 0;
    final stopwatch = Stopwatch()..start();
    while (sentBytes < expectedBytes) {
      _ensureNotCancelled();
      final remaining = expectedBytes - sentBytes;
      final chunkLength = min(remaining, payload.length).toInt();
      request.add(
        chunkLength == payload.length
            ? payload
            : payload.sublist(0, chunkLength),
      );
      await request.flush().timeout(_idleTimeout);
      sentBytes += chunkLength;
      onProgress(InternetSpeedTestProgress(
        stage: InternetSpeedTestStage.upload,
        overallProgress:
            (0.60 + 0.40 * (sentBytes / expectedBytes).clamp(0.0, 1.0)).toDouble(),
        completedUnits: sentBytes,
        totalUnits: expectedBytes,
        transferredBytes: sentBytes,
        totalBytes: expectedBytes,
        currentMbps: InternetSpeedTestMath.megabitsPerSecond(
          sentBytes,
          stopwatch.elapsed,
        ),
      ));
    }

    // Native HttpClient does not expose browser Resource Timing phases.
    // Use the end-to-end body-send-to-response-headers interval instead of
    // treating IOSink.flush as proof that bytes reached the remote server.
    final response = await request.close().timeout(_requestTimeout);
    stopwatch.stop();
    await _ensureSuccess(response, 'Upload');
    await response.drain<void>().timeout(_idleTimeout);

    if (stopwatch.elapsedMicroseconds <= 0) {
      throw const HttpException('Upload duration was too short to measure');
    }
    return _TransferMeasurement(sentBytes, stopwatch.elapsed);
  }

  Future<InternetSpeedTestResult> run({
    required InternetSpeedTestProfile profile,
    required InternetSpeedProgressCallback onProgress,
  }) async {
    if (_running) throw StateError('A speed test is already running');
    _running = true;
    _cancelled = false;
    final totalStopwatch = Stopwatch()..start();
    final client = _clientFactory()
      ..connectionTimeout = _requestTimeout
      ..idleTimeout = _idleTimeout
      ..userAgent = 'IraqNetworkMonitor';
    _client = client;

    try {
      final latencySamples = <double>[];
      for (var index = 0; index < _latencySamples; index++) {
        _ensureNotCancelled();
        latencySamples.add(await _measureHttpLatency(client));
        onProgress(InternetSpeedTestProgress(
          stage: InternetSpeedTestStage.latency,
          overallProgress: 0.15 * (index + 1) / _latencySamples,
          completedUnits: index + 1,
          totalUnits: _latencySamples,
        ));
      }

      final download = await _download(
        client,
        profile.downloadBytes,
        onProgress,
      );
      _ensureNotCancelled();
      final upload = await _upload(
        client,
        profile.uploadBytes,
        onProgress,
      );
      totalStopwatch.stop();
      onProgress(const InternetSpeedTestProgress(
        stage: InternetSpeedTestStage.upload,
        overallProgress: 1,
        completedUnits: 1,
        totalUnits: 1,
      ));

      return InternetSpeedTestResult(
        httpLatencyMs: InternetSpeedTestMath.median(latencySamples),
        httpVariationMs: InternetSpeedTestMath.averageAbsoluteVariation(
          latencySamples,
        ),
        downloadMbps: InternetSpeedTestMath.megabitsPerSecond(
          download.bytes,
          download.duration,
        ),
        uploadMbps: InternetSpeedTestMath.megabitsPerSecond(
          upload.bytes,
          upload.duration,
        ),
        downloadedBytes: download.bytes,
        uploadedBytes: upload.bytes,
        totalDuration: totalStopwatch.elapsed,
      );
    } catch (error) {
      if (_cancelled || error is InternetSpeedTestCancelled) {
        throw const InternetSpeedTestCancelled();
      }
      rethrow;
    } finally {
      client.close(force: true);
      _client = null;
      _running = false;
    }
  }
}

class InternetSpeedTestMath {
  InternetSpeedTestMath._();

  static double median(Iterable<double> values) {
    final sorted = values.toList()..sort();
    if (sorted.isEmpty) throw ArgumentError('At least one sample is required');
    final middle = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[middle];
    return (sorted[middle - 1] + sorted[middle]) / 2;
  }

  static double averageAbsoluteVariation(Iterable<double> values) {
    final samples = values.toList(growable: false);
    if (samples.length < 2) return 0;
    var sum = 0.0;
    for (var index = 1; index < samples.length; index++) {
      sum += (samples[index] - samples[index - 1]).abs();
    }
    return sum / (samples.length - 1);
  }

  /// Decimal megabits per second (Mbps), not mebibits per second.
  static double megabitsPerSecond(int bytes, Duration duration) {
    if (bytes < 0) throw ArgumentError.value(bytes, 'bytes');
    if (duration.inMicroseconds <= 0) return 0;
    return bytes * 8 / duration.inMicroseconds;
  }
}
