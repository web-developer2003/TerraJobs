import 'dart:convert';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/test_stubs.dart';

void main() {
  test('request exceeding the deadline throws ApiTimeoutException', () async {
    final client = MockClient((request) async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return http.Response(jsonEncode({'ok': true}), 200);
    });
    final api = ApiClient(FakeTokenStore()..accessToken = 't',
        client: client, timeout: const Duration(milliseconds: 50));
    await expectLater(
        api.get('/jobs/'), throwsA(isA<ApiTimeoutException>()));
  });

  test('two parallel 401s trigger exactly ONE refresh', () async {
    var refreshCalls = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/token/refresh/') {
        refreshCalls++;
        // Hold the refresh open long enough for both 401s to pile up on it.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return http.Response(
            jsonEncode({'access': 'new', 'refresh': 'r2'}), 200);
      }
      if (request.headers['Authorization'] == 'Bearer old') {
        return http.Response(jsonEncode({'detail': 'expired'}), 401);
      }
      return http.Response(jsonEncode({'ok': true}), 200);
    });
    final tokens = FakeTokenStore()
      ..accessToken = 'old'
      ..refreshToken = 'r1';
    final api = ApiClient(tokens, client: client);

    final results = await Future.wait([api.get('/a/'), api.get('/b/')]);

    expect(results, everyElement(equals({'ok': true})));
    expect(refreshCalls, 1);
    expect(tokens.accessToken, 'new');
  });

  test('rotated refresh token from the refresh response is persisted',
      () async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/token/refresh/') {
        return http.Response(
            jsonEncode({'access': 'new', 'refresh': 'rotated'}), 200);
      }
      if (request.headers['Authorization'] == 'Bearer old') {
        return http.Response(jsonEncode({'detail': 'expired'}), 401);
      }
      return http.Response(jsonEncode({'ok': true}), 200);
    });
    final tokens = FakeTokenStore()
      ..accessToken = 'old'
      ..refreshToken = 'r1';
    final api = ApiClient(tokens, client: client);

    await api.get('/me/');

    expect(tokens.refreshToken, 'rotated');
  });

  test('refresh response without a rotated token keeps the old refresh',
      () async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/token/refresh/') {
        return http.Response(jsonEncode({'access': 'new'}), 200);
      }
      if (request.headers['Authorization'] == 'Bearer old') {
        return http.Response(jsonEncode({'detail': 'expired'}), 401);
      }
      return http.Response(jsonEncode({'ok': true}), 200);
    });
    final tokens = FakeTokenStore()
      ..accessToken = 'old'
      ..refreshToken = 'r1';
    await ApiClient(tokens, client: client).get('/me/');
    expect(tokens.refreshToken, 'r1');
  });

  test('uploadFiles retries after a 401 + refresh', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/token/refresh/') {
        return http.Response(jsonEncode({'access': 'new'}), 200);
      }
      if (request.headers['Authorization'] == 'Bearer old') {
        return http.Response(jsonEncode({'detail': 'expired'}), 401);
      }
      return http.Response(jsonEncode({'uploaded': true}), 201);
    });
    final tokens = FakeTokenStore()
      ..accessToken = 'old'
      ..refreshToken = 'r1';
    final api = ApiClient(tokens, client: client);

    final file = XFile.fromData(
      Uint8List.fromList([1, 2, 3]),
      name: 'proof.jpg',
      mimeType: 'image/jpeg',
    );
    final result =
        await api.uploadFiles('/job-days/1/upload-proof/', [file]);

    expect(result, {'uploaded': true});
    expect(tokens.accessToken, 'new');
  });

  test('non-String access value in refresh response is treated as failed refresh',
      () async {
    final tokens = FakeTokenStore()
      ..accessToken = 'dead'
      ..refreshToken = 'r1';
    final api = ApiClient(tokens,
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/token/refresh/') {
            // access is an int, not a String — must NOT throw TypeError
            return http.Response(jsonEncode({'access': 42}), 200);
          }
          return http.Response(jsonEncode({'detail': 'auth required'}), 401);
        }));
    await expectLater(
      api.get('/me/'),
      throwsA(isA<AuthException>()),
    );
  });
}
