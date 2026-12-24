import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_map_engine/nova_map_engine.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'driver_api.dart';
import 'driver_controller.dart';
import 'driver_forms.dart';
import 'driver_widgets.dart';

class DriverScreen extends StatefulWidget {
  const DriverScreen({
    super.key,
    required this.sessionId,
    required this.riderName,
    this.onRider,
    this.api,
    this.tripsPanel,
    this.balancePanel,
  });
  final String sessionId, riderName;
  final VoidCallback? onRider;
  final DriverGateway? api;
  final Widget? tripsPanel;
  final Widget? balancePanel;
  @override
  State<DriverScreen> createState() => _DriverScreenState();
}

class _DriverScreenState extends State<DriverScreen> {
  late final DriverController state = DriverController(
    widget.api ?? DriverApi(widget.sessionId),
  );
  final map = NovaMapController();
  Timer? heartbeat, ticker;
  int tab = 0;
  bool perspective = true;
  String? mapError;
  @override
  void initState() {
    super.initState();
    unawaited(state.load());
    heartbeat = Timer.periodic(
      const Duration(seconds: 20),
      (_) => state.heartbeat(),
    );
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && (tab == 0 || tab == 2)) setState(() {});
    });
  }

  @override
  void dispose() {
    heartbeat?.cancel();
    ticker?.cancel();
    state.dispose();
    map.dispose();
    super.dispose();
  }

  DriverJson? value(String name) => state.data?[name] is Map
      ? Map<String, dynamic>.from(state.data![name] as Map)
      : null;
  Future<void> form(String title, String path, List<DriverField> fields) async {
    final result = await showDriverForm(context, title: title, fields: fields);
    if (result != null && mounted) await state.change(path, result);
  }

  Future<void> profile() async {
    final p = value('profile');
    await form('Perfil de conductor de prueba', 'profile', [
      DriverField(
        'firstName',
        'Nombre',
        p?['firstName'] as String? ?? widget.riderName,
      ),
      DriverField(
        'lastName',
        'Apellidos',
        p?['lastName'] as String? ?? 'Prueba',
      ),
      DriverField(
        'phone',
        'Teléfono ficticio',
        p?['phone'] as String? ?? '+529991234567',
      ),
      const DriverField(
        'city',
        'Ciudad',
        'merida',
        options: {'merida': 'Mérida, Yucatán'},
      ),
    ]);
  }

  Future<void> vehicle() async {
    final v = value('vehicle');
    await form('Vehículo de prueba', 'vehicle', [
      DriverField('make', 'Marca', v?['make'] as String? ?? 'NOVA'),
      DriverField('model', 'Modelo', v?['model'] as String? ?? 'Demo'),
      DriverField('year', 'Año', '${v?['year'] ?? 2024}', number: true),
      DriverField(
        'plate',
        'Placas ficticias',
        v?['plate'] as String? ?? 'DEMO123',
      ),
      DriverField('color', 'Color', v?['color'] as String? ?? 'Plata'),
      DriverField('seats', 'Plazas', '${v?['seats'] ?? 4}', number: true),
      DriverField(
        'category',
        'Categoría',
        v?['category'] as String? ?? 'nova',
        options: const {
          'nova': 'NOVA Go',
          'comfort': 'NOVA Comfort',
          'xl': 'NOVA XL',
        },
      ),
    ]);
  }

  Future<void> preferences() async {
    final p = state.preferences;
    await form('Costos y objetivos estimados', 'preferences', [
      DriverField(
        'fuelKmPerLiter',
        'Rendimiento (km por litro)',
        '${p['fuelKmPerLiter'] ?? 12}',
        number: true,
      ),
      DriverField(
        'fuelPriceMinorPerLiter',
        'Combustible (MXN por litro)',
        ((p['fuelPriceMinorPerLiter'] as num? ?? 2400) / 100).toStringAsFixed(
          2,
        ),
        number: true,
        money: true,
      ),
      DriverField(
        'maintenanceMinorPerKm',
        'Mantenimiento (MXN por km)',
        ((p['maintenanceMinorPerKm'] as num? ?? 100) / 100).toStringAsFixed(2),
        number: true,
        money: true,
      ),
      DriverField(
        'fixedCostMinorPerHour',
        'Costos fijos (MXN por hora)',
        ((p['fixedCostMinorPerHour'] as num? ?? 3000) / 100).toStringAsFixed(2),
        number: true,
        money: true,
      ),
      DriverField(
        'commissionBasisPoints',
        'Comisión de prueba (%)',
        ((p['commissionBasisPoints'] as num? ?? 1500) / 100).toStringAsFixed(2),
        number: true,
        money: true,
      ),
      DriverField(
        'taxBasisPoints',
        'Impuesto estimado (%)',
        ((p['taxBasisPoints'] as num? ?? 0) / 100).toStringAsFixed(2),
        number: true,
        money: true,
      ),
      DriverField(
        'goalMinorDaily',
        'Objetivo diario (MXN)',
        ((p['goalMinorDaily'] as num? ?? 80000) / 100).toStringAsFixed(2),
        number: true,
        money: true,
      ),
    ]);
  }

  Future<void> leave() async {
    if (state.online) {
      final ok = await state.change('availability', {'online': false});
      if (!ok || !mounted) return;
    }
    if (widget.onRider != null) {
      widget.onRider!();
    } else if (mounted) {
      Navigator.maybePop(context);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: state,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text(
          'NOVA Driver',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: state.busy ? null : leave,
            child: const Text('Ir a Rider'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const DriverNotice(),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < 5; i++)
                        ChoiceChip(
                          label: Text(
                            [
                              'Inicio',
                              'Expediente',
                              'Solicitudes',
                              'Ganancias',
                              'Preferencias',
                            ][i],
                          ),
                          selected: tab == i,
                          onSelected: (_) => setState(() => tab = i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (state.error != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        state.error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: state.busy ? null : state.load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reintentar conexión'),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (state.busy)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Guardando información local',
                    ),
                  if (state.data == null) ...[
                    const SizedBox(height: 40),
                    const Text('Preparando tu espacio de conductor…'),
                    const SizedBox(height: 40),
                  ] else
                    ...switch (tab) {
                      0 => _home(),
                      1 => _dossier(),
                      2 => _requests(),
                      3 => _earnings(),
                      _ => _preferences(),
                    },
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  List<Widget> _home() => [
    Text(
      'Tu ciudad. Tu siguiente paso.',
      style: Theme.of(context).textTheme.headlineMedium,
    ),
    const SizedBox(height: 12),
    Text(
      'Hola, ${value('profile')?['firstName'] ?? widget.riderName}. Tu disponibilidad pertenece únicamente a este laboratorio local.',
    ),
    const SizedBox(height: 20),
    LayoutBuilder(
      builder: (context, c) {
        final controls = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NovaSurface(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    state.online ? 'Disponible en simulación' : 'Desconectado',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'No recibes solicitudes reales. La disponibilidad vence si cierras esta pantalla o se pierde la conexión.',
                  ),
                  const SizedBox(height: 16),
                  NovaButton(
                    onPressed: state.busy || (!state.eligible && !state.online)
                        ? null
                        : () => state.change('availability', {
                            'online': !state.online,
                          }),
                    child: Text(
                      state.online ? 'Desconectarme' : 'Conectarme en prueba',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (final reason
                in ((state.data?['eligibility'] as Map?)?['reasons'] as List? ??
                    []))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $reason'),
              ),
            if (!state.eligible)
              TextButton(
                onPressed: () => setState(() => tab = 1),
                child: const Text('Completar expediente'),
              ),
            const SizedBox(height: 12),
            DriverMetric(
              label: 'Ganancia operativa estimada · hoy',
              value: driverMoney(
                (state.data?['earnings'] as Map?)?['operatingProfitMinor']
                    as num?,
              ),
              detail: 'Sin viajes operativos ni saldo retirable',
            ),
          ],
        );
        return c.maxWidth >= 850
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 350, child: controls),
                  const SizedBox(width: 20),
                  Expanded(child: _map()),
                ],
              )
            : Column(children: [controls, const SizedBox(height: 20), _map()]);
      },
    ),
    const SizedBox(height: 20),
    const Text(
      'Tu seguridad empieza con información clara. La aprobación demo no acredita identidad, licencia, seguro ni aptitud para conducir.',
    ),
  ];
  Widget _map() => SizedBox(
    height: 330,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        children: [
          Positioned.fill(
            child: NovaMap(
              controller: map,
              onExplore: () {},
              onFailure: (message) {
                if (mounted) setState(() => mapError = message);
              },
            ),
          ),
          Positioned(
            left: 12,
            top: 12,
            right: 70,
            child: PointerInterceptor(
              child: NovaSurface(
                padding: const EdgeInsets.all(10),
                child: Text(
                  mapError ?? 'Mérida · sin ubicaciones de otros conductores',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
          ),
          Positioned(
            right: 12,
            top: 12,
            child: PointerInterceptor(
              child: IconButton.filled(
                tooltip: 'Cambiar perspectiva Driver',
                onPressed: () async {
                  perspective = !perspective;
                  await map.setPerspective(perspective);
                  if (mounted) setState(() {});
                },
                icon: Text(perspective ? '2D' : '3D'),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  List<Widget> _dossier() {
    final p = value('profile'),
        v = value('vehicle'),
        verification = value('verification');
    final docs = state.data?['documents'] as List? ?? [];
    final status = verification?['status'] as String?;
    return [
      Text(
        'Tu expediente de prueba',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 12),
      const Text(
        'Solo se registran datos ficticios y documentos de ejemplo. No subas identificaciones, licencias ni pólizas personales.',
      ),
      const SizedBox(height: 20),
      _step(
        '1. Perfil',
        p == null ? 'Pendiente' : '${p['firstName']} ${p['lastName']}',
        p == null ? 'Crear perfil de conductor' : 'Editar perfil',
        profile,
      ),
      const SizedBox(height: 12),
      _step(
        '2. Vehículo',
        v == null ? 'Pendiente' : '${v['make']} ${v['model']} · ${v['plate']}',
        v == null ? 'Registrar vehículo' : 'Editar vehículo',
        vehicle,
      ),
      const SizedBox(height: 12),
      NovaSurface(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '3. Documentos sintéticos',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            for (final raw in docs) ...[
              Text(
                '${(raw as Map)['name'] ?? raw['kind'] ?? 'Documento de ejemplo'} · ${raw['synthetic'] == false ? 'Sin verificar' : 'ejemplo sin validez'}',
              ),
              Text(
                'Vigencia de prueba: ${driverDate(raw['expiresAt'])}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
            ],
            NovaButton(
              onPressed: state.busy
                  ? null
                  : () => state.change('documents/demo'),
              secondary: true,
              child: const Text('Cargar documentos de ejemplo'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      Text(
        'Revisión: ${driverStatus(status)}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (verification?['reason'] != null) Text('${verification!['reason']}'),
      const SizedBox(height: 12),
      if (status != 'SUBMITTED' && status != 'DEMO_APPROVED')
        NovaButton(
          onPressed: state.busy || p == null || v == null || docs.length < 3
              ? null
              : () => state.change('verification/submit'),
          child: const Text('Enviar expediente de prueba'),
        ),
      if (status == 'SUBMITTED') ...[
        const DriverNotice(
          text:
              'Simulación de revisión local. Ninguna autoridad ni persona ha comprobado estos documentos.',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton(
              onPressed: state.busy
                  ? null
                  : () => state.change('verification/demo-review', {
                      'decision': 'approve',
                    }),
              child: const Text('Aprobar revisión demo'),
            ),
            OutlinedButton(
              onPressed: state.busy
                  ? null
                  : () => state.change('verification/demo-review', {
                      'decision': 'reject',
                    }),
              child: const Text('Rechazar revisión demo'),
            ),
          ],
        ),
      ],
      if (status == 'DEMO_APPROVED') ...[
        const DriverNotice(
          text:
              'Aprobación demo guardada. Puedes probar la disponibilidad; no estás habilitado para prestar servicios reales.',
        ),
        TextButton(
          onPressed: () => setState(() => tab = 0),
          child: const Text('Volver a Inicio'),
        ),
      ],
    ];
  }

  Widget _step(
    String title,
    String detail,
    String action,
    VoidCallback callback,
  ) => NovaSurface(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(detail),
        const SizedBox(height: 12),
        NovaButton(
          onPressed: state.busy ? null : callback,
          secondary: true,
          child: Text(action),
        ),
      ],
    ),
  );
  List<Widget> _requests() => [
    Text('Solicitudes', style: Theme.of(context).textTheme.headlineMedium),
    const SizedBox(height: 12),
    const Text(
      'Sin despacho ni solicitudes de pasajeros reales. Genera un escenario explícito para revisar la información antes de aceptar.',
    ),
    if (widget.tripsPanel != null) ...[
      const SizedBox(height: 22),
      widget.tripsPanel!,
      const SizedBox(height: 22),
      const Divider(),
      const SizedBox(height: 18),
    ],
    const SizedBox(height: 18),
    NovaButton(
      onPressed: state.busy || !state.online
          ? null
          : () => state.change('requests/demo'),
      child: const Text('Generar solicitud de prueba'),
    ),
    if (!state.online)
      const Padding(
        padding: EdgeInsets.only(top: 10),
        child: Text('Conéctate en Inicio después de completar el expediente.'),
      ),
    const SizedBox(height: 20),
    if (state.offers.isEmpty)
      const NovaEmptyState(
        title: 'Todo en calma',
        message:
            'No tienes solicitudes locales. No se muestran pasajeros inventados como si fueran reales.',
      ),
    for (final offer in state.offers)
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DriverRequestCard(
          offer: offer,
          busy: state.busy,
          onDecision: (decision) => state.change(
            'requests/${Uri.encodeComponent(offer['id'] as String)}/decision',
            {'decision': decision},
          ),
        ),
      ),
  ];
  List<Widget> _earnings() => [
    if (widget.balancePanel != null) ...[
      widget.balancePanel!,
      const SizedBox(height: 20),
    ],
    Text(
      'Ganancias con claridad',
      style: Theme.of(context).textTheme.headlineMedium,
    ),
    const SizedBox(height: 12),
    const Text(
      'Sin pagos, liquidaciones ni saldo disponible. Puedes cargar cifras sintéticas para revisar el cálculo de rentabilidad.',
    ),
    const SizedBox(height: 16),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in const {
          'day': 'Hoy',
          'week': 'Semana',
          'month': 'Mes',
        }.entries)
          ChoiceChip(
            label: Text(entry.value),
            selected: state.period == entry.key,
            onSelected: state.busy
                ? null
                : (_) => state.selectPeriod(entry.key),
          ),
      ],
    ),
    const SizedBox(height: 18),
    if (state.earningsData != null) DriverEarnings(data: state.earningsData!),
    const SizedBox(height: 20),
    Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        FilledButton(
          onPressed: state.busy ? null : () => state.change('earnings/demo'),
          child: const Text('Cargar escenario financiero demo'),
        ),
        OutlinedButton(
          onPressed: state.busy
              ? null
              : () => state.change('earnings/reset-demo'),
          child: const Text('Limpiar escenario demo'),
        ),
        TextButton.icon(
          onPressed: () {
            final d = state.earningsData;
            Clipboard.setData(
              ClipboardData(
                text:
                    'NOVA Driver · cifras de prueba · ${state.period}\nBruto: ${driverMoney(d?['grossMinor'] as num?)}\nGanancia operativa estimada: ${driverMoney(d?['operatingProfitMinor'] as num?)}\nSin ganancias reales ni garantizadas.',
              ),
            );
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Resumen de prueba copiado.')),
            );
          },
          icon: const Icon(Icons.copy_outlined),
          label: const Text('Copiar resumen'),
        ),
      ],
    ),
  ];
  List<Widget> _preferences() {
    final p = state.preferences;
    return [
      Text(
        'Tu operación, tus números',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 12),
      const Text(
        'Estas variables alimentan estimaciones. Los costos reales, impuestos y disponibilidad deben verificarse por separado.',
      ),
      const SizedBox(height: 20),
      DriverValueLine(
        label: 'Rendimiento del vehículo',
        value: '${p['fuelKmPerLiter'] ?? 12} km/l',
      ),
      DriverValueLine(
        label: 'Precio de combustible',
        value: '${driverMoney(p['fuelPriceMinorPerLiter'] as num?)} / l',
      ),
      DriverValueLine(
        label: 'Mantenimiento',
        value: '${driverMoney(p['maintenanceMinorPerKm'] as num?)} / km',
      ),
      DriverValueLine(
        label: 'Costos fijos',
        value: '${driverMoney(p['fixedCostMinorPerHour'] as num?)} / hora',
      ),
      DriverValueLine(
        label: 'Objetivo diario',
        value: driverMoney(p['goalMinorDaily'] as num?),
      ),
      DriverValueLine(
        label: 'Comisión del escenario',
        value:
            '${((p['commissionBasisPoints'] as num? ?? 1500) / 100).toStringAsFixed(1)} %',
      ),
      const SizedBox(height: 20),
      NovaButton(
        onPressed: state.busy ? null : preferences,
        child: const Text('Configurar costos y objetivo'),
      ),
    ];
  }
}
