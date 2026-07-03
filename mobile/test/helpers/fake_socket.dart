import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

/// Minimal in-memory WebSocketChannel: a StreamController plays the server
/// side and a list records everything the client sends.
class FakeWebSocketChannel implements WebSocketChannel {
  final incoming = StreamController<dynamic>();
  final sent = <String>[];
  final readyCompleter = Completer<void>();
  bool closedByClient = false;

  @override
  int? closeCode;

  @override
  String? closeReason;

  @override
  String? get protocol => null;

  @override
  Future<void> get ready => readyCompleter.future;

  @override
  Stream<dynamic> get stream => incoming.stream;

  @override
  late final WebSocketSink sink = _FakeWebSocketSink(this);

  /// Simulate the server pushing a JSON frame.
  void serverSends(Map<String, dynamic> frame) =>
      incoming.add(jsonEncode(frame));

  /// Simulate the server closing the connection with [code].
  void serverCloses(int code) {
    closeCode = code;
    incoming.close();
  }

  // StreamChannel plumbing (cast/changeSink/pipe/transform/...) is never
  // used by ReconnectingSocket.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWebSocketSink implements WebSocketSink {
  _FakeWebSocketSink(this._channel);
  final FakeWebSocketChannel _channel;

  @override
  void add(dynamic data) => _channel.sent.add(data as String);

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<dynamic> addStream(Stream<dynamic> stream) => stream.forEach(add);

  @override
  Future<dynamic> close([int? closeCode, String? closeReason]) async {
    _channel.closedByClient = true;
    if (!_channel.incoming.isClosed) {
      await _channel.incoming.close();
    }
  }

  @override
  Future<dynamic> get done => _channel.incoming.done;
}

/// Injectable [WebSocketConnector] that hands out fresh fakes and records
/// every URI it was asked to connect to.
class FakeConnector {
  final channels = <FakeWebSocketChannel>[];
  final uris = <Uri>[];

  WebSocketChannel call(Uri uri) {
    uris.add(uri);
    final channel = FakeWebSocketChannel();
    channels.add(channel);
    return channel;
  }
}
