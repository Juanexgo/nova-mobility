import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_rider/features/safety/admin_console_screen.dart';
import 'package:nova_rider/features/safety/safety_api.dart';
import 'package:nova_rider/features/safety/safety_screen.dart';

SafetyIncident incident({
  String id = 'incident-1',
  String status = 'OPEN',
  String category = 'safety',
  String description = 'Semáforo apagado en la esquina.',
}) => SafetyIncident(
  id: id,
  category: category,
  severity: 'high',
  status: status,
  description: description,
  createdAt: DateTime(2026, 12, 22, 10),
);

SupportTicket ticket({String status = 'OPEN'}) => SupportTicket(
  id: 'ticket-1',
  status: status,
  subject: 'No veo mi reserva',
  messages: [SupportMessage(author: 'user', body: 'La reserva no aparece.', at: DateTime(2026, 12, 22, 11))],
  createdAt: DateTime(2026, 12, 22, 11),
);

class FakeSafetyGateway implements SafetyGateway {
  final List<String> calls = [];
  List<SafetyIncident> incidentList = [incident()];
  List<SupportTicket> ticketList = [ticket()];
  String adminKey = 'admin_key_1234567890';

  @override
  Future<SafetyIncident> reportIncident({
    String? tripId,
    required String category,
    required String severity,
    required String description,
  }) async {
    calls.add('report:$category:$severity:$tripId');
    final created = incident(id: 'incident-new', category: category, description: description);
    incidentList = [created, ...incidentList];
    return created;
  }

  @override
  Future<List<SafetyIncident>> incidents() async => incidentList;

  @override
  Future<SupportTicket> createTicket({
    String? tripId,
    required String subject,
    required String message,
  }) async {
    calls.add('ticket:$subject');
    ticketList = [ticket(), ...ticketList];
    return ticketList.first;
  }

  @override
  Future<List<SupportTicket>> tickets() async => ticketList;

  @override
  Future<SupportTicket> addTicketMessage(String id, String message) async {
    calls.add('message:$id');
    return ticketList.first;
  }

  @override
  Future<List<SafetyIncident>> adminIncidents(String key) async {
    calls.add('adminIncidents:$key');
    if (key != adminKey) throw StateError('Clave incorrecta');
    return incidentList;
  }

  @override
  Future<SafetyIncident> adminSetIncidentStatus(
    String key,
    String id,
    String status, {
    String? note,
  }) async {
    calls.add('adminStatus:$id:$status');
    final updated = incident(id: id, status: status);
    incidentList = [updated];
    return updated;
  }

  @override
  Future<List<SupportTicket>> adminTickets(String key) async {
    if (key != adminKey) throw StateError('Clave incorrecta');
    return ticketList;
  }

  @override
  Future<SupportTicket> adminReply(String key, String id, String message) async {
    calls.add('adminReply:$id');
    return ticketList.first;
  }

  @override
  Future<SupportTicket> adminClose(String key, String id) async {
    calls.add('adminClose:$id');
    ticketList = [ticket(status: 'CLOSED')];
    return ticketList.first;
  }

  @override
  Future<List<AuditEntry>> adminAudit(String key) async {
    if (key != adminKey) throw StateError('Clave incorrecta');
    return [
      AuditEntry(action: 'incident.reported', actorKind: 'session', at: DateTime(2026, 12, 22, 10), target: 'incident-1'),
    ];
  }
}

Future<void> pumpTall(WidgetTester tester, Widget widget) async {
  tester.view.physicalSize = const Size(1200, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(widget);
}

void main() {
  testWidgets('safety screen reports an incident linked to the trip and creates a ticket', (tester) async {
    final gateway = FakeSafetyGateway();
    await pumpTall(
      tester,
      MaterialApp(
        theme: NovaTheme.dark,
        home: SafetyScreen(
          sessionId: 'session_1234567890abc',
          tripId: 'trip-12345678',
          api: gateway,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Si hay peligro inmediato, llama al 911.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('safety-description')), 'Vehículo sospechoso en la esquina.');
    await tester.tap(find.text('Reportar incidencia'));
    await tester.pump();
    await tester.pump();
    expect(gateway.calls, contains('report:safety:medium:trip-12345678'));
    expect(find.text('Vehículo sospechoso en la esquina.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('safety-subject')), 'Problema con el viaje');
    await tester.enterText(find.byKey(const ValueKey('safety-ticket-message')), 'El conductor no llegó.');
    await tester.tap(find.text('Crear ticket de soporte'));
    await tester.pump();
    await tester.pump();
    expect(gateway.calls, contains('ticket:Problema con el viaje'));
  });

  testWidgets('admin console authenticates locally, resolves incidents and closes tickets', (tester) async {
    final gateway = FakeSafetyGateway();
    await pumpTall(
      tester,
      MaterialApp(
        theme: NovaTheme.dark,
        home: AdminConsoleScreen(
          api: gateway,
          initialKey: 'admin_key_1234567890',
        ),
      ),
    );
    await tester.tap(find.text('Abrir consola'));
    await tester.pump();
    await tester.pump();
    expect(gateway.calls, contains('adminIncidents:admin_key_1234567890'));
    expect(find.text('Semáforo apagado en la esquina.'), findsOneWidget);
    await tester.tap(find.text('Resolver'));
    await tester.pump();
    await tester.pump();
    expect(gateway.calls, contains('adminStatus:incident-1:RESOLVED'));
    expect(find.textContaining('RESOLVED'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pump();
    await tester.pump();
    expect(gateway.calls, contains('adminClose:ticket-1'));
  });
}
