import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'safety_api.dart';

/// Local lab console for incidents, support and the audit trail. The single
/// local admin key is not a production role system and is never logged.
class AdminConsoleScreen extends StatefulWidget {
  const AdminConsoleScreen({super.key, this.api, this.initialKey});
  final SafetyGateway? api;
  final String? initialKey;
  @override
  State<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends State<AdminConsoleScreen> {
  late final SafetyGateway api = widget.api ?? SafetyApi(sessionId: 'admin-local-console-0000');
  late final key = TextEditingController(text: widget.initialKey);
  List<SafetyIncident> incidents = [];
  List<SupportTicket> tickets = [];
  List<AuditEntry> audit = [];
  bool loaded = false, busy = false;
  String? error;

  @override
  void dispose() {
    key.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    final keyValue = key.text;
    final results = await Future.wait([
      api.adminIncidents(keyValue),
      api.adminTickets(keyValue),
      api.adminAudit(keyValue),
    ]);
    if (!mounted) return;
    setState(() {
      incidents = results[0] as List<SafetyIncident>;
      tickets = results[1] as List<SupportTicket>;
      audit = results[2] as List<AuditEntry>;
      loaded = true;
    });
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await _fetch();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = safetyError(e);
          loaded = false;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> mutate(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      await _fetch();
    } catch (e) {
      if (mounted) setState(() => error = safetyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reply(SupportTicket ticket) async {
    final message = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Responder: ${ticket.subject}'),
        content: TextField(
          controller: message,
          maxLength: 2000,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Respuesta de soporte'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, message.text.trim()), child: const Text('Enviar')),
        ],
      ),
    );
    message.dispose();
    if (text == null || text.length < 4) return;
    await mutate(() async => api.adminReply(key.text, ticket.id, text));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Administración local')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const NovaSurface(
              padding: EdgeInsets.all(14),
              child: Text(
                'Consola de laboratorio. La clave local no es RBAC ni una identidad de producción; nunca se registra en auditoría. NOVA Admin con Next.js sigue pendiente.',
                style: TextStyle(fontSize: 12, height: 1.5),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('admin-key'),
              controller: key,
              obscureText: true,
              enabled: !loaded,
              decoration: const InputDecoration(labelText: 'Clave de administración local'),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              children: [
                NovaButton(onPressed: busy ? null : load, child: Text(loaded ? 'Recargar' : 'Abrir consola')),
                if (loaded)
                  OutlinedButton(
                    onPressed: () => setState(() {
                      loaded = false;
                      incidents = [];
                      tickets = [];
                      audit = [];
                    }),
                    child: const Text('Cambiar clave'),
                  ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(error!, style: TextStyle(color: theme.colorScheme.error)),
                ),
              ),
            if (loaded) ...[
              const SizedBox(height: 24),
              Text('Incidencias (${incidents.length})', style: theme.textTheme.titleLarge),
              if (incidents.isEmpty) const Text('Sin incidencias.'),
              for (final incident in incidents) ...[
                const SizedBox(height: 8),
                NovaSurface(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${incident.category} · ${incident.severity} · ${incident.status}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(incident.description),
                      if (incident.adminNote != null) Text('Nota: ${incident.adminNote}'),
                      const SizedBox(height: 8),
                      if (incident.status != 'RESOLVED' && incident.status != 'DISMISSED')
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: busy ? null : () => mutate(() async => api.adminSetIncidentStatus(key.text, incident.id, 'TRIAGED', note: 'En revisión local.')),
                              child: const Text('En revisión'),
                            ),
                            OutlinedButton(
                              onPressed: busy ? null : () => mutate(() async => api.adminSetIncidentStatus(key.text, incident.id, 'RESOLVED', note: 'Resuelto en laboratorio.')),
                              child: const Text('Resolver'),
                            ),
                            TextButton(
                              onPressed: busy ? null : () => mutate(() async => api.adminSetIncidentStatus(key.text, incident.id, 'DISMISSED')),
                              child: const Text('Descartar'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Text('Tickets (${tickets.length})', style: theme.textTheme.titleLarge),
              if (tickets.isEmpty) const Text('Sin tickets.'),
              for (final ticket in tickets) ...[
                const SizedBox(height: 8),
                NovaSurface(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${ticket.subject} · ${ticket.status}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      for (final message in ticket.messages)
                        Text('${message.author == 'support' ? 'Soporte' : 'Usuario'}: ${message.body}', style: const TextStyle(fontSize: 12)),
                      if (ticket.status != 'CLOSED')
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(onPressed: busy ? null : () => reply(ticket), child: const Text('Responder')),
                            TextButton(onPressed: busy ? null : () => mutate(() async => api.adminClose(key.text, ticket.id)), child: const Text('Cerrar')),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Text('Auditoría (${audit.length})', style: theme.textTheme.titleLarge),
              for (final entry in audit.take(12))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    '${entry.action} · ${entry.actorKind}${entry.target == null ? '' : ' · ${entry.target!.substring(0, entry.target!.length.clamp(0, 8))}'}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
