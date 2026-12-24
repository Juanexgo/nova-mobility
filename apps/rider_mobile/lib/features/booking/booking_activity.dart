import 'dart:async';
import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'booking_api.dart';
import 'booking_widgets.dart';

class BookingActivity extends StatefulWidget {
  const BookingActivity({super.key, required this.sessionId, this.api});
  final String sessionId;
  final BookingGateway? api;
  @override
  State<BookingActivity> createState() => _BookingActivityState();
}

class _BookingActivityState extends State<BookingActivity> {
  late final BookingGateway api =
      widget.api ?? BookingApi(sessionId: widget.sessionId);
  List<LocalBooking>? bookings;
  String? error;
  String? cancelling;
  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    try {
      final result = await api.bookings();
      if (mounted) {
        setState(() {
          bookings = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = bookingError(e));
    }
  }

  Future<void> cancel(LocalBooking booking) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Cancelar reserva local?'),
        content: const Text(
          'Esta acción cancela solo el registro de prueba. No hay conductor ni cobro asociado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Conservar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancelar reserva'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => cancelling = booking.id);
    try {
      await api.cancel(booking.id);
      await load();
    } catch (e) {
      if (mounted) setState(() => error = bookingError(e));
    } finally {
      if (mounted) setState(() => cancelling = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NovaEmptyState(
                title: 'No pudimos cargar tu actividad',
                message: error!,
              ),
              TextButton(onPressed: load, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
    }
    if (bookings == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (bookings!.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: NovaEmptyState(
            title: 'Tu próxima historia',
            message:
                'Todavía no tienes reservas locales. Elige un destino para probar el flujo.',
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'RESERVAS LOCALES · SIN CONDUCTORES NI COBROS',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          for (final booking in bookings!)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: NovaSurface(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      booking.cancelled
                          ? 'Cancelada · prueba local'
                          : 'Confirmada · prueba local',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: booking.cancelled
                            ? null
                            : Theme.of(context).brightness == Brightness.dark
                            ? NovaTokens.successOnDark
                            : NovaTokens.success,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${booking.originLabel} → ${booking.destinationLabel}',
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${formatBookingDate(booking.createdAt)} · ${BookingQuote.money(booking.quote.amountMinor)}',
                    ),
                    if (booking.scheduledAt != null)
                      Text(
                        'Programación: ${formatBookingDate(booking.scheduledAt!)}',
                      ),
                    const SizedBox(height: 8),
                    SelectableText(
                      'Ref. ${booking.id}',
                      style: const TextStyle(fontSize: 10),
                    ),
                    if (!booking.cancelled)
                      TextButton(
                        onPressed: cancelling == null
                            ? () => cancel(booking)
                            : null,
                        child: Text(
                          cancelling == booking.id
                              ? 'Cancelando…'
                              : 'Cancelar reserva local',
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
