import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/api_client.dart';
import 'package:handsman/providers/chat_unread_provider.dart';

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

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/conversations/unread-count/') {
      calls++;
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
}
