import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_rider/features/auth/auth_controller.dart';
import 'package:nova_rider/features/account/account_panel.dart';

class ProfileStore implements SessionStore {
  String? value;
  bool failWrite = false;
  int writes = 0;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> clear() async => value = null;
  @override
  Future<void> write(String value) async {
    if (failWrite) throw StateError('unavailable');
    writes++;
    this.value = value;
  }
}

Future<AuthController> signedIn(
  ProfileStore store, {
  String country = '+52',
  String number = '9991234567',
}) async {
  final auth = AuthController(store: store);
  await auth.restore();
  await auth.requestOtp(number, countryDialCode: country);
  await auth.verifyOtp(AuthConfig.demoCode);
  await auth.register(
    firstName: 'Ana',
    lastName: 'Prueba',
    acceptedTerms: true,
  );
  return auth;
}

void main() {
  test(
    'country-specific validation cannot silently change the selected country',
    () {
      expect(
        AuthController.normalizePhone('2015550100', countryDialCode: '+1'),
        '+12015550100',
      );
      expect(
        AuthController.normalizePhone(
          '+1 (201) 555-0100',
          countryDialCode: '+1',
        ),
        '+12015550100',
      );
      expect(
        AuthController.normalizePhone('600111222', countryDialCode: '+34'),
        '+34600111222',
      );
      expect(
        AuthController.normalizePhone('+52 9991234567', countryDialCode: '+34'),
        isNull,
      );
      expect(
        AuthController.normalizePhone('1234567890', countryDialCode: '+1'),
        isNull,
      );
      expect(
        AuthController.normalizePhone('600111222', countryDialCode: '+99'),
        isNull,
      );
    },
  );
  test(
    'international resend preserves country and persisted id survives restore',
    () async {
      var now = DateTime.utc(2026, 12, 15);
      final store = ProfileStore();
      final auth = AuthController(store: store, now: () => now);
      addTearDown(auth.dispose);
      await auth.restore();
      await auth.requestOtp('600111222', countryDialCode: '+34');
      now = now.add(const Duration(seconds: 61));
      await auth.resendOtp();
      expect(auth.phone, '+34600111222');
      await auth.verifyOtp(AuthConfig.demoCode);
      await auth.register(
        firstName: 'Ana',
        lastName: 'Prueba',
        acceptedTerms: true,
      );
      expect(auth.session!.id, matches(RegExp(r'^[0-9a-f]{32}$')));
      final restored = AuthController(store: store, now: () => now);
      addTearDown(restored.dispose);
      await restored.restore();
      expect(restored.session!.id, auth.session!.id);
      expect(restored.phoneCountryDialCode, '+34');
    },
  );
  test(
    'legacy profiles migrate once without a phone-derived identifier',
    () async {
      final store = ProfileStore();
      store.value = jsonEncode({
        'demo': true,
        'phone': '+529991234567',
        'firstName': 'Ana',
        'lastName': 'Prueba',
        'expiresAt': DateTime.now()
            .add(const Duration(hours: 1))
            .toIso8601String(),
      });
      final first = AuthController(store: store);
      addTearDown(first.dispose);
      await first.restore();
      expect(store.writes, 1);
      expect(first.session!.id, matches(RegExp(r'^[0-9a-f]{32}$')));
      final second = AuthController(store: store);
      addTearDown(second.dispose);
      await second.restore();
      expect(store.writes, 1);
      expect(second.session!.id, first.session!.id);
    },
  );
  test(
    'profile changes keep id and lifetime, and failures preserve previous profile',
    () async {
      final store = ProfileStore();
      final auth = await signedIn(store);
      addTearDown(auth.dispose);
      final original = auth.session!;
      expect(
        await auth.updateProfile(firstName: '  Elena  ', lastName: '  Canul  '),
        isTrue,
      );
      expect(auth.session!.name, 'Elena Canul');
      expect(auth.session!.id, original.id);
      expect(auth.session!.expiresAt, original.expiresAt);
      expect(
        await auth.updateProfile(firstName: '', lastName: 'Canul'),
        isFalse,
      );
      store.failWrite = true;
      expect(
        await auth.updateProfile(firstName: 'Sofía', lastName: 'Prueba'),
        isFalse,
      );
      expect(auth.session!.name, 'Elena Canul');
      expect(auth.error, contains('guardar'));
      final restored = AuthController(store: store);
      addTearDown(restored.dispose);
      await restored.restore();
      expect(restored.session!.name, 'Elena Canul');
    },
  );
  testWidgets(
    'account edit dialog saves profile and logout action clears session',
    (tester) async {
      final auth = await signedIn(ProfileStore());
      addTearDown(auth.dispose);
      var loggedOut = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: NovaTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: AccountPanel(
                auth: auth,
                onTheme: () {},
                onLoggedOut: () => loggedOut = true,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Editar perfil'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Elena');
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(find.text('Elena Prueba'), findsOneWidget);
      await tester.ensureVisible(find.text('Cerrar sesión'));
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(auth.session, isNull);
      expect(loggedOut, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
