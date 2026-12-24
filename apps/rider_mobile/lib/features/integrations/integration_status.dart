import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_map_engine/nova_map_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

class IntegrationHealth {
  const IntegrationHealth({required this.driverSandbox});
  final bool driverSandbox;
  factory IntegrationHealth.fromJson(Map<String, dynamic> data) {
    if (data['status'] != 'ok' ||
        data['environment'] != 'local-sandbox' ||
        data['realDispatch'] != false ||
        data['realPayments'] != false) {
      throw const FormatException('API local incompatible');
    }
    return IntegrationHealth(driverSandbox: data['driverSandbox'] == true);
  }
}

abstract interface class IntegrationGateway {
  Future<IntegrationHealth> health();
  Future<LocationPermission> locationPermission();
}

class LocalIntegrationGateway implements IntegrationGateway {
  LocalIntegrationGateway({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: const String.fromEnvironment(
                'API_BASE_URL',
                defaultValue: 'http://127.0.0.1:8788',
              ),
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 8),
            ),
          );
  final Dio _dio;
  @override
  Future<IntegrationHealth> health() async {
    final response = await _dio.get<Map<String, dynamic>>('/health');
    return IntegrationHealth.fromJson(response.data ?? const {});
  }

  @override
  Future<LocationPermission> locationPermission() =>
      Geolocator.checkPermission();
}

/// Clears only this local profile's destination preferences, never identity or bookings.
Future<void> clearSessionPlaces(String sessionId) async {
  final prefix = 'nova.places.${base64Url.encode(utf8.encode(sessionId))}';
  final prefs = await SharedPreferences.getInstance();
  final recent = await prefs.remove('$prefix.recent');
  final favorites = await prefs.remove('$prefix.favorites');
  if (!recent || !favorites) {
    throw StateError('No se pudieron eliminar los destinos locales.');
  }
}

class IntegrationStatusScreen extends StatefulWidget {
  const IntegrationStatusScreen({
    super.key,
    required this.sessionId,
    this.gateway,
    this.onBack,
  });
  final String sessionId;
  final VoidCallback? onBack;
  final IntegrationGateway? gateway;
  @override
  State<IntegrationStatusScreen> createState() =>
      _IntegrationStatusScreenState();
}

