import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Demo is deliberately unavailable in all release builds and production.
abstract final class AuthConfig {
  static const environment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'development',
  );
  static const requestedDemo = bool.fromEnvironment(
    'DEMO_MODE',
    defaultValue: true,
  );
  static bool get demoEnabled =>
      !kReleaseMode && environment != 'production' && requestedDemo;
  static const demoCode = '246810';
}

enum AuthStage { restoring, phone, otp, register, authenticated }

@immutable
class NovaSession {
  const NovaSession({
    required this.id,
    required this.phone,
    required this.firstName,
    required this.lastName,
    required this.expiresAt,
  });

  /// Random local sandbox identifier. This is not an authentication token.
  final String id;
  final String phone;
  final String firstName;
  final String lastName;
  final DateTime expiresAt;
  String get name => '$firstName $lastName';
  Map<String, Object> toJson() => {
    'demo': true,
    'id': id,
    'phone': phone,
    'firstName': firstName,
    'lastName': lastName,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
  };
  NovaSession copyWith({String? id, String? firstName, String? lastName}) =>
      NovaSession(
        id: id ?? this.id,
        phone: phone,
        firstName: firstName ?? this.firstName,
        lastName: lastName ?? this.lastName,
        expiresAt: expiresAt,
      );
  static NovaSession? decode(String raw) {
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['demo'] != true) return null;
      final id = data['id'] as String? ?? '';
      if (id.isNotEmpty && !RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) return null;
      return NovaSession(
        id: id,
        phone: data['phone'] as String,
        firstName: data['firstName'] as String,
        lastName: data['lastName'] as String,
        expiresAt: DateTime.parse(data['expiresAt'] as String),
      );
    } catch (_) {
      return null;
    }
  }
}

abstract interface class SessionStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'nova.demo.session.v1';
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);
  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Local simulator for first-run validation, never an identity provider.
/// Production authentication must use a server/provider adapter and token rotation.
class AuthController extends ChangeNotifier {
  AuthController({
    SessionStore? store,
    DateTime Function()? now,
    bool? demoEnabled,
  }) : _store = store ?? SecureSessionStore(),
       _now = now ?? DateTime.now,
       demoEnabled = AuthConfig.demoEnabled && (demoEnabled ?? true);
  final SessionStore _store;
  final DateTime Function() _now;
  final bool demoEnabled;
  AuthStage stage = AuthStage.restoring;
  bool busy = false;
  String? error;
  String phone = '';
  String phoneCountryDialCode = '+52';
  NovaSession? session;
  DateTime? _otpExpiresAt;
  DateTime? _resendAt;
  DateTime? _windowStart;
  DateTime? _verifiedAt;
  int _requests = 0;
  int _attempts = 0;
  Timer? _ticker;
  Timer? _sessionExpiry;
  bool _disposed = false;
  int get resendSeconds {
    final remaining = _resendAt?.difference(_now());
    if (remaining == null || remaining.isNegative) return 0;
    return (remaining.inMicroseconds / Duration.microsecondsPerSecond).ceil();
  }

  int get otpSeconds {
    final remaining = _otpExpiresAt?.difference(_now());
    if (remaining == null || remaining.isNegative) return 0;
    return (remaining.inMicroseconds / Duration.microsecondsPerSecond).ceil();
  }

  static const supportedCountries = <String, String>{
    '+52': 'México',
    '+1': 'Estados Unidos',
    '+34': 'España',
  };

  /// Structural validation for supported countries; demo never verifies ownership.
  static String? normalizePhone(
    String input, {
    String countryDialCode = '+52',
  }) {
    if (!supportedCountries.containsKey(countryDialCode)) return null;
    final clean = input.replaceAll(RegExp(r'[\s()\-]'), '');
    final national = clean.startsWith(countryDialCode)
        ? clean.substring(countryDialCode.length)
        : clean;
    final pattern = switch (countryDialCode) {
      '+52' => RegExp(r'^\d{10}$'),
      '+1' => RegExp(r'^[2-9]\d{2}[2-9]\d{6}$'),
      '+34' => RegExp(r'^[6-9]\d{8}$'),
      _ => RegExp(r'(?!)'),
    };
    return pattern.hasMatch(national) ? '$countryDialCode$national' : null;
  }

