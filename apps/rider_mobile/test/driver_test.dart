import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_rider/features/driver/driver.dart';

class FakeDriverApi implements DriverGateway {
  FakeDriverApi({DateTime? now}) : clock = now ?? DateTime.now();
  DateTime clock;
  final List<String> calls = [];
  bool fail = false;
  Completer<void>? gate, heartbeatGate;
  DriverJson state = {
    'profile': null,
    'vehicle': null,
    'documents': [],
    'verification': {'status': 'DRAFT', 'reason': null},
    'availability': {'online': false, 'expiresAt': null},
    'eligibility': {
      'eligible': false,
      'reasons': ['Completa tu perfil de prueba.'],
    },
    'preferences': {
      'fuelKmPerLiter': 12,
      'fuelPriceMinorPerLiter': 2400,
      'maintenanceMinorPerKm': 100,
      'fixedCostMinorPerHour': 3000,
      'commissionBasisPoints': 1500,
      'taxBasisPoints': 0,
      'goalMinorDaily': 80000,
    },
    'requests': [],
  };
  DriverJson finance = {
    'period': 'day',
    'currency': 'MXN',
    'synthetic': false,
    'tripCount': 0,
    'grossMinor': 0,
    'commissionMinor': 0,
    'netMinor': 0,
    'fuelMinor': 0,
    'maintenanceMinor': 0,
    'fixedCostMinor': 0,
    'taxMinor': 0,
    'operatingProfitMinor': 0,
    'passengerKm': 0,
    'emptyKm': 0,
    'onlineMinutes': 0,
    'effectiveMinutes': 0,
    'profitPerKmMinor': 0,
    'profitPerHourMinor': 0,
    'records': [],
  };
  DriverJson copy(DriverJson v) =>
      Map<String, dynamic>.from(jsonDecode(jsonEncode(v)) as Map);
  @override
  Future<DriverJson> snapshot() async {
    if (fail) {
      throw DioException(requestOptions: RequestOptions(path: '/driver'));
    }
    return copy(state);
  }

  @override
  Future<List<DriverJson>> requests() async =>
      (state['requests'] as List).map((r) => copy(r as DriverJson)).toList();
  @override
  Future<DriverJson> earnings(String period) async => {
    ...copy(finance),
    'period': period,
  };
  @override
  Future<DriverJson> mutate(String path, [DriverJson body = const {}]) async {
    calls.add(path);
    if (gate != null) await gate!.future;
    if (fail) {
      throw DioException(requestOptions: RequestOptions(path: '/driver/$path'));
    }
    if (path == 'profile') {
      state['profile'] = body;
    }
    if (path == 'vehicle') {
      state['vehicle'] = body;
    }
    if (path == 'documents/demo') {
      state['documents'] = [
        for (final name in [
          'Licencia de ejemplo',
          'Seguro de ejemplo',
          'Registro de ejemplo',
        ])
          {
            'id': name,
            'name': name,
            'synthetic': true,
            'expiresAt': clock.add(const Duration(days: 30)).toIso8601String(),
          },
      ];
    }
    if (path == 'verification/submit') {
      state['verification'] = {'status': 'SUBMITTED'};
    }
    if (path == 'verification/demo-review') {
      final approve = body['decision'] == 'approve';
      state['verification'] = {
        'status': approve ? 'DEMO_APPROVED' : 'DEMO_REJECTED',
      };
      state['eligibility'] = {
        'eligible': approve,
        'reasons': approve ? [] : ['Revisión demo rechazada.'],
      };
    }
    if (path == 'availability') {
      state['availability'] = {
        'online': body['online'],
        'expiresAt': body['online'] == true
            ? clock.add(const Duration(seconds: 60)).toIso8601String()
            : null,
      };
    }
    if (path == 'heartbeat') {
      final previous = copy(state);
      if (heartbeatGate != null) {
        await heartbeatGate!.future;
        return previous;
      }
      state['availability'] = {
        'online': true,
        'expiresAt': clock.add(const Duration(seconds: 60)).toIso8601String(),
      };
    }
    if (path == 'preferences') {
      state['preferences'] = {...state['preferences'] as Map, ...body};
    }
    if (path == 'requests/demo') {
      state['requests'] = [
        {
          'id': 'offer-demo',
          'status': 'PENDING',
          'expiresAt': clock.add(const Duration(seconds: 60)).toIso8601String(),
          'offeredMinor': 15000,
          'pickupLabel': 'Recogida de ejemplo',
          'destinationLabel': 'Destino de ejemplo',
          'pickupDistanceMeters': 1200,
          'pickupDurationSeconds': 240,
          'tripDistanceMeters': 5500,
          'tripDurationSeconds': 900,
          'category': 'nova',
          'costEstimate': {
            'commissionMinor': 2250,
            'netMinor': 12750,
            'fuelMinor': 1340,
            'maintenanceMinor': 670,
            'fixedCostMinor': 950,
            'taxMinor': 0,
            'operatingProfitMinor': 9790,
            'profitPerKmMinor': 1461,
            'profitPerHourMinor': 30916,
          },
        },
      ];
    }
    if (path.endsWith('/decision')) {
      (state['requests'] as List).first['status'] = body['decision'] == 'accept'
          ? 'ACCEPTED_DEMO'
          : 'REJECTED_DEMO';
    }
    if (path == 'earnings/demo') {
      finance = {
        ...finance,
        'synthetic': true,
        'tripCount': 3,
        'grossMinor': 100000,
        'commissionMinor': 15000,
        'netMinor': 85000,
        'fuelMinor': 8000,
        'maintenanceMinor': 5000,
        'fixedCostMinor': 2500,
        'operatingProfitMinor': 69500,
        'passengerKm': 40,
        'emptyKm': 10,
        'onlineMinutes': 120,
        'effectiveMinutes': 90,
      };
    }
    if (path == 'earnings/reset-demo') {
      finance = {
        ...finance,
        'synthetic': false,
        'grossMinor': 0,
        'operatingProfitMinor': 0,
        'tripCount': 0,
      };
    }
    return copy(state);
  }
}

