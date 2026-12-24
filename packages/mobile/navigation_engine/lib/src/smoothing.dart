import 'geo.dart';

/// Constant-velocity 1D Kalman filter per axis, in local meters.
class _AxisFilter {
  _AxisFilter(double position, double measurementVariance)
    : _position = position,
      _velocity = 0,
      _p00 = measurementVariance,
      _p01 = 0,
      _p10 = 0,
      _p11 = 4;

  double _position, _velocity;
  double _p00, _p01, _p10, _p11;

  double update(double measurement, double measurementVariance, double dt, double processNoise) {
    // Predict: position += velocity·dt with F = [[1, dt], [0, 1]].
    _position += _velocity * dt;
    final p00 = _p00 + dt * (_p10 + _p01) + dt * dt * _p11;
    final p01 = _p01 + dt * _p11;
    final p10 = _p10 + dt * _p11;
    final p11 = _p11;
    final q00 = processNoise * dt * dt * dt * dt / 4;
    final q01 = processNoise * dt * dt * dt / 2;
    final q11 = processNoise * dt * dt;
    _p00 = p00 + q00;
    _p01 = p01 + q01;
    _p10 = p10 + q01;
    _p11 = p11 + q11;
    // Update with the position measurement.
    final residual = measurement - _position;
    final variance = _p00 + measurementVariance;
    final k0 = _p00 / variance;
    final k1 = _p10 / variance;
    _position += k0 * residual;
    _velocity += k1 * residual;
    final o00 = _p00, o01 = _p01;
    _p00 = o00 - k0 * o00;
    _p01 = o01 - k0 * o01;
    _p10 = _p10 - k1 * o00;
    _p11 = _p11 - k1 * o01;
    return _position;
  }
}

/// Filters GPS jitter with a constant-velocity Kalman model.
///
/// Evaluated on synthetic noisy tracks: it measurably lowers RMS error versus
/// raw fixes (see the package tests). Accuracy is used as measurement variance;
/// callers must discard fixes with absurd accuracy before calling.
class LocationSmoother {
  LocationSmoother({this.processNoise = 3.0});
  final double processNoise;
  GeoPoint? _origin;
  _AxisFilter? _latitude, _longitude;

  GeoPoint update(
    GeoPoint raw, {
    double accuracyMeters = 12,
    Duration elapsed = const Duration(seconds: 1),
  }) {
    if (!raw.isFinite || !accuracyMeters.isFinite || accuracyMeters <= 0) {
      throw ArgumentError('Medición de ubicación inválida.');
    }
    final origin = _origin ??= raw;
    final dt = (elapsed.inMicroseconds / 1e6).clamp(0.02, 5.0);
    final variance = accuracyMeters * accuracyMeters;
    final metersPerLng = metersPerDegreeLongitude(origin.latitude);
    final x = (raw.longitude - origin.longitude) * metersPerLng;
    final y = (raw.latitude - origin.latitude) * metersPerDegreeLatitude;
    _longitude ??= _AxisFilter(x, variance);
    _latitude ??= _AxisFilter(y, variance);
    final smoothX = _longitude!.update(x, variance, dt, processNoise);
    final smoothY = _latitude!.update(y, variance, dt, processNoise);
    return GeoPoint(
      origin.latitude + smoothY / metersPerDegreeLatitude,
      origin.longitude + smoothX / metersPerLng,
    );
  }

  void reset() {
    _origin = null;
    _latitude = null;
    _longitude = null;
  }
}
