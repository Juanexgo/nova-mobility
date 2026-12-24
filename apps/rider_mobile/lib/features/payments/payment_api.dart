import 'dart:math';
import 'package:dio/dio.dart';
import '../booking/booking_api.dart' show bookingError;

String paymentError(Object error) => error is DioException
    ? bookingError(error)
    : 'No se pudo completar la operación de pago. Vuelve a intentar.';

class TripPayment {
  const TripPayment({
    required this.id,
    required this.tripId,
    required this.method,
    required this.status,
    required this.amountMinor,
    required this.commissionMinor,
    required this.netMinor,
    required this.taxMinor,
  });
  final String id, tripId, method, status;
  final int amountMinor, commissionMinor, netMinor, taxMinor;
  bool get captured => status == 'CAPTURED';
  bool get refunded => status == 'REFUNDED';
  factory TripPayment.fromJson(Map<String, dynamic> json) => TripPayment(
    id: json['id'] as String,
    tripId: json['tripId'] as String,
    method: json['method'] as String? ?? 'cash',
    status: json['status'] as String,
    amountMinor: (json['amountMinor'] as num? ?? 0).round(),
    commissionMinor: (json['commissionMinor'] as num? ?? 0).round(),
    netMinor: (json['netMinor'] as num? ?? 0).round(),
    taxMinor: (json['taxMinor'] as num? ?? 0).round(),
  );
}

class BalanceMovement {
  const BalanceMovement({required this.reference, required this.kind, required this.at, required this.direction, required this.amountMinor});
  final String reference, kind, direction;
  final DateTime at;
  final int amountMinor;
  factory BalanceMovement.fromJson(Map<String, dynamic> json) => BalanceMovement(
    reference: json['reference'] as String? ?? '',
    kind: json['kind'] as String? ?? '',
    at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime.now(),
    direction: json['direction'] as String? ?? 'credit',
    amountMinor: (json['amountMinor'] as num? ?? 0).round(),
  );
}

class DriverBalance {
  const DriverBalance({required this.availableMinor, required this.pendingMinor, required this.movements, required this.payouts, required this.note});
  final int availableMinor, pendingMinor;
  final List<BalanceMovement> movements;
  final List<Map<String, dynamic>> payouts;
  final String note;
  factory DriverBalance.fromJson(Map<String, dynamic> json) => DriverBalance(
    availableMinor: (json['availableMinor'] as num? ?? 0).round(),
    pendingMinor: (json['pendingMinor'] as num? ?? 0).round(),
    movements: ((json['movements'] as List?) ?? const [])
        .map((m) => BalanceMovement.fromJson(Map<String, dynamic>.from(m as Map)))
        .toList(),
    payouts: ((json['payouts'] as List?) ?? const [])
        .map((p) => Map<String, dynamic>.from(p as Map))
        .toList(),
    note: json['note'] as String? ?? '',
  );
}

/// Client-generated idempotency key for a sandbox payout.
String payoutKey() {
  final random = Random.secure();
  return 'payout-${DateTime.now().microsecondsSinceEpoch}-${List.generate(12, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
}

abstract interface class PaymentGateway {
  Future<TripPayment> create(String tripId, String method);
  Future<List<TripPayment>> list();
  Future<TripPayment> capture(String id);
  Future<TripPayment> cancel(String id);
  Future<TripPayment> refund(String id);
  Future<DriverBalance> balance();
  Future<DriverBalance> payout(int amountMinor, String idempotencyKey);
}

class PaymentApi implements PaymentGateway {
  PaymentApi({required String sessionId, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: const String.fromEnvironment('API_BASE_URL', defaultValue: 'http://127.0.0.1:8788'),
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 15),
              headers: {'x-nova-session': sessionId},
            ),
          );
  final Dio _dio;
  @override
  Future<TripPayment> create(String tripId, String method) async => TripPayment.fromJson(
    (await _dio.post<Map<String, dynamic>>('/payments', data: {'tripId': tripId, 'method': method})).data!,
  );
  @override
  Future<List<TripPayment>> list() async => (((await _dio.get<Map<String, dynamic>>('/payments')).data!['payments'] as List))
      .map((p) => TripPayment.fromJson(Map<String, dynamic>.from(p as Map)))
      .toList();
  @override
  Future<TripPayment> capture(String id) async => TripPayment.fromJson(
    (await _dio.post<Map<String, dynamic>>('/payments/${Uri.encodeComponent(id)}/capture', data: {})).data!,
  );
  @override
  Future<TripPayment> cancel(String id) async => TripPayment.fromJson(
    (await _dio.post<Map<String, dynamic>>('/payments/${Uri.encodeComponent(id)}/cancel', data: {})).data!,
  );
  @override
  Future<TripPayment> refund(String id) async => TripPayment.fromJson(
    (await _dio.post<Map<String, dynamic>>('/payments/${Uri.encodeComponent(id)}/refund', data: {})).data!,
  );
  @override
  Future<DriverBalance> balance() async => DriverBalance.fromJson(
    (await _dio.get<Map<String, dynamic>>('/driver/balance')).data!,
  );
  @override
  Future<DriverBalance> payout(int amountMinor, String idempotencyKey) async => DriverBalance.fromJson(
    (await _dio.post<Map<String, dynamic>>('/driver/payouts', data: {'amountMinor': amountMinor, 'idempotencyKey': idempotencyKey})).data!,
  );
}
