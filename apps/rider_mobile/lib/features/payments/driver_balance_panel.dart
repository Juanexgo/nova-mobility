import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import '../payments/payment_api.dart';
import '../trips/trip_api.dart' show tripMoney;

/// NOVA Balance driver view: available sandbox balance, movements and a local
/// payout request. No bank transfer or linked account exists without a provider.
class DriverBalancePanel extends StatefulWidget {
  const DriverBalancePanel({super.key, required this.sessionId, this.api});
  final String sessionId;
  final PaymentGateway? api;
  @override
  State<DriverBalancePanel> createState() => _DriverBalancePanelState();
}

class _DriverBalancePanelState extends State<DriverBalancePanel> {
  late final PaymentGateway api = widget.api ?? PaymentApi(sessionId: widget.sessionId);
  DriverBalance? data;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    if (busy) return;
    busy = true;
    try {
      final next = await api.balance();
      if (mounted) {
        setState(() {
          data = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = paymentError(e));
    } finally {
      busy = false;
    }
  }

  Future<void> payout() async {
    final balance = data;
    if (balance == null || balance.availableMinor <= 0 || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final next = await api.payout(balance.availableMinor, payoutKey());
      if (mounted) setState(() => data = next);
    } catch (e) {
      if (mounted) setState(() => error = paymentError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balance = data;
    return NovaSurface(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('NOVA Balance · sandbox', style: theme.textTheme.titleLarge),
              ),
              IconButton(
                tooltip: 'Actualizar balance',
                onPressed: busy ? null : refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (balance == null && error == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(semanticsLabel: 'Consultando balance de sandbox'),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            ),
          if (balance != null) ...[
            Text('Disponible para liquidar', style: theme.textTheme.bodySmall),
            Text(tripMoney(balance.availableMinor), style: theme.textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text('Pendiente de captura: ${tripMoney(balance.pendingMinor)}'),
            const SizedBox(height: 12),
            if (balance.availableMinor > 0)
              NovaButton(
                onPressed: busy ? null : payout,
                child: Text('Liquidar ${tripMoney(balance.availableMinor)} en sandbox'),
              )
            else
              const Text('Sin saldo disponible en este escenario.'),
            if (balance.movements.isNotEmpty) ...[
              const Divider(height: 24),
              Text('Movimientos', style: theme.textTheme.titleMedium),
              for (final movement in balance.movements.take(6))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${movement.kind} · ${movement.reference}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Text(
                        '${movement.direction == 'credit' ? '+' : '−'}${tripMoney(movement.amountMinor)}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
            ],
            if (balance.payouts.isNotEmpty) ...[
              const Divider(height: 24),
              Text('Liquidaciones sandbox', style: theme.textTheme.titleMedium),
              for (final payout in balance.payouts.take(4))
                Text(
                  '${tripMoney((payout['amountMinor'] as num?)?.round())} · ${payout['status']}',
                  style: const TextStyle(fontSize: 12),
                ),
            ],
            const SizedBox(height: 10),
            Text(balance.note, style: const TextStyle(fontSize: 11)),
          ],
        ],
      ),
    );
  }
}
