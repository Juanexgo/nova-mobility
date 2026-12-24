import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_rider/features/trips/live_activity.dart';

void main() {
  test('live activity bridge sends only progress data on iOS', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final calls = <MethodCall>[];
    const channel = MethodChannel('nova.live_activity');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return call.method == 'start' ? 'activity-1' : true;
        });
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
    final service = LiveActivityService();
    const progress = LiveActivityProgress(
      status: 'En camino',
      instruction: 'Gira a la derecha en 200 m',
      remainingKilometers: 2.4,
      remainingMinutes: 6,
      driverName: 'Conductor de prueba',
    );
    expect(
      await service.start(
        tripID: 'trip-1',
        origin: 'Centro',
        destination: 'Norte',
        progress: progress,
      ),
      'activity-1',
    );
    expect(await service.update(tripID: 'trip-1', progress: progress), true);
    expect(await service.end('trip-1'), true);
    expect(calls.map((call) => call.method), ['start', 'update', 'end']);
    final start = calls.first.arguments as Map;
    expect(start['tripID'], 'trip-1');
    expect(start['origin'], 'Centro');
    expect(start['remainingKilometers'], 2.4);
    expect(start['remainingMinutes'], 6);
    for (final call in calls) {
      final arguments = call.arguments as Map;
      expect(arguments.containsKey('pin'), false);
      expect(arguments.containsKey('session'), false);
    }
  });

  test('live activity bridge is a no-op outside iOS', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final service = LiveActivityService();
    expect(
      await service.start(
        tripID: 'trip-1',
        origin: 'Centro',
        destination: 'Norte',
        progress: const LiveActivityProgress(
          status: 'En camino',
          instruction: 'Continúa',
          remainingKilometers: 1,
          remainingMinutes: 2,
          driverName: 'Prueba',
        ),
      ),
      null,
    );
    expect(await service.end('trip-1'), false);
  });
}
