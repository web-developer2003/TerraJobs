import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/api_client.dart';
import 'package:handsman/models/user.dart';
import 'package:handsman/providers/auth_provider.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/test_stubs.dart';

class _RecordingTokenStore extends FakeTokenStore {
  _RecordingTokenStore(this.log);
  final List<String> log;

  @override
  Future<void> clear() async {
    log.add('tokens.clear');
    await super.clear();
  }
}

AppUser _user() =>
    AppUser(id: 1, phone: '+998900000000', role: 'worker', firstName: 'T');

void main() {
  test('a dead session (failed refresh) logs the user out via authFailures',
      () async {
    final tokens = FakeTokenStore()
      ..accessToken = 'dead'
      ..refreshToken = 'dead-r';
    final api = ApiClient(tokens, client: MockClient((request) async {
      // Every call, including the refresh, is rejected.
      return http.Response(jsonEncode({'detail': 'nope'}), 401);
    }));
    final auth = AuthProvider(api, tokens)..user = _user();
    var notified = false;
    auth.addListener(() => notified = true);

    await expectLater(api.get('/me/'), throwsA(isA<AuthException>()));
    // Let the broadcast stream deliver.
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(auth.user, isNull);
    expect(notified, isTrue);
  });

  test('logout runs teardown BEFORE clearing tokens', () async {
    final order = <String>[];
    final tokens = _RecordingTokenStore(order)
      ..accessToken = 'a'
      ..refreshToken = 'r';
    final api = ApiClient(tokens,
        client: MockClient((_) async => http.Response('{}', 200)));
    final auth = AuthProvider(api, tokens)
      ..user = _user()
      ..beforeLogout = () async => order.add('teardown');

    await auth.logout();

    expect(order, ['teardown', 'tokens.clear']);
    expect(auth.user, isNull);
    expect(tokens.accessToken, isNull);
  });

  test('a teardown failure never blocks logout', () async {
    final tokens = FakeTokenStore()
      ..accessToken = 'a'
      ..refreshToken = 'r';
    final api = ApiClient(tokens,
        client: MockClient((_) async => http.Response('{}', 200)));
    final auth = AuthProvider(api, tokens)
      ..user = _user()
      ..beforeLogout = () async => throw Exception('push server down');

    await auth.logout();

    expect(auth.user, isNull);
    expect(tokens.accessToken, isNull);
  });
}
