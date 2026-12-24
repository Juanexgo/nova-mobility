import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_rider/features/trips/driver_trips_panel.dart';
import 'package:nova_rider/features/trips/navigation_screen.dart';
import 'package:nova_rider/features/trips/realtime_client.dart';
import 'package:nova_rider/features/trips/trip_api.dart';
import 'package:nova_rider/features/trips/trip_screen.dart';

TripView tripView({
  String status = 'SEARCHING_DRIVER',
  String role = 'rider',
  String? pin = '4821',
  TripDriver? driver,
}) => TripView(
  id: 'trip-1',
  role: role,
  status: status,
  category: 'nova',
  originLabel: 'Centro de Mérida',
  destinationLabel: 'Zona norte',
  stops: const [],
  distanceMeters: 6000,
  durationSeconds: 900,
  amountMinor: 12345,
  pricingVersion: 'merida-local-sandbox-v1',
  pin: pin,
  driver: driver,
  commissionMinor: role == 'driver' ? 1852 : null,
  netMinor: role == 'driver' ? 10493 : null,
  events: [
    TripEvent(at: DateTime(2026, 12, 21, 12), status: 'SEARCHING_DRIVER', actor: 'system'),
  ],
);

final driver = TripDriver(
  firstName: 'Ana',
  vehicle: const {
    'make': 'NOVA',
    'model': 'Demo',
    'plate': 'DEMO123',
    'color': 'Plata',
    'seats': 4,
    'category': 'nova',
  },
);

DriverOffer offer() => DriverOffer(
  offerId: 'offer-1',
  expiresAt: DateTime.now().add(const Duration(seconds: 25)),
  attempt: 0,
  tripId: 'trip-1',
  originLabel: 'Centro de Mérida',
  destinationLabel: 'Zona norte',
  distanceMeters: 6000,
  durationSeconds: 900,
  fareMinor: 12345,
  pickupDistanceMeters: 1200,
  pickupEtaSeconds: 240,
  estimate: const {
    'commissionMinor': 1852,
    'fuelMinor': 700,
    'maintenanceMinor': 200,
    'fixedCostMinor': 300,
    'operatingProfitMinor': 9000,
    'profitPerKmMinor': 1500,
    'profitPerHourMinor': 5000,
  },
);

class FakeTripGateway implements TripGateway {
  TripView current = tripView();
  DriverTrips driverData = DriverTrips(offers: [offer()]);
  final List<String> calls = [];
  TripView? nextOnGet;
  @override
  Future<TripView> request({
    required String quoteId,
    required String originLabel,
    required String destinationLabel,
    List<String> stops = const [],
  }) async {
    calls.add('request');
    return current;
  }

  @override
  Future<TripView> get(String id) async {
    calls.add('get');
    if (nextOnGet != null) {
      current = nextOnGet!;
      nextOnGet = null;
    }
    return current;
  }

  @override
  Future<List<TripView>> list() async => [current];

  @override
  Future<DriverTrips> driverView() async {
    calls.add('driverView');
    return driverData;
  }

  @override
  Future<DriverTrips> driverDecision(String id, String decision) async {
    calls.add('decision:$decision');
    driverData = DriverTrips(
      offers: const [],
      activeTrip: tripView(status: 'DRIVER_ASSIGNED', role: 'driver', pin: null, driver: driver),
    );
    return driverData;
  }

  @override
  Future<DriverTrips> driverAction(String id, String action, {String? pin}) async {
    calls.add('action:$action:${pin ?? ''}');
    driverData = DriverTrips(
      offers: const [],
      activeTrip: tripView(status: action == 'verify' ? 'DRIVER_ARRIVED' : 'IN_PROGRESS', role: 'driver', pin: null, driver: driver),
    );
    return driverData;
  }

  @override
  Future<TripView> cancel(String id) async {
    calls.add('cancel');
    current = tripView(status: 'CANCELLED', pin: null);
    return current;
  }
}

