import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/api_client.dart';
import 'package:handsman/providers/notifications_provider.dart';

import '../helpers/test_stubs.dart';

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
}
