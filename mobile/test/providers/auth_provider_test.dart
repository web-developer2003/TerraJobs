import 'dart:convert';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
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

  // ── Phase F, Task GM-B: change password + change phone ─────────────────
  group('changePassword (POST /me/change-password/)', () {
    test('posts current_password + new_password to the right endpoint',
        () async {
      http.Request? seen;
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((request) async {
        seen = request;
        return http.Response(jsonEncode({'detail': 'Password changed.'}), 200);
      }));
      final auth = AuthProvider(api, tokens)..user = _user();

      await auth.changePassword(
          currentPassword: 'old-pass-1', newPassword: 'new-pass-2');

      expect(seen!.method, 'POST');
      expect(seen!.url.path, '/api/me/change-password/');
      expect(jsonDecode(seen!.body), {
        'current_password': 'old-pass-1',
        'new_password': 'new-pass-2',
      });
    });

    test('stores the fresh token pair the server returns', () async {
      // The server blacklists every outstanding refresh token on a password
      // change and returns a new pair. Dropping it would leave this device
      // holding a revoked token and silently log the user out within an hour.
      final tokens = FakeTokenStore()
        ..accessToken = 'old-access'
        ..refreshToken = 'old-refresh';
      final api = ApiClient(tokens, client: MockClient((request) async {
        return http.Response(
            jsonEncode({
              'detail': 'Password changed.',
              'access': 'fresh-access',
              'refresh': 'fresh-refresh',
            }),
            200);
      }));
      final auth = AuthProvider(api, tokens)..user = _user();

      await auth.changePassword(
          currentPassword: 'old-pass-1', newPassword: 'new-pass-2');

      expect(tokens.accessToken, 'fresh-access');
      expect(tokens.refreshToken, 'fresh-refresh');
    });

    test('a wrong current password surfaces the 400 detail to the UI',
        () async {
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((_) async {
        return http.Response(
            jsonEncode({'detail': 'Current password is incorrect.'}), 400);
      }));
      final auth = AuthProvider(api, tokens)..user = _user();

      await expectLater(
        auth.changePassword(currentPassword: 'wrong', newPassword: 'whatever1'),
        throwsA(isA<ApiRequestException>()
            .having((e) => e.statusCode, 'statusCode', 400)),
      );
    });

    test('a weak new password surfaces the field error', () async {
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'new_password': ['This password is too common.']
          }),
          400,
        );
      }));
      final auth = AuthProvider(api, tokens)..user = _user();

      await expectLater(
        auth.changePassword(currentPassword: 'old', newPassword: 'password'),
        throwsA(isA<ValidationException>().having(
            (e) => e.fieldErrors.keys, 'fieldErrors', contains('new_password'))),
      );
    });
  });

  group('updatePhone (PATCH /me/)', () {
    test('PATCHes /me/ with the phone and adopts the returned user', () async {
      http.Request? seen;
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'id': 1,
            'phone': '+998911112233',
            'role': 'worker',
            'first_name': 'T',
          }),
          200,
        );
      }));
      final auth = AuthProvider(api, tokens)..user = _user();
      var notified = false;
      auth.addListener(() => notified = true);

      await auth.updatePhone(phone: '+998911112233');

      expect(seen!.method, 'PATCH');
      expect(seen!.url.path, '/api/me/');
      expect(jsonDecode(seen!.body), {'phone': '+998911112233'});
      expect(auth.user!.phone, '+998911112233');
      expect(notified, isTrue);
    });

    test('a unique collision on `phone` becomes PhoneInUseException', () async {
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'phone': ['user with this phone already exists.']
          }),
          400,
        );
      }));
      final auth = AuthProvider(api, tokens)..user = _user();

      await expectLater(
        auth.updatePhone(phone: '+998911112233'),
        throwsA(isA<PhoneInUseException>()),
      );
      // The in-memory user is untouched by a rejected change.
      expect(auth.user!.phone, '+998900000000');
    });

    test('a non-phone validation error propagates unchanged', () async {
      final tokens = FakeTokenStore()..accessToken = 'a';
      final api = ApiClient(tokens, client: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'non_field_errors': ['nope']
          }),
          400,
        );
      }));
      final auth = AuthProvider(api, tokens)..user = _user();

      await expectLater(
        auth.updatePhone(phone: '+998911112233'),
        throwsA(isA<ValidationException>()),
      );
    });
  });
}
