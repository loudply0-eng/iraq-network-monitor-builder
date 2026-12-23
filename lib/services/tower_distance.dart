import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Estimate distance using the *current* user position and retained tower
/// position. No distance is available if either endpoint is unavailable.
double? approximateTowerDistance(LatLng? user, LatLng? tower) {
  if (user == null || tower == null) return null;
  return Geolocator.distanceBetween(
    user.latitude,
    user.longitude,
    tower.latitude,
    tower.longitude,
  );
}
