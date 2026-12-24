import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:nova_rider/features/integrations/integration_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeGateway implements IntegrationGateway {
  bool fail = true;
  int healthCalls = 0, permissionCalls = 0;
  @override
  Future<IntegrationHealth> health() async {
    healthCalls++;
    if (fail) throw StateError('offline');
    return const IntegrationHealth(driverSandbox: true);
  }

  @override
  Future<LocationPermission> locationPermission() async {
    permissionCalls++;
    return LocationPermission.denied;
  }
}

void main() {
  test('health cannot claim a production server is local sandbox', () {
    expect(
      () => IntegrationHealth.fromJson({
        'status': 'ok',
        'environment': 'production',
        'realDispatch': true,
        'realPayments': true,
      }),
      throwsFormatException,
    );
    expect(
      IntegrationHealth.fromJson({
        'status': 'ok',
        'environment': 'local-sandbox',
        'realDispatch': false,
        'realPayments': false,
        'driverSandbox': true,
      }).driverSandbox,
      isTrue,
    );
  });
  test(
    'clearing places is isolated from other profiles and general settings',
    () async {
      String prefix(String id) =>
          'nova.places.${base64Url.encode(utf8.encode(id))}';
      SharedPreferences.setMockInitialValues({
        '${prefix('mine')}.recent': '[]',
        '${prefix('mine')}.favorites': '{}',
        '${prefix('other')}.recent': '["preserve"]',
        'nova.theme': 'dark',
        'nova.demo.profile': 'preserve',
      });
      await clearSessionPlaces('mine');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('${prefix('mine')}.recent'), isNull);
      expect(prefs.getString('${prefix('mine')}.favorites'), isNull);
      expect(prefs.getString('${prefix('other')}.recent'), '["preserve"]');
      expect(prefs.getString('nova.theme'), 'dark');
      expect(prefs.getString('nova.demo.profile'), 'preserve');
    },
  );
  testWidgets(
    'connection failure can be refreshed without requesting location',
    (tester) async {
      final gateway = FakeGateway();
      await tester.pumpWidget(
        MaterialApp(
          home: IntegrationStatusScreen(
            sessionId: 'test-session',
            gateway: gateway,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('No pudimos conectar'), findsOneWidget);
      expect(find.textContaining('Ubicación sin autorizar'), findsOneWidget);
      gateway.fail = false;
      await tester.tap(find.text('Revisar conexión'));
      await tester.pumpAndSettle();
      expect(find.textContaining('API local conectada'), findsOneWidget);
      expect(gateway.healthCalls, 2);
      expect(gateway.permissionCalls, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
