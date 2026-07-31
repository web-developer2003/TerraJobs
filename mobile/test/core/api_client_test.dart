import 'dart:convert';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/test_stubs.dart';

void main() {
  ApiClient apiWith(MockClient client) =>
      ApiClient(FakeTokenStore()..accessToken = 't', client: client);

  group('ApiClient error mapping', () {
    test('DRF {detail: ...} body becomes ApiRequestException with message',
        () async {
      final api = apiWith(MockClient((_) async =>
          http.Response(jsonEncode({'detail': 'Not found.'}), 404)));
      await expectLater(
        api.get('/jobs/999/'),
        throwsA(isA<ApiRequestException>()
            .having((e) => e.message, 'message', 'Not found.')
            .having((e) => e.statusCode, 'statusCode', 404)),
      );
    });

    test('DRF field-error map becomes ValidationException with fieldErrors',
        () async {
      final api = apiWith(MockClient((_) async => http.Response(
          jsonEncode({
            'phone': ['This field is required.'],
            'password': ['Too short.'],
          }),
          400)));
      await expectLater(
        api.post('/auth/register/', body: {}),
        throwsA(isA<ValidationException>()
            .having((e) => e.fieldErrors['phone'], 'phone errors',
                ['This field is required.'])
            .having((e) => e.fieldErrors['password'], 'password errors',
                ['Too short.'])
            .having((e) => e.statusCode, 'statusCode', 400)),
      );
    });

    test('non-JSON 502 HTML body becomes ServerException', () async {
      final api = apiWith(MockClient((_) async =>
          http.Response('<html><body>Bad gateway</body></html>', 502)));
      await expectLater(
        api.get('/jobs/'),
        throwsA(isA<ServerException>()
            .having((e) => e.statusCode, 'statusCode', 502)),
      );
    });

    test('5xx JSON body still becomes ServerException', () async {
      final api = apiWith(MockClient((_) async =>
          http.Response(jsonEncode({'detail': 'boom'}), 500)));
      await expectLater(
          api.get('/jobs/'), throwsA(isA<ServerException>()));
    });

    test('network throw becomes NetworkException', () async {
      final api = apiWith(MockClient(
          (_) async => throw http.ClientException('Connection refused')));
      await expectLater(
          api.get('/jobs/'), throwsA(isA<NetworkException>()));
    });

    test('401 with failed refresh becomes AuthException and clears tokens',
        () async {
      final tokens = FakeTokenStore()
        ..accessToken = 'dead'
        ..refreshToken = 'dead-r';
      final api = ApiClient(tokens, client: MockClient((request) async {
        if (request.url.path == '/api/auth/token/refresh/') {
          return http.Response(
              jsonEncode({'detail': 'Token is invalid'}), 401);
        }
        return http.Response(jsonEncode({'detail': 'auth required'}), 401);
      }));
      await expectLater(api.get('/me/'), throwsA(isA<AuthException>()));
      expect(tokens.accessToken, isNull);
      expect(tokens.refreshToken, isNull);
    });

    test('401 then successful refresh retries and succeeds', () async {
      final tokens = FakeTokenStore()
        ..accessToken = 'old'
        ..refreshToken = 'r1';
      final api = ApiClient(tokens, client: MockClient((request) async {
        if (request.url.path == '/api/auth/token/refresh/') {
          return http.Response(jsonEncode({'access': 'new'}), 200);
        }
        if (request.headers['Authorization'] == 'Bearer old') {
          return http.Response(jsonEncode({'detail': 'expired'}), 401);
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      }));
      expect(await api.get('/me/'), {'ok': true});
      expect(tokens.accessToken, 'new');
    });

    test(
        'refresh returns 200 with non-JSON body → caller gets AuthException, '
        'not FormatException', () async {
      final tokens = FakeTokenStore()
        ..accessToken = 'dead'
        ..refreshToken = 'r1';
      final api = ApiClient(tokens, client: MockClient((request) async {
        if (request.url.path == '/api/auth/token/refresh/') {
          return http.Response('<html>200 but broken</html>', 200);
        }
        return http.Response(jsonEncode({'detail': 'auth required'}), 401);
      }));
      await expectLater(
        api.get('/me/'),
        throwsA(isA<AuthException>()),
      );
    });

    test(
        'refresh returns 200 with {} (missing access key) → AuthException',
        () async {
      final tokens = FakeTokenStore()
        ..accessToken = 'dead'
        ..refreshToken = 'r1';
      final api = ApiClient(tokens, client: MockClient((request) async {
        if (request.url.path == '/api/auth/token/refresh/') {
          return http.Response(jsonEncode(<String, dynamic>{}), 200);
        }
        return http.Response(jsonEncode({'detail': 'auth required'}), 401);
      }));
      await expectLater(
        api.get('/me/'),
        throwsA(isA<AuthException>()),
      );
    });

    test('uploadFiles: ClientException during send becomes NetworkException',
        () async {
      final api = apiWith(
          MockClient((_) async => throw http.ClientException('boom')));
      final fakeFile = XFile.fromData(
        Uint8List.fromList([0, 1, 2]),
        name: 'photo.jpg',
        mimeType: 'image/jpeg',
      );
      await expectLater(
        api.uploadFiles('/jobs/1/photos/', [fakeFile]),
        throwsA(isA<NetworkException>()),
      );
    });

    test(
        'refresh throws (network error) → error propagates; later request can '
        'still refresh (completer was reset)', () async {
      final tokens = FakeTokenStore()
        ..accessToken = 'old'
        ..refreshToken = 'r1';
      var refreshShouldFail = true;
      final api = ApiClient(tokens, client: MockClient((request) async {
        if (request.url.path == '/api/auth/token/refresh/') {
          if (refreshShouldFail) {
            throw http.ClientException('refresh network down');
          }
          // Success case: return valid refresh response
          return http.Response(jsonEncode({'access': 'new'}), 200);
        }
        // Non-refresh requests
        if (request.headers['Authorization'] == 'Bearer old') {
          return http.Response(jsonEncode({'detail': 'expired'}), 401);
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      }));

      // Phase 1: request triggers 401, refresh throws NetworkException.
      // Verify the error propagates to the caller.
      await expectLater(
        api.get('/me/'),
        throwsA(isA<NetworkException>()
            .having((e) => e.message, 'message', contains('refresh network'))),
      );

      // Phase 2: flip the refresh mock to succeed, issue another request.
      // If _refreshCompleter was NOT reset, this would hang/fail. Since it IS
      // reset in the finally block, the new 401 can trigger a fresh refresh.
      refreshShouldFail = false;
      expect(await api.get('/me/'), {'ok': true});
      expect(tokens.accessToken, 'new');
    });
  });

  group('upload timeout', () {
    XFile fakePhoto() => XFile.fromData(
          Uint8List.fromList([0, 1, 2]),
          name: 'photo.jpg',
          mimeType: 'image/jpeg',
        );

    MockClient slowClient(Duration delay) => MockClient((_) async {
          await Future<void>.delayed(delay);
          return http.Response(jsonEncode({'ok': true}), 200);
        });

    test(
        'upload slower than `timeout` but under `uploadTimeout` succeeds '
        '(uploads use their own deadline)', () async {
      final api = ApiClient(
        FakeTokenStore()..accessToken = 't',
        client: slowClient(const Duration(milliseconds: 200)),
        timeout: const Duration(milliseconds: 50),
        uploadTimeout: const Duration(seconds: 5),
      );
      expect(
        await api.uploadFiles('/job-days/1/upload-proof/', [fakePhoto()]),
        {'ok': true},
      );
    });

    test('upload slower than `uploadTimeout` throws ApiTimeoutException',
        () async {
      final api = ApiClient(
        FakeTokenStore()..accessToken = 't',
        client: slowClient(const Duration(milliseconds: 200)),
        timeout: const Duration(seconds: 5),
        uploadTimeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        api.uploadFiles('/job-days/1/upload-proof/', [fakePhoto()]),
        throwsA(isA<ApiTimeoutException>()),
      );
    });

    test('non-upload requests still use the standard `timeout`', () async {
      final api = ApiClient(
        FakeTokenStore()..accessToken = 't',
        client: slowClient(const Duration(milliseconds: 200)),
        timeout: const Duration(milliseconds: 50),
        uploadTimeout: const Duration(seconds: 5),
      );
      await expectLater(
          api.get('/jobs/'), throwsA(isA<ApiTimeoutException>()));
    });
  });
}
