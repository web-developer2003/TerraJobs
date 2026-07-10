import 'dart:convert';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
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

  // ── Phase F, Task F5: name edit + avatar upload/remove ─────────────────
  group('updateMe (PATCH /me/)', () {
    test('PATCHes only the passed fields and updates the in-memory user',
        () async {
      http.Request? seen;
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'id': 1,
            'phone': '+998900000000',
            'role': 'worker',
            'first_name': 'Bahodir',
            'last_name': 'Yusupov',
          }),
          200,
        );
      }));
      final auth = AuthProvider(api, tokens)..user = _user();
      var notified = false;
      auth.addListener(() => notified = true);

      await auth.updateMe(firstName: 'Bahodir', lastName: 'Yusupov');

      expect(seen!.method, 'PATCH');
      expect(seen!.url.path, '/api/me/');
      expect(jsonDecode(seen!.body),
          {'first_name': 'Bahodir', 'last_name': 'Yusupov'});
      expect(auth.user!.firstName, 'Bahodir');
      expect(auth.user!.lastName, 'Yusupov');
      expect(notified, isTrue);
    });

    test('omits fields that were not passed', () async {
      http.Request? seen;
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((request) async {
        seen = request;
        return http.Response(jsonEncode({'id': 1, 'first_name': 'Solo'}), 200);
      }));
      final auth = AuthProvider(api, tokens)..user = _user();

      await auth.updateMe(firstName: 'Solo');

      expect(jsonDecode(seen!.body), {'first_name': 'Solo'});
    });
  });

  group('uploadAvatar (POST /me/avatar/)', () {
    test('uploads multipart to /me/avatar/ (field `image`) and sets the URL',
        () async {
      http.Request? seen;
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'id': 1,
            'phone': '+998900000000',
            'role': 'worker',
            'first_name': 'T',
            'avatar': 'https://cdn.example.com/avatars/2026/07/new.jpg',
          }),
          200,
        );
      }));
      final auth = AuthProvider(api, tokens)..user = _user();
      var notified = false;
      auth.addListener(() => notified = true);

      final file = XFile.fromData(
        Uint8List.fromList([1, 2, 3]),
        name: 'pic.jpg',
        mimeType: 'image/jpeg',
      );
      await auth.uploadAvatar(file);

      expect(seen!.method, 'POST');
      expect(seen!.url.path, '/api/me/avatar/');
      // Multipart body carries the `image` field part.
      expect(seen!.body, contains('name="image"'));
      expect(auth.user!.avatarUrl,
          'https://cdn.example.com/avatars/2026/07/new.jpg');
      expect(notified, isTrue);
    });
  });

  group('removeAvatar (DELETE /me/avatar/)', () {
    test('clears the avatar when the backend returns an empty 204', () async {
      http.Request? seen;
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((request) async {
        seen = request;
        return http.Response('', 204);
      }));
      final auth = AuthProvider(api, tokens)
        ..user = AppUser(
          id: 1,
          phone: '+998900000000',
          role: 'worker',
          firstName: 'T',
          avatarUrl: 'https://cdn.example.com/avatars/old.jpg',
        );

      await auth.removeAvatar();

      expect(seen!.method, 'DELETE');
      expect(seen!.url.path, '/api/me/avatar/');
      expect(auth.user!.avatarUrl, isNull);
      expect(auth.user!.firstName, 'T'); // other fields preserved
    });

    test('adopts the returned user when the backend echoes it', () async {
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'id': 1,
            'phone': '+998900000000',
            'role': 'worker',
            'first_name': 'T',
            'avatar': null,
          }),
          200,
        );
      }));
      final auth = AuthProvider(api, tokens)
        ..user = AppUser(
          id: 1,
          phone: '+998900000000',
          role: 'worker',
          firstName: 'T',
          avatarUrl: 'https://cdn.example.com/avatars/old.jpg',
        );

      await auth.removeAvatar();

      expect(auth.user!.avatarUrl, isNull);
    });
  });
}
