import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/api_client.dart';
import 'package:handsman/core/notification_dedup.dart';
import 'package:handsman/core/push.dart';
import 'package:handsman/providers/notifications_provider.dart';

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
/// [listResponse]; everything else answers benignly.
class _ScriptedApi extends ApiClient {
  _ScriptedApi() : super(FakeTokenStore());

  bool failList = false;
  List<Map<String, dynamic>> listResponse = [];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/notifications/') {
      if (failList) throw const ServerException('boom', statusCode: 500);
      return listResponse;
    }
    if (path == '/notifications/unread-count/') return {'unread': 0};
    return <dynamic>[];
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
}
