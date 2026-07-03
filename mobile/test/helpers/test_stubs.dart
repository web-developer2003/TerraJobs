import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/token_store.dart';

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
