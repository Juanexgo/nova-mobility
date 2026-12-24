import 'dart:async';
import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'trip_api.dart';
import 'navigation_screen.dart';
import 'live_activity.dart';

/// Driver-side trip offers and active-trip controls. Polls the local API while
/// mounted; every state change is confirmed by the server response.
class DriverTripsPanel extends StatefulWidget {
  const DriverTripsPanel({
    super.key,
    required this.sessionId,
    this.api,
    this.poll = const Duration(seconds: 4),
  });
  final String sessionId;
  final TripGateway? api;
  final Duration poll;
  @override
  State<DriverTripsPanel> createState() => _DriverTripsPanelState();
}

class _DriverTripsPanelState extends State<DriverTripsPanel> {
  late final TripGateway api = widget.api ?? TripApi(sessionId: widget.sessionId);
  final pin = TextEditingController();
  DriverTrips? data;
  Timer? timer;
  bool busy = false, loaded = false;
  String? error;
  final liveActivity = LiveActivityService();
  String? _liveTripId, _liveStatus;

  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(widget.poll, (_) => refresh(silent: true));
  }

  @override
  void dispose() {
    timer?.cancel();
    pin.dispose();
    super.dispose();
  }

  String _liveInstruction(String status) => switch (status) {
    'DRIVER_ASSIGNED' => 'Dirígete al punto de recogida',
    'DRIVER_EN_ROUTE' => 'En camino al pasajero',
    'DRIVER_ARRIVED' => 'Esperando verificación del pasajero',
    'PASSENGER_VERIFIED' => 'Pasajero verificado · inicia el viaje',
    'IN_PROGRESS' => 'Viaje en curso hacia el destino',
    _ => 'Viaje de prueba',
  };

  /// Mirrors the active trip into an iOS Live Activity when available.
  /// On other platforms the service is a no-op.
  void _syncLiveActivity() {
    final active = data?.activeTrip;
    if (active == null) {
      final id = _liveTripId;
      if (id != null) {
        _liveTripId = null;
        _liveStatus = null;
        unawaited(liveActivity.end(id).catchError((_) => false));
      }
      return;
    }
    final progress = LiveActivityProgress(
      status: tripStatusLabel(active.status),
      instruction: _liveInstruction(active.status),
      remainingKilometers: active.distanceMeters / 1000,
      remainingMinutes: (active.durationSeconds / 60).ceil(),
      driverName: 'Conductor de prueba',
    );
    if (_liveTripId != active.id) {
      _liveTripId = active.id;
      _liveStatus = active.status;
      unawaited(
        liveActivity
            .start(
              tripID: active.id,
              origin: active.originLabel,
              destination: active.destinationLabel,
              progress: progress,
            )
            .catchError((_) => null),
      );
    } else if (_liveStatus != active.status) {
      _liveStatus = active.status;
      unawaited(
        liveActivity
            .update(tripID: active.id, progress: progress)
            .catchError((_) => false),
      );
    }
  }

  Future<void> refresh({bool silent = false}) async {
    if (busy) return;
    busy = true;
    if (!silent && mounted) setState(() => error = null);
    try {
      final next = await api.driverView();
      if (mounted) {
        setState(() {
          data = next;
          loaded = true;
          error = null;
        });
        _syncLiveActivity();
      }
    } catch (e) {
      if (mounted && !silent) setState(() => error = tripError(e));
    } finally {
      busy = false;
    }
  }

  Future<void> decide(String id, String decision) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final next = await api.driverDecision(id, decision);
      if (mounted) {
        setState(() => data = next);
        _syncLiveActivity();
      }
    } catch (e) {
      if (mounted) setState(() => error = tripError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> act(String id, String action, {String? pinValue}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final next = await api.driverAction(id, action, pin: pinValue);
      if (mounted) {
        setState(() => data = next);
        _syncLiveActivity();
        pin.clear();
        if (action == 'complete') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Viaje de prueba completado. Ganancia sintética registrada en Ganancias.'),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = tripError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final offers = data?.offers ?? const <DriverOffer>[];
    final active = data?.activeTrip;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Viajes de prueba', style: theme.textTheme.titleLarge),
            ),
            IconButton(
              tooltip: 'Actualizar viajes',
              onPressed: busy ? null : refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const Text(
          'Ofertas sintéticas de este laboratorio. Aceptar no asigna un pasajero real ni genera un cobro.',
          style: TextStyle(fontSize: 12),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          ),
        if (!loaded && data == null && error == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: LinearProgressIndicator(semanticsLabel: 'Consultando viajes de prueba'),
          ),
        for (final offer in offers) ...[
          const SizedBox(height: 14),
          _OfferCard(
            offer: offer,
            busy: busy,
            onDecision: (decision) => decide(offer.tripId, decision),
          ),
        ],
        if (active != null) ...[
          const SizedBox(height: 14),
          _ActiveCard(
            trip: active,
            busy: busy,
            pin: pin,
            onAction: (action, {pinValue}) =>
                act(active.id, action, pinValue: pinValue),
          ),
        ],
        if (loaded && offers.isEmpty && active == null)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Sin ofertas ni viaje activo. Conéctate en Inicio y solicita un viaje desde NOVA Rider en el mismo navegador.',
            ),
          ),
      ],
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.offer,
    required this.busy,
    required this.onDecision,
  });
  final DriverOffer offer;
  final bool busy;
  final ValueChanged<String> onDecision;
  @override
  Widget build(BuildContext context) {
    final estimate = offer.estimate;
    final seconds = offer.expiresAt.difference(DateTime.now()).inSeconds;
    return NovaSurface(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'OFERTA SINTÉTICA · SIN PASAJERO REAL',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Text(tripMoney(offer.fareMinor), style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text('${offer.originLabel} → ${offer.destinationLabel}'),
          const SizedBox(height: 10),
          _Value(label: 'Trayecto', value: '${(offer.distanceMeters / 1000).toStringAsFixed(1)} km · ${(offer.durationSeconds / 60).ceil()} min'),
          _Value(
            label: 'Recogida estimada',
            value: offer.pickupDistanceMeters == null
                ? 'Sin ubicación publicada por el conductor'
                : '${(offer.pickupDistanceMeters! / 1000).toStringAsFixed(1)} km · ${((offer.pickupEtaSeconds ?? 0) / 60).ceil()} min',
          ),
          const Divider(height: 20),
          _Value(label: 'Comisión estimada', value: tripMoney(estimate['commissionMinor'] as num?)),
          _Value(label: 'Combustible', value: tripMoney(estimate['fuelMinor'] as num?)),
          _Value(label: 'Mantenimiento', value: tripMoney(estimate['maintenanceMinor'] as num?)),
          _Value(label: 'Costos fijos', value: tripMoney(estimate['fixedCostMinor'] as num?)),
          _Value(label: 'Ganancia operativa estimada', value: tripMoney(estimate['operatingProfitMinor'] as num?)),
          _Value(label: 'Por km / por hora', value: '${tripMoney(estimate['profitPerKmMinor'] as num?)} · ${tripMoney(estimate['profitPerHourMinor'] as num?)}'),
          const SizedBox(height: 8),
          Text(
            seconds > 0 ? 'La oferta vence en ${seconds}s (hora del servidor al consultar).' : 'Oferta vencida; se actualizará al consultar.',
            style: const TextStyle(fontSize: 11),
          ),
          const Text(
            'Estimaciones del escenario, no ganancias garantizadas.',
            style: TextStyle(fontSize: 11),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton(
                onPressed: busy ? null : () => onDecision('accept'),
                child: const Text('Aceptar prueba'),
              ),
              OutlinedButton(
                onPressed: busy ? null : () => onDecision('reject'),
                child: const Text('Rechazar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({
    required this.trip,
    required this.busy,
    required this.pin,
    required this.onAction,
  });
  final TripView trip;
  final bool busy;
  final TextEditingController pin;
  final void Function(String action, {String? pinValue}) onAction;
  @override
  Widget build(BuildContext context) {
    final action = switch (trip.status) {
      'DRIVER_ASSIGNED' => ('enroute', 'Iniciar ruta al pasajero'),
      'DRIVER_EN_ROUTE' => ('arrived', 'Llegué al punto de recogida'),
      'PASSENGER_VERIFIED' => ('start', 'Iniciar viaje'),
      'IN_PROGRESS' => ('complete', 'Completar viaje'),
      _ => (null, null),
    };
    return NovaSurface(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('VIAJE ACTIVO · ${tripStatusLabel(trip.status)}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Text('${trip.originLabel} → ${trip.destinationLabel}'),
          const SizedBox(height: 8),
          _Value(label: 'Distancia', value: '${(trip.distanceMeters / 1000).toStringAsFixed(1)} km'),
          _Value(label: 'Duración estimada', value: '${(trip.durationSeconds / 60).ceil()} min'),
          _Value(label: 'Importe', value: tripMoney(trip.amountMinor)),
          _Value(label: 'Comisión', value: tripMoney(trip.commissionMinor)),
          _Value(label: 'Neto', value: tripMoney(trip.netMinor)),
          if (trip.status == 'DRIVER_ARRIVED') ...[
            const SizedBox(height: 12),
            TextField(
              controller: pin,
              maxLength: 4,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'PIN del pasajero',
                helperText: 'El pasajero lo ve en su pantalla.',
              ),
            ),
            NovaButton(
              onPressed: busy ? null : () => onAction('verify', pinValue: pin.text.trim()),
              child: const Text('Verificar pasajero'),
            ),
          ] else if (action.$1 != null)
            NovaButton(
              onPressed: busy ? null : () => onAction(action.$1!),
              child: Text(action.$2!),
            ),
          if (trip.routeCoordinates.length > 1) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => NavigationScreen(
                    originLabel: trip.originLabel,
                    destinationLabel: trip.destinationLabel,
                    routeCoordinates: trip.routeCoordinates,
                  ),
                ),
              ),
              icon: const Icon(Icons.navigation_outlined),
              label: const Text('Abrir navegación simulada'),
            ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Ningún pasajero real está en este vehículo. El PIN lo autoriza el servidor local.',
            style: TextStyle(fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _Value extends StatelessWidget {
  const _Value({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}
