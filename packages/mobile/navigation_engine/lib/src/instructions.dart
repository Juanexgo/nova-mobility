import 'dart:math' as math;
import 'geo.dart';
import 'route.dart';

enum ManeuverType {
  depart,
  slightLeft,
  left,
  slightRight,
  right,
  uTurn,
  arrive,
}

class Maneuver {
  const Maneuver({
    required this.distanceAlongMeters,
    required this.type,
    required this.location,
  });
  final double distanceAlongMeters;
  final ManeuverType type;
  final GeoPoint location;
}

class NavigationInstruction {
  const NavigationInstruction({
    required this.type,
    required this.text,
    required this.distanceMeters,
    required this.location,
  });
  final ManeuverType type;
  final String text;
  final double distanceMeters;
  final GeoPoint location;
}

/// Turn points at vertices with a meaningful bearing change, plus arrival.
List<Maneuver> buildManeuvers(NavigatorRoute route) {
  final result = <Maneuver>[
    Maneuver(distanceAlongMeters: 0, type: ManeuverType.depart, location: route.points.first),
  ];
  var cumulative = 0.0;
  for (var i = 1; i < route.points.length - 1; i++) {
    cumulative += distanceMeters(route.points[i - 1], route.points[i]);
    final incoming = bearingDegrees(route.points[i - 1], route.points[i]);
    final outgoing = bearingDegrees(route.points[i], route.points[i + 1]);
    final delta = turnDelta(incoming, outgoing);
    final magnitude = delta.abs();
    if (magnitude < 20) continue;
    final type = magnitude >= 160
        ? ManeuverType.uTurn
        : delta > 0
        ? (magnitude >= 45 ? ManeuverType.right : ManeuverType.slightRight)
        : (magnitude >= 45 ? ManeuverType.left : ManeuverType.slightLeft);
    result.add(Maneuver(distanceAlongMeters: cumulative, type: type, location: route.points[i]));
  }
  result.add(
    Maneuver(
      distanceAlongMeters: route.lengthMeters,
      type: ManeuverType.arrive,
      location: route.points.last,
    ),
  );
  return result;
}

String formatDistance(double meters) {
  if (meters >= 1000) return '${(meters / 1000).toStringAsFixed(1)} km';
  if (meters >= 100) return '${(meters / 50).round() * 50} m';
  return '${math.max(1, meters.round())} m';
}

String describeManeuver(ManeuverType type, double meters) {
  final soon = meters < 20;
  final distance = soon ? 'ahora' : 'en ${formatDistance(meters)}';
  return switch (type) {
    ManeuverType.left => soon ? 'Gira a la izquierda ahora' : 'En ${formatDistance(meters)}, gira a la izquierda',
    ManeuverType.right => soon ? 'Gira a la derecha ahora' : 'En ${formatDistance(meters)}, gira a la derecha',
    ManeuverType.slightLeft => soon ? 'Mantente a la izquierda ahora' : 'En ${formatDistance(meters)}, mantente a la izquierda',
    ManeuverType.slightRight => soon ? 'Mantente a la derecha ahora' : 'En ${formatDistance(meters)}, mantente a la derecha',
    ManeuverType.uTurn => soon ? 'Da vuelta en U ahora' : 'En ${formatDistance(meters)}, da vuelta en U',
    ManeuverType.arrive => meters < 20 ? 'Llegaste a tu destino' : 'Tu destino está a ${formatDistance(meters)}',
    ManeuverType.depart => 'Continúa por la ruta ($distance)',
  };
}

String maneuverSymbol(ManeuverType type) => switch (type) {
  ManeuverType.left => '←',
  ManeuverType.right => '→',
  ManeuverType.slightLeft => '↖',
  ManeuverType.slightRight => '↗',
  ManeuverType.uTurn => '⤺',
  ManeuverType.arrive => '◉',
  ManeuverType.depart => '↑',
};
