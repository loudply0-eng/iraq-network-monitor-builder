/// A reading explicitly reported as registered by the Android cell-info API.
/// The primary snapshot remains unchanged for existing history and tower lookup.
class RegisteredRadioReading {
  const RegisteredRadioReading({
    required this.radio,
    this.rsrp,
    this.rsrq,
    this.sinr,
    this.band,
  });

  final String radio;
  final num? rsrp;
  final num? rsrq;
  final num? sinr;
  final String? band;
}

List<RegisteredRadioReading> parseRegisteredRadioReadings(Map<Object?, Object?> snapshot) {
  if (snapshot['cellAvailable'] != true) return const [];
  final raw = snapshot['registeredReadings'];
  final items = raw is List ? raw : [snapshot];
  final result = <String, RegisteredRadioReading>{};
  num? finite(Object? value) => value is num && value.isFinite ? value : null;
  for (final item in items) {
    if (item is! Map || item['cellAvailable'] != true) continue;
    final radio = item['radioTech'];
    if (radio != '4G LTE' && radio != '5G NR') continue;
    final name = radio as String;
    final sinr = finite(item['sinr']);
    final minSinr = name == '4G LTE' ? -20 : -23;
    final maxSinr = name == '4G LTE' ? 30 : 40;
    result.putIfAbsent(name, () => RegisteredRadioReading(
      radio: name,
      rsrp: finite(item['rsrp']),
      rsrq: finite(item['rsrq']),
      sinr: sinr != null && sinr >= minSinr && sinr <= maxSinr ? sinr : null,
      band: item['band'] is String ? item['band'] as String : null,
    ));
  }
  return [
    for (final name in ['4G LTE', '5G NR'])
      if (result.containsKey(name)) result[name]!,
  ];
}
