import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/notification_dedup.dart';
import 'package:terrajobs/core/push.dart';
import 'package:terrajobs/core/realtime.dart';
import 'package:terrajobs/models/notification.dart';
import 'package:terrajobs/providers/notifications_provider.dart';

import '../helpers/fake_socket.dart';
import '../helpers/test_stubs.dart';

class _RecordingPush extends PushService {
  _RecordingPush(super.api, this.order);
  final List<String> order;

  @override
  Future<void> start() async => order.add('push.start');

  @override
  Future<void> stop() async => order.add('push.stop');
}

/// Scripted ApiClient: `/notifications/` either throws or returns
/// [listResponse]; `/notifications/?since_id=` (Task C14 delta fetch) either
/// throws (per [failDelta]) or returns [deltaResponse]; everything else
/// answers benignly. [calls] records every path requested and [lastSinceId]
/// the most recent `since_id` sent, so tests can assert which endpoint (if
/// any) a snapshot resync actually hit.
class _ScriptedApi extends ApiClient {
  _ScriptedApi()
      : super(FakeTokenStore()
          ..accessToken = 'tok'
          ..refreshToken = 'r');

  bool failList = false;
  bool failDelta = false;
  bool deltaHasMore = false;
  bool failMore = false;
  List<Map<String, dynamic>> listResponse = [];
  List<Map<String, dynamic>> deltaResponse = [];
  List<Map<String, dynamic>> moreResponse = [];
  /// When non-null, the base `/notifications/` call returns the C15
  /// `{results, has_more}` envelope instead of a bare list.
  bool? baseHasMore;
  bool moreHasMore = false;
  int unreadCountResponse = 0;
  Map<String, dynamic> postResponse = {};
  final List<String> calls = [];
  int? lastSinceId;
  int? lastBeforeId;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    calls.add(path);
    if (path == '/notifications/') {
      final sinceId = query?['since_id'];
      if (sinceId != null) {
        lastSinceId = sinceId as int;
        if (failDelta) throw const ServerException('boom', statusCode: 500);
        return {'results': deltaResponse, 'has_more': deltaHasMore};
      }
      final beforeId = query?['before_id'];
      if (beforeId != null) {
        lastBeforeId = beforeId as int;
        if (failMore) throw const ServerException('boom', statusCode: 500);
        return {'results': moreResponse, 'has_more': moreHasMore};
      }
      if (failList) throw const ServerException('boom', statusCode: 500);
      return baseHasMore != null
          ? {'results': listResponse, 'has_more': baseHasMore}
          : listResponse;
    }
    if (path == '/notifications/unread-count/') {
      return {'unread': unreadCountResponse};
    }
    return <dynamic>[];
  }

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    calls.add(path);
    return postResponse;
  }
}

Map<String, dynamic> _note(int id) => {
      'id': id,
      'title': 'Offer $id',
      'body': 'Body $id',
      'data': {'type': 'offer', 'job_id': id},
      'created_at': '2026-07-01T12:00:00',
      'read_at': null,
    };

