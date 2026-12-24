import 'dart:math' as math;
import 'geo.dart';

class RouteMatch {
  const RouteMatch({
    required this.point,
    required this.distanceAlongMeters,
    required this.distanceMeters,
    required this.segmentIndex,
  });
  final GeoPoint point;
  final double distanceAlongMeters;
  final double distanceMeters;
  final int segmentIndex;
}

/// Immutable polyline with cumulative lengths and cheap snapping.
class NavigatorRoute {
  NavigatorRoute(List<GeoPoint> points, {this.durationSeconds, this.label = ''})
    : points = List.unmodifiable(points) {
    if (this.points.length < 2) {
      throw ArgumentError('Una ruta requiere al menos dos puntos.');
    }
    for (final point in this.points) {
      if (!point.isFinite ||
          point.latitude.abs() > 90 ||
          point.longitude.abs() > 180) {
        throw ArgumentError('Coordenada de ruta inválida.');
      }
    }
    final cumulative = <double>[0];
    for (var i = 1; i < this.points.length; i++) {
      cumulative.add(cumulative.last + distanceMeters(this.points[i - 1], this.points[i]));
    }
    if (cumulative.last <= 0) throw ArgumentError('La ruta no tiene longitud.');
    _cumulative = List.unmodifiable(cumulative);
  }

  final List<GeoPoint> points;
  final int? durationSeconds;
  final String label;
  late final List<double> _cumulative;

  double get lengthMeters => _cumulative.last;

  int segmentFor(double meters) {
    if (meters <= 0) return 0;
    if (meters >= lengthMeters) return points.length - 2;
    var low = 0, high = _cumulative.length - 1;
    while (low + 1 < high) {
      final middle = (low + high) ~/ 2;
      if (_cumulative[middle] <= meters) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return low;
  }

  GeoPoint positionAt(double meters) {
    final clamped = meters.clamp(0.0, lengthMeters);
    final index = segmentFor(clamped);
    final start = _cumulative[index];
    final length = _cumulative[index + 1] - start;
    final t = length == 0 ? 0.0 : ((clamped - start) / length).clamp(0.0, 1.0);
    return interpolate(points[index], points[index + 1], t);
  }

  double bearingAt(double meters) {
    final index = segmentFor(meters.clamp(0.0, lengthMeters));
    return bearingDegrees(points[index], points[index + 1]);
  }

  /// Snaps a raw position to the closest segment.
  RouteMatch match(GeoPoint raw) {
    var best = RouteMatch(
      point: points.first,
      distanceAlongMeters: 0,
      distanceMeters: double.infinity,
      segmentIndex: 0,
    );
    for (var i = 0; i < points.length - 1; i++) {
      final segmentLength = _cumulative[i + 1] - _cumulative[i];
      final projection = projectOnSegment(raw, points[i], points[i + 1]);
      if (projection.distanceMeters < best.distanceMeters) {
        best = RouteMatch(
          point: projection.snapped,
          distanceAlongMeters: _cumulative[i] + segmentLength * projection.t,
          distanceMeters: projection.distanceMeters,
          segmentIndex: i,
        );
      }
    }
    return best;
  }

  /// Tail of the route from [meters] onward, used when a local recalculation occurs.
  NavigatorRoute remainingFrom(double meters) {
    final clamped = meters.clamp(0.0, lengthMeters);
    final index = segmentFor(clamped);
    final tail = <GeoPoint>[positionAt(clamped), ...points.skip(index + 1)];
    final remaining = math.max(0.0, lengthMeters - clamped);
    return NavigatorRoute(
      tail.length >= 2 ? tail : [positionAt(clamped), points.last],
      durationSeconds: durationSeconds == null
          ? null
          : math.max(1, (durationSeconds! * remaining / lengthMeters).round()),
      label: label,
    );
  }

  @override
  String toString() => 'NavigatorRoute(${points.length} puntos, ${lengthMeters.round()} m)';
}
