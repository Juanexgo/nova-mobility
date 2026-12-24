import 'dart:async';
import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import '../payments/payment_api.dart';
import '../safety/safety_api.dart';
import '../safety/safety_screen.dart';
import 'realtime_client.dart';
import 'trip_api.dart';

/// Rider view of one sandbox trip: searching, assigned, in progress or done.
class TripScreen extends StatefulWidget {
  const TripScreen({
    super.key,
    required this.sessionId,
    required this.api,
    required this.initial,
    this.realtime,
    this.payments,
    this.poll = const Duration(seconds: 3),
  });
  final String sessionId;
  final TripGateway api;
  final TripView initial;
  final RealtimeClient? realtime;
  final PaymentGateway? payments;
  final Duration poll;
  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  late TripView trip = widget.initial;
  Timer? _timer;
  StreamSubscription<RealtimeEvent>? _events;
  String? _error, _paymentError;
  bool _busy = false, _paymentBusy = false;
  TripPayment? _payment;

  @override
  void initState() {
    super.initState();
    _schedule();
    if (trip.status == 'COMPLETED') _loadPayment();
    final realtime = widget.realtime;
    if (realtime != null) {
      realtime.connect();
      _events = realtime.events.listen((event) {
        if (event.tripId == null || event.tripId == trip.id) refresh();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _events?.cancel();
    widget.realtime?.dispose();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    if (trip.active) _timer = Timer.periodic(widget.poll, (_) => refresh());
  }

  Future<void> refresh() async {
    if (_busy) return;
    _busy = true;
    try {
      final next = await widget.api.get(trip.id);
      if (!mounted) return;
      setState(() {
        trip = next;
        _error = null;
      });
      if (next.status == 'COMPLETED' && _payment == null) _loadPayment();
    } catch (error) {
      if (mounted) setState(() => _error = tripError(error));
    } finally {
      _busy = false;
      if (mounted) _schedule();
    }
  }

  Future<void> _loadPayment() async {
    final gateway = widget.payments;
    if (gateway == null) return;
    try {
      final all = await gateway.list();
      for (final item in all) {
        if (item.tripId == trip.id) {
          if (mounted) setState(() => _payment = item);
          return;
        }
      }
    } catch (_) {
      /* The payment panel stays available to retry by creating the payment. */
    }
  }

  Future<void> _pay(String method) async {
    final gateway = widget.payments;
    if (gateway == null || _paymentBusy) return;
    setState(() {
      _paymentBusy = true;
      _paymentError = null;
    });
    try {
      final created = await gateway.create(trip.id, method);
      final captured = created.captured ? created : await gateway.capture(created.id);
      if (mounted) setState(() => _payment = captured);
    } catch (error) {
      if (mounted) setState(() => _paymentError = paymentError(error));
    } finally {
      if (mounted) setState(() => _paymentBusy = false);
    }
  }

  Future<void> _refund() async {
    final gateway = widget.payments;
    final payment = _payment;
    if (gateway == null || payment == null || _paymentBusy) return;
    setState(() {
      _paymentBusy = true;
      _paymentError = null;
    });
    try {
      final refunded = await gateway.refund(payment.id);
      if (mounted) setState(() => _payment = refunded);
    } catch (error) {
      if (mounted) setState(() => _paymentError = paymentError(error));
    } finally {
      if (mounted) setState(() => _paymentBusy = false);
    }
  }

  Future<void> _cancel() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final next = await widget.api.cancel(trip.id);
      if (!mounted) return;
      setState(() {
        trip = next;
        _error = null;
      });
      if (next.status == 'COMPLETED' && _payment == null) _loadPayment();
    } catch (error) {
      if (mounted) setState(() => _error = tripError(error));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _schedule();
      }
    }
  }

