import 'dart:convert';

import 'package:http/http.dart' as http;

/// Approximate coordinates for a radio cell returned by OpenCelliD.
/// These are community database estimates, not a surveyed mast position.
class CellTowerLocation {
  const CellTowerLocation({
    required this.latitude,
    required this.longitude,
    this.rangeMeters,
    this.samples,
    this.radio,
    this.cellId,
  });

  final double latitude;
  final double longitude;
  final int? rangeMeters;
  final int? samples;
  final String? radio;
  final String? cellId;

  factory CellTowerLocation.fromJson(Map<String, dynamic> json) {
    final latitude = _asDouble(json['lat']);
    final longitude = _asDouble(json['lon']);
    if (latitude == null ||
        longitude == null ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw const FormatException('The cell database returned invalid coordinates.');
    }

    return CellTowerLocation(
      latitude: latitude,
      longitude: longitude,
      rangeMeters: _asInt(json['range']),
      samples: _asInt(json['samples']),
      radio: json['radio']?.toString(),
      cellId: json['cellid']?.toString(),
    );
  }

  static double? _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  static int? _asInt(dynamic value) {
    if (value is num) return value.isFinite ? value.toInt() : null;
    return int.tryParse(value?.toString() ?? '');
  }
}

class CellTowerLookupException implements Exception {
  const CellTowerLookupException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Looks up the currently registered cell by MCC/MNC/TAC/full Cell ID.
class CellTowerLocator {
  CellTowerLocator({http.Client Function()? clientFactory})
      : _clientFactory = clientFactory ?? http.Client.new;
  final http.Client Function() _clientFactory;
  static const _maxResponseBytes = 32 * 1024;

  Future<CellTowerLocation?> lookup({
    required String apiKey,
    required Map<String, dynamic> cell,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty || key.length > 256) {
      throw const CellTowerLookupException('مفتاح OpenCelliD غير صالح.');
    }

    final mcc = _integer(cell['mcc']);
    final mnc = _integer(cell['mnc']);
    final tac = _integer(cell['tac']);
    final cellId = _integer(cell['cellId']);
    if (mcc == null || mnc == null || tac == null || cellId == null) {
      throw const CellTowerLookupException(
        'الهاتف لم يزوّد التطبيق بكل معرّفات الخلية المطلوبة (MCC/MNC/TAC/Cell ID).',
      );
    }

    final radioTech = (cell['radioTech'] ?? '').toString().toUpperCase();
    final radio = radioTech.contains('NR') || radioTech.contains('5G')
        ? 'NR'
        : radioTech.contains('LTE') || radioTech.contains('4G')
            ? 'LTE'
            : null;
    if (radio == null) {
      throw const CellTowerLookupException(
        'قاعدة البيانات تدعم هنا البحث عن خلايا LTE و5G NR فقط.',
      );
    }

    final uri = Uri.https('opencellid.org', '/cell/get', {
      'key': key,
      'mcc': mcc.toString(),
      'mnc': mnc.toString(),
      'lac': tac.toString(),
      'cellid': cellId.toString(),
      'radio': radio,
      'format': 'json',
    });

    final client = _clientFactory();
    try {
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..maxRedirects = 0
        ..headers['Accept'] = 'application/json'
        ..headers['Cache-Control'] = 'no-cache'
        ..headers['Accept-Encoding'] = 'identity';

      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 18));

      if (response.statusCode != 200 || response.request?.url != uri) {
        throw CellTowerLookupException(
          'خدمة OpenCelliD أعادت HTTP ' + response.statusCode.toString() + '. تحقق من المفتاح والإنترنت.',
        );
      }

      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 18),
      )) {
        if (bytes.length + chunk.length > _maxResponseBytes) {
          throw const CellTowerLookupException('استجابة قاعدة الأبراج أكبر من الحد المسموح.');
        }
        bytes.addAll(chunk);
      }

      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) {
        throw const CellTowerLookupException('استجابة قاعدة الأبراج غير مفهومة.');
      }
      final payload = Map<String, dynamic>.from(decoded);
      if (payload['stat'] == 'fail' || payload['error'] != null) {
        throw const CellTowerLookupException('رفضت خدمة OpenCelliD طلب تحديد البرج.');
      }

      if (payload['lat'] == null || payload['lon'] == null) return null;
      return CellTowerLocation.fromJson(payload);
    } on CellTowerLookupException {
      rethrow;
    } on FormatException {
      throw const CellTowerLookupException('تعذر قراءة بيانات البرج من قاعدة البيانات.');
    } catch (_) {
      throw const CellTowerLookupException('تعذر الوصول إلى OpenCelliD. تحقق من الإنترنت أو حاول مجدداً.');
    } finally {
      client.close();
    }
  }

  static int? _integer(dynamic value) {
    if (value is int) return value >= 0 ? value : null;
    if (value is num) {
      if (!value.isFinite) return null;
      final parsed = value.toInt();
      return parsed >= 0 ? parsed : null;
    }
    final parsed = int.tryParse(value?.toString() ?? '');
    return parsed != null && parsed >= 0 ? parsed : null;
  }
}
