import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as ws_status;

import 'config.dart';
import 'token_store.dart';

/// A single live event pushed from the backend over `/ws/user/`.
///
/// `type` is the high-level frame type (`notification`, `connected`, `pong`).
/// For `notification` frames, [event] is the domain event (`offer`,
/// `offer_accepted`, `offer_declined`, `offer_rescinded`, `attached`,
/// `application`, `day_confirmed`, `chat`, ...) and [jobId] / [unread] /
/// [title] / [body] carry the payload the UI reacts to.
class RealtimeEvent {
  RealtimeEvent({
    required this.type,
    this.event,
    this.jobId,
    this.unread,
    this.title,
    this.body,
    this.raw = const {},
  });

  final String type;
  final String? event;
  final int? jobId;
  final int? unread;
  final String? title;
  final String? body;
  final Map<String, dynamic> raw;

  bool get isNotification => type == 'notification';

  factory RealtimeEvent.fromJson(Map<String, dynamic> j) {
    int? asInt(dynamic v) =>
        v is int ? v : (v == null ? null : int.tryParse('$v'));
    final note = j['notification'];
    return RealtimeEvent(
      type: (j['type'] ?? '').toString(),
      event: j['event']?.toString(),
      jobId: asInt(j['job_id']),
      unread: asInt(j['unread']),
      title: note is Map ? note['title']?.toString() : null,
      body: note is Map ? note['body']?.toString() : null,
      raw: j,
    );
  }
}

/// Maintains a single authenticated websocket to the backend and exposes a
/// broadcast stream of [RealtimeEvent]s. Auto-reconnects with backoff and sends
/// a periodic heartbeat so idle connections aren't dropped.
class RealtimeService {
  RealtimeService(this.tokens);
  final TokenStore tokens;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _reconnect;
  Timer? _heartbeat;
  int _attempt = 0;
  bool _wantConnected = false;

  final _controller = StreamController<RealtimeEvent>.broadcast();

  /// Listen here for live events. Survives reconnects.
  Stream<RealtimeEvent> get events => _controller.stream;

  bool get isConnected => _channel != null;

  /// Open the connection (idempotent). Call after login.
  void connect() {
    _wantConnected = true;
    _open();
  }

  /// Tear the connection down (e.g. on logout). Stops reconnect attempts.
  void disconnect() {
    _wantConnected = false;
    _reconnect?.cancel();
    _heartbeat?.cancel();
    _sub?.cancel();
    try {
      _channel?.sink.close(ws_status.normalClosure);
    } catch (_) {}
    _channel = null;
  }

  void _open() {
    final token = tokens.accessToken;
    if (!_wantConnected || token == null) return;
    _sub?.cancel();
    try {
      final url = '${AppConfig.wsBase}/ws/user/?token=$token';
      final channel = WebSocketChannel.connect(Uri.parse(url));
      _channel = channel;
      _sub = channel.stream.listen(
        _onData,
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
      _startHeartbeat();
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _onData(dynamic raw) {
    _attempt = 0; // healthy frame -> reset backoff
    try {
      final decoded = jsonDecode(raw as String);
      if (decoded is Map<String, dynamic>) {
        _controller.add(RealtimeEvent.fromJson(decoded));
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[Realtime] bad frame: $e');
    }
  }

  void _startHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) {
      try {
        _channel?.sink.add(jsonEncode({'type': 'ping'}));
      } catch (_) {}
    });
  }

  void _scheduleReconnect() {
    _heartbeat?.cancel();
    _sub?.cancel();
    _channel = null;
    if (!_wantConnected) return;
    _reconnect?.cancel();
    // Exponential backoff capped at 30s: 1, 2, 4, 8, 16, 30, 30...
    final seconds = (1 << _attempt.clamp(0, 5)).clamp(1, 30);
    _attempt++;
    _reconnect = Timer(Duration(seconds: seconds), _open);
  }

  void dispose() {
    disconnect();
    _controller.close();
  }
}