class _IntegrationStatusScreenState extends State<IntegrationStatusScreen> {
  bool get mapboxConfigured => NovaMap.token.startsWith('pk.');
  String get mapProviderText => mapboxConfigured
      ? 'Mapbox Standard está configurado con un token público. La configuración no prueba por sí sola que el proveedor, la cuota y los permisos respondan; se debe validar su carga. Búsqueda real: Photon. Rutas viales: OSRM. Necesitan internet y reciben consultas/coordenadas sin identidad de perfil.'
      : 'Mapa web: MapLibre y OpenFreeMap. Búsqueda real: Photon. Rutas viales: OSRM. Necesitan internet; comprobar la API no garantiza que esos proveedores estén disponibles. Las búsquedas y coordenadas se envían al proveedor, sin identidad de perfil.';
  String get pendingProvidersText => mapboxConfigured
      ? 'SMS, Apple y Google requieren cuentas, configuración y credenciales del proveedor. Actualmente la identidad es demo. El token público de Mapbox está configurado, pero falta validar el proveedor en ejecución. Nunca pegues claves secretas aquí o en el chat. Consulta .env.example y README.md.'
      : 'SMS, Apple, Google y Mapbox Standard requieren cuentas, configuración y credenciales del proveedor. Actualmente la identidad es demo. El mapa web disponible usa OpenFreeMap. Nunca pegues claves secretas aquí o en el chat. Consulta .env.example y README.md.';
  late final IntegrationGateway gateway =
      widget.gateway ?? LocalIntegrationGateway();
  IntegrationHealth? health;
  LocationPermission? permission;
  bool loading = false, clearing = false;
  String? error, locationError, clearStatus;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
      locationError = null;
    });
    IntegrationHealth? result;
    LocationPermission? location;
    String? failure, permissionFailure;
    try {
      result = await gateway.health();
    } catch (_) {
      failure =
          'No pudimos conectar con la API local. Comprueba que el servidor del puerto 8788 esté iniciado y vuelve a intentar.';
    }
    try {
      location = await gateway.locationPermission();
    } catch (_) {
      permissionFailure =
          'El navegador no pudo consultar este permiso. Puedes seguir usando puntos manuales.';
    }
    if (!mounted) return;
    setState(() {
      health = result;
      permission = location;
      error = failure;
      locationError = permissionFailure;
      loading = false;
    });
  }

  Future<void> clearPlaces() async {
    if (clearing) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Borrar destinos guardados'),
        content: const Text(
          'Se eliminarán recientes, Casa y Trabajo de este perfil en este navegador. Tu sesión, reservas y datos Driver permanecerán disponibles.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Conservar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar destinos'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() {
      clearing = true;
      clearStatus = null;
    });
    try {
      await clearSessionPlaces(widget.sessionId);
      if (mounted) {
        setState(() => clearStatus = 'Destinos de este perfil eliminados.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => clearStatus =
              'No pudimos eliminar los destinos. Intenta de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => clearing = false);
    }
  }

  String get permissionText => switch (permission) {
    LocationPermission.always || LocationPermission.whileInUse =>
      'Ubicación autorizada al usar el navegador.',
    LocationPermission.deniedForever =>
      'Ubicación bloqueada. Puedes cambiarla desde los permisos del navegador o elegir puntos manualmente.',
    LocationPermission.denied =>
      'Ubicación sin autorizar. No es necesaria para elegir puntos manualmente.',
    _ => 'Ubicación sin estado disponible. Puedes elegir puntos manualmente.',
  };
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: widget.onBack == null
          ? null
          : IconButton(
              tooltip: 'Volver a Rider',
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back),
            ),
      title: const Text('Conexiones y datos locales'),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Tu entorno, con claridad.',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 12),
              const Text(
                'Las comprobaciones de esta pantalla no solicitan ubicación ni envían documentos, SMS o pagos.',
              ),
              const SizedBox(height: 24),
              _StatusCard(
                title: 'Servidor local',
                icon: health != null
                    ? Icons.check_circle_outline
                    : Icons.cloud_off_outlined,
                child: loading
                    ? const LinearProgressIndicator(
                        semanticsLabel: 'Comprobando API',
                      )
                    : Text(
                        error ??
                            'API local conectada. Reservas de prueba; sin cobros ni despacho real.',
                      ),
              ),
              const SizedBox(height: 12),
              NovaButton(
                onPressed: loading ? null : refresh,
                child: const Text('Revisar conexión'),
              ),
              const SizedBox(height: 20),
              _StatusCard(
                title: 'Ubicación del navegador',
                icon: Icons.my_location,
                child: Text(locationError ?? permissionText),
              ),
              const SizedBox(height: 20),
              _StatusCard(
                title: 'Cartografía y rutas',
                icon: Icons.map_outlined,
                child: Text(mapProviderText),
              ),
              const SizedBox(height: 20),
              _StatusCard(
                title: 'Integraciones pendientes',
                icon: Icons.settings_outlined,
                child: Text(pendingProvidersText),
              ),
              const SizedBox(height: 20),
              _StatusCard(
                title: 'Driver y operaciones',
                icon: Icons.drive_eta_outlined,
                child: Text(
                  health?.driverSandbox == true
                      ? 'NOVA Driver está habilitado en sandbox local. La revisión de documentos y las solicitudes de prueba no verifican identidad ni asignan pasajeros reales.'
                      : 'La API no anuncia todavía la capacidad Driver en esta comprobación. La disponibilidad real, pagos y despacho necesitan fases e integraciones posteriores.',
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Tus destinos en este navegador',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Puedes borrar recientes y favoritos de este perfil. Esta acción no borra reservas, documentos de prueba ni tu sesión.',
              ),
              const SizedBox(height: 12),
              NovaButton(
                onPressed: clearing ? null : clearPlaces,
                secondary: true,
                child: const Text('Borrar recientes y favoritos'),
              ),
              if (clearStatus != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(liveRegion: true, child: Text(clearStatus!)),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.title,
    required this.icon,
    required this.child,
  });
  final String title;
  final IconData icon;
  final Widget child;
  @override
  Widget build(BuildContext context) => NovaSurface(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}