  static String _newSessionId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _fail(String message) {
    error = message;
    _emit();
  }

  Future<void> restore() async {
    if (busy) return;
    busy = true;
    _emit();
    try {
      final raw = await _store.read();
      final stored = raw == null ? null : NovaSession.decode(raw);
      if (demoEnabled && stored != null && stored.expiresAt.isAfter(_now())) {
        // Older phase-1 sessions receive an opaque id once; no phone-derived ids.
        final migrated = stored.id.isEmpty
            ? stored.copyWith(id: _newSessionId())
            : stored;
        if (stored.id.isEmpty) {
          await _store.write(jsonEncode(migrated.toJson()));
        }
        session = migrated;
        phone = migrated.phone;
        phoneCountryDialCode = supportedCountries.keys.firstWhere(
          (code) => phone.startsWith(code),
          orElse: () => '+52',
        );
        _scheduleSessionExpiry();
        stage = AuthStage.authenticated;
      } else {
        if (raw != null) await _store.clear();
        stage = AuthStage.phone;
      }
    } catch (_) {
      stage = AuthStage.phone;
      error = 'No pudimos recuperar tu sesión. Intenta de nuevo.';
    } finally {
      busy = false;
      _emit();
    }
  }

  Future<void> requestOtp(
    String rawPhone, {
    String countryDialCode = '+52',
  }) async {
    if (busy) return;
    error = null;
    if (!demoEnabled) {
      _fail(
        'La autenticación aún no está configurada. El modo demo está deshabilitado.',
      );
      return;
    }
    final normalized = normalizePhone(
      rawPhone,
      countryDialCode: countryDialCode,
    );
    if (normalized == null) {
      _fail('Introduce un número válido para el país seleccionado.');
      return;
    }
    if (resendSeconds > 0) {
      _fail('Espera $resendSeconds segundos antes de solicitar otro código.');
      return;
    }
    final now = _now();
    if (_windowStart == null ||
        now.difference(_windowStart!) >= const Duration(minutes: 15)) {
      _windowStart = now;
      _requests = 0;
    }
    if (_requests >= 5) {
      _fail('Límite de solicitudes alcanzado. Intenta en 15 minutos.');
      return;
    }
    _requests++;
    phone = normalized;
    phoneCountryDialCode = countryDialCode;
    _attempts = 0;
    _verifiedAt = null;
    _otpExpiresAt = now.add(const Duration(minutes: 5));
    _resendAt = now.add(const Duration(seconds: 60));
    stage = AuthStage.otp;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _emit());
    _emit();
  }

  Future<void> resendOtp() =>
      requestOtp(phone, countryDialCode: phoneCountryDialCode);
  Future<void> verifyOtp(String code) async {
    if (busy) return;
    error = null;
    if (!demoEnabled || stage != AuthStage.otp) {
      _fail('Solicita un código primero.');
      return;
    }
    if (_otpExpiresAt == null || !_otpExpiresAt!.isAfter(_now())) {
      _fail('El código expiró. Solicita uno nuevo.');
      return;
    }
    if (_attempts >= 5) {
      _fail(
        'Demasiados intentos. Solicita otro código cuando termine el contador.',
      );
      return;
    }
    _attempts++;
    if (!RegExp(r'^\d{6}$').hasMatch(code) || code != AuthConfig.demoCode) {
      _fail('Código incorrecto. Intenta de nuevo.');
      return;
    }
    _verifiedAt = _now();
    stage = AuthStage.register;
    _ticker?.cancel();
    _emit();
  }

  void changePhone() {
    if (busy) return;
    stage = AuthStage.phone;
    error = null;
    _verifiedAt = null;
    _otpExpiresAt = null;
    _ticker?.cancel();
    _emit();
  }

  Future<void> register({
    required String firstName,
    required String lastName,
    required bool acceptedTerms,
  }) async {
    if (busy) return;
    error = null;
    if (!demoEnabled ||
        stage != AuthStage.register ||
        _verifiedAt == null ||
        _now().difference(_verifiedAt!) >= const Duration(minutes: 10)) {
      _fail('Verifica tu teléfono para continuar.');
      return;
    }
    if (firstName.trim().isEmpty ||
        lastName.trim().isEmpty ||
        firstName.length > 80 ||
        lastName.length > 120) {
      _fail('Introduce tu nombre y apellidos (máximo 80 y 120 caracteres).');
      return;
    }
    if (!acceptedTerms) {
      _fail('Debes aceptar los términos y el aviso de privacidad.');
      return;
    }
    busy = true;
    _emit();
    final created = NovaSession(
      id: _newSessionId(),
      phone: phone,
      firstName: firstName.trim(),
      lastName: lastName.trim(),
      expiresAt: _now().add(const Duration(days: 1)),
    );
    try {
      await _store.write(jsonEncode(created.toJson()));
      session = created;
      _scheduleSessionExpiry();
      stage = AuthStage.authenticated;
    } catch (_) {
      error = 'No pudimos guardar tu sesión de forma segura. Intenta de nuevo.';
    } finally {
      busy = false;
      _emit();
    }
  }

  Future<bool> updateProfile({
    required String firstName,
    required String lastName,
  }) async {
    if (busy) return false;
    await refreshSessionValidity();
    final current = session;
    if (current == null || !demoEnabled) {
      _fail('Inicia una sesión de desarrollo para editar tu perfil.');
      return false;
    }
    error = null;
    if (firstName.trim().isEmpty ||
        lastName.trim().isEmpty ||
        firstName.length > 80 ||
        lastName.length > 120) {
      _fail('Introduce tu nombre y apellidos (máximo 80 y 120 caracteres).');
      return false;
    }
    busy = true;
    _emit();
    try {
      final updated = current.copyWith(
        firstName: firstName.trim(),
        lastName: lastName.trim(),
      );
      await _store.write(jsonEncode(updated.toJson()));
      if (session?.id != current.id || !current.expiresAt.isAfter(_now())) {
        await _store.clear();
        return false;
      }
      session = updated;
      return true;
    } catch (_) {
      error = 'No pudimos guardar los cambios. Intenta de nuevo.';
      return false;
    } finally {
      busy = false;
      _emit();
    }
  }

  void _scheduleSessionExpiry() {
    _sessionExpiry?.cancel();
    final current = session;
    if (current == null || _disposed) return;
    final remaining = current.expiresAt.difference(_now());
    _sessionExpiry = Timer(
      remaining.isNegative ? Duration.zero : remaining,
      () => unawaited(refreshSessionValidity()),
    );
  }

  /// Call on app resume as timers may be suspended while backgrounded.
  Future<void> refreshSessionValidity() async {
    final current = session;
    if (current == null || _disposed) return;
    if (current.expiresAt.isAfter(_now())) {
      _scheduleSessionExpiry();
      return;
    }
    _sessionExpiry?.cancel();
    session = null;
    stage = AuthStage.phone;
    _verifiedAt = null;
    busy = true;
    error = 'Tu sesión demo expiró. Vuelve a verificar tu teléfono.';
    _emit();
    try {
      await _store.clear();
    } catch (_) {
      error =
          'Tu sesión expiró. No pudimos eliminar los datos locales; intenta cerrar sesión de nuevo.';
    } finally {
      busy = false;
      _emit();
    }
  }

  Future<void> logout() async {
    if (busy) return;
    busy = true;
    _emit();
    try {
      await _store.clear();
      _sessionExpiry?.cancel();
      session = null;
      stage = AuthStage.phone;
      _verifiedAt = null;
      error = null;
    } catch (_) {
      error = 'No pudimos cerrar la sesión. Intenta de nuevo.';
    } finally {
      busy = false;
      _emit();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _sessionExpiry?.cancel();
    super.dispose();
  }
}
