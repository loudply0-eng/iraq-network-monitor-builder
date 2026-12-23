/// Accept only the lookup-specific native result whose monotonic sample
/// timestamp and active data subscription were verified by Android-side code.
/// Ordinary getCellData snapshots are never valid for tower lookup.
Map<String, dynamic> verifiedLookupCell(Object? raw) {
  if (raw is! Map) throw const FormatException('No fresh cell sample');
  final data = Map<String, dynamic>.from(raw);
  final timestamp = data['sampleTimestampNanos'];
  final subscription = data['subscriptionId'];
  if (data['freshnessVerified'] != true ||
      data['cellAvailable'] != true ||
      timestamp is! int ||
      timestamp <= 0 ||
      subscription is! int ||
      subscription < 0) {
    throw const FormatException('Current cell not verified');
  }
  return data;
}

/// Bind the immutable native observation to the exact serving-cell generation.
/// A later ordinary cached read cannot authorize a query with an older snapshot.
class VerifiedLookupObservation {
  VerifiedLookupObservation(Map<String, dynamic> cell, this.generation)
    : cell = Map<String, dynamic>.unmodifiable(cell);

  final Map<String, dynamic> cell;
  final int generation;

  bool matches(int currentGeneration) => generation == currentGeneration;
}
