import 'package:dio/dio.dart';
import '../booking/booking_api.dart' show bookingError;

String safetyError(Object error) => error is DioException
    ? bookingError(error)
    : 'No se pudo completar la operación de seguridad. Vuelve a intentar.';

class SafetyIncident {
  const SafetyIncident({
    required this.id,
    required this.category,
    required this.severity,
    required this.status,
    required this.description,
    required this.createdAt,
    this.tripId,
    this.adminNote,
  });
  final String id, category, severity, status, description;
  final DateTime createdAt;
  final String? tripId, adminNote;
  factory SafetyIncident.fromJson(Map<String, dynamic> json) => SafetyIncident(
    id: json['id'] as String,
    category: json['category'] as String,
    severity: json['severity'] as String,
    status: json['status'] as String,
    description: json['description'] as String,
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    tripId: json['tripId'] as String?,
    adminNote: json['adminNote'] as String?,
  );
}

class SupportMessage {
  const SupportMessage({required this.author, required this.body, required this.at});
  final String author, body;
  final DateTime at;
  factory SupportMessage.fromJson(Map<String, dynamic> json) => SupportMessage(
    author: json['author'] as String? ?? 'user',
    body: json['body'] as String? ?? '',
    at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime.now(),
  );
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.status,
    required this.subject,
    required this.messages,
    required this.createdAt,
    this.tripId,
  });
  final String id, status, subject;
  final List<SupportMessage> messages;
  final DateTime createdAt;
  final String? tripId;
  factory SupportTicket.fromJson(Map<String, dynamic> json) => SupportTicket(
    id: json['id'] as String,
    status: json['status'] as String,
    subject: json['subject'] as String,
    messages: ((json['messages'] as List?) ?? const [])
        .map((m) => SupportMessage.fromJson(Map<String, dynamic>.from(m as Map)))
        .toList(),
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    tripId: json['tripId'] as String?,
  );
}

class AuditEntry {
  const AuditEntry({required this.action, required this.actorKind, required this.at, this.target});
  final String action, actorKind;
  final DateTime at;
  final String? target;
  factory AuditEntry.fromJson(Map<String, dynamic> json) => AuditEntry(
    action: json['action'] as String? ?? '',
    actorKind: json['actorKind'] as String? ?? '',
    at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime.now(),
    target: json['target'] as String?,
  );
}

abstract interface class SafetyGateway {
  Future<SafetyIncident> reportIncident({
    String? tripId,
    required String category,
    required String severity,
    required String description,
  });
  Future<List<SafetyIncident>> incidents();
  Future<SupportTicket> createTicket({
    String? tripId,
    required String subject,
    required String message,
  });
  Future<List<SupportTicket>> tickets();
  Future<SupportTicket> addTicketMessage(String id, String message);
  Future<List<SafetyIncident>> adminIncidents(String key);
  Future<SafetyIncident> adminSetIncidentStatus(
    String key,
    String id,
    String status, {
    String? note,
  });
  Future<List<SupportTicket>> adminTickets(String key);
  Future<SupportTicket> adminReply(String key, String id, String message);
  Future<SupportTicket> adminClose(String key, String id);
  Future<List<AuditEntry>> adminAudit(String key);
}

class SafetyApi implements SafetyGateway {
  SafetyApi({required String sessionId, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: const String.fromEnvironment('API_BASE_URL', defaultValue: 'http://127.0.0.1:8788'),
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 15),
              headers: {'x-nova-session': sessionId},
            ),
          );
  final Dio _dio;
  Options admin(String key) => Options(headers: {'x-nova-admin': key});

  @override
  Future<SafetyIncident> reportIncident({
    String? tripId,
    required String category,
    required String severity,
    required String description,
  }) async => SafetyIncident.fromJson(
    (await _dio.post<Map<String, dynamic>>('/safety/incidents', data: {
      'category': category,
      'severity': severity,
      'description': description,
      'tripId': ?tripId,
    })).data!,
  );
  @override
  Future<List<SafetyIncident>> incidents() async =>
      (((await _dio.get<Map<String, dynamic>>('/safety/incidents')).data!['incidents'] as List))
          .map((i) => SafetyIncident.fromJson(Map<String, dynamic>.from(i as Map)))
          .toList();
  @override
  Future<SupportTicket> createTicket({
    String? tripId,
    required String subject,
    required String message,
  }) async => SupportTicket.fromJson(
    (await _dio.post<Map<String, dynamic>>('/support/tickets', data: {
      'subject': subject,
      'message': message,
      'tripId': ?tripId,
    })).data!,
  );
  @override
  Future<List<SupportTicket>> tickets() async =>
      (((await _dio.get<Map<String, dynamic>>('/support/tickets')).data!['tickets'] as List))
          .map((t) => SupportTicket.fromJson(Map<String, dynamic>.from(t as Map)))
          .toList();
  @override
  Future<SupportTicket> addTicketMessage(String id, String message) async => SupportTicket.fromJson(
    (await _dio.post<Map<String, dynamic>>('/support/tickets/${Uri.encodeComponent(id)}/messages', data: {'message': message})).data!,
  );
  @override
  Future<List<SafetyIncident>> adminIncidents(String key) async =>
      (((await _dio.get<Map<String, dynamic>>('/admin/incidents', options: admin(key))).data!['incidents'] as List))
          .map((i) => SafetyIncident.fromJson(Map<String, dynamic>.from(i as Map)))
          .toList();
  @override
  Future<SafetyIncident> adminSetIncidentStatus(
    String key,
    String id,
    String status, {
    String? note,
  }) async => SafetyIncident.fromJson(
    (await _dio.post<Map<String, dynamic>>(
      '/admin/incidents/${Uri.encodeComponent(id)}/status',
      data: {'status': status, 'note': ?note},
      options: admin(key),
    )).data!,
  );
  @override
  Future<List<SupportTicket>> adminTickets(String key) async =>
      (((await _dio.get<Map<String, dynamic>>('/admin/tickets', options: admin(key))).data!['tickets'] as List))
          .map((t) => SupportTicket.fromJson(Map<String, dynamic>.from(t as Map)))
          .toList();
  @override
  Future<SupportTicket> adminReply(String key, String id, String message) async => SupportTicket.fromJson(
    (await _dio.post<Map<String, dynamic>>(
      '/admin/tickets/${Uri.encodeComponent(id)}/reply',
      data: {'message': message},
      options: admin(key),
    )).data!,
  );
  @override
  Future<SupportTicket> adminClose(String key, String id) async => SupportTicket.fromJson(
    (await _dio.post<Map<String, dynamic>>('/admin/tickets/${Uri.encodeComponent(id)}/close', data: {}, options: admin(key))).data!,
  );
  @override
  Future<List<AuditEntry>> adminAudit(String key) async =>
      (((await _dio.get<Map<String, dynamic>>('/admin/audit', options: admin(key))).data!['entries'] as List))
          .map((e) => AuditEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
}
