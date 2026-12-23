/// Invalidates a tower lookup when the observed serving cell changes.
class ServingCellLookupGuard {
  String? _identity;
  int _generation = 0;

  int get generation => _generation;
  bool get hasIdentity => _identity != null;

  bool observe(Map<String, dynamic>? cell) {
    final identity = _key(cell);
    if (identity == _identity) return false;
    _identity = identity;
    _generation++;
    return true;
  }

  bool isCurrent(int generation) => generation == _generation;

  static String? _key(Map<String, dynamic>? cell) {
    if (cell == null || cell['cellAvailable'] != true) return null;
    final fields = <int>[];
    for (final name in ['mcc', 'mnc', 'tac', 'cellId']) {
      final value = int.tryParse(cell[name]?.toString().trim() ?? '');
      if (value == null || value < 0) return null;
      fields.add(value);
    }
    final tech = cell['radioTech']?.toString().toUpperCase() ?? '';
    final radio = tech.contains('NR') || tech.contains('5G')
        ? 'NR'
        : tech.contains('LTE') || tech.contains('4G')
        ? 'LTE'
        : null;
    if (radio == null) return null;
    final subscription = int.tryParse(cell['subscriptionId']?.toString() ?? '');
    final scope = subscription != null && subscription >= 0
        ? subscription.toString()
        : 'unknown';
    return '$scope:$radio:${fields.join(":")}';
  }
}