  String _hint(TripView trip) => switch (trip.status) {
    'SEARCHING_DRIVER' =>
      'Buscando un conductor de prueba conectado en este laboratorio local.',
    'DRIVER_ASSIGNED' => 'Tu conductor de prueba va a salir hacia el punto de recogida.',
    'DRIVER_EN_ROUTE' => 'Sigue el avance; el conductor se dirige a ti.',
    'DRIVER_ARRIVED' => 'El conductor llegó. Comparte tu PIN en persona para verificarlo.',
    'PASSENGER_VERIFIED' => 'Pasajero verificado por el servidor. El viaje puede iniciar.',
    'IN_PROGRESS' => 'Viaje en curso. Sin cobro ni conductor real.',
    'COMPLETED' => 'Viaje completado en simulación. No hubo cobro real.',
    'CANCELLED' => 'Viaje cancelado. No se generó cargo.',
    'EXPIRED' => 'Ningún conductor de prueba respondió. Puedes solicitarlo de nuevo.',
    _ => 'Estado informado por el servidor.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final completed = trip.status == 'COMPLETED';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Viaje de prueba'),
        actions: [
          IconButton(
            tooltip: 'Seguridad y soporte',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => SafetyScreen(
                  sessionId: widget.sessionId,
                  tripId: trip.id,
                  api: SafetyApi(sessionId: widget.sessionId),
                ),
              ),
            ),
            icon: const Icon(Icons.shield_outlined),
          ),
          IconButton(
            tooltip: 'Actualizar estado',
            onPressed: _busy ? null : refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const NovaSurface(
              padding: EdgeInsets.all(14),
              child: Text(
                'Laboratorio local · sin cobro, sin conductor real y sin despacho comercial. Los estados los decide el servidor local.',
                style: TextStyle(fontSize: 12, height: 1.5),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: completed
                        ? NovaTokens.success
                        : trip.active
                        ? NovaTokens.blue
                        : theme.colorScheme.outline,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tripStatusLabel(trip.status),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(_hint(trip)),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
            if (trip.driver != null) ...[
              const SizedBox(height: 20),
              _DriverCard(driver: trip.driver!),
            ],
            if (trip.pin != null && trip.active) ...[
              const SizedBox(height: 20),
              NovaSurface(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PIN de verificación', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Semantics(
                      label: 'PIN de verificación ${trip.pin!.split('').join(' ')}',
                      child: Text(
                        trip.pin!,
                        style: const TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Dáselo al conductor en persona. No lo compartas por mensajes ni lo publiques.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            NovaSurface(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Trayecto', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 10),
                  _Line(icon: Icons.trip_origin, text: trip.originLabel),
                  for (final stop in trip.stops) _Line(icon: Icons.circle, text: stop),
                  _Line(icon: Icons.place, text: trip.destinationLabel),
                  const Divider(height: 24),
                  Text('${(trip.distanceMeters / 1000).toStringAsFixed(1)} km · ${(trip.durationSeconds / 60).ceil()} min estimados'),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Importe de prueba'),
                      Text(
                        tripMoney(trip.amountMinor),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  if (trip.commissionMinor != null)
                    Text(
                      'Comisión de escenario: ${tripMoney(trip.commissionMinor)} · neto: ${tripMoney(trip.netMinor)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Reglas: ${trip.pricingVersion}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ],
              ),
            ),
            if (widget.payments != null && trip.status == 'COMPLETED') ...[
              const SizedBox(height: 20),
              NovaSurface(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pago de prueba', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (_payment == null)
                      const Text(
                        'Sin pago registrado. Elige un método sandbox: no se cobra una tarjeta real.',
                      )
                    else ...[
                      Text(
                        _payment!.captured
                            ? 'Pago capturado en sandbox.'
                            : _payment!.refunded
                            ? 'Pago reembolsado en sandbox.'
                            : 'Estado del pago: ${_payment!.status}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Importe ${tripMoney(_payment!.amountMinor)} · conductor ${tripMoney(_payment!.netMinor)} · comisión ${tripMoney(_payment!.commissionMinor)}',
                      ),
                    ],
                    if (_paymentError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _paymentError!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (_payment == null)
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton(
                            onPressed: _paymentBusy ? null : () => _pay('test_card'),
                            child: const Text('Pagar con tarjeta de prueba'),
                          ),
                          OutlinedButton(
                            onPressed: _paymentBusy ? null : () => _pay('cash'),
                            child: const Text('Pagar en efectivo (sandbox)'),
                          ),
                        ],
                      )
                    else if (_payment!.captured)
                      OutlinedButton(
                        onPressed: _paymentBusy ? null : _refund,
                        child: const Text('Reembolsar (sandbox)'),
                      ),
                    const SizedBox(height: 8),
                    const Text(
                      'Ledger local de doble partida. Sin Stripe, sin Apple Pay/Google Pay y sin transferencia real.',
                      style: TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (trip.cancellable)
              OutlinedButton(
                onPressed: _busy ? null : _cancel,
                child: const Text('Cancelar viaje de prueba'),
              ),
            if (completed || !trip.active) ...[
              const SizedBox(height: 10),
              NovaButton(
                onPressed: () => Navigator.maybePop(context),
                child: const Text('Volver'),
              ),
            ],
            if (trip.events.isNotEmpty) ...[
              const SizedBox(height: 26),
              Text('Historial', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final event in trip.events.reversed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '${event.at.toLocal().hour.toString().padLeft(2, '0')}:${event.at.toLocal().minute.toString().padLeft(2, '0')} · ${tripStatusLabel(event.status)} (${event.actor})',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _DriverCard extends StatelessWidget {
  const _DriverCard({required this.driver});
  final TripDriver driver;
  @override
  Widget build(BuildContext context) {
    final vehicle = driver.vehicle;
    return NovaSurface(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            child: Text(driver.firstName.isEmpty ? 'N' : driver.firstName[0].toUpperCase()),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${driver.firstName} · conductor de prueba',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${vehicle['make'] ?? ''} ${vehicle['model'] ?? ''} · ${vehicle['color'] ?? ''}',
                  style: const TextStyle(fontSize: 12),
                ),
                Text(
                  'Placas ${vehicle['plate'] ?? 'DEMO'} · ${vehicle['seats'] ?? 4} plazas',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
