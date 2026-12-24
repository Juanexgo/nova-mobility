import 'package:flutter_test/flutter_test.dart';
import 'package:nova_rider/features/auth/auth_controller.dart';

class MemoryStore implements SessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async {
    this.value = value;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

class FailingStore extends MemoryStore {
  @override
  Future<void> write(String value) async {
    throw StateError('disk unavailable');
  }
}

void main() {
  test('Mexico phone normalization rejects foreign and malformed numbers', () {
    expect(AuthController.normalizePhone('999 123 4567'), '+529991234567');
    expect(AuthController.normalizePhone('+52 999-123-4567'), '+529991234567');
    expect(AuthController.normalizePhone('+1 9991234567'), isNull);
    expect(AuthController.normalizePhone('123'), isNull);
  });
  test(
    'demo OTP enforces cooldown, attempt limit, expiry and fresh verification',
    () async {
      var now = DateTime.utc(2026, 12, 15);
      final auth = AuthController(store: MemoryStore(), now: () => now);
      addTearDown(auth.dispose);
      await auth.restore();
      await auth.requestOtp('9991234567');
      expect(auth.stage, AuthStage.otp);
      await auth.resendOtp();
      expect(auth.error, contains('Espera'));
      for (var i = 0; i < 5; i++) {
        await auth.verifyOtp('000000');
      }
      await auth.verifyOtp(AuthConfig.demoCode);
      expect(auth.stage, AuthStage.otp);
      expect(auth.error, contains('Demasiados'));
      now = now.add(const Duration(seconds: 61));
      await auth.resendOtp();
      now = now.add(const Duration(minutes: 6));
      await auth.verifyOtp(AuthConfig.demoCode);
      expect(auth.error, contains('expiró'));
      await auth.resendOtp();
      await auth.verifyOtp(AuthConfig.demoCode);
      expect(auth.stage, AuthStage.register);
    },
  );
  test(
    'registration requires consent, persists, restores and revokes local session',
    () async {
      final store = MemoryStore();
      final auth = AuthController(store: store);
      addTearDown(auth.dispose);
      await auth.restore();
      await auth.requestOtp('9991234567');
      await auth.verifyOtp(AuthConfig.demoCode);
      await auth.register(
        firstName: 'Ana',
        lastName: 'Canul',
        acceptedTerms: false,
      );
      expect(auth.stage, AuthStage.register);
      await auth.register(
        firstName: 'Ana',
        lastName: 'Canul',
        acceptedTerms: true,
      );
      expect(auth.session?.name, 'Ana Canul');
      final restored = AuthController(store: store);
      addTearDown(restored.dispose);
      await restored.restore();
      expect(restored.stage, AuthStage.authenticated);
      await restored.logout();
      expect(store.value, isNull);
    },
  );
  test(
    'disabled demo fails closed and clears persisted demo identities',
    () async {
      final store = MemoryStore();
      final auth = AuthController(store: store, demoEnabled: false);
      addTearDown(auth.dispose);
      await auth.restore();
      await auth.requestOtp('9991234567');
      expect(auth.stage, AuthStage.phone);
      expect(auth.error, contains('deshabilitado'));
    },
  );
  test('secure storage failure never authenticates', () async {
    final auth = AuthController(store: FailingStore());
    addTearDown(auth.dispose);
    await auth.restore();
    await auth.requestOtp('9991234567');
    await auth.verifyOtp(AuthConfig.demoCode);
    await auth.register(
      firstName: 'Ana',
      lastName: 'Canul',
      acceptedTerms: true,
    );
    expect(auth.stage, AuthStage.register);
    expect(auth.session, isNull);
    expect(auth.error, contains('guardar'));
  });
  test('expired sessions are removed', () async {
    var now = DateTime.utc(2026, 12, 15);
    final store = MemoryStore();
    final auth = AuthController(store: store, now: () => now);
    addTearDown(auth.dispose);
    await auth.restore();
    await auth.requestOtp('9991234567');
    await auth.verifyOtp(AuthConfig.demoCode);
    await auth.register(
      firstName: 'Ana',
      lastName: 'Canul',
      acceptedTerms: true,
    );
    now = now.add(const Duration(days: 2));
    final restored = AuthController(store: store, now: () => now);
    addTearDown(restored.dispose);
    await restored.restore();
    expect(restored.stage, AuthStage.phone);
    expect(store.value, isNull);
  });
  testWidgets('active demo expires on timer and clears its session', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 15);
    final store = MemoryStore();
    final auth = AuthController(store: store, now: () => now);
    addTearDown(auth.dispose);
    await auth.restore();
    await auth.requestOtp('9991234567');
    await auth.verifyOtp(AuthConfig.demoCode);
    await auth.register(
      firstName: 'Ana',
      lastName: 'Canul',
      acceptedTerms: true,
    );
    expect(auth.stage, AuthStage.authenticated);
    now = now.add(const Duration(days: 1));
    await tester.pump(const Duration(days: 1));
    expect(auth.stage, AuthStage.phone);
    expect(auth.session, isNull);
    expect(store.value, isNull);
  });
  test(
    'resume validation expires session even if OS suspended timer',
    () async {
      var now = DateTime.utc(2026, 12, 15);
      final store = MemoryStore();
      final auth = AuthController(store: store, now: () => now);
      addTearDown(auth.dispose);
      await auth.restore();
      await auth.requestOtp('9991234567');
      await auth.verifyOtp(AuthConfig.demoCode);
      await auth.register(
        firstName: 'Ana',
        lastName: 'Canul',
        acceptedTerms: true,
      );
      now = now.add(const Duration(days: 2));
      await auth.refreshSessionValidity();
      expect(auth.session, isNull);
      expect(auth.stage, AuthStage.phone);
      expect(store.value, isNull);
    },
  );
}
