import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/api_client.dart';
import 'package:handsman/core/realtime.dart';
import 'package:handsman/providers/notifications_provider.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/fake_socket.dart';
import '../helpers/test_stubs.dart';

void main() {
  test('reconnect resyncs unread count and the notification list', () {
    fakeAsync((async) {
      final calls = <String>[];
      final client = MockClient((request) async {
        calls.add(request.url.path);
        if (request.url.path == '/api/notifications/unread-count/') {
          return http.Response(jsonEncode({'unread': 3}), 200);
        }
        return http.Response(jsonEncode([]), 200);
      });
      final tokens = FakeTokenStore()
        ..accessToken = 'tok'
        ..refreshToken = 'r';
      final api = ApiClient(tokens, client: client);
      final connector = FakeConnector();
      final realtime = RealtimeService(api, connector: connector.call);
      final provider = NotificationsProvider(api, realtime: realtime);

      realtime.connect();
      async.flushMicrotasks();
      connector.channels[0].readyCompleter.complete();
      async.flushMicrotasks();
      expect(realtime.isConnected, isTrue);
      expect(calls, isEmpty); // first connect: no resync needed

      // Connection drops...
      connector.channels[0].serverCloses(1006);
      async.elapse(const Duration(seconds: 31));
      async.flushMicrotasks();
      expect(connector.channels, hasLength(2));

      // ...and comes back: the server greets with a snapshot frame, which
      // drives the resync (Task C14) — local `items` is still empty here
      // (this provider never called loadList), so the snapshot's newer
      // latest_id triggers a full reload, NOT a separate unread-count call
      // (unread comes from the snapshot frame itself).
      connector.channels[1].readyCompleter.complete();
      async.flushMicrotasks();
      connector.channels[1].serverSends(
          {'type': 'snapshot', 'unread': 3, 'latest_id': 9});
      async.flushMicrotasks();
      expect(calls, contains('/api/notifications/'));
      expect(calls, isNot(contains('/api/notifications/unread-count/')));
      expect(provider.unread, 3);

      provider.dispose();
    });
  });

  test('4401 close refreshes the token exactly once before reconnecting',
      () {
    fakeAsync((async) {
      var refreshCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/token/refresh/') {
          refreshCalls++;
          return http.Response(
              jsonEncode({'access': 'new', 'refresh': 'r2'}), 200);
        }
        if (request.url.path == '/api/notifications/unread-count/') {
          return http.Response(jsonEncode({'unread': 0}), 200);
        }
        return http.Response(jsonEncode([]), 200);
      });
      final tokens = FakeTokenStore()
        ..accessToken = 'old'
        ..refreshToken = 'r1';
      final api = ApiClient(tokens, client: client);
      final connector = FakeConnector();
      final realtime = RealtimeService(api, connector: connector.call);

      realtime.connect();
      async.flushMicrotasks();
      expect(connector.uris[0].queryParameters['token'], 'old');
      connector.channels[0].readyCompleter.complete();
      async.flushMicrotasks();

      // The server rejects the now-expired token mid-session.
      connector.channels[0].serverCloses(4401);
      async.elapse(const Duration(seconds: 31));
      async.flushMicrotasks();

      expect(refreshCalls, 1);
      expect(connector.uris, hasLength(2));
      expect(connector.uris[1].queryParameters['token'], 'new');
      expect(tokens.refreshToken, 'r2'); // rotation persisted

      realtime.dispose();
    });
  });

  group('RealtimeEvent.fromJson — snapshot frame (Task C14)', () {
    test('isSnapshot is true only for a snapshot frame', () {
      expect(
        RealtimeEvent.fromJson(
            {'type': 'snapshot', 'unread': 0, 'latest_id': null}).isSnapshot,
        isTrue,
      );
      expect(
        RealtimeEvent.fromJson({'type': 'notification'}).isSnapshot,
        isFalse,
      );
    });

    test('latestId parses an int latest_id', () {
      final e = RealtimeEvent.fromJson(
          {'type': 'snapshot', 'unread': 2, 'latest_id': 42});
      expect(e.latestId, 42);
      expect(e.unread, 2);
    });

    test('latestId is null when latest_id is absent or null', () {
      expect(
        RealtimeEvent.fromJson(
            {'type': 'snapshot', 'unread': 0, 'latest_id': null}).latestId,
        isNull,
      );
      expect(
        RealtimeEvent.fromJson({'type': 'snapshot', 'unread': 0}).latestId,
        isNull,
      );
    });

    test('latestId parses a numeric string latest_id', () {
      final e = RealtimeEvent.fromJson(
          {'type': 'snapshot', 'unread': 1, 'latest_id': '17'});
      expect(e.latestId, 17);
    });
  });
}
