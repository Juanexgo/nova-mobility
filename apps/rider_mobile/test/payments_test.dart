import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_rider/features/payments/driver_balance_panel.dart';
import 'package:nova_rider/features/payments/payment_api.dart';
import 'package:nova_rider/features/trips/trip_api.dart';
import 'package:nova_rider/features/trips/trip_screen.dart';

TripPayment payment(String status) => TripPayment(
  id: 'pay-1',
  tripId: 'trip-1',
  method: 'test_card',
  status: status,
  amountMinor: 12345,
  commissionMinor: 1852,
  netMinor: 10493,
  taxMinor: 1975,
);

class FakePaymentGateway implements PaymentGateway {
  final List<String> calls = [];
  DriverBalance balanceData = DriverBalance(
    availableMinor: 15000,
    pendingMinor: 0,
    movements: [
      BalanceMovement(
        reference: 'payment:pay-1:capture',
        kind: 'trip_payment',
        at: DateTime(2026, 12, 21, 12),
        direction: 'credit',
        amountMinor: 15000,
      ),
    ],
    payouts: const [],
    note: 'Saldo de sandbox; sin transferencia real.',
  );

  @override
  Future<TripPayment> create(String tripId, String method) async {
    calls.add('create:$method');
    return payment('AUTHORIZED');
  }

  @override
  Future<List<TripPayment>> list() async => [];

  @override
  Future<TripPayment> capture(String id) async {
    calls.add('capture');
    return payment('CAPTURED');
  }

  @override
  Future<TripPayment> cancel(String id) async => payment('CANCELLED');

  @override
  Future<TripPayment> refund(String id) async {
    calls.add('refund');
    return payment('REFUNDED');
  }

  @override
  Future<DriverBalance> balance() async => balanceData;

  @override
  Future<DriverBalance> payout(int amountMinor, String idempotencyKey) async {
    calls.add('payout:$amountMinor');
    balanceData = DriverBalance(
      availableMinor: 0,
      pendingMinor: 0,
      movements: balanceData.movements,
      payouts: [
        {'amountMinor': amountMinor, 'status': 'PAID_SANDBOX'},
      ],
      note: balanceData.note,
    );
    return balanceData;
  }
}

TripView completedTrip() => TripView(
  id: 'trip-1',
  role: 'rider',
  status: 'COMPLETED',
  category: 'nova',
  originLabel: 'Centro de Mérida',
  destinationLabel: 'Zona norte',
  stops: const [],
  distanceMeters: 6000,
  durationSeconds: 900,
  amountMinor: 12345,
  pricingVersion: 'merida-local-sandbox-v1',
  events: const [],
  pin: '4821',
);

Future<void> pumpTall(WidgetTester tester, Widget widget) async {
  tester.view.physicalSize = const Size(1200, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(widget);
}

void main() {
  testWidgets('completed trip offers sandbox payment, captures it and allows a sandbox refund', (tester) async {
    final gateway = FakePaymentGateway();
    await pumpTall(
      tester,
      MaterialApp(
        theme: NovaTheme.dark,
        home: TripScreen(
          sessionId: 'session_1234567890abc',
          api: _NoopTrips(completedTrip()),
          initial: completedTrip(),
          payments: gateway,
          poll: const Duration(hours: 1),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Pago de prueba'), findsOneWidget);
    expect(find.text('Pagar con tarjeta de prueba'), findsOneWidget);
    await tester.tap(find.text('Pagar con tarjeta de prueba'));
    await tester.pump();
    await tester.pump();
    expect(gateway.calls, ['create:test_card', 'capture']);
    expect(find.text('Pago capturado en sandbox.'), findsOneWidget);
    await tester.tap(find.text('Reembolsar (sandbox)'));
    await tester.pump();
    await tester.pump();
    expect(gateway.calls.last, 'refund');
    expect(find.text('Pago reembolsado en sandbox.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('driver balance shows available sandbox balance and pays out locally', (tester) async {
    final gateway = FakePaymentGateway();
    await pumpTall(
      tester,
      MaterialApp(
        theme: NovaTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(
            child: DriverBalancePanel(
              sessionId: 'session_1234567890abc',
              api: gateway,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('\$150.00 MXN'), findsOneWidget);
    expect(find.textContaining('trip_payment'), findsOneWidget);
    await tester.tap(find.textContaining('Liquidar \$150.00 MXN'));
    await tester.pump();
    await tester.pump();
    expect(gateway.calls, ['payout:15000']);
    expect(find.text('\$0.00 MXN'), findsOneWidget);
    expect(find.textContaining('PAID_SANDBOX'), findsOneWidget);
  });
}

class _NoopTrips implements TripGateway {
  _NoopTrips(this.trip);
  TripView trip;
  @override
  Future<TripView> get(String id) async => trip;
  @override
  Future<List<TripView>> list() async => [trip];
  @override
  Future<TripView> request({
    required String quoteId,
    required String originLabel,
    required String destinationLabel,
    List<String> stops = const [],
  }) async => trip;
  @override
  Future<DriverTrips> driverView() async => const DriverTrips(offers: []);
  @override
  Future<DriverTrips> driverDecision(String id, String decision) async => const DriverTrips(offers: []);
  @override
  Future<DriverTrips> driverAction(String id, String action, {String? pin}) async => const DriverTrips(offers: []);
  @override
  Future<TripView> cancel(String id) async => trip;
}
