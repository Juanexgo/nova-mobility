import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'booking_api.dart';

String formatBookingDate(DateTime value) {
  final v = value.toLocal();
  return '${v.day}/${v.month}/${v.year} ${v.hour.toString().padLeft(2, '0')}:${v.minute.toString().padLeft(2, '0')}';
}

class QuoteBreakdown extends StatelessWidget {
  const QuoteBreakdown({
    super.key,
    required this.quote,
    required this.now,
    this.showExpiry = true,
  });
  final BookingQuote quote;
  final DateTime now;
  final bool showExpiry;
  @override
  Widget build(BuildContext context) => NovaSurface(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'PRECIO DE PRUEBA · MXN',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 10),
        for (final entry in quote.breakdown.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _PriceLine(
              label: switch (entry.key) {
                'baseMinor' => 'Tarifa base',
                'distanceMinor' => 'Distancia',
                'timeMinor' => 'Tiempo',
                'taxMinor' => 'Impuesto de prueba',
                _ => entry.key,
              },
              amount: entry.value,
            ),
          ),
        const Divider(),
        _PriceLine(label: 'Total', amount: quote.amountMinor, bold: true),
        if (showExpiry) ...[
          const SizedBox(height: 10),
          Text(
            quote.expired(now)
                ? 'Cotización vencida. Actualiza para continuar.'
                : 'Vigente por ${quote.expiresAt.difference(now).inSeconds}s',
            style: TextStyle(
              fontSize: 12,
              color: quote.expired(now)
                  ? Theme.of(context).colorScheme.error
                  : null,
            ),
          ),
        ],
      ],
    ),
  );
}

class _PriceLine extends StatelessWidget {
  const _PriceLine({
    required this.label,
    required this.amount,
    this.bold = false,
  });
  final String label;
  final int amount;
  final bool bold;
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.normal,
    );
    if (MediaQuery.textScalerOf(context).scale(14) > 20) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: style),
          Text(
            BookingQuote.money(amount),
            textAlign: TextAlign.end,
            style: style,
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: Text(label, style: style)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            BookingQuote.money(amount),
            textAlign: TextAlign.end,
            style: style,
          ),
        ),
      ],
    );
  }
}

class CoordinatePickerDialog extends StatefulWidget {
  const CoordinatePickerDialog({
    super.key,
    required this.latitude,
    required this.longitude,
  });
  final TextEditingController latitude, longitude;
  @override
  State<CoordinatePickerDialog> createState() => _CoordinateDialogState();
}

class _CoordinateDialogState extends State<CoordinatePickerDialog> {
  String? error;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Elegir coordenadas'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Punto dentro de Mérida y alrededores. Confirma la posición en el mapa.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: widget.latitude,
            decoration: const InputDecoration(labelText: 'Latitud'),
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: widget.longitude,
            decoration: const InputDecoration(labelText: 'Longitud'),
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      TextButton(
        onPressed: () {
          final a = double.tryParse(widget.latitude.text),
              b = double.tryParse(widget.longitude.text);
          if (a == null ||
              b == null ||
              !a.isFinite ||
              !b.isFinite ||
              a < 20.7 ||
              a > 21.3 ||
              b < -90 ||
              b > -89.2) {
            setState(
              () => error =
                  'Introduce coordenadas válidas dentro de la zona de Mérida.',
            );
            return;
          }
          Navigator.pop(
            context,
            BookingPlace(
              id: 'manual-$a-$b',
              name: 'Punto manual',
              address: '${a.toStringAsFixed(5)}, ${b.toStringAsFixed(5)}',
              latitude: a,
              longitude: b,
              source: 'manual',
            ),
          );
        },
        child: const Text('Usar punto'),
      ),
    ],
  );
}
