import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_rider/features/booking/booking.dart';

const origin = BookingPlace(
  id: 'o',
  name: 'Centro demo',
  address: 'Punto sintético',
  latitude: 20.9674,
  longitude: -89.6237,
  source: 'manual',
);
const destination = BookingPlace(
  id: 'd',
  name: 'Norte demo',
  address: 'Punto sintético',
  latitude: 21.016,
  longitude: -89.612,
  source: 'manual',
);
const route = BookingRoute(
  id: 'r',
  distanceMeters: 6000,
  durationSeconds: 900,
  coordinates: [
    [-89.6237, 20.9674],
    [-89.612, 21.016],
  ],
  source: 'manual',
  synthetic: true,
);

class Memory implements PlaceMemory {
  final List<BookingPlace> values = [];
  final Map<String, BookingPlace> saved = {};
  @override
  Future<List<BookingPlace>> recent() async => values;
  @override
  Future<Map<String, BookingPlace>> favorites() async => saved;
  @override
  Future<void> remember(BookingPlace p) async {
    values.insert(0, p);
  }

  @override
  Future<void> favorite(String key, BookingPlace p) async {
    saved[key] = p;
  }
}

class FakeApi implements BookingGateway {
  DateTime time = DateTime(2026, 12, 16, 12);
  int confirms = 0;
  bool failNext = false;
  final List<String> keys = [];
  final List<String?> submittedNotes = [];
  Completer<LocalBooking>? delay;
  List<BookingPlace> requestedStops = [];
  Future<List<BookingPlace>> Function(String)? searchFn;
  BookingQuote quoteValue(String category) => BookingQuote(
    id: 'q-$category',
    routeId: 'r',
    category: category,
    currency: 'MXN',
    amountMinor: 12345,
    breakdown: const {
      'baseMinor': 3000,
      'distanceMinor': 6000,
      'timeMinor': 1642,
      'taxMinor': 1703,
    },
    expiresAt: time.add(const Duration(minutes: 2)),
    mode: 'demo',
  );
  LocalBooking booked() => LocalBooking(
    id: 'booking-1',
    status: 'CONFIRMED_SANDBOX',
    quote: quoteValue('nova'),
    originLabel: origin.name,
    destinationLabel: destination.name,
    createdAt: time,
  );
  @override
  Future<List<BookingPlace>> search(String query, {required bool demo}) async =>
      searchFn == null ? [destination] : searchFn!(query);
  @override
  Future<List<BookingRoute>> routes(
    BookingPlace a,
    BookingPlace b, {
    required bool demo,
    List<BookingPlace> stops = const [],
  }) async {
    requestedStops = stops;
    return [route];
  }

  @override
  Future<BookingQuote> quote(String id, String category) async =>
      quoteValue(category);
  @override
  Future<LocalBooking> confirm({
    required BookingQuote quote,
    required String idempotencyKey,
    required String originLabel,
    required String destinationLabel,
    DateTime? scheduledAt,
    String? entranceNote,
    String? preferences,
    List<String> stopLabels = const [],
    String paymentMethod = 'cash',
  }) async {
    confirms++;
    keys.add(idempotencyKey);
    submittedNotes.add(entranceNote);
    if (failNext) {
      failNext = false;
      throw Exception('offline');
    }
    return delay == null ? booked() : delay!.future;
  }

  @override
  Future<List<LocalBooking>> bookings() async => [booked()];
  @override
  Future<LocalBooking> cancel(String id) async => LocalBooking(
    id: id,
    status: 'CANCELLED_SANDBOX',
    quote: quoteValue('nova'),
    originLabel: origin.name,
    destinationLabel: destination.name,
    createdAt: time,
  );
}

