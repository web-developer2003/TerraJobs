// mobile/test/providers/notification_settings_provider_test.dart
//
// Phase F, Task GM-B (contract #5): per-category push preferences backed by
// GET/PATCH /api/me/notification-settings/. The provider is screen-scoped, so
// these tests drive it directly against a MockClient.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/providers/notification_settings_provider.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/test_stubs.dart';

ApiClient _api(MockClientHandler handler) =>
    ApiClient(FakeTokenStore()..accessToken = 'a', client: MockClient(handler));

void main() {
  test('load() GETs /me/notification-settings/ and adopts the three flags',
      () async {
    http.Request? seen;
    final prefs = NotificationSettingsProvider(_api((request) async {
      seen = request;
      return http.Response(
        jsonEncode({'chat': true, 'offers': false, 'job_status': true}),
        200,
      );
    }));

    await prefs.load();

    expect(seen!.method, 'GET');
    expect(seen!.url.path, '/api/me/notification-settings/');
    expect(prefs.loading, isFalse);
    expect(prefs.error, isNull);
    expect(prefs.chat, isTrue);
    expect(prefs.offers, isFalse);
    expect(prefs.jobStatus, isTrue);
  });

  test('a failed load() lands in error instead of throwing', () async {
    final prefs = NotificationSettingsProvider(_api(
        (_) async => http.Response(jsonEncode({'detail': 'boom'}), 500)));

    await prefs.load();

    expect(prefs.loading, isFalse);
    expect(prefs.error, isA<ServerException>());
  });

  test('setKey PATCHes ONLY the toggled key', () async {
    http.Request? seen;
    final prefs = NotificationSettingsProvider(_api((request) async {
      seen = request;
      return http.Response(
        jsonEncode({'chat': true, 'offers': false, 'job_status': true}),
        200,
      );
    }));

    await prefs.setOffers(false);

    expect(seen!.method, 'PATCH');
    expect(seen!.url.path, '/api/me/notification-settings/');
    expect(jsonDecode(seen!.body), {'offers': false});
    expect(prefs.offers, isFalse);
  });

  test('the flip is optimistic: the new value is visible before the PATCH '
      'resolves', () async {
    final prefs = NotificationSettingsProvider(_api((_) async {
      // Observe the state while the request is still in flight.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return http.Response(
        jsonEncode({'chat': false, 'offers': true, 'job_status': true}),
        200,
      );
    }));

    final pending = prefs.setChat(false);
    expect(prefs.chat, isFalse); // already flipped
    await pending;
    expect(prefs.chat, isFalse);
  });

  test('a failed PATCH reverts the flag and rethrows', () async {
    final prefs = NotificationSettingsProvider(_api(
        (_) async => http.Response(jsonEncode({'detail': 'nope'}), 500)));
    expect(prefs.jobStatus, isTrue);

    await expectLater(
      prefs.setJobStatus(false),
      throwsA(isA<ServerException>()),
    );

    expect(prefs.jobStatus, isTrue, reason: 'must revert to the old value');
  });

  test('setting a key to its current value is a no-op (no request)', () async {
    var calls = 0;
    final prefs = NotificationSettingsProvider(_api((_) async {
      calls++;
      return http.Response('{}', 200);
    }));

    await prefs.setChat(true); // already true

    expect(calls, 0);
  });
}
