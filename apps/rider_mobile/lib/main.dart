import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'features/auth/auth_controller.dart';
import 'features/home/home_screen.dart';
import 'features/driver/driver.dart';
import 'features/payments/driver_balance_panel.dart';
import 'features/safety/admin_console_screen.dart';
import 'features/trips/driver_trips_panel.dart';
import 'features/integrations/integration_status.dart';
import 'features/account/account_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nova_map_engine/nova_map_engine.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && NovaMap.available) {
    MapboxOptions.setAccessToken(NovaMap.token);
  }
  runApp(const ProviderScope(child: NovaApp()));
}

final authProvider = ChangeNotifierProvider<AuthController>((ref) {
  final auth = AuthController();
  unawaited(auth.restore());
  return auth;
});
final themeProvider = NotifierProvider<ThemePreference, ThemeMode>(
  ThemePreference.new,
);

class ThemePreference extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;
  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString('nova.theme');
      state = ThemeMode.values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => ThemeMode.system,
      );
    } catch (_) {
      /* Theme remains usable if preference storage is unavailable. */
    }
  }

  void next() {
    state = switch (state) {
      ThemeMode.system => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.light,
      ThemeMode.light => ThemeMode.system,
    };
    unawaited(
      SharedPreferences.getInstance()
          .then((prefs) => prefs.setString('nova.theme', state.name))
          .catchError((_) => false),
    );
  }
}

class NovaApp extends ConsumerStatefulWidget {
  const NovaApp({super.key});
  @override
  ConsumerState<NovaApp> createState() => _NovaAppState();
}

class _NovaAppState extends ConsumerState<NovaApp> with WidgetsBindingObserver {
  late final GoRouter router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const LaunchFlow()),
      GoRoute(path: '/auth', builder: (_, _) => const AuthScreen()),
      GoRoute(path: '/location', builder: (_, _) => const PermissionScreen()),
      GoRoute(path: '/home', builder: (_, _) => const RiderHome()),
      GoRoute(path: '/driver', builder: (_, _) => const DriverEntry()),
      GoRoute(
        path: '/integrations',
        builder: (_, _) => const IntegrationsEntry(),
      ),
    ],
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      if ((state.uri.path == '/home' || state.uri.path == '/location') &&
          auth.session == null &&
          auth.stage != AuthStage.restoring) {
        return '/';
      }
      return null;
    },
  );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(ref.read(themeProvider.notifier).restore());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(authProvider).refreshSessionValidity());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'NOVA Mobility',
    debugShowCheckedModeBanner: false,
    theme: NovaTheme.light,
    darkTheme: NovaTheme.dark,
    themeMode: ref.watch(themeProvider),
    locale: const Locale('es', 'MX'),
    supportedLocales: const [Locale('es', 'MX')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    routerConfig: router,
  );
}

