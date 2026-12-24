import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:web_socket_channel/web_socket_channel.dart';

class RealtimeEvent {
  const RealtimeEvent({
    required this.seq,
    required this.type,
    required this.at,
    this.tripId,
  });
  final int seq;
  final String type;
  final DateTime at;
  final String? tripId;
}

/// Minimal socket abstraction so reconnect/dedupe logic is testable without a server.
abstract interface class RealtimeSocket {
  Stream<String> get messages;
  void send(String data);
  Future<void> close();
}

class WebSocketRealtimeSocket implements RealtimeSocket {
  WebSocketRealtimeSocket(this.channel);
  final WebSocketChannel channel;
  @override
  Stream<String> get messages => channel.stream.map(
    (event) => event is String ? event : utf8.decode(event as List<int>),
  );
  @override
  void send(String data) => channel.sink.add(data);
  @override
  Future<void> close() => channel.sink.close();
}

/// Push-only channel to the local API. Events are deduplicated by the
/// server's monotonic sequence; state changes always go through REST.
class RealtimeClient {
  RealtimeClient({
    required this.sessionId,
    Uri? uri,
    RealtimeSocket Function(Uri uri)? connect,
    this.reconnect = true,
    this.initialRetryDelay = const Duration(seconds: 1),
    this.pingInterval = const Duration(seconds: 20),
  }) : _uri = uri ?? defaultUri(sessionId),
       _connect = connect ?? _defaultConnect;

  final String sessionId;
  final bool reconnect;
  final Duration initialRetryDelay;
  final Duration pingInterval;
  final Uri _uri;
  final RealtimeSocket Function(Uri uri) _connect;
  final _events = StreamController<RealtimeEvent>.broadcast();
  RealtimeSocket? _socket;
  StreamSubscription<String>? _subscription;
  Timer? _retry, _ping;
  int _lastSeq = 0, _attempt = 0;
  bool _disposed = false;

  static Uri defaultUri(String sessionId) {
    const base = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://127.0.0.1:8788',
    );
    final parsed = Uri.parse(base);
    return parsed.replace(
      scheme: parsed.scheme == 'https' ? 'wss' : 'ws',
      path: '/realtime',
      queryParameters: {'session': sessionId},
    );
  }

  static RealtimeSocket _defaultConnect(Uri uri) =>
      WebSocketRealtimeSocket(WebSocketChannel.connect(uri));

  Stream<RealtimeEvent> get events => _events.stream;
  bool get connected => _socket != null;

  void connect() {
    if (_disposed || _socket != null) return;
    try {
      final socket = _connect(_uri);
      _socket = socket;
      _attempt = 0;
      _subscription = socket.messages.listen(
        _onMessage,
        onDone: _onDone,
        onError: (_) => _onDone(),
      );
      _ping?.cancel();
      _ping = Timer.periodic(pingInterval, (_) {
        _socket?.send(jsonEncode({'type': 'ping'}));
      });
    } catch (_) {
      _scheduleRetry();
    }
  }

  void _onMessage(String data) {
    try {
      final value = jsonDecode(data);
      if (value is! Map || value['type'] != 'event') return;
      final event = value['event'] as Map?;
      if (event == null) return;
      final seq = event['seq'];
      if (seq is! num) return;
      if (seq.toInt() <= _lastSeq) return;
      _lastSeq = seq.toInt();
      final at = DateTime.tryParse(event['at'] as String? ?? '');
      _events.add(
        RealtimeEvent(
          seq: seq.toInt(),
          type: event['type'] as String? ?? 'unknown',
          at: at ?? DateTime.now(),
          tripId: event['tripId'] as String?,
        ),
      );
    } catch (_) {
      /* Ignore malformed frames; never execute received content. */
    }
  }

  void _onDone() {
    _subscription = null;
    _socket = null;
    _ping?.cancel();
    if (reconnect && !_disposed) _scheduleRetry();
  }

  void _scheduleRetry() {
    _retry?.cancel();
    final delay = Duration(
      milliseconds: (initialRetryDelay.inMilliseconds *
              math.pow(2, math.min(_attempt, 5)))
          .round(),
    );
    _attempt++;
    // Reconnection recovers missed events by refetching state over REST in the UI.
    _retry = Timer(delay, connect);
  }

  Future<void> dispose() async {
    _disposed = true;
    _retry?.cancel();
    _ping?.cancel();
    await _subscription?.cancel();
    await _socket?.close();
    _socket = null;
    await _events.close();
  }
}
