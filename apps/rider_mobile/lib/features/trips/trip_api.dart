import 'package:dio/dio.dart';
import '../booking/booking_api.dart' show bookingError;

String tripMoney(num? minor) =>
    minor == null ? '—' : '\$${(minor / 100).toStringAsFixed(2)} MXN';

String tripStatusLabel(String status) => switch (status) {
  'SEARCHING_DRIVER' => 'Buscando conductor de prueba',
  'DRIVER_ASSIGNED' => 'Conductor asignado',
  'DRIVER_EN_ROUTE' => 'El conductor va por ti',
  'DRIVER_ARRIVED' => 'El conductor llegó',
  'PASSENGER_VERIFIED' => 'Pasajero verificado',
  'IN_PROGRESS' => 'Viaje en curso',
  'COMPLETED' => 'Viaje completado',
  'CANCELLED' => 'Viaje cancelado',
  'EXPIRED' => 'Búsqueda expirada',
  'FAILED' => 'Viaje con error',
  _ => status,
};

String tripError(Object error) => error is DioException
    ? bookingError(error)
    : 'No se pudo completar la operación del viaje. Vuelve a intentar.';

class TripDriver {
  const TripDriver({required this.firstName, required this.vehicle});
  final String firstName;
  final Map<String, dynamic> vehicle;
  factory TripDriver.fromJson(Map<String, dynamic> json) => TripDriver(
    firstName: json['firstName'] as String? ?? 'Conductor',
    vehicle: Map<String, dynamic>.from(json['vehicle'] as Map? ?? {}),
  );
}

class TripEvent {
  const TripEvent({required this.at, required this.status, required this.actor});
  final DateTime at;
  final String status, actor;
  factory TripEvent.fromJson(Map<String, dynamic> json) => TripEvent(
    at: DateTime.parse(json['at'] as String),
    status: json['status'] as String,
    actor: json['actor'] as String? ?? 'system',
  );
}

class TripView {
  const TripView({
    required this.id,
    required this.role,
    required this.status,
    required this.category,
    required this.originLabel,
    required this.destinationLabel,
    required this.stops,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.amountMinor,
    required this.pricingVersion,
    required this.events,
    this.pin,
    this.driver,
    this.commissionMinor,
    this.netMinor,
    this.routeCoordinates = const [],
  });
  final String id, role, status, category, originLabel, destinationLabel;
  final List<String> stops;
  final int distanceMeters, durationSeconds, amountMinor;
  final String pricingVersion;
  final List<TripEvent> events;
  final String? pin;
  final TripDriver? driver;
  final int? commissionMinor, netMinor;
  final List<List<double>> routeCoordinates;

  bool get active => const {
    'SEARCHING_DRIVER',
    'DRIVER_ASSIGNED',
    'DRIVER_EN_ROUTE',
    'DRIVER_ARRIVED',
    'PASSENGER_VERIFIED',
    'IN_PROGRESS',
  }.contains(status);
  bool get cancellable => const {
    'SEARCHING_DRIVER',
    'DRIVER_ASSIGNED',
    'DRIVER_EN_ROUTE',
    'DRIVER_ARRIVED',
  }.contains(status);

