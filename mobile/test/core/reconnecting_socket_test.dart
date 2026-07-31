import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/reconnecting_socket.dart';

import '../helpers/fake_socket.dart';

void main() {
  final wsUri = Uri.parse('ws://test/ws/user/?token=t');

  test('connects, forwards frames, pings on interval, pong keeps it alive',
      () {
    fakeAsync((async) {
      final connector = FakeConnector();
      final socket = ReconnectingSocket(
        buildUri: () async => wsUri,
        connector: connector.call,
      );
      final frames = <Map<String, dynamic>>[];
      socket.frames.listen(frames.add);
      final states = <SocketState>[];
      socket.state.listen(states.add);

      expect(socket.send({'type': 'ping'}), isFalse); // not connected yet

      socket.connect();
      async.flushMicrotasks();
      expect(connector.uris, [wsUri]);
      expect(socket.currentState, SocketState.connecting);

      connector.channels.single.readyCompleter.complete();
      async.flushMicrotasks();
      expect(socket.currentState, SocketState.connected);

      connector.channels.single.serverSends({'type': 'connected'});
      async.flushMicrotasks();
      expect(frames, [
        {'type': 'connected'}
      ]);

      // Heartbeat fires at 25s.
      async.elapse(const Duration(seconds: 25));
      expect(connector.channels.single.sent,
          [jsonEncode({'type': 'ping'})]);

      // Server answers within the 10s pong window: stays connected.
      connector.channels.single.serverSends({'type': 'pong'});
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 11));
      expect(socket.currentState, SocketState.connected);

      expect(states, [SocketState.connecting, SocketState.connected]);
      socket.disconnect();
      async.flushMicrotasks();
      expect(socket.currentState, SocketState.disconnected);
    });
  });

  test('send returns true only while connected', () {
    fakeAsync((async) {
      final connector = FakeConnector();
      final socket = ReconnectingSocket(
        buildUri: () async => wsUri,
        connector: connector.call,
      );
      socket.connect();
      async.flushMicrotasks();
      connector.channels.single.readyCompleter.complete();
      async.flushMicrotasks();

      expect(socket.send({'type': 'ping'}), isTrue);
      expect(connector.channels.single.sent,
          [jsonEncode({'type': 'ping'})]);

      socket.disconnect();
      async.flushMicrotasks();
      expect(socket.send({'type': 'ping'}), isFalse);
    });
  });

  test('missing pong tears down and reconnects; onReconnected fires', () {
    fakeAsync((async) {
      final connector = FakeConnector();
      var reconnects = 0;
      final socket = ReconnectingSocket(
        buildUri: () async => wsUri,
        connector: connector.call,
      )..onReconnected = () => reconnects++;

      socket.connect();
      async.flushMicrotasks();
      connector.channels[0].readyCompleter.complete();
      async.flushMicrotasks();
      expect(socket.currentState, SocketState.connected);
      expect(reconnects, 0); // first connect is not a REconnect

      // Ping at t=25s, then 10s of silence -> watchdog kills the socket.
      async.elapse(const Duration(seconds: 25));
      async.elapse(const Duration(seconds: 10));
      expect(socket.currentState, SocketState.disconnected);

      // Attempt 0 backoff is at most 1s.
      async.elapse(const Duration(seconds: 1));
      async.flushMicrotasks();
      expect(connector.channels, hasLength(2));
      connector.channels[1].readyCompleter.complete();
      async.flushMicrotasks();
      expect(socket.currentState, SocketState.connected);
      expect(reconnects, 1);

      socket.disconnect();
    });
  });

  test('server close records the close code and reconnects', () {
    fakeAsync((async) {
      final connector = FakeConnector();
      final socket = ReconnectingSocket(
        buildUri: () async => wsUri,
        connector: connector.call,
      );
      socket.connect();
      async.flushMicrotasks();
      connector.channels[0].readyCompleter.complete();
      async.flushMicrotasks();

      connector.channels[0].serverCloses(4401);
      async.flushMicrotasks();
      expect(socket.lastCloseCode, 4401);
      expect(socket.currentState, SocketState.disconnected);

      async.elapse(const Duration(seconds: 1)); // attempt-0 retry
      async.flushMicrotasks();
      expect(connector.channels, hasLength(2));

      socket.disconnect();
    });
  });

  test('buildUri returning null leaves the socket disconnected', () {
    fakeAsync((async) {
      final connector = FakeConnector();
      final socket = ReconnectingSocket(
        buildUri: () async => null,
        connector: connector.call,
      );
      socket.connect();
      async.flushMicrotasks();
      expect(socket.currentState, SocketState.disconnected);
      async.elapse(const Duration(minutes: 2));
      expect(connector.channels, isEmpty); // no retry storm without a token
      expect(socket.send({'type': 'ping'}), isFalse);
    });
  });

  test('backoff schedule: exponential, capped at 30s, jitter within bounds',
      () {
    // unitRandom = 1.0 gives the cap for each attempt: 1,2,4,8,16,30,30...
    expect(ReconnectingSocket.backoffDelay(0, 1),
        const Duration(seconds: 1));
    expect(ReconnectingSocket.backoffDelay(1, 1),
        const Duration(seconds: 2));
    expect(ReconnectingSocket.backoffDelay(2, 1),
        const Duration(seconds: 4));
    expect(ReconnectingSocket.backoffDelay(3, 1),
        const Duration(seconds: 8));
    expect(ReconnectingSocket.backoffDelay(4, 1),
        const Duration(seconds: 16));
    expect(ReconnectingSocket.backoffDelay(5, 1),
        const Duration(seconds: 30));
    expect(ReconnectingSocket.backoffDelay(50, 1),
        const Duration(seconds: 30));
    // unitRandom = 0.0 gives the 250ms jitter floor.
    expect(ReconnectingSocket.backoffDelay(0, 0),
        const Duration(milliseconds: 250));
    // Full jitter always lands inside [250ms, cap].
    for (var attempt = 0; attempt < 8; attempt++) {
      for (final r in [0.0, 0.25, 0.5, 0.75, 1.0]) {
        final d = ReconnectingSocket.backoffDelay(attempt, r);
        expect(d, greaterThanOrEqualTo(const Duration(milliseconds: 250)));
        expect(d, lessThanOrEqualTo(const Duration(seconds: 30)));
      }
    }
  });
}