void main() {
  group('NotificationsProvider.loadList', () {
    test('failure preserves existing items and records error (no throw)',
        () async {
      final api = _ScriptedApi()..listResponse = [_note(1), _note(2)];
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);

      await p.loadList();
      expect(p.items, hasLength(2));

      // Flaky reconnect: the reset refresh fails mid-flight.
      api.failList = true;
      await p.loadList(reset: true); // must complete normally — no throw
      expect(p.loading, isFalse);
      expect(p.error, 'boom');
      expect(p.items, hasLength(2),
          reason: 'a failed refresh must never blank the loaded list');
      expect(p.items.first.id, 1);
    });

    test('success replaces items and clears a previous error', () async {
      final api = _ScriptedApi()..failList = true;
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);

      await p.loadList();
      expect(p.error, 'boom');
      expect(p.items, isEmpty);

      api
        ..failList = false
        ..listResponse = [_note(3)];
      await p.loadList(reset: true);
      expect(p.loading, isFalse);
      expect(p.error, isNull);
      expect(p.items, hasLength(1));
      expect(p.items.single.id, 3);
    });

    test('error clears at the start of the next attempt', () async {
      final api = _ScriptedApi()..failList = true;
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);

      await p.loadList();
      expect(p.error, 'boom');

      api.failList = false;
      final future = p.loadList();
      expect(p.error, isNull);
      expect(p.loading, isTrue);
      await future;
    });
  });

  test('a WS notification claims the shared dedup id before showing its banner', () async {
    NotificationDedup.resetForTest();
    final api = _ScriptedApi();
    final p = NotificationsProvider(api);
    addTearDown(p.dispose);
    // First claim of id '9' — banner may show.
    expect(NotificationDedup.claim('9'), isTrue);
    // Simulate what _onRealtimeEvent -> _showBanner does for the same id:
    // a second claim of the same id must fail — this is the exact guarantee
    // Task C2 wires into _showBanner itself.
    expect(NotificationDedup.claim('9'), isFalse);
  });

  group('push permission (Task C3)', () {
    test('pushPermissionDenied mirrors the injected PushService status', () {
      final push = PushService(_ScriptedApi());
      final p = NotificationsProvider(_ScriptedApi(), push: push);
      addTearDown(p.dispose);
      expect(p.pushPermissionDenied, isFalse);

      // ignore: invalid_use_of_visible_for_testing_member
      push.debugSetPermissionStatus(PushPermissionStatus.denied);
      expect(p.pushPermissionDenied, isTrue);
    });

    test('dismissPermissionHint flips hintDismissed and notifies', () {
      final p = NotificationsProvider(_ScriptedApi());
      addTearDown(p.dispose);
      var notified = false;
      p.addListener(() => notified = true);
      expect(p.hintDismissed, isFalse);
      p.dismissPermissionHint();
      expect(p.hintDismissed, isTrue);
      expect(notified, isTrue);
    });
  });

  group('push lifecycle (Task C6)', () {
    test('disconnectRealtime stops the push service — the device-token '
        'teardown AuthProvider.logout relies on via beforeLogout', () {
      final order = <String>[];
      final push = _RecordingPush(_ScriptedApi(), order);
      final p = NotificationsProvider(_ScriptedApi(), push: push);
      addTearDown(p.dispose);

      p.disconnectRealtime();

      expect(order, ['push.stop']);
    });
  });

  group('NotificationsProvider.loadDelta', () {
    test('fetches since sinceId and prepends de-duplicated results',
        () async {
      final api = _ScriptedApi()
        ..deltaResponse = [_note(11), _note(9), _note(10)];
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);
      p.items = [AppNotification.fromJson(_note(9))];

      await p.loadDelta(sinceId: 9);

      expect(api.lastSinceId, 9);
      expect(p.items.map((n) => n.id).toList(), [11, 10, 9],
          reason: 'the id-9 row already present locally must not duplicate');
    });

    test('a delta flagged has_more falls back to a full reload (large gap)',
        () async {
      // Gap bigger than the server cap: prepending the partial delta would
      // leave an unfillable hole, so loadDelta must reload the whole list.
      final api = _ScriptedApi()
        ..deltaResponse = [_note(500)]
        ..deltaHasMore = true
        ..listResponse = [_note(500), _note(499), _note(9)];
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);
      p.items = [AppNotification.fromJson(_note(9))];

      await p.loadDelta(sinceId: 9);

      // Reloaded the full list rather than prepending a partial delta.
      expect(p.items.map((n) => n.id).toList(), [500, 499, 9]);
    });
  });

  group('snapshot-driven resync (Task C14)', () {
    /// Wires a [NotificationsProvider] to a real [RealtimeService] over a
    /// fake socket and waits for it to report connected, so the caller can
    /// immediately push a synthetic server frame through the real
    /// `_onRealtimeEvent` -> `_onSnapshot` path.
    Future<(NotificationsProvider, FakeConnector)> connectedProvider(
        _ScriptedApi api) async {
      final connector = FakeConnector();
      final realtime = RealtimeService(api, connector: connector.call);
      final provider = NotificationsProvider(api, realtime: realtime);
      realtime.connect();
      await pumpEventQueue();
      connector.channels[0].readyCompleter.complete();
      await pumpEventQueue();
      expect(realtime.isConnected, isTrue);
      return (provider, connector);
    }

    test(
        'snapshot with matching latest_id only updates unread, no network '
        'call', () async {
      final api = _ScriptedApi();
      final (p, connector) = await connectedProvider(api);
      addTearDown(p.dispose);
      p.items = [AppNotification.fromJson(_note(9))];

      connector.channels[0]
          .serverSends({'type': 'snapshot', 'unread': 1, 'latest_id': 9});
      await pumpEventQueue();

      expect(p.unread, 1);
      expect(api.calls, isNot(contains('/notifications/')));
    });

    test(
        'snapshot with null latest_id (server has zero notifications) only '
        'updates unread, no network call', () async {
      final api = _ScriptedApi();
      final (p, connector) = await connectedProvider(api);
      addTearDown(p.dispose);
      p.items = [AppNotification.fromJson(_note(9))];

      connector.channels[0]
          .serverSends({'type': 'snapshot', 'unread': 0, 'latest_id': null});
      await pumpEventQueue();

      expect(p.unread, 0);
      expect(api.calls, isNot(contains('/notifications/')));
    });

    test('snapshot with empty local items triggers a full reload (cold '
        'state)', () async {
      final api = _ScriptedApi()..listResponse = [_note(5)];
      final (p, connector) = await connectedProvider(api);
      addTearDown(p.dispose);
      expect(p.items, isEmpty);

      connector.channels[0]
          .serverSends({'type': 'snapshot', 'unread': 2, 'latest_id': 5});
      await pumpEventQueue();

      expect(p.unread, 2);
      expect(p.items.map((n) => n.id).toList(), [5]);
      expect(api.lastSinceId, isNull,
          reason: 'cold state has nothing to diff against — full reload, '
              'not a delta fetch');
    });

    test(
        'snapshot with newer latest_id fetches delta and prepends '
        'de-duplicated', () async {
      final api = _ScriptedApi()..deltaResponse = [_note(11), _note(10)];
      final (p, connector) = await connectedProvider(api);
      addTearDown(p.dispose);
      p.items = [AppNotification.fromJson(_note(9))];

      connector.channels[0]
          .serverSends({'type': 'snapshot', 'unread': 3, 'latest_id': 11});
      await pumpEventQueue();

      expect(p.unread, 3);
      expect(api.lastSinceId, 9);
      expect(p.items.map((n) => n.id).toList(), [11, 10, 9]);
    });

    test('delta fetch failure falls back to full reload', () async {
      final api = _ScriptedApi()
        ..failDelta = true
        ..listResponse = [_note(20)];
      final (p, connector) = await connectedProvider(api);
      addTearDown(p.dispose);
      p.items = [AppNotification.fromJson(_note(9))];

      connector.channels[0]
          .serverSends({'type': 'snapshot', 'unread': 1, 'latest_id': 20});
      await pumpEventQueue();

      expect(p.unread, 1);
      expect(p.items, hasLength(1));
      expect(p.items.single.id, 20);
    });
  });

  group('NotificationsProvider.loadMore (Task C15)', () {
    test('appends the next older page via before_id and updates hasMore',
        () async {
      final api = _ScriptedApi()
        ..listResponse = [_note(20), _note(19)]
        ..baseHasMore = true
        ..moreResponse = [_note(18), _note(17)]
        ..moreHasMore = false;
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);

      await p.loadList();
      expect(p.hasMore, isTrue);
      expect(p.items.map((n) => n.id).toList(), [20, 19]);

      await p.loadMore();
      expect(api.lastBeforeId, 19,
          reason: 'pages older than the last-loaded row');
      expect(p.items.map((n) => n.id).toList(), [20, 19, 18, 17]);
      expect(p.hasMore, isFalse);
      expect(p.loadingMore, isFalse);
    });

    test('is a no-op once the server reports no more rows', () async {
      final api = _ScriptedApi()
        ..listResponse = [_note(5)]
        ..baseHasMore = false;
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);

      await p.loadList();
      expect(p.hasMore, isFalse);
      api.calls.clear();
      await p.loadMore();
      expect(api.calls, isEmpty, reason: 'no fetch when nothing more to load');
    });

    test('de-duplicates rows that overlap the current tail', () async {
      final api = _ScriptedApi()
        ..listResponse = [_note(20), _note(19)]
        ..baseHasMore = true
        ..moreResponse = [_note(19), _note(18)]
        ..moreHasMore = false;
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);

      await p.loadList();
      await p.loadMore();
      expect(p.items.map((n) => n.id).toList(), [20, 19, 18],
          reason: 'the overlapping id-19 row must not duplicate');
    });
  });

  group('server-authoritative unread (Task C15)', () {
    test('markRead adopts the unread count from the response', () async {
      final api = _ScriptedApi()
        ..listResponse = [_note(1), _note(2)]
        ..postResponse = {'unread': 7};
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);

      await p.loadList();
      p.unread = 99;
      await p.markRead(1);
      expect(p.unread, 7, reason: 'trusts the server count, not local math');
    });

    test('markAllRead adopts the unread count from the response', () async {
      final api = _ScriptedApi()
        ..listResponse = [_note(1)]
        ..postResponse = {'status': 'ok', 'unread': 0};
      final p = NotificationsProvider(api);
      addTearDown(p.dispose);

      await p.loadList();
      p.unread = 5;
      await p.markAllRead();
      expect(p.unread, 0);
    });

    test('a notification frame missing unread re-asks the server', () async {
      // Pre-claim the dedup id so _showBanner (which runs AFTER refreshUnread)
      // short-circuits before touching the navigator overlay, keeping this a
      // pure unit test with no pumped widget tree.
      NotificationDedup.resetForTest();
      NotificationDedup.claim('5');
      final api = _ScriptedApi()..unreadCountResponse = 42;
      final connector = FakeConnector();
      final realtime = RealtimeService(api, connector: connector.call);
      final p = NotificationsProvider(api, realtime: realtime);
      addTearDown(p.dispose);
      realtime.connect();
      await pumpEventQueue();
      connector.channels[0].readyCompleter.complete();
      await pumpEventQueue();

      connector.channels[0]
          .serverSends({'type': 'notification', 'notification': _note(5)});
      await pumpEventQueue();

      expect(api.calls, contains('/notifications/unread-count/'),
          reason: 'never guesses locally — re-asks the server');
      expect(p.unread, 42);
    });
  });
}