  factory TripView.fromJson(Map<String, dynamic> json) {
    final route = Map<String, dynamic>.from(json['route'] as Map? ?? {});
    final fare = Map<String, dynamic>.from(json['fare'] as Map? ?? {});
    return TripView(
      id: json['id'] as String,
      role: json['role'] as String? ?? 'rider',
      status: json['status'] as String,
      category: json['category'] as String? ?? 'nova',
      originLabel: json['originLabel'] as String? ?? '',
      destinationLabel: json['destinationLabel'] as String? ?? '',
      stops: ((json['stops'] as List?) ?? const []).map((v) => v.toString()).toList(),
      distanceMeters: (route['distanceMeters'] as num? ?? 0).round(),
      durationSeconds: (route['durationSeconds'] as num? ?? 0).round(),
      amountMinor: (fare['amountMinor'] as num? ?? 0).round(),
      pricingVersion: fare['pricingVersion'] as String? ?? '',
      pin: json['pin'] as String?,
      driver: json['driver'] == null
          ? null
          : TripDriver.fromJson(Map<String, dynamic>.from(json['driver'] as Map)),
      commissionMinor: (fare['commissionMinor'] as num?)?.round(),
      netMinor: (fare['netMinor'] as num?)?.round(),
      routeCoordinates: ((route['coordinates'] as List?) ?? const [])
          .map((p) => (p as List).map((n) => (n as num).toDouble()).toList())
          .toList(),
      events: ((json['events'] as List?) ?? const [])
          .map((e) => TripEvent.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

class DriverOffer {
  const DriverOffer({
    required this.offerId,
    required this.expiresAt,
    required this.attempt,
    required this.tripId,
    required this.originLabel,
    required this.destinationLabel,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.fareMinor,
    required this.estimate,
    this.pickupDistanceMeters,
    this.pickupEtaSeconds,
  });
  final String offerId, tripId, originLabel, destinationLabel;
  final DateTime expiresAt;
  final int attempt, distanceMeters, durationSeconds, fareMinor;
  final Map<String, dynamic> estimate;
  final int? pickupDistanceMeters, pickupEtaSeconds;
  factory DriverOffer.fromJson(Map<String, dynamic> json) {
    final trip = Map<String, dynamic>.from(json['trip'] as Map);
    return DriverOffer(
      offerId: json['offerId'] as String,
      expiresAt: DateTime.parse(json['expiresAt'] as String),
      attempt: (json['attempt'] as num? ?? 0).round(),
      tripId: trip['id'] as String,
      originLabel: trip['originLabel'] as String? ?? '',
      destinationLabel: trip['destinationLabel'] as String? ?? '',
      distanceMeters: (trip['distanceMeters'] as num? ?? 0).round(),
      durationSeconds: (trip['durationSeconds'] as num? ?? 0).round(),
      fareMinor: (trip['fareMinor'] as num? ?? 0).round(),
      pickupDistanceMeters: (trip['pickupDistanceMeters'] as num?)?.round(),
      pickupEtaSeconds: (trip['pickupEtaSeconds'] as num?)?.round(),
      estimate: Map<String, dynamic>.from(trip['estimate'] as Map? ?? {}),
    );
  }
}

class DriverTrips {
  const DriverTrips({required this.offers, this.activeTrip});
  final List<DriverOffer> offers;
  final TripView? activeTrip;
  factory DriverTrips.fromJson(Map<String, dynamic> json) => DriverTrips(
    offers: ((json['offers'] as List?) ?? const [])
        .map((o) => DriverOffer.fromJson(Map<String, dynamic>.from(o as Map)))
        .toList(),
    activeTrip: json['activeTrip'] == null
        ? null
        : TripView.fromJson(Map<String, dynamic>.from(json['activeTrip'] as Map)),
  );
}

abstract interface class TripGateway {
  Future<TripView> request({
    required String quoteId,
    required String originLabel,
    required String destinationLabel,
    List<String> stops = const [],
  });
  Future<TripView> get(String id);
  Future<List<TripView>> list();
  Future<DriverTrips> driverView();
  Future<DriverTrips> driverDecision(String id, String decision);
  Future<DriverTrips> driverAction(String id, String action, {String? pin});
  Future<TripView> cancel(String id);
}

class TripApi implements TripGateway {
  TripApi({required String sessionId, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: const String.fromEnvironment(
                'API_BASE_URL',
                defaultValue: 'http://127.0.0.1:8788',
              ),
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 15),
              headers: {'x-nova-session': sessionId},
            ),
          );
  final Dio _dio;

  @override
  Future<TripView> request({
    required String quoteId,
    required String originLabel,
    required String destinationLabel,
    List<String> stops = const [],
  }) async => TripView.fromJson(
    (await _dio.post<Map<String, dynamic>>(
      '/trips',
      data: {
        'quoteId': quoteId,
        'originLabel': originLabel,
        'destinationLabel': destinationLabel,
        'stops': stops,
      },
    )).data!,
  );
  @override
  Future<TripView> get(String id) async => TripView.fromJson(
    (await _dio.get<Map<String, dynamic>>(
      '/trips/${Uri.encodeComponent(id)}',
    )).data!,
  );
  @override
  Future<List<TripView>> list() async =>
      (((await _dio.get<Map<String, dynamic>>('/trips')).data!['trips'] as List))
          .map((j) => TripView.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
  @override
  Future<DriverTrips> driverView() async => DriverTrips.fromJson(
    (await _dio.get<Map<String, dynamic>>('/trips/driver')).data!,
  );
  @override
  Future<DriverTrips> driverDecision(String id, String decision) async =>
      DriverTrips.fromJson(
        (await _dio.post<Map<String, dynamic>>(
          '/trips/${Uri.encodeComponent(id)}/driver-decision',
          data: {'decision': decision},
        )).data!,
      );
  @override
  Future<DriverTrips> driverAction(
    String id,
    String action, {
    String? pin,
  }) async => DriverTrips.fromJson(
    (await _dio.post<Map<String, dynamic>>(
      '/trips/${Uri.encodeComponent(id)}/driver-state',
      data: {'action': action, 'pin': ?pin},
    )).data!,
  );
  @override
  Future<TripView> cancel(String id) async => TripView.fromJson(
    (await _dio.post<Map<String, dynamic>>(
      '/trips/${Uri.encodeComponent(id)}/cancel',
      data: {},
    )).data!,
  );
}
