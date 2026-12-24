import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_rider/features/home/home_screen.dart';

void main() {
  Future<void> home(WidgetTester tester, {bool requestLocation = false}) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: NovaTheme.light,
        home: HomeScreen(
          name: 'Ana',
          requestLocation: requestLocation,
          onLogout: () {},
          onTheme: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'denying location keeps manual pickup available and never reads GPS',
    (tester) async {
      final methods = <String>[];
      const channel = MethodChannel('flutter.baseflow.com/geolocator');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        methods.add(call.method);
        if (call.method == 'checkPermission' ||
            call.method == 'requestPermission') {
          return 0;
        }
        throw PlatformException(code: 'unexpected', message: call.method);
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await home(tester, requestLocation: true);
      expect(methods, ['checkPermission', 'requestPermission']);
      expect(find.textContaining('Ubicación no autorizada'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(210, 640), const Offset(0, -350));
      await tester.pumpAndSettle();
      final manual = find.text('Seleccionar punto de recogida');
      await tester.ensureVisible(manual);
      await tester.tap(manual);
      await tester.pumpAndSettle();
      expect(find.text('Punto de recogida manual'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), '20.9674');
      await tester.enterText(find.byType(TextField).at(1), '-89.6237');
      await tester.tap(find.text('Usar punto'));
      await tester.pumpAndSettle();
      expect(find.text('Punto manual seleccionado'), findsOneWidget);
      expect(methods, isNot(contains('getCurrentPosition')));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'exploring map hides navigation and restore control brings it back',
    (tester) async {
      await home(tester);
      expect(find.text('Viajar'), findsOneWidget);
      await tester.dragFrom(const Offset(90, 420), const Offset(80, 20));
      await tester.pumpAndSettle();
      expect(find.text('Viajar'), findsNothing);
      await tester.tap(find.byTooltip('Restaurar panel'));
      await tester.pumpAndSettle();
      expect(find.text('Viajar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('perspective control exposes one accessible name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await home(tester);
    final node = tester.getSemantics(find.byTooltip('Cambiar a 2D'));
    expect(node.tooltip, 'Cambiar a 2D');
    expect(node.label, isEmpty);
    handle.dispose();
  });

  testWidgets('expanding ride sheet hides navigation', (tester) async {
    await home(tester);
    expect(find.text('Viajar'), findsOneWidget);
    await tester.dragFrom(const Offset(210, 640), const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.text('Viajar'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
