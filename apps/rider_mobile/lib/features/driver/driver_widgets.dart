import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'driver_api.dart';

class DriverNotice extends StatelessWidget {
  const DriverNotice({
    super.key,
    this.text =
        'NOVA Driver · laboratorio local. No hay conductores operativos, viajes asignados ni cobros reales.',
  });
  final String text;
  @override
  Widget build(BuildContext context) => NovaSurface(
    padding: const EdgeInsets.all(14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.science_outlined, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 12, height: 1.5)),
        ),
      ],
    ),
  );
}

class DriverMetric extends StatelessWidget {
  const DriverMetric({
    super.key,
    required this.label,
    required this.value,
    this.detail,
  });
  final String label, value;
  final String? detail;
  @override
  Widget build(BuildContext context) => NovaSurface(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Text(value, style: Theme.of(context).textTheme.titleLarge),
        if (detail != null) ...[
          const SizedBox(height: 4),
          Text(detail!, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    ),
  );
}

class DriverValueLine extends StatelessWidget {
  const DriverValueLine({super.key, required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: LayoutBuilder(
      builder: (context, c) => c.maxWidth < 320
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(label)),
                const SizedBox(width: 16),
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
    ),
  );
}

String driverDate(dynamic raw) {
  if (raw is! String) return 'Sin fecha';
  final value = DateTime.tryParse(raw)?.toLocal();
  return value == null
      ? 'Sin fecha'
      : '${value.day}/${value.month}/${value.year}';
}

String driverStatus(String? status) => switch (status) {
  'DRAFT' => 'Borrador',
  'SUBMITTED' => 'En revisión de prueba',
  'DEMO_APPROVED' => 'Aprobado en simulación',
  'DEMO_REJECTED' => 'Rechazado en simulación',
  'PENDING' => 'Pendiente',
  'ACCEPTED_DEMO' => 'Aceptada en prueba',
  'REJECTED_DEMO' => 'Rechazada en prueba',
  'EXPIRED' => 'Expirada',
  _ => status ?? 'Sin estado',
};

class DriverEarnings extends StatelessWidget {
  const DriverEarnings({super.key, required this.data});
  final DriverJson data;
  num number(String key) => data[key] is num ? data[key] as num : 0;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (data['synthetic'] == true)
        const DriverNotice(
          text:
              'ESCENARIO FINANCIERO SINTÉTICO · Los importes ilustran cálculos y no son ganancias reales ni garantizadas.',
        ),
      const SizedBox(height: 16),
      LayoutBuilder(
        builder: (context, c) {
          final width = c.maxWidth >= 700 ? (c.maxWidth - 28) / 3 : c.maxWidth;
          return Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              SizedBox(
                width: width,
                child: DriverMetric(
                  label: 'Ingreso bruto',
                  value: driverMoney(number('grossMinor')),
                ),
              ),
              SizedBox(
                width: width,
                child: DriverMetric(
                  label: 'Después de comisión',
                  value: driverMoney(number('netMinor')),
                ),
              ),
              SizedBox(
                width: width,
                child: DriverMetric(
                  label: 'Ganancia operativa estimada',
                  value: driverMoney(number('operatingProfitMinor')),
                  detail: 'Después de costos e impuestos estimados',
                ),
              ),
            ],
          );
        },
      ),
      const SizedBox(height: 20),
      DriverValueLine(
        label: 'Viajes del escenario',
        value: '${number('tripCount')}',
      ),
      DriverValueLine(
        label: 'Comisión',
        value: driverMoney(number('commissionMinor')),
      ),
      DriverValueLine(
        label: 'Combustible estimado',
        value: driverMoney(number('fuelMinor')),
      ),
      DriverValueLine(
        label: 'Mantenimiento estimado',
        value: driverMoney(number('maintenanceMinor')),
      ),
      DriverValueLine(
        label: 'Costos fijos estimados',
        value: driverMoney(number('fixedCostMinor')),
      ),
      DriverValueLine(
        label: 'Impuestos estimados',
        value: driverMoney(number('taxMinor')),
      ),
      const Divider(),
      DriverValueLine(
        label: 'Kilómetros con pasajero',
        value: '${number('passengerKm').toStringAsFixed(1)} km',
      ),
      DriverValueLine(
        label: 'Kilómetros sin pasajero',
        value: '${number('emptyKm').toStringAsFixed(1)} km',
      ),
      DriverValueLine(
        label: 'Tiempo conectado',
        value: '${number('onlineMinutes').toStringAsFixed(0)} min',
      ),
      DriverValueLine(
        label: 'Tiempo efectivo',
        value: '${number('effectiveMinutes').toStringAsFixed(0)} min',
      ),
      DriverValueLine(
        label: 'Ganancia estimada por kilómetro',
        value: driverMoney(number('profitPerKmMinor')),
      ),
      DriverValueLine(
        label: 'Ganancia estimada por hora',
        value: driverMoney(number('profitPerHourMinor')),
      ),
    ],
  );
}