void main() {
  test(
    'driver operations block duplicates and recover after transport failure',
    () async {
      final api = FakeDriverApi();
      final state = DriverController(api);
      addTearDown(state.dispose);
      await state.load();
      api.gate = Completer<void>();
      final first = state.change('profile', {'firstName': 'Ana'});
      expect(state.busy, isTrue);
      expect(await state.change('vehicle', {}), isFalse);
      api.gate!.complete();
      expect(await first, isTrue);
      expect(api.calls, ['profile']);
      api.fail = true;
      expect(await state.change('documents/demo'), isFalse);
      expect(state.busy, isFalse);
      expect(state.error, isNotNull);
      api.fail = false;
      await state.load();
      expect(state.error, isNull);
    },
  );
  test(
    'availability expires locally and stale heartbeat cannot revive manual offline',
    () async {
      var now = DateTime(2026, 12, 16, 12);
      final api = FakeDriverApi(now: now);
      api.state['eligibility'] = {'eligible': true, 'reasons': []};
      final state = DriverController(api, now: () => now);
      addTearDown(state.dispose);
      await state.load();
      await state.change('availability', {'online': true});
      expect(state.online, isTrue);
      api.heartbeatGate = Completer<void>();
      final refresh = state.heartbeat();
      await state.change('availability', {'online': false});
      api.heartbeatGate!.complete();
      await refresh;
      expect(state.online, isFalse);
      api.heartbeatGate = null;
      await state.change('availability', {'online': true});
      now = now.add(const Duration(seconds: 61));
      expect(state.online, isFalse);
      final before = api.calls.length;
      await state.heartbeat();
      expect(api.calls.length, before);
    },
  );
  Future<void> page(
    WidgetTester tester,
    FakeDriverApi api, {
    double width = 1100,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: NovaTheme.light,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: DriverScreen(
            sessionId: 'driver-test-session-local',
            riderName: 'Ana',
            api: api,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label).first;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'driver dossier connects registration review availability offers and estimates',
    (tester) async {
      final api = FakeDriverApi();
      await page(tester, api);
      final onlineButton = find.widgetWithText(
        FilledButton,
        'Conectarme en prueba',
      );
      expect(tester.widget<FilledButton>(onlineButton).onPressed, isNull);
      await tap(tester, 'Expediente');
      await tap(tester, 'Crear perfil de conductor');
      await tap(tester, 'Guardar');
      expect(api.state['profile']['firstName'], 'Ana');
      await tap(tester, 'Registrar vehículo');
      await tap(tester, 'Guardar');
      expect(api.state['vehicle']['plate'], 'DEMO123');
      await tap(tester, 'Cargar documentos de ejemplo');
      await tap(tester, 'Enviar expediente de prueba');
      await tap(tester, 'Aprobar revisión demo');
      expect(api.state['eligibility']['eligible'], isTrue);
      await tap(tester, 'Inicio');
      await tap(tester, 'Conectarme en prueba');
      expect(api.state['availability']['online'], isTrue);
      await tap(tester, 'Solicitudes');
      await tap(tester, 'Generar solicitud de prueba');
      await tap(tester, 'Aceptar prueba');
      expect(find.text('Aceptada en prueba'), findsOneWidget);
      await tap(tester, 'Ganancias');
      await tap(tester, 'Cargar escenario financiero demo');
      expect(
        find.textContaining('ESCENARIO FINANCIERO SINTÉTICO'),
        findsOneWidget,
      );
      expect(api.finance['grossMinor'], 100000);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('driver layout supports narrow screen and doubled text', (
    tester,
  ) async {
    final api = FakeDriverApi();
    await page(tester, api, width: 360, scale: 2);
    await tap(tester, 'Ganancias');
    await tap(tester, 'Cargar escenario financiero demo');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
