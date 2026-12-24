import 'dart:convert';
import 'package:dio/dio.dart';

class BookingPlace {
  const BookingPlace({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.source,
  });
  final String id, name, address, source;
  final double latitude, longitude;
  bool get synthetic =>
      id.startsWith('demo-') ||
      source == 'demo' ||
      source.contains('synthetic');
  factory BookingPlace.fromJson(Map<String, dynamic> json) => BookingPlace(
    id: json['id'] as String,
    name: json['name'] as String,
    address: json['address'] as String? ?? '',
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    source: json['source'] as String? ?? 'manual',
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'source': source,
  };
}

class BookingRoute {
  const BookingRoute({
    required this.id,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.coordinates,
    required this.source,
    required this.synthetic,
  });
  final String id, source;
  final double distanceMeters, durationSeconds;
  final List<List<double>> coordinates;
  final bool synthetic;
  factory BookingRoute.fromJson(Map<String, dynamic> json) => BookingRoute(
    id: json['id'] as String,
    distanceMeters: (json['distanceMeters'] as num).toDouble(),
    durationSeconds: (json['durationSeconds'] as num).toDouble(),
    coordinates:
        ((json['geometry'] as Map<String, dynamic>)['coordinates'] as List)
            .map((p) => (p as List).map((n) => (n as num).toDouble()).toList())
            .toList(),
    source: json['source'] as String,
    synthetic: json['synthetic'] as bool? ?? false,
  );
}

class BookingQuote {
  const BookingQuote({
    required this.id,
    required this.routeId,
    required this.category,
    required this.currency,
    required this.amountMinor,
    required this.breakdown,
    required this.expiresAt,
    required this.mode,
  });
  final String id, routeId, category, currency, mode;
  final int amountMinor;
  final Map<String, int> breakdown;
  final DateTime expiresAt;
  bool expired(DateTime now) => !expiresAt.isAfter(now);
  factory BookingQuote.fromJson(Map<String, dynamic> j) => BookingQuote(
    id: j['id'] as String,
    routeId: j['routeId'] as String,
    category: j['category'] as String,
    currency: j['currency'] as String,
    amountMinor: j['amountMinor'] as int,
    breakdown: (j['breakdown'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(k, v as int),
    ),
    expiresAt: DateTime.parse(j['expiresAt'] as String),
    mode: j['mode'] as String,
  );
  static String money(int minor) => '\$${(minor / 100).toStringAsFixed(2)} MXN';
}

class LocalBooking {
  const LocalBooking({
    required this.id,
    required this.status,
    required this.quote,
    required this.originLabel,
    required this.destinationLabel,
    required this.createdAt,
    this.scheduledAt,
    this.paymentMethod = 'cash',
    this.stopLabels = const [],
  });
  final String id, status, originLabel, destinationLabel;
  final List<String> stopLabels;
  final BookingQuote quote;
  final DateTime createdAt;
  final DateTime? scheduledAt;
  final String paymentMethod;
  bool get cancelled => status == 'CANCELLED_SANDBOX';
  factory LocalBooking.fromJson(Map<String, dynamic> j) => LocalBooking(
    id: j['id'] as String,
    status: j['status'] as String,
    quote: BookingQuote.fromJson(j['quote'] as Map<String, dynamic>),
    originLabel: j['originLabel'] as String,
    destinationLabel: j['destinationLabel'] as String,
    createdAt: DateTime.parse(j['createdAt'] as String),
    paymentMethod: j['paymentMethod'] as String? ?? 'cash',
    stopLabels: ((j['stopLabels'] as List?) ?? const [])
        .map((v) => v.toString())
        .toList(),
    scheduledAt: j['scheduledAt'] == null
        ? null
        : DateTime.parse(j['scheduledAt'] as String),
  );
}

abstract interface class BookingGateway {
  Future<List<BookingPlace>> search(String query, {required bool demo});
  Future<List<BookingRoute>> routes(
    BookingPlace origin,
    BookingPlace destination, {
    required bool demo,
    List<BookingPlace> stops = const [],
  });
  Future<BookingQuote> quote(String routeId, String category);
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
  });
  Future<List<LocalBooking>> bookings();
  Future<LocalBooking> cancel(String id);
}

class BookingApi implements BookingGateway {
  BookingApi({required String sessionId, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: const String.fromEnvironment(
                'API_BASE_URL',
                defaultValue: 'http://127.0.0.1:8788',
              ),
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 25),
              headers: {'x-nova-session': sessionId},
            ),
          );
  final Dio _dio;
  @override
  Future<List<BookingPlace>> search(String query, {required bool demo}) async {
    final r = await _dio.get<Map<String, dynamic>>(
      '/places',
      queryParameters: {'q': query, 'mode': demo ? 'demo' : 'live'},
    );
    return (r.data!['places'] as List)
        .map((j) => BookingPlace.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<BookingRoute>> routes(
    BookingPlace origin,
    BookingPlace destination, {
    required bool demo,
    List<BookingPlace> stops = const [],
  }) async {
    final r = await _dio.get<Map<String, dynamic>>(
      '/routes',
      queryParameters: {
        'originLat': origin.latitude,
        'originLng': origin.longitude,
        'destinationLat': destination.latitude,
        'destinationLng': destination.longitude,
        'mode': demo ? 'demo' : 'live',
        if (stops.isNotEmpty)
          'stops': jsonEncode(
            stops
                .map((p) => {'latitude': p.latitude, 'longitude': p.longitude})
                .toList(),
          ),
      },
    );
    return (r.data!['routes'] as List)
        .map((j) => BookingRoute.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<BookingQuote> quote(String routeId, String category) async =>
      BookingQuote.fromJson(
        (await _dio.post<Map<String, dynamic>>(
          '/quotes',
          data: {'routeId': routeId, 'category': category},
        )).data!,
      );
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
  }) async => LocalBooking.fromJson(
    (await _dio.post<Map<String, dynamic>>(
      '/bookings',
      data: {
        'quoteId': quote.id,
        'idempotencyKey': idempotencyKey,
        'originLabel': originLabel,
        'destinationLabel': destinationLabel,
        if (scheduledAt != null)
          'scheduledAt': scheduledAt.toUtc().toIso8601String(),
        if (entranceNote != null && entranceNote.isNotEmpty)
          'entranceNote': entranceNote,
        if (preferences != null && preferences.isNotEmpty)
          'preferences': preferences,
        'stopLabels': stopLabels,
        'paymentMethod': paymentMethod,
      },
    )).data!,
  );
  @override
  Future<List<LocalBooking>> bookings() async =>
      ((await _dio.get<Map<String, dynamic>>('/bookings')).data!['bookings']
              as List)
          .map((j) => LocalBooking.fromJson(j as Map<String, dynamic>))
          .toList();
  @override
  Future<LocalBooking> cancel(String id) async => LocalBooking.fromJson(
    (await _dio.post<Map<String, dynamic>>(
      '/bookings/${Uri.encodeComponent(id)}/cancel',
      data: {},
    )).data!,
  );
}

String bookingError(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) {
      final message = data['message'];
      return message is List ? message.join('. ') : message.toString();
    }
    return 'No se pudo conectar con el servidor local. Comprueba que la API esté iniciada y vuelve a intentar.';
  }
  return 'No se pudo completar la operación. Vuelve a intentar.';
}