Widget host(Widget child) => MaterialApp(
  theme: NovaTheme.dark,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

/// Tall surface so lazy lists build the controls under test without scrolling.
Future<void> pumpTall(WidgetTester tester, Widget widget) async {
  tester.view.physicalSize = const Size(1200, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(widget);
}

void main() {
  testWidgets('rider trip screen shows the server status, PIN and refreshes by polling', (tester) async {
    final api = FakeTripGateway();
    await pumpTall(
      tester,
      MaterialApp(
        theme: NovaTheme.dark,
        home: TripScreen(
          sessionId: 'session_1234567890abc',
          api: api,
          initial: api.current,
          poll: const Duration(seconds: 1),
        ),
      ),
    );
    expect(find.text('Buscando conductor de prueba'), findsOneWidget);
    expect(find.text('4821'), findsOneWidget);
    expect(find.text('Cancelar viaje de prueba'), findsOneWidget);

    api.nextOnGet = tripView(
      status: 'DRIVER_ASSIGNED',
      driver: driver,
      pin: '4821',
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Conductor asignado'), findsOneWidget);
    expect(find.textContaining('Ana · conductor de prueba'), findsOneWidget);
    expect(find.textContaining('DEMO123'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('rider trip screen cancels through the API and hides the cancel action', (tester) async {
    final api = FakeTripGateway();
    await pumpTall(
      tester,
      MaterialApp(
        theme: NovaTheme.dark,
        home: TripScreen(
          sessionId: 'session_1234567890abc',
          api: api,
          initial: api.current,
          poll: const Duration(hours: 1),
        ),
      ),
    );
    await tester.tap(find.text('Cancelar viaje de prueba'));
    await tester.pump();
    await tester.pump();
    expect(api.calls, contains('cancel'));
    expect(find.text('Viaje cancelado'), findsOneWidget);
    expect(find.text('Cancelar viaje de prueba'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('driver panel accepts an offer and verifies the passenger PIN', (tester) async {
    final api = FakeTripGateway();
    await tester.pumpWidget(
      host(
        DriverTripsPanel(
          sessionId: 'session_1234567890abc',
          api: api,
          poll: const Duration(hours: 1),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Aceptar prueba'), findsOneWidget);
    expect(find.textContaining('OFERTA SINTÉTICA'), findsOneWidget);
    await tester.tap(find.text('Aceptar prueba'));
    await tester.pump();
    await tester.pump();
    expect(api.calls, contains('decision:accept'));
    expect(find.textContaining('VIAJE ACTIVO'), findsOneWidget);

    api.driverData = DriverTrips(
      offers: const [],
      activeTrip: tripView(status: 'DRIVER_ARRIVED', role: 'driver', pin: null, driver: driver),
    );
    await tester.tap(find.byTooltip('Actualizar viajes'));
    await tester.pump();
    await tester.pump();
    expect(find.text('PIN del pasajero'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '4821');
    await tester.tap(find.text('Verificar pasajero'));
    await tester.pump();
    await tester.pump();
    expect(api.calls, contains('action:verify:4821'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('simulated navigation advances, detects deviation and recalculates', (tester) async {
    final route = [
      [-89.6237, 20.9674],
      [-89.61, 20.9674],
      [-89.61, 20.99],
    ];
    await pumpTall(
      tester,
      MaterialApp(
        theme: NovaTheme.dark,
        home: NavigationScreen(
          originLabel: 'Centro',
          destinationLabel: 'Norte',
          routeCoordinates: route,
          tick: const Duration(milliseconds: 500),
          speedMetersPerSecond: 25,
        ),
      ),
    );
    expect(find.textContaining('izquierda'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Quedan'), findsOneWidget);
    await tester.tap(find.text('Simular desvío'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Fuera de ruta'), findsOneWidget);
    await tester.tap(find.text('Recalcular ruta'));
    await tester.pump();
    expect(find.textContaining('Fuera de ruta'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('realtime client deduplicates sequenced events and ignores malformed frames', () async {
    final socket = FakeRealtimeSocket();
    final client = RealtimeClient(
      sessionId: 'session_1234567890abc',
      uri: Uri.parse('ws://127.0.0.1:8788/realtime'),
      connect: (_) => socket,
      reconnect: false,
      pingInterval: const Duration(hours: 1),
    );
    final events = <RealtimeEvent>[];
    final subscription = client.events.listen(events.add);
    client.connect();
    socket.emit(jsonEncode({'type': 'welcome', 'seq': 3}));
    socket.emit(jsonEncode({
      'type': 'event',
      'event': {
        'id': 'a',
        'seq': 5,
        'type': 'trip.offer',
        'at': '2026-12-21T12:00:00Z',
        'tripId': 'trip-1',
      },
    }));
    socket.emit(jsonEncode({
      'type': 'event',
      'event': {
        'id': 'a',
        'seq': 5,
        'type': 'trip.offer',
        'at': '2026-12-21T12:00:00Z',
        'tripId': 'trip-1',
      },
    }));
    socket.emit('no es json');
    await Future<void>.delayed(Duration.zero);
    expect(events.length, 1);
    expect(events.single.type, 'trip.offer');
    expect(events.single.tripId, 'trip-1');
    expect(socket.sent, isEmpty);
    await subscription.cancel();
    await client.dispose();
  });

  test('realtime client reconnects with exponential backoff after the socket closes', () async {
    final sockets = <FakeRealtimeSocket>[];
    final client = RealtimeClient(
      sessionId: 'session_1234567890abc',
      uri: Uri.parse('ws://127.0.0.1:8788/realtime'),
      connect: (_) {
        final socket = FakeRealtimeSocket();
        sockets.add(socket);
        return socket;
      },
      initialRetryDelay: const Duration(milliseconds: 10),
      pingInterval: const Duration(hours: 1),
    );
    client.connect();
    expect(sockets.length, 1);
    sockets.first.closeFromServer();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(sockets.length, greaterThanOrEqualTo(2));
    await client.dispose();
  });
}

class FakeRealtimeSocket implements RealtimeSocket {
  final _controller = StreamController<String>();
  final sent = <String>[];
  @override
  Stream<String> get messages => _controller.stream;
  @override
  void send(String data) => sent.add(data);
  @override
  Future<void> close() async {
    if (!_controller.isClosed) await _controller.close();
  }

  void emit(String data) {
    if (!_controller.isClosed) _controller.add(data);
  }

  void closeFromServer() {
    if (!_controller.isClosed) _controller.close();
  }
}
