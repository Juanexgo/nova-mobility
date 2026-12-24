import 'dart:math' as math;

/// Geographic point in WGS84 degrees.
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);
  final double latitude, longitude;
  bool get isFinite => latitude.isFinite && longitude.isFinite;
  @override
  String toString() =>
      'GeoPoint(${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)})';
}

const double earthRadiusMeters = 6371000;
const double metersPerDegreeLatitude = math.pi * earthRadiusMeters / 180;

double metersPerDegreeLongitude(double latitude) =>
    metersPerDegreeLatitude * math.cos(latitude * math.pi / 180);

double _radians(double degrees) => degrees * math.pi / 180;
double _degrees(double radians) => radians * 180 / math.pi;

/// Great-circle distance in meters.
double distanceMeters(GeoPoint a, GeoPoint b) {
  final dLat = _radians(b.latitude - a.latitude);
  final dLng = _radians(b.longitude - a.longitude);
  final h = math.pow(math.sin(dLat / 2), 2) +
      math.cos(_radians(a.latitude)) *
          math.cos(_radians(b.latitude)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * earthRadiusMeters * math.asin(math.min(1, math.sqrt(h)));
}

/// Initial bearing from [a] to [b] in degrees (0 = north, clockwise).
double bearingDegrees(GeoPoint a, GeoPoint b) {
  final dLng = _radians(b.longitude - a.longitude);
  final y = math.sin(dLng) * math.cos(_radians(b.latitude));
  final x = math.cos(_radians(a.latitude)) * math.sin(_radians(b.latitude)) -
      math.sin(_radians(a.latitude)) *
          math.cos(_radians(b.latitude)) *
          math.cos(dLng);
  return (_degrees(math.atan2(y, x)) + 360) % 360;
}

/// Smallest signed turn between two bearings in (-180, 180]. Positive = right.
double turnDelta(double fromBearing, double toBearing) {
  var delta = (toBearing - fromBearing + 540) % 360 - 180;
  if (delta == -180) delta = 180;
  return delta;
}

/// Linear interpolation in degrees, adequate for city-scale segments.
GeoPoint interpolate(GeoPoint a, GeoPoint b, double t) => GeoPoint(
  a.latitude + (b.latitude - a.latitude) * t,
  a.longitude + (b.longitude - a.longitude) * t,
);

/// Projects [point] onto the segment a→b using a local equirectangular plane.
({double t, double distanceMeters, GeoPoint snapped}) projectOnSegment(
  GeoPoint point,
  GeoPoint a,
  GeoPoint b,
) {
  final mPerLng = metersPerDegreeLongitude(a.latitude);
  final ax = 0.0, ay = 0.0;
  final bx = (b.longitude - a.longitude) * mPerLng;
  final by = (b.latitude - a.latitude) * metersPerDegreeLatitude;
  final px = (point.longitude - a.longitude) * mPerLng;
  final py = (point.latitude - a.latitude) * metersPerDegreeLatitude;
  final dx = bx - ax, dy = by - ay;
  final lengthSquared = dx * dx + dy * dy;
  final t = lengthSquared == 0
      ? 0.0
      : (((px - ax) * dx + (py - ay) * dy) / lengthSquared).clamp(0.0, 1.0);
  final cx = ax + dx * t, cy = ay + dy * t;
  final distance = math.sqrt(math.pow(px - cx, 2) + math.pow(py - cy, 2));
  return (t: t, distanceMeters: distance, snapped: interpolate(a, b, t));
}
