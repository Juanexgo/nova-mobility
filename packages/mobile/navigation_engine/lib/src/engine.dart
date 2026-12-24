import 'dart:math' as math;
import 'geo.dart';
import 'instructions.dart';
import 'route.dart';

/// Immutable result of one position update, computed by the engine.
class NavigationState {
  const NavigationState({
    required this.position,
    required this.rawPosition,
    required this.segmentIndex,
    required this.headingDegrees,
    required this.distanceAlongMeters,
    required this.remainingMeters,
    required this.remainingSeconds,
    required this.progress,
    required this.offRoute,
    required this.arrived,
    required this.instruction,
  });
  final GeoPoint position;
  final GeoPoint rawPosition;
  final int segmentIndex;
  final double headingDegrees;
  final double distanceAlongMeters;
  final double remainingMeters;
  final double remainingSeconds;
  final double progress;
  final bool offRoute;
  final bool arrived;
  final NavigationInstruction instruction;
}

/// Server-independent navigation core. It never invents a GPS position:
/// callers supply measurements, and the engine only matches, tracks and
/// describes them against a route.
class NavigationEngine {
  NavigationEngine(
    NavigatorRoute route, {
    this.maxRouteDeviationMeters = 45,
    this.arrivalRadiusMeters = 20,
    this.fallbackSpeedMetersPerSecond = 8.4,
  }) : _route = route,
       _maneuvers = buildManeuvers(route);

  final double maxRouteDeviationMeters;
  final double arrivalRadiusMeters;
  final double fallbackSpeedMetersPerSecond;
  NavigatorRoute _route;
  List<Maneuver> _maneuvers;
  double _distanceAlong = 0;
  double _heading = 0;
  NavigationState? _last;

  NavigatorRoute get route => _route;
  NavigationState? get last => _last;
  bool get arrived => _last?.arrived ?? false;
  bool get offRoute => _last?.offRoute ?? false;

  NavigationState update(
    GeoPoint raw, {
    double? speedMetersPerSecond,
    double? headingDegrees,
  }) {
    if (!raw.isFinite) throw ArgumentError('Posición inválida.');
    final match = _route.match(raw);
    final offRoute = match.distanceMeters > maxRouteDeviationMeters;
    if (!offRoute) {
      // Monotonic progress: a noisy fix never moves the trip backwards.
      if (match.distanceAlongMeters > _distanceAlong) {
        _distanceAlong = match.distanceAlongMeters;
      }
      _heading = _route.bearingAt(_distanceAlong);
    } else if (headingDegrees != null && headingDegrees.isFinite) {
      _heading = headingDegrees % 360;
    }
    final remaining = math.max(0.0, _route.lengthMeters - _distanceAlong);
    final speed = speedMetersPerSecond != null && speedMetersPerSecond > 0
        ? speedMetersPerSecond
        : fallbackSpeedMetersPerSecond;
    final remainingSeconds = _route.durationSeconds != null
        ? _route.durationSeconds! * remaining / _route.lengthMeters
        : remaining / speed;
    final maneuver = _nextManeuver();
    final distance = math.max(0.0, maneuver.distanceAlongMeters - _distanceAlong);
    final instruction = NavigationInstruction(
      type: maneuver.type,
      text: describeManeuver(maneuver.type, distance),
      distanceMeters: distance,
      location: maneuver.location,
    );
    final state = NavigationState(
      position: offRoute ? raw : match.point,
      rawPosition: raw,
      segmentIndex: match.segmentIndex,
      headingDegrees: _heading,
      distanceAlongMeters: _distanceAlong,
      remainingMeters: remaining,
      remainingSeconds: remainingSeconds,
      progress: (_distanceAlong / _route.lengthMeters).clamp(0.0, 1.0),
      offRoute: offRoute,
      arrived: remaining <= arrivalRadiusMeters,
      instruction: instruction,
    );
    _last = state;
    return state;
  }

  Maneuver _nextManeuver() {
    for (final maneuver in _maneuvers) {
      if (maneuver.distanceAlongMeters > _distanceAlong + 2) return maneuver;
    }
    return _maneuvers.last;
  }

  /// Replaces the route, for example after a deviation. Progress is kept when
  /// the geometry is a recalculation of the same trip.
  void reroute(NavigatorRoute next, {bool preserveProgress = true}) {
    final previous = _distanceAlong;
    _route = next;
    _maneuvers = buildManeuvers(next);
    _distanceAlong = preserveProgress
        ? math.min(previous, next.lengthMeters)
        : 0;
    _last = null;
  }
}