class DriverRequestCard extends StatelessWidget {
  const DriverRequestCard({
    super.key,
    required this.offer,
    required this.busy,
    required this.onDecision,
  });
  final DriverJson offer;
  final bool busy;
  final ValueChanged<String> onDecision;
  num number(String key) => offer[key] is num ? offer[key] as num : 0;
  @override
  Widget build(BuildContext context) {
    final expires = DateTime.tryParse('${offer['expiresAt']}');
    final seconds = expires?.difference(DateTime.now()).inSeconds ?? 0;
    final pending =
        ['PENDING', 'OFFERED', 'PENDING_DEMO'].contains(offer['status']) &&
        seconds > 0;
    final estimate = Map<String, dynamic>.from(
      offer['costEstimate'] as Map? ?? {},
    );
    return NovaSurface(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SOLICITUD SINTÉTICA · SIN PASAJERO REAL',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Text(
            driverMoney(number('offeredMinor')),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            '${offer['pickupLabel'] ?? 'Recogida de ejemplo'} → ${offer['destinationLabel'] ?? 'Destino de ejemplo'}',
          ),
          const SizedBox(height: 12),
          DriverValueLine(
            label: 'Categoría del escenario',
            value: '${offer['category'] ?? 'nova'}',
          ),
          DriverValueLine(
            label: 'Recogida',
            value:
                '${(number('pickupDistanceMeters') / 1000).toStringAsFixed(1)} km · ${(number('pickupDurationSeconds') / 60).ceil()} min',
          ),
          DriverValueLine(
            label: 'Trayecto',
            value:
                '${(number('tripDistanceMeters') / 1000).toStringAsFixed(1)} km · ${(number('tripDurationSeconds') / 60).ceil()} min',
          ),
          const Divider(),
          DriverValueLine(
            label: 'Comisión estimada',
            value: driverMoney(estimate['commissionMinor'] as num?),
          ),
          DriverValueLine(
            label: 'Combustible estimado',
            value: driverMoney(estimate['fuelMinor'] as num?),
          ),
          DriverValueLine(
            label: 'Mantenimiento estimado',
            value: driverMoney(estimate['maintenanceMinor'] as num?),
          ),
          DriverValueLine(
            label: 'Costos fijos estimados',
            value: driverMoney(estimate['fixedCostMinor'] as num?),
          ),
          DriverValueLine(
            label: 'Ganancia operativa estimada',
            value: driverMoney(estimate['operatingProfitMinor'] as num?),
          ),
          DriverValueLine(
            label: 'Ganancia estimada por km',
            value: driverMoney(estimate['profitPerKmMinor'] as num?),
          ),
          DriverValueLine(
            label: 'Ganancia estimada por hora',
            value: driverMoney(estimate['profitPerHourMinor'] as num?),
          ),
          const SizedBox(height: 8),
          const Text(
            'Estimaciones del escenario, sin garantía de ganancias. Aceptar no inicia un viaje ni asigna un pasajero.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 14),
          Text(
            pending
                ? 'Vence en ${seconds}s'
                : driverStatus(
                    seconds <= 0 &&
                            [
                              'PENDING',
                              'OFFERED',
                              'PENDING_DEMO',
                            ].contains(offer['status'])
                        ? 'EXPIRED'
                        : offer['status'] as String?,
                  ),
          ),
          if (pending) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton(
                  onPressed: busy ? null : () => onDecision('accept'),
                  child: const Text('Aceptar prueba'),
                ),
                OutlinedButton(
                  onPressed: busy ? null : () => onDecision('reject'),
                  child: const Text('Rechazar prueba'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
