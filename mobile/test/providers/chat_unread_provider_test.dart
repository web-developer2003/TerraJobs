import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/realtime.dart';
import 'package:terrajobs/providers/chat_unread_provider.dart';

import '../helpers/test_stubs.dart';

/// Scripted ApiClient: answers `/conversations/unread-count/` with [count]
/// (or throws when [fail]) and records how many times it was hit.
class _CountApi extends ApiClient {
  _CountApi()
      : super(FakeTokenStore()
          ..accessToken = 'tok'
          ..refreshToken = 'r');

  int count = 0;
  bool fail = false;
  int calls = 0;
  /// Keeps a refresh in flight long enough to observe coalescing.
  Duration? delay;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/conversations/unread-count/') {
      calls++;
      if (delay != null) await Future<void>.delayed(delay!);
      if (fail) throw const ServerException('boom', statusCode: 500);
      return {'unread': count};
    }
    return <dynamic>[];
  }
}

void main() {
  test('refresh sets unread from the server response', () async {
    final api = _CountApi()..count = 4;
    final p = ChatUnreadProvider(api);
    addTearDown(p.dispose);

    expect(p.unread, 0);
    await p.refresh();
    expect(p.unread, 4);
  });

  test('refresh swallows errors and keeps the last good value', () async {
    final api = _CountApi()..count = 3;
    final p = ChatUnreadProvider(api);
    addTearDown(p.dispose);

    await p.refresh();
    expect(p.unread, 3);

    api.fail = true;
    await p.refresh(); // must not throw
    expect(p.unread, 3, reason: 'best-effort poll keeps the last good value');
  });

  test('startPolling refreshes immediately and flips isPolling', () async {
    final api = _CountApi()..count = 2;
    final p = ChatUnreadProvider(api);
    addTearDown(p.dispose);

    expect(p.isPolling, isFalse);
    p.startPolling();
    expect(p.isPolling, isTrue);
    await pumpEventQueue();
    expect(api.calls, greaterThanOrEqualTo(1));
    expect(p.unread, 2);

    p.stopPolling();
    expect(p.isPolling, isFalse);
  });

  group('realtime chat_message (Task G2)', () {
    RealtimeEvent chatFrame({int conversationId = 7, int messageId = 31}) =>
        RealtimeEvent.fromJson({
          'type': 'chat_message',
          'conversation_id': conversationId,
          'message_id': messageId,
          'sender_id': 4,
          'preview': 'salom',
          'created_at': '2026-07-22T10:00:00Z',
        });

    test('bumps the badge immediately, without waiting for the poll',
        () async {
      final api = _CountApi()..count = 5;
      final p = ChatUnreadProvider(api);
      addTearDown(p.dispose);
      final events = StreamController<RealtimeEvent>.broadcast();
      addTearDown(events.close);
      p.bindRealtime(events.stream);

      var notified = 0;
      p.addListener(() => notified++);

      events.add(chatFrame());
      await pumpEventQueue();

      // Optimistic bump landed synchronously (no 30s poll involved) and the
      // server value then reconciled it.
      expect(notified, greaterThanOrEqualTo(1));
      expect(p.isPolling, isFalse, reason: 'no poller was ever started');
      expect(api.calls, 1, reason: 'exactly one authoritative refresh');
      expect(p.unread, 5, reason: 'server count overwrites the optimistic +1');
    });

    test('server count overwrites rather than accumulates (no double count)',
        () async {
      final api = _CountApi()
        ..count = 2
        ..delay = const Duration(milliseconds: 20);
      final p = ChatUnreadProvider(api);
      addTearDown(p.dispose);
      final events = StreamController<RealtimeEvent>.broadcast();
      addTearDown(events.close);
      p.bindRealtime(events.stream);

      events.add(chatFrame(messageId: 1));
      events.add(chatFrame(messageId: 2));
      events.add(chatFrame(messageId: 3));
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(p.unread, 2, reason: '3 frames must not stack onto the server 2');
      expect(api.calls, 2,
          reason: 'the two frames arriving mid-flight coalesce into one '
              'follow-up refresh');
    });

    test('a frame for the open conversation does not touch the badge',
        () async {
      final api = _CountApi()..count = 9;
      final p = ChatUnreadProvider(api);
      addTearDown(p.dispose);
      final events = StreamController<RealtimeEvent>.broadcast();
      addTearDown(events.close);
      p.bindRealtime(events.stream);

      p.enterConversation(7);
      events.add(chatFrame(conversationId: 7));
      await pumpEventQueue();

      expect(p.unread, 0, reason: 'the user is reading that thread');
      expect(api.calls, 0);

      // Another conversation still counts.
      events.add(chatFrame(conversationId: 8));
      await pumpEventQueue();
      expect(api.calls, 1);
      expect(p.unread, 9);
    });

    test('chat_message frames are re-broadcast for the inbox', () async {
      final api = _CountApi();
      final p = ChatUnreadProvider(api);
      addTearDown(p.dispose);
      final events = StreamController<RealtimeEvent>.broadcast();
      addTearDown(events.close);
      p.bindRealtime(events.stream);

      final seen = <int?>[];
      p.chatMessages.listen((e) => seen.add(e.conversationId));

      events.add(chatFrame(conversationId: 3));
      events.add(RealtimeEvent.fromJson(
          {'type': 'notification', 'event': 'offer', 'job_id': 1}));
      await pumpEventQueue();

      expect(seen, [3], reason: 'only chat frames are re-broadcast');
    });
  });
}
