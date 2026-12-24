import 'package:flutter/foundation.dart';
import 'driver_api.dart';

class DriverController extends ChangeNotifier {
  DriverController(this.api, {DateTime Function()? now})
    : now = now ?? DateTime.now;
  final DateTime Function() now;
  final DriverGateway api;
  DriverJson? data, earningsData;
  List<DriverJson> offers = [];
  bool busy = false;
  String? error;
  String period = 'day';
  bool _disposed = false;
  int _revision = 0;
  bool get online {
    final availability = data?['availability'] as Map?;
    final expiry = DateTime.tryParse('${availability?['expiresAt']}');
    return availability?['online'] == true &&
        expiry != null &&
        expiry.isAfter(now());
  }

  bool get eligible => (data?['eligibility'] as Map?)?['eligible'] == true;
  DriverJson get preferences =>
      Map<String, dynamic>.from(data?['preferences'] as Map? ?? {});
  void emit() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (busy) return;
    busy = true;
    _revision++;
    error = null;
    emit();
    try {
      data = await api.snapshot();
      offers = await api.requests();
      earningsData = await api.earnings(period);
    } catch (e) {
      error = driverError(e);
    } finally {
      busy = false;
      emit();
    }
  }

  Future<bool> change(String path, [DriverJson body = const {}]) async {
    if (busy) return false;
    busy = true;
    _revision++;
    error = null;
    emit();
    try {
      await api.mutate(path, body);
      data = await api.snapshot();
      offers = await api.requests();
      earningsData = await api.earnings(period);
      return true;
    } catch (e) {
      error = driverError(e);
      return false;
    } finally {
      busy = false;
      emit();
    }
  }

  Future<void> heartbeat() async {
    if (!online || busy) return;
    final revision = _revision;
    try {
      final result = await api.mutate('heartbeat');
      if (revision != _revision || _disposed) return;
      data = result;
      offers = (data?['requests'] as List? ?? [])
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
      emit();
    } catch (e) {
      if (revision != _revision || _disposed) return;
      error = driverError(e);
      emit();
    }
  }

  Future<void> selectPeriod(String value) async {
    if (busy) return;
    period = value;
    busy = true;
    error = null;
    emit();
    try {
      earningsData = await api.earnings(period);
    } catch (e) {
      error = driverError(e);
    } finally {
      busy = false;
      emit();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
