import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import '../booking/booking.dart';
import 'package:geolocator/geolocator.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_map_engine/nova_map_engine.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.name,
    required this.onLogout,
    required this.onTheme,
    this.requestLocation = false,
    this.sessionId = '00000000000000000000000000000000',
    this.accountBuilder,
  });
  final String name, sessionId;
  final WidgetBuilder? accountBuilder;
  final bool requestLocation;
  final VoidCallback onLogout, onTheme;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final map = NovaMapController();
  final sheet = DraggableScrollableController();
  bool explored = false, expanded = false, threeD = true;
  int tab = 0;
  String? mapError;
  String pickup = 'Seleccionar punto de recogida';
  double? pickupLatitude, pickupLongitude;
  Future<void> book() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => BookingScreen(
          sessionId: widget.sessionId,
          riderName: widget.name,
          pickupLatitude: pickupLatitude,
          pickupLongitude: pickupLongitude,
        ),
      ),
    );
    if (mounted) {
      setState(() => explored = false);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.requestLocation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          locate();
        }
      });
    }
  }

  @override
  void dispose() {
    sheet.dispose();
    map.dispose();
    super.dispose();
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  Future<void> locate() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) {
          return;
        }
        message(
          'Ubicación no autorizada. Puedes seleccionar la recogida manualmente.',
        );
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      await map.recenter(position.latitude, position.longitude);
      if (mounted) {
        setState(() {
          pickup = 'Ubicación actual disponible';
          pickupLatitude = position.latitude;
          pickupLongitude = position.longitude;
        });
      }
    } catch (_) {
      if (mounted) {
        message(
          'No se pudo obtener tu ubicación. Puedes elegirla manualmente.',
        );
      }
    }
  }

  Future<void> manualPickup() async {
    final lat = TextEditingController();
    final lon = TextEditingController();
    final result = await showDialog<List<double>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Punto de recogida manual'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Introduce coordenadas o utiliza el mapa y el buscador del planificador de viaje.',
            ),
            TextField(
              controller: lat,
              decoration: const InputDecoration(labelText: 'Latitud'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
            TextField(
              controller: lon,
              decoration: const InputDecoration(labelText: 'Longitud'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              final a = double.tryParse(lat.text);
              final b = double.tryParse(lon.text);
              if (a != null && b != null && a.abs() <= 90 && b.abs() <= 180) {
                Navigator.pop(context, [a, b]);
              }
            },
            child: const Text('Usar punto'),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    lat.dispose();
    lon.dispose();
    if (!mounted) {
      return;
    }
    if (result != null) {
      await map.recenter(result[0], result[1]);
      if (mounted) {
        setState(() {
          pickup = 'Punto manual seleccionado';
          pickupLatitude = result[0];
          pickupLongitude = result[1];
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: NovaMap(
              controller: map,
              onExplore: () => setState(() => explored = true),
              onPick: (point) {
                map.recenter(point.latitude, point.longitude);
                setState(() {
                  pickupLatitude = point.latitude;
                  pickupLongitude = point.longitude;
                  pickup = 'Punto del mapa seleccionado';
                });
              },
              onFailure: (s) {
                if (mounted) {
                  setState(() => mapError = s);
                }
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _OverlaySurface(
                          padding: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Hola, ${widget.name}',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const Text('Mérida, Yucatán · entorno local'),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      PointerInterceptor(
                        child: IconButton.filled(
                          tooltip: 'Cuenta',
                          onPressed: () => setState(() => tab = 3),
                          icon: const Icon(Icons.person_outline),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!NovaMap.available)
                    const _OverlaySurface(
                      padding: EdgeInsets.zero,
                      child: Padding(
                        padding: EdgeInsets.all(10),
                        child: Text(
                          'DEMO · Ilustración urbana, no mapa real',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  if (NovaMap.available)
                    _OverlaySurface(
                      padding: EdgeInsets.all(8),
                      child: Text(
                        NovaMap.token.isEmpty
                            ? 'Mapa real · OpenFreeMap / OSM · alturas orientativas'
                            : 'Mapbox Standard · token público configurado',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  if (mapError != null)
                    _OverlaySurface(
                      padding: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text(mapError!),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _OverlaySurface(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          IconButton(
                            tooltip: threeD ? 'Cambiar a 2D' : 'Cambiar a 3D',
                            onPressed: () async {
                              setState(() => threeD = !threeD);
                              await map.setPerspective(threeD);
                              if (mounted) {
                                setState(() {});
                              }
                            },
                            icon: ExcludeSemantics(
                              child: Text(
                                threeD ? '2D' : '3D',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Usar mi ubicación',
                            onPressed: locate,
                            icon: const Icon(Icons.my_location),
                          ),
                          IconButton(
                            tooltip: 'Cambiar tema',
                            onPressed: widget.onTheme,
                            icon: Icon(
                              dark
                                  ? Icons.light_mode_outlined
                                  : Icons.dark_mode_outlined,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Restaurar panel',
                            onPressed: () => setState(() => explored = false),
                            icon: const Icon(Icons.keyboard_arrow_up),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (tab == 0)
            NotificationListener<DraggableScrollableNotification>(
              onNotification: (n) {
                final next = n.extent > .4;
                if (next != expanded) {
                  setState(() => expanded = next);
                }
                return false;
              },
              child: DraggableScrollableSheet(
                controller: sheet,
                initialChildSize: .34,
                minChildSize: .22,
                maxChildSize: .78,
                snap: true,
                snapSizes: const [.34, .78],
                builder: (context, scroll) => PointerInterceptor(
                  child: Container(
                    margin: EdgeInsets.only(
                      right: MediaQuery.sizeOf(context).width >= 1000
                          ? MediaQuery.sizeOf(context).width - 460
                          : 0,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(32),
                      ),
                    ),
                    child: ListView(
                      controller: scroll,
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 110),
                      children: [
                        Center(
                          child: Container(
                            width: 34,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.grey,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          '¿A dónde vamos?',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 16),
                        Semantics(
                          button: true,
                          label: 'Buscar destino',
                          onTap: book,
                          excludeSemantics: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: book,
                            child: _OverlaySurface(
                              padding: EdgeInsets.zero,
                              child: const Padding(
                                padding: EdgeInsets.all(18),
                                child: Row(
                                  children: [
                                    Icon(Icons.search),
                                    SizedBox(width: 12),
                                    Expanded(child: Text('Buscar destino')),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Material(
                          type: MaterialType.transparency,
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.trip_origin),
                            title: Text(pickup),
                            subtitle: const Text(
                              'También puedes usar coordenadas',
                            ),
                            onTap: manualPickup,
                          ),
                        ),
                        const Divider(),
                        const Text(
                          'TU CIUDAD, A TU RITMO',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Planea una ruta y revisa el precio antes de confirmar. Las reservas de este entorno son de prueba: no asignan conductores ni realizan cobros.',
                        ),
                        const SizedBox(height: 16),
                        TextButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const Scaffold(
                                body: SafeArea(child: NovaGallery()),
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.palette_outlined),
                          label: const Text('Explorar sistema de diseño'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (tab != 0)
            Positioned(
              left: 16,
              right: 16,
              bottom: 100,
              top: 180,
              child: _OverlaySurface(
                padding: EdgeInsets.zero,
                child: tab == 1
                    ? BookingActivity(sessionId: widget.sessionId)
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: tab == 3
                            ? widget.accountBuilder?.call(context) ??
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.name,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.headlineMedium,
                                      ),
                                      const SizedBox(height: 16),
                                      const Text(
                                        'Sesión de desarrollo · no se realizan pagos ni viajes.',
                                      ),
                                      const SizedBox(height: 20),
                                      NovaButton(
                                        onPressed: widget.onTheme,
                                        child: const Text('Cambiar tema'),
                                      ),
                                      const SizedBox(height: 12),
                                      NovaButton(
                                        onPressed: widget.onLogout,
                                        secondary: true,
                                        child: const Text('Cerrar sesión'),
                                      ),
                                    ],
                                  )
                            : NovaEmptyState(
                                title: tab == 1
                                    ? 'Tu próxima historia'
                                    : 'Tus pagos, con claridad',
                                message: tab == 1
                                    ? 'Todavía no hay reservas locales.'
                                    : 'Los métodos de pago se integrarán en sandbox en la fase 5.',
                              ),
                      ),
              ),
            ),
          if (MediaQuery.viewInsetsOf(context).bottom == 0 &&
              ((!explored && !expanded) || tab != 0))
            Positioned(
              left: 24,
              right: MediaQuery.sizeOf(context).width >= 1000
                  ? MediaQuery.sizeOf(context).width - 454
                  : 24,
              bottom: 16 + MediaQuery.paddingOf(context).bottom,
              child: _OverlaySurface(
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    children: [
                      for (var i = 0; i < 4; i++)
                        Expanded(
                          child: Semantics(
                            selected: tab == i,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => setState(() => tab = i),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      [
                                        Icons.north_east,
                                        Icons.history,
                                        Icons.credit_card,
                                        Icons.person_outline,
                                      ][i],
                                      color: tab == i
                                          ? const Color(0xff2563eb)
                                          : null,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      [
                                        'Viajar',
                                        'Actividad',
                                        'Pagos',
                                        'Cuenta',
                                      ][i],
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: tab == i
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OverlaySurface extends StatelessWidget {
  const _OverlaySurface({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => PointerInterceptor(
    child: NovaSurface(padding: padding, child: child),
  );
}
