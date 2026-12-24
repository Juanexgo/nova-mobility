import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_map_engine/nova_map_engine.dart';
import 'package:nova_rider/features/home/home_screen.dart';

/// On-device smoke check for the native Mapbox Standard home map.
/// Run with: `flutter test integration_test/mapbox_ios_test.dart -d <device>`
/// and `--dart-define=MAPBOX_ACCESS_TOKEN=pk...`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Mapbox Standard home map renders on iOS with a public token', (
    tester,
  ) async {
    expect(
      NovaMap.available,
      isTrue,
      reason: 'MAPBOX_ACCESS_TOKEN (pk.) is required for the native map',
    );
    expect(NovaMap.token, startsWith('pk.'));
    MapboxOptions.setAccessToken(NovaMap.token);

    await tester.pumpWidget(
      MaterialApp(
        theme: NovaTheme.dark,
        home: HomeScreen(name: 'Ana', onLogout: () {}, onTheme: () {}),
      ),
    );
    await tester.pump();

    // Native Mapbox initialization plus network tile loading.
    await Future<void>.delayed(const Duration(seconds: 18));
    await tester.pump();

    expect(find.byType(MapWidget), findsOneWidget);
    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(find.text('Mapbox Standard · token público configurado'), findsOneWidget);
    expect(find.textContaining('No se pudo cargar el mapa'), findsNothing);
    expect(find.text('Mapa no configurado para esta plataforma.'), findsNothing);

    // Keep the rendered map visible briefly for host-side screenshot capture.
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      await tester.pump();
      expect(find.textContaining('No se pudo cargar el mapa'), findsNothing);
    }
  });
}
