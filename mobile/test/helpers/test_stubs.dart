import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/api_client.dart';
import 'package:handsman/core/token_store.dart';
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
    final jsonBody = path.endsWith('/wallet/') ? '{}' : '[]';
    final body = utf8.encode(jsonBody);
    return http.StreamedResponse(Stream.value(body), 200);
  }
}

/// ApiClient that never makes real network calls. Use in widget tests
/// that construct providers but don't exercise network paths.
ApiClient fakeApiClient() => ApiClient(FakeTokenStore(), client: _StubHttpClient());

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
