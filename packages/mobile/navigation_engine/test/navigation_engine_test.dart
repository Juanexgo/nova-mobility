import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_navigation_engine/nova_navigation_engine.dart';

List<GeoPoint> eastLine([int n = 6]) =>
    List.generate(n, (i) => GeoPoint(20.9674, -89.6237 + i * 0.004));

NavigatorRoute leftTurnRoute() => NavigatorRoute([
  const GeoPoint(20.9674, -89.6237),
  const GeoPoint(20.9674, -89.61),
  const GeoPoint(20.99, -89.61),
]);

NavigatorRoute rightTurnRoute() => NavigatorRoute([
  const GeoPoint(20.9674, -89.6237),
  const GeoPoint(20.98, -89.6237),
  const GeoPoint(20.98, -89.61),
]);

void main() {
  test('route computes length, interpolation and snapping to the closest segment', () {
    final route = NavigatorRoute(eastLine());
    expect(route.lengthMeters, greaterThan(2000));
    expect(route.positionAt(0).longitude, closeTo(-89.6237, 1e-9));
    expect(route.positionAt(route.lengthMeters).longitude, closeTo(-89.6037, 1e-9));
    final middle = route.positionAt(route.lengthMeters / 2);
    expect(middle.latitude, closeTo(20.9674, 1e-9));
    final match = route.match(GeoPoint(middle.latitude + 0.00009, middle.longitude));
    expect(match.distanceAlongMeters, closeTo(route.lengthMeters / 2, 30));
    expect(match.distanceMeters, closeTo(10, 2));
    expect(match.segmentIndex, greaterThanOrEqualTo(0));
  });

  test('invalid routes are rejected', () {
    expect(() => NavigatorRoute([const GeoPoint(20.96, -89.62)]), throwsArgumentError);
    expect(
      () => NavigatorRoute([const GeoPoint(20.96, -89.62), const GeoPoint(20.96, -89.62)]),
      throwsArgumentError,
    );
    expect(
      () => NavigatorRoute([const GeoPoint(95, -89.62), const GeoPoint(20.96, -89.62)]),
      throwsArgumentError,
    );
  });

  test('engine tracks monotonic progress, remaining distance and ETA', () {
    final route = NavigatorRoute(eastLine());
    final engine = NavigationEngine(route);
    final quarter = engine.update(route.positionAt(route.lengthMeters * .25), speedMetersPerSecond: 10);
    expect(quarter.progress, closeTo(.25, .02));
    expect(quarter.remainingMeters, closeTo(route.lengthMeters * .75, 20));
    expect(quarter.remainingSeconds, closeTo(quarter.remainingMeters / 10, 1));
    expect(quarter.offRoute, false);
    final half = engine.update(route.positionAt(route.lengthMeters * .5), speedMetersPerSecond: 10);
    expect(half.progress, greaterThan(quarter.progress));
    // A backwards fix never rewinds the trip.
    final rewound = engine.update(route.positionAt(route.lengthMeters * .2), speedMetersPerSecond: 10);
    expect(rewound.distanceAlongMeters, closeTo(half.distanceAlongMeters, 1));
  });

  test('ETA uses the route duration when available', () {
    final route = NavigatorRoute(eastLine(), durationSeconds: 600);
    final state = NavigationEngine(route).update(route.positionAt(route.lengthMeters / 2));
    expect(state.remainingSeconds, closeTo(300, 5));
  });

  test('deviation is detected and progress freezes until a reroute', () {
    final route = NavigatorRoute(eastLine());
    final engine = NavigationEngine(route);
    final atHalf = route.positionAt(route.lengthMeters / 2);
    engine.update(atHalf);
    final off = engine.update(GeoPoint(atHalf.latitude + 0.002, atHalf.longitude));
    expect(off.offRoute, true);
    expect(off.position, off.rawPosition);
    expect(off.distanceAlongMeters, closeTo(route.lengthMeters / 2, 20));
    final remaining = route.remainingFrom(route.lengthMeters / 2);
    engine.reroute(remaining, preserveProgress: false);
    final recovered = engine.update(remaining.points.first);
    expect(recovered.offRoute, false);
    expect(recovered.progress, lessThan(.05));
    expect(recovered.remainingMeters, closeTo(route.lengthMeters / 2, 30));
  });

  test('turn instructions follow the route geometry and announce arrival', () {
    final route = leftTurnRoute();
    final corner = route.lengthMeters - distanceMeters(const GeoPoint(20.9674, -89.61), const GeoPoint(20.99, -89.61));
    final engine = NavigationEngine(route);
    final start = engine.update(route.points.first);
    expect(start.instruction.type, ManeuverType.left);
    expect(start.instruction.text, contains('izquierda'));
    expect(start.instruction.distanceMeters, closeTo(corner, 5));
    final nearCorner = route.positionAt(corner - 5);
    final near = engine.update(nearCorner);
    expect(near.instruction.text, 'Gira a la izquierda ahora');
    final after = engine.update(route.positionAt(corner + 50));
    expect(after.instruction.type, ManeuverType.arrive);
    final end = engine.update(route.points.last);
    expect(end.arrived, true);
    expect(end.instruction.text, 'Llegaste a tu destino');
    expect(NavigationEngine(rightTurnRoute()).update(rightTurnRoute().points.first).instruction.type, ManeuverType.right);
  });

  test('camera keeps the heading and zooms out with speed', () {
    final route = NavigatorRoute(eastLine());
    final state = NavigationEngine(route).update(route.positionAt(route.lengthMeters / 2));
    final slow = navigationCamera(state, speedMetersPerSecond: 5);
    final fast = navigationCamera(state, speedMetersPerSecond: 20);
    expect(slow.bearingDegrees, closeTo(state.headingDegrees, 1e-9));
    expect(slow.pitchDegrees, 55);
    expect(fast.zoom, lessThan(slow.zoom));
    expect(state.headingDegrees, closeTo(90, 1));
  });

  test('Kalman smoothing lowers RMS error on a noisy synthetic track', () {
    final random = math.Random(42);
    final smoother = LocationSmoother();
    final truth = <GeoPoint>[];
    final raw = <GeoPoint>[];
    final smooth = <GeoPoint>[];
    for (var i = 0; i < 80; i++) {
      final truePoint = GeoPoint(20.9674, -89.6237 + i * 0.0001);
      final noiseLat = (random.nextDouble() * 2 - 1) * 15 / metersPerDegreeLatitude;
      final noiseLng = (random.nextDouble() * 2 - 1) * 15 / metersPerDegreeLongitude(truePoint.latitude);
      final noisy = GeoPoint(truePoint.latitude + noiseLat, truePoint.longitude + noiseLng);
      truth.add(truePoint);
      raw.add(noisy);
      smooth.add(smoother.update(noisy, accuracyMeters: 10, elapsed: const Duration(seconds: 1)));
    }
    double rms(List<GeoPoint> sample) {
      var total = 0.0;
      var count = 0;
      for (var i = 10; i < sample.length; i++) {
        total += math.pow(distanceMeters(truth[i], sample[i]), 2);
        count++;
      }
      return math.sqrt(total / count);
    }
    final rawError = rms(raw);
    final smoothError = rms(smooth);
    expect(smoothError, lessThan(rawError * .8));
  });
}
