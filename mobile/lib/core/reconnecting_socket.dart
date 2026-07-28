import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/status.dart' as ws_status;
import 'package:web_socket_channel/web_socket_channel.dart';

enum SocketState { disconnected, connecting, connected }

/// Builds the URI to connect to. Returning null means "don't connect"
/// (typically: no auth token available).
typedef UriBuilder = Future<Uri?> Function();

/// Injectable channel factory so tests can substitute a fake transport.
typedef WebSocketConnector = WebSocketChannel Function(Uri uri);

/// A self-healing websocket:
///  * capped exponential backoff (1,2,4,8,16,30s) with full jitter,
///  * heartbeat ping every [heartbeatInterval] with a pong watchdog —
///    [pongTimeout] of silence after a ping forces a reconnect,
///  * [onReconnected] resync hook after every successful RE-connect,
///  * [state] stream for connection-status UI.
class ReconnectingSocket {
  ReconnectingSocket({
    required this.buildUri,
    WebSocketConnector? connector,
    this.heartbeatInterval = const Duration(seconds: 25),
    this.pongTimeout = const Duration(seconds: 10),
  }) : _connector = connector ?? WebSocketChannel.connect;

  final UriBuilder buildUri;
  final WebSocketConnector _connector;
  final Duration heartbeatInterval;
  final Duration pongTimeout;

  /// Called after every successful reconnect (not the first connect):
  /// resync whatever may have been missed while the socket was down.
  void Function()? onReconnected;

  /// Close code of the most recent connection drop (e.g. 4401 = the server
  /// rejected our token). Consulted by buildUri implementations to decide
  /// whether to refresh credentials before the next attempt.
  int? lastCloseCode;

  final _frames = StreamController<Map<String, dynamic>>.broadcast();
  final _stateController = StreamController<SocketState>.broadcast();
  final _random = Random();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer;
  Timer? _heartbeat;
  Timer? _pongWatchdog;
  int _attempt = 0;
  int _generation = 0; // bumped by disconnect() to abandon in-flight opens
  bool _wantConnected = false;
  bool _hadConnected = false;
  SocketState _state = SocketState.disconnected;

  /// Decoded JSON frames from the server. Survives reconnects.
  Stream<Map<String, dynamic>> get frames => _frames.stream;

  /// Connection-state changes (for a "connecting…" pill in the UI).
  Stream<SocketState> get state => _stateController.stream;

  SocketState get currentState => _state;

  /// Open the connection (idempotent). Call after login / on resume.
  void connect() {
    _wantConnected = true;
    if (_channel != null || _state == SocketState.connecting) return;
    if (_reconnectTimer?.isActive ?? false) return;
    _open();
  }

  /// Tear the connection down and stop reconnecting (logout / app pause).
  Future<void> disconnect() async {
    _wantConnected = false;
    _generation++;
    _reconnectTimer?.cancel();
    _attempt = 0;
    _teardownChannel();
    _setState(SocketState.disconnected);
  }

  /// Send a JSON frame. Returns false (and drops the frame) when the
  /// socket isn't connected — callers decide whether to queue or ignore.
  bool send(Map<String, dynamic> frame) {
    final channel = _channel;
    if (_state != SocketState.connected || channel == null) return false;
    try {
      channel.sink.add(jsonEncode(frame));
      return true;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    disconnect();
    _frames.close();
    _stateController.close();
  }

  /// Full-jitter exponential backoff: attempt n waits a uniformly random
  /// duration in [250ms, min(2^n, 30)s]. Pure so tests can pin the bounds.
  @visibleForTesting
  static Duration backoffDelay(int attempt, double unitRandom) {
    final capSeconds = (1 << attempt.clamp(0, 5)).clamp(1, 30);
    const floorMs = 250;
    final capMs = capSeconds * 1000;
    return Duration(
        milliseconds: floorMs + (unitRandom * (capMs - floorMs)).round());
  }

  Future<void> _open() async {
    if (!_wantConnected || _channel != null) return;
    final gen = _generation;
    _setState(SocketState.connecting);

    Uri? uri;
    try {
      uri = await buildUri();
    } catch (_) {
      uri = null;
    }
    if (gen != _generation || !_wantConnected) return;
    if (uri == null) {
      // No token: stay quiet. connect() will be called again after login.
      _setState(SocketState.disconnected);
      return;
    }

    final WebSocketChannel channel;
    try {
      channel = _connector(uri);
    } catch (_) {
      _scheduleReconnect();
      return;
    }
    _channel = channel;

    try {
      await channel.ready;
    } catch (_) {
      if (gen == _generation) _scheduleReconnect();
      return;
    }
    if (gen != _generation || !_wantConnected) return;

    _attempt = 0;
    _sub = channel.stream.listen(
      _onData,
      onError: (_) => _scheduleReconnect(),
      onDone: _scheduleReconnect,
      cancelOnError: true,
    );
    final isReconnect = _hadConnected;
    _hadConnected = true;
    _setState(SocketState.connected);
    _startHeartbeat();
    if (isReconnect) onReconnected?.call();
  }

  void _onData(dynamic raw) {
    _pongWatchdog?.cancel(); // any traffic proves the link is alive
    try {
      final decoded = jsonDecode(raw as String);
      if (decoded is Map<String, dynamic>) _frames.add(decoded);
    } catch (e) {
      if (kDebugMode) debugPrint('[Socket] bad frame: $e');
    }
  }

  void _startHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(heartbeatInterval, (_) {
      if (!send({'type': 'ping'})) return;
      _pongWatchdog?.cancel();
      _pongWatchdog = Timer(pongTimeout, () {
        // Silence since our ping: the connection is dead but the OS
        // hasn't noticed. Force the issue.
        _scheduleReconnect();
      });
    });
  }

  void _scheduleReconnect() {
    lastCloseCode = _channel?.closeCode;
    _teardownChannel();
    if (!_wantConnected) {
      _setState(SocketState.disconnected);
      return;
    }
    if (_reconnectTimer?.isActive ?? false) return;
    _setState(SocketState.disconnected);
    final delay = backoffDelay(_attempt, _random.nextDouble());
    _attempt++;
    _reconnectTimer = Timer(delay, _open);
  }

  void _teardownChannel() {
    _heartbeat?.cancel();
    _pongWatchdog?.cancel();
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close(ws_status.normalClosure);
    } catch (_) {}
    _channel = null;
  }

  void _setState(SocketState s) {
    if (_state == s) return;
    _state = s;
    _stateController.add(s);
  }
}
