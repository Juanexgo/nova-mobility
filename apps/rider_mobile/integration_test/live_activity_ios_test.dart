import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nova_rider/features/trips/live_activity.dart';

/// Runs on a real (simulator) iOS app so the ActivityKit channel, the widget
/// extension and the Info.plist entitlement are exercised together.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('iOS Live Activity starts, updates and ends', (tester) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    final service = LiveActivityService();
    const tripID = 'nova-demo-live-activity';
    const first = LiveActivityProgress(
      status: 'En camino',
      instruction: 'Gira a la derecha en 200 m',
      remainingKilometers: 2.4,
      remainingMinutes: 6,
      driverName: 'Conductor de prueba',
    );
    final id = await service.start(
      tripID: tripID,
      origin: 'Centro de Mérida',
      destination: 'Zona norte',
      progress: first,
    );
    expect(id, isNotNull);
    expect(id, isNotEmpty);
    const updated = LiveActivityProgress(
      status: 'En viaje',
      instruction: 'Continúa 1.2 km por la ruta',
      remainingKilometers: 1.2,
      remainingMinutes: 3,
      driverName: 'Conductor de prueba',
    );
    expect(await service.update(tripID: tripID, progress: updated), true);
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(await service.end(tripID), true);
  });
}
