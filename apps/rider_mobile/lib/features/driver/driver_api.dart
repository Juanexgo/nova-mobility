import 'package:dio/dio.dart';

typedef DriverJson = Map<String, dynamic>;

abstract interface class DriverGateway {
  Future<DriverJson> snapshot();
  Future<DriverJson> mutate(String path, [DriverJson body = const {}]);
  Future<List<DriverJson>> requests();
  Future<DriverJson> earnings(String period);
}

class DriverApi implements DriverGateway {
  DriverApi(String sessionId, {Dio? client})
    : _client =
          client ??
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
  final Dio _client;
  @override
  Future<DriverJson> snapshot() async =>
      (await _client.get<DriverJson>('/driver')).data!;
  @override
  Future<DriverJson> mutate(String path, [DriverJson body = const {}]) async =>
      (await _client.post<DriverJson>('/driver/$path', data: body)).data!;
  @override
  Future<List<DriverJson>> requests() async =>
      ((await _client.get<DriverJson>('/driver/requests')).data!['requests']
              as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();
  @override
  Future<DriverJson> earnings(String period) async =>
      (await _client.get<DriverJson>(
        '/driver/earnings',
        queryParameters: {'period': period},
      )).data!;
}

String driverError(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['message'] is String) {
      return data['message'] as String;
    }
    return 'No pudimos conectar con la API local. Comprueba que siga abierta y reintenta.';
  }
  return 'No pudimos completar la operación. Reintenta.';
}

String driverMoney(num? minor) =>
    '\$${((minor ?? 0) / 100).toStringAsFixed(2)} MXN';
