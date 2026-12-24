import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'safety_api.dart';

/// Emergency guidance, incident reporting and local support for a rider/driver.
/// It never places a call: the emergency number is shown as selectable text.
class SafetyScreen extends StatefulWidget {
  const SafetyScreen({super.key, required this.sessionId, this.tripId, this.api});
  final String sessionId;
  final String? tripId;
  final SafetyGateway? api;
  @override
  State<SafetyScreen> createState() => _SafetyScreenState();
}

class _SafetyScreenState extends State<SafetyScreen> {
  late final SafetyGateway api = widget.api ?? SafetyApi(sessionId: widget.sessionId);
  final description = TextEditingController();
  final subject = TextEditingController();
  final ticketMessage = TextEditingController();
  final replies = <String, TextEditingController>{};
  List<SafetyIncident> incidents = [];
  List<SupportTicket> tickets = [];
  String category = 'safety', severity = 'medium';
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    description.dispose();
    subject.dispose();
    ticketMessage.dispose();
    for (final controller in replies.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    try {
      final results = await Future.wait([api.incidents(), api.tickets()]);
      if (!mounted) return;
      setState(() {
        incidents = results[0] as List<SafetyIncident>;
        tickets = results[1] as List<SupportTicket>;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = safetyError(e));
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() => error = e is StateError ? e.message : safetyError(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> report() => run(() async {
    if (description.text.trim().length < 10) {
      throw StateError('Describe la incidencia con al menos 10 caracteres.');
    }
    await api.reportIncident(
      tripId: widget.tripId,
      category: category,
      severity: severity,
      description: description.text.trim(),
    );
    description.clear();
    await load();
  });

  Future<void> createTicket() => run(() async {
    if (subject.text.trim().length < 4 || ticketMessage.text.trim().length < 4) {
      throw StateError('Escribe un asunto y un mensaje.');
    }
    await api.createTicket(
      tripId: widget.tripId,
      subject: subject.text.trim(),
      message: ticketMessage.text.trim(),
    );
    subject.clear();
    ticketMessage.clear();
    await load();
  });

  Future<void> reply(String id) => run(() async {
    final controller = replies.putIfAbsent(id, TextEditingController.new);
    if (controller.text.trim().length < 4) throw StateError('Escribe una respuesta.');
    await api.addTicketMessage(id, controller.text.trim());
    controller.clear();
    await load();
  });

  String _date(DateTime value) =>
      '${value.day}/${value.month} ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Seguridad y soporte')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const NovaSurface(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Si hay peligro inmediato, llama al 911.', style: TextStyle(fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  SelectableText('911', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  SizedBox(height: 6),
                  Text(
                    'NOVA no realiza llamadas ni contacta servicios de emergencia en este laboratorio. Comparte tu ubicación y datos con el operador.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            if (widget.tripId != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Asociado al viaje ${widget.tripId!.substring(0, 8)}…', style: const TextStyle(fontSize: 12)),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(error!, style: TextStyle(color: theme.colorScheme.error)),
                ),
              ),
            const SizedBox(height: 22),
            Text('Reportar una incidencia', style: theme.textTheme.titleLarge),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: category,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: const {
                'safety': 'Seguridad',
                'accident': 'Accidente',
                'harassment': 'Acoso',
                'lost_item': 'Objeto perdido',
                'payment': 'Pago',
                'other': 'Otro',
              }.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: busy ? null : (value) => setState(() => category = value ?? category),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: severity,
              decoration: const InputDecoration(labelText: 'Severidad'),
              items: const {
                'low': 'Baja',
                'medium': 'Media',
                'high': 'Alta',
                'critical': 'Crítica',
              }.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: busy ? null : (value) => setState(() => severity = value ?? severity),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('safety-description'),
              controller: description,
              maxLength: 1000,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: '¿Qué ocurrió?',
                helperText: 'No incluyas datos sensibles innecesarios.',
              ),
            ),
            NovaButton(onPressed: busy ? null : report, child: const Text('Reportar incidencia')),
            if (incidents.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final incident in incidents.take(6))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: NovaSurface(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${incident.category} · ${incident.status} · ${incident.severity}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(incident.description),
                        Text(_date(incident.createdAt), style: const TextStyle(fontSize: 11)),
                        if (incident.adminNote != null) Text('Soporte: ${incident.adminNote}', style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 22),
            Text('Soporte', style: theme.textTheme.titleLarge),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('safety-subject'),
              controller: subject, maxLength: 120, decoration: const InputDecoration(labelText: 'Asunto')),
            TextField(
              key: const ValueKey('safety-ticket-message'),
              controller: ticketMessage, maxLength: 2000, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Mensaje para soporte')),
            NovaButton(onPressed: busy ? null : createTicket, child: const Text('Crear ticket de soporte')),
            if (tickets.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final ticket in tickets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: NovaSurface(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(ticket.subject, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('${ticket.status} · ${ticket.messages.length} mensajes', style: const TextStyle(fontSize: 12)),
                        for (final message in ticket.messages.take(4))
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text('${message.author == 'support' ? 'Soporte' : 'Tú'}: ${message.body}', style: const TextStyle(fontSize: 12)),
                          ),
                        if (ticket.status != 'CLOSED')
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: replies.putIfAbsent(ticket.id, TextEditingController.new),
                                  decoration: const InputDecoration(labelText: 'Responder'),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Enviar respuesta',
                                onPressed: busy ? null : () => reply(ticket.id),
                                icon: const Icon(Icons.send),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
