/// A tower distance must not be presented as current from a stale/future GPS fix.
const towerGpsMaximumAge = Duration(seconds: 30);

bool isTowerGpsFresh(DateTime? fixAt, DateTime now) {
  if (fixAt == null) return false;
  final age = now.difference(fixAt);
  return age >= Duration.zero && age < towerGpsMaximumAge;
}