void main() {
  late FakeApi api;
  late BookingController controller;
  setUp(() {
    api = FakeApi();
    controller = BookingController(
      api: api,
      memory: Memory(),
      now: () => api.time,
    );
  });
  tearDown(() => controller.dispose());
  Future<void> ready() async {
    controller.setDemo(true);
    controller.choose(origin, pickup: true);
    controller.choose(destination);
    await controller.preview();
  }

  test('stale autocomplete never replaces newer query', () async {
    final slow = Completer<List<BookingPlace>>();
    api.searchFn = (q) =>
        q == 'old' ? slow.future : Future.value([destination]);
    final first = controller.search('old');
    await controller.search('new');
    slow.complete([origin]);
    await first;
    expect(controller.results.single.id, 'd');
    expect(controller.searching, false);
  });
  test(
    'route includes stops and quotes are server supplied, expiry blocks booking',
    () async {
      controller.choose(origin, pickup: true);
      controller.choose(destination);
      controller.choose(origin, stop: true);
      await controller.preview();
      expect(api.requestedStops.length, 1);
      expect(controller.quotes.length, 3);
      expect(controller.quote!.amountMinor, 12345);
      api.time = api.time.add(const Duration(minutes: 3));
      await controller.confirm();
      expect(api.confirms, 0);
      expect(controller.error, contains('venció'));
      await controller.refreshQuotes();
      expect(controller.canConfirm, true);
    },
  );
  test(
    'double confirmation is blocked and transport retry preserves idempotency key',
    () async {
      await ready();
      api.failNext = true;
      await controller.confirm(entranceNote: 'Puerta original');
      expect(controller.booking, isNull);
      api.delay = Completer<LocalBooking>();
      final retry = controller.confirm(
        entranceNote: 'Nueva puerta que no debe alterar el reintento',
      );
      await controller.confirm();
      expect(api.confirms, 2);
      expect(api.keys[0], api.keys[1]);
      expect(api.submittedNotes, ['Puerta original', 'Puerta original']);
      api.delay!.complete(api.booked());
      await retry;
      expect(controller.step, BookingStep.confirmed);
      await controller.confirm();
      expect(api.confirms, 2);
    },
  );
  test('switching data mode invalidates prior route and locations', () async {
    await ready();
    controller.setDemo(true);
    expect(controller.route, isNull);
    expect(controller.quotes, isEmpty);
    expect(controller.origin, isNull);
    expect(controller.destination, isNull);
    expect(controller.step, BookingStep.search);
  });
  test('invalid schedule cannot create reservation', () async {
    await ready();
    controller.scheduledAt = api.time.add(const Duration(minutes: 2));
    await controller.confirm();
    expect(api.confirms, 0);
    expect(controller.error, contains('5 minutos'));
  });

  test(
    'favorites and recents survive memory store recreation and are session scoped',
    () async {
      SharedPreferences.setMockInitialValues({});
      final first = SavedPlaces('session-a');
      await first.remember(destination);
      await first.favorite('Casa', destination);
      final restored = SavedPlaces('session-a');
      expect((await restored.recent()).single.id, destination.id);
      expect((await restored.favorites())['Casa']!.name, destination.name);
      expect(await SavedPlaces('session-b').recent(), isEmpty);
      expect(await SavedPlaces('session-b').favorites(), isEmpty);
    },
  );
  test('demo saved place cannot enter live routing silently', () {
    controller.choose(
      const BookingPlace(
        id: 'demo-o',
        name: 'Punto demo',
        address: 'Sintético',
        latitude: 20.96,
        longitude: -89.62,
        source: 'NOVA synthetic fixture',
      ),
    );
    expect(controller.destination, isNull);
    expect(controller.error, contains('recorrido de prueba'));
  });
  testWidgets('booking preview fits narrow viewport with doubled text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final live = FakeApi()..time = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        theme: NovaTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: BookingScreen(
          sessionId: 'large-text',
          riderName: 'Ana',
          pickupLatitude: origin.latitude,
          pickupLongitude: origin.longitude,
          api: live,
          memory: Memory(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final input = find.widgetWithText(TextField, 'Buscar destino');
    await tester.ensureVisible(input);
    await tester.enterText(input, 'Norte');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(destination.name));
    await tester.tap(find.text(destination.name));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ver ruta y precio'));
    await tester.tap(find.text('Ver ruta y precio'));
    await tester.pumpAndSettle();
    expect(find.text('NOVA Go'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'localhost journey connects destination route quote and local confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final live = FakeApi()..time = DateTime.now();
      await tester.pumpWidget(
        MaterialApp(
          theme: NovaTheme.light,
          home: BookingScreen(
            sessionId: 'test',
            riderName: 'Ana',
            pickupLatitude: origin.latitude,
            pickupLongitude: origin.longitude,
            api: live,
            memory: Memory(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Buscar destino'),
        'Norte',
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      await tester.tap(find.text(destination.name));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ver ruta y precio'));
      await tester.tap(find.text('Ver ruta y precio'));
      await tester.pumpAndSettle();
      expect(find.text('NOVA Go'), findsOneWidget);
      expect(find.text('NOVA Comfort'), findsOneWidget);
      await tester.ensureVisible(find.text('Confirmar reserva de prueba'));
      await tester.tap(find.text('Confirmar reserva de prueba'));
      await tester.pumpAndSettle();
      expect(find.text('Reserva local guardada.'), findsOneWidget);
      expect(live.confirms, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
