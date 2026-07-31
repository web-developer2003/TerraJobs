import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/token_store.dart';
import 'package:http/http.dart' as http;

/// In-memory TokenStore that never touches flutter_secure_storage, so plain
/// unit tests need no platform-channel mocks.
class FakeTokenStore extends TokenStore {
  @override
  Future<void> load() async {}

  @override
  Future<void> save({required String access, required String refresh}) async {
    accessToken = access;
    refreshToken = refresh;
  }

  @override
  Future<void> clear() async {
    accessToken = null;
    refreshToken = null;
  }
}

class _StubHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // Wallet endpoint expects a Map object; list endpoints expect an array.
    final path = request.url.path;
    final jsonBody = path.endsWith('/notification-settings/')
        ? '{"chat":true,"offers":true,"job_status":true}'
        : path.endsWith('/wallet/')
            ? '{}'
            : '[]';
    final body = utf8.encode(jsonBody);
    return http.StreamedResponse(Stream.value(body), 200);
  }
}

/// Stub HTTP client that returns different job lists for the two hirer tabs.
/// GET /jobs/?mine=hirer              → [{"id":1,"title":"Posted Job",...}]
/// GET /jobs/?mine=hirer&status=...   → [{"id":2,"title":"Active Job",...}]
/// All other list endpoints return []; /wallet/ returns {}.
class _SplitJobsStubClient extends http.BaseClient {
  _SplitJobsStubClient(
      {required this.postedJobJson, required this.activeJobJson});

  final String postedJobJson;
  final String activeJobJson;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path.endsWith('/wallet/')) {
      return _respond('{}');
    }
    if (path.contains('/jobs/')) {
      final params = request.url.queryParameters;
      if (params.containsKey('status')) {
        return _respond('[$activeJobJson]');
      }
      if (params['mine'] != null) {
        return _respond('[$postedJobJson]');
      }
    }
    return _respond('[]');
  }

  static http.StreamedResponse _respond(String json) {
    return http.StreamedResponse(Stream.value(utf8.encode(json)), 200);
  }
}

/// ApiClient that never makes real network calls. Use in widget tests
/// that construct providers but don't exercise network paths.
ApiClient fakeApiClient() => ApiClient(FakeTokenStore(), client: _StubHttpClient());

/// ApiClient whose /jobs/ endpoint returns different lists for the two hirer
/// tabs (by detecting the `status` query param). Used for C1 regression test.
ApiClient splitJobsApiClient({
  required String postedJobJson,
  required String activeJobJson,
}) =>
    ApiClient(
      FakeTokenStore(),
      client: _SplitJobsStubClient(
        postedJobJson: postedJobJson,
        activeJobJson: activeJobJson,
      ),
    );

/// Stubs the flutter_secure_storage method channel (used by ThemeProvider and
/// LocaleProvider constructors) so widget tests can pump the full app.
void mockSecureStorage() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (call) async {
      if (call.method == 'readAll') return <String, String>{};
      return null; // read -> null, write/delete -> ok
    },
  );
}
