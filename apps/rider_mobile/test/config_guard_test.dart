import 'package:flutter_test/flutter_test.dart';
import 'package:nova_rider/features/auth/auth_controller.dart';

class GuardStore implements SessionStore {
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

void main() {
  test(
    'production configuration rejects explicit demo request',
    () async {
      expect(AuthConfig.demoEnabled, isFalse);
      final auth = AuthController(store: GuardStore(), demoEnabled: true);
      addTearDown(auth.dispose);
      await auth.restore();
      await auth.requestOtp('9991234567');
      expect(auth.demoEnabled, isFalse);
      expect(auth.stage, AuthStage.phone);
      expect(auth.session, isNull);
      expect(auth.error, contains('deshabilitado'));
    },
    skip: AuthConfig.environment != 'production'
        ? 'Run with --dart-define=APP_ENV=production --dart-define=DEMO_MODE=true'
        : false,
  );
}