class LaunchFlow extends ConsumerWidget {
  const LaunchFlow({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth.stage == AuthStage.restoring) {
      return const Scaffold(
        backgroundColor: Color(0xff09090b),
        body: Center(
          child: CircularProgressIndicator(
            semanticsLabel: 'Recuperando sesión',
          ),
        ),
      );
    }
    if (auth.session != null) {
      return const RiderHome();
    }
    return const WelcomeScreen();
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff09090b),
    body: Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            'assets/images/welcome.png',
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                CustomPaint(painter: CityPainter(true, true)),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xff09090b).withValues(alpha: .1),
                  Colors.transparent,
                  const Color(0xff09090b),
                ],
                stops: const [0, .45, 1],
              ),
            ),
          ),
        ),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, bounds) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: bounds.maxHeight),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'NOVA.',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 7,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'MOVILIDAD CON OTRA PERSPECTIVA',
                          style: TextStyle(
                            color: Color(0xffa1a1aa),
                            fontSize: 10,
                            letterSpacing: 2,
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(height: 230),
                        const Text(
                          'Tu ciudad.\nTu movimiento.',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 44,
                            height: 1.08,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -1.7,
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'Una nueva forma de llegar a donde quieres estar.',
                          style: TextStyle(
                            color: Color(0xffc7c7cd),
                            fontSize: 16,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 30),
                        NovaButton(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            beginAuthentication(context);
                          },
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(child: Text('Comenzar')),
                              SizedBox(width: 16),
                              Icon(Icons.arrow_forward, size: 18),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: TextButton(
                            onPressed: () => beginAuthentication(context),
                            child: const Text(
                              'Ya tengo una cuenta',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                        Center(
                          child: TextButton.icon(
                            onPressed: () => context.go('/driver'),
                            icon: const Icon(
                              Icons.drive_eta_outlined,
                              color: Colors.white70,
                            ),
                            label: const Text(
                              'Quiero conducir · NOVA Driver',
                              style: TextStyle(color: Colors.white70),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Center(
                          child: Text(
                            'VERSIÓN DE DESARROLLO · MÉRIDA',
                            style: TextStyle(
                              color: Color(0xffa1a1aa),
                              fontSize: 10,
                              letterSpacing: 1.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final phone = TextEditingController(),
      otp = TextEditingController(),
      first = TextEditingController(),
      last = TextEditingController();
  bool accepted = false;
  String countryDialCode = '+52';
  late final Timer ticker;
  @override
  void initState() {
    super.initState();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    ticker.cancel();
    for (final c in [phone, otp, first, last]) {
      c.dispose();
    }
    super.dispose();
  }

  void legal() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Aviso de desarrollo'),
      content: const SingleChildScrollView(
        child: Text(
          'NOVA se encuentra en desarrollo. El acceso demo no envía SMS ni crea una cuenta real. El perfil demo se guarda en este navegador y se elimina al cerrar sesión. Las reservas de prueba se guardan en el servidor local. La cartografía usa OpenFreeMap y las búsquedas/rutas reales consultan Photon y OSRM; usa datos sintéticos en las pruebas. No uses datos sensibles.\n\nLos términos del servicio y el aviso de privacidad comerciales están pendientes de revisión antes de habilitar usuarios reales.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Entendido'),
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final isOtp = auth.stage == AuthStage.otp;
    final register = auth.stage == AuthStage.register;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          onPressed: () {
            if (isOtp || register) {
              auth.changePhone();
            } else {
              context.go('/');
            }
          },
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          TextButton(
            onPressed: () => ref.read(themeProvider.notifier).next(),
            child: const Text('Tema'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(28),
              children: [
                const Text(
                  'NOVA.',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 4,
                  ),
                ),
                const SizedBox(height: 32),
                Text(
                  register
                      ? 'Un gusto conocerte.'
                      : isOtp
                      ? 'Tu código.\nTu siguiente paso.'
                      : 'Empieza con\ntu número.',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: 14),
                Text(
                  register
                      ? 'Solo necesitamos saber cómo llamarte.'
                      : isOtp
                      ? 'Código para ${auth.phone}'
                      : 'Te ayudaremos a conectar con tu ciudad.',
                ),
                const SizedBox(height: 28),
                if (auth.demoEnabled)
                  const NovaSurface(
                    padding: EdgeInsets.zero,
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'DEMO · No se envían SMS. Código de prueba: 246810. No crea una cuenta real.',
                      ),
                    ),
                  ),
                const SizedBox(height: 22),
                if (!isOtp && !register) ...[
                  DropdownButtonFormField<String>(
                    initialValue: countryDialCode,
                    decoration: const InputDecoration(labelText: 'País'),
                    items: AuthController.supportedCountries.entries
                        .map(
                          (entry) => DropdownMenuItem(
                            value: entry.key,
                            child: Text('${entry.value} (${entry.key})'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setState(() {
                      countryDialCode = value ?? '+52';
                      phone.clear();
                    }),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [
                      AutofillHints.telephoneNumberNational,
                    ],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(
                        countryDialCode == '+34' ? 9 : 10,
                      ),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Número de teléfono',
                      prefixText: '$countryDialCode ',
                    ),
                  ),
                ],
                if (isOtp) ...[
                  TextField(
                    controller: otp,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Código de seis dígitos',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('Vence en ${auth.otpSeconds}s'),
                  TextButton(
                    onPressed: auth.resendSeconds > 0 || auth.busy
                        ? null
                        : () => auth.resendOtp(),
                    child: Text(
                      auth.resendSeconds > 0
                          ? 'Reenviar en ${auth.resendSeconds}s'
                          : 'Reenviar código',
                    ),
                  ),
                ],
                if (register) ...[
                  TextField(
                    controller: first,
                    autofillHints: const [AutofillHints.givenName],
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Nombre'),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: last,
                    autofillHints: const [AutofillHints.familyName],
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Apellidos'),
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: accepted,
                    onChanged: (v) => setState(() => accepted = v ?? false),
                    title: const Text(
                      'Entiendo el uso local de mis datos en esta demo.',
                    ),
                  ),
                ],
                if (auth.error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        auth.error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                NovaButton(
                  onPressed: auth.busy
                      ? null
                      : () async {
                          if (register) {
                            await auth.register(
                              firstName: first.text,
                              lastName: last.text,
                              acceptedTerms: accepted,
                            );
                          } else if (isOtp) {
                            await auth.verifyOtp(otp.text);
                          } else {
                            await auth.requestOtp(
                              phone.text,
                              countryDialCode: countryDialCode,
                            );
                          }
                          if (auth.session != null && context.mounted) {
                            final next = GoRouterState.of(
                              context,
                            ).uri.queryParameters['next'];
                            context.go(
                              next == '/driver' || next == '/integrations'
                                  ? next!
                                  : '/location',
                            );
                          }
                        },
                  child: auth.busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          register
                              ? 'Continuar'
                              : isOtp
                              ? 'Verificar código'
                              : 'Continuar',
                        ),
                ),
                const SizedBox(height: 18),
                if (!isOtp && !register)
                  const Text(
                    'Apple y Google: integración pendiente de credenciales. No disponibles en esta versión.',
                    textAlign: TextAlign.center,
                  ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: legal,
                  child: const Text('Privacidad y condiciones de desarrollo'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PermissionScreen extends StatelessWidget {
  const PermissionScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.near_me_outlined,
                  size: 64,
                  color: Color(0xff2563eb),
                ),
                const SizedBox(height: 40),
                Text(
                  'Tu próximo viaje\ncomienza aquí.',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: 20),
                const Text(
                  'Utilizamos tu ubicación para encontrar el mejor punto de recogida y ayudarte a llegar a tu destino.',
                ),
                const SizedBox(height: 16),
                const Text(
                  'Solo al usar la aplicación. También puedes elegir la recogida manualmente.',
                ),
                const SizedBox(height: 40),
                NovaButton(
                  onPressed: () async {
                    context.go('/home?locate=true');
                  },
                  child: const Text('Activar ubicación'),
                ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton(
                    onPressed: () => context.go('/home'),
                    child: const Text('Ahora no'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class RiderHome extends ConsumerWidget {
  const RiderHome({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth.session == null) {
      return const WelcomeScreen();
    }
    return HomeScreen(
      name: auth.session!.firstName,
      sessionId: auth.session!.id,
      accountBuilder: (context) => AccountPanel(
        auth: auth,
        extras: [
          TextButton.icon(
            onPressed: () => context.go('/driver'),
            icon: const Icon(Icons.drive_eta_outlined),
            label: const Text('Abrir NOVA Driver'),
          ),
          TextButton.icon(
            onPressed: () => context.go('/integrations'),
            icon: const Icon(Icons.hub_outlined),
            label: const Text('Integraciones y datos locales'),
          ),
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const AdminConsoleScreen(),
              ),
            ),
            icon: const Icon(Icons.admin_panel_settings_outlined),
            label: const Text('Administración local (laboratorio)'),
          ),
        ],
        onTheme: () => ref.read(themeProvider.notifier).next(),
        onLoggedOut: () {
          if (context.mounted) {
            context.go('/');
          }
        },
      ),
      requestLocation:
          GoRouterState.of(context).uri.queryParameters['locate'] == 'true',
      onTheme: () => ref.read(themeProvider.notifier).next(),
      onLogout: () async {
        await auth.logout();
        if (context.mounted) {
          context.go('/');
        }
      },
    );
  }
}

void beginAuthentication(BuildContext context) {
  final location = GoRouterState.of(context).uri;
  final next = location.path == '/driver' || location.path == '/integrations'
      ? location.path
      : location.queryParameters['next'];
  context.go(
    next == null ? '/auth' : '/auth?next=${Uri.encodeComponent(next)}',
  );
}

class DriverEntry extends ConsumerWidget {
  const DriverEntry({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth.stage == AuthStage.restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (auth.session == null) {
      return const WelcomeScreen();
    }
    return DriverScreen(
      sessionId: auth.session!.id,
      riderName: auth.session!.name,
      onRider: () => context.go('/home'),
      tripsPanel: DriverTripsPanel(sessionId: auth.session!.id),
      balancePanel: DriverBalancePanel(sessionId: auth.session!.id),
    );
  }
}

class IntegrationsEntry extends ConsumerWidget {
  const IntegrationsEntry({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth.stage == AuthStage.restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (auth.session == null) {
      return const WelcomeScreen();
    }
    return IntegrationStatusScreen(
      sessionId: auth.session!.id,
      onBack: () => context.go('/home'),
    );
  }
}
