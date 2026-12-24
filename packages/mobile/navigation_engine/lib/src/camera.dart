import 'engine.dart';

/// Camera parameters derived from navigation progress. Pure values: the map
/// adapter decides how to animate them.
class NavigationCamera {
  const NavigationCamera({
    required this.bearingDegrees,
    required this.pitchDegrees,
    required this.zoom,
  });
  final double bearingDegrees;
  final double pitchDegrees;
  final double zoom;
}

NavigationCamera navigationCamera(
  NavigationState state, {
  double speedMetersPerSecond = 0,
}) {
  final zoom = speedMetersPerSecond >= 16
      ? 15.2
      : speedMetersPerSecond >= 7
      ? 16.0
      : 16.8;
  return NavigationCamera(
    bearingDegrees: state.headingDegrees,
    pitchDegrees: state.arrived ? 30 : 55,
    zoom: zoom,
  );
}
