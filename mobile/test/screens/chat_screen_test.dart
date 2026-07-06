// mobile/test/screens/chat_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/api_client.dart';
import 'package:handsman/core/token_store.dart';
import 'package:handsman/l10n/gen/app_localizations.dart';
import 'package:handsman/models/user.dart';
import 'package:handsman/providers/auth_provider.dart';
import 'package:handsman/screens/chat_screen.dart';
import 'package:handsman/ui/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../helpers/test_stubs.dart';

// ── Fake HTTP client that throws an error on the conversation endpoint ──

class _ThrowingHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw Exception('Network error: Connection refused');
  }
}

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  _FakeAuth(this.api);
  @override
  final ApiClient api;
  @override
  AppUser? user = AppUser(
      id: 1, phone: '+998901234567', role: 'worker', firstName: 'Test');
  @override
  bool get isAuthenticated => true;
  @override
  bool loading = false;
  @override
  Future<void> Function()? beforeLogout;
  @override
  TokenStore get tokens => FakeTokenStore();
  @override
  Future<void> bootstrap() async {}
  @override
  Future<void> login(_, __) async {}
  @override
  Future<void> register(
      {required phone,
      required password,
      required role,
      firstName = ''}) async {}
  @override
  Future<void> refreshUser() async {}
  @override
  Future<void> updateWorkerProfile(_) async {}
  @override
  Future<void> verifyMyId() async {}
  @override
  Future<void> logout() async {}
}

Widget _pumpChatScreen(ApiClient api) {
  mockSecureStorage();
  return ChangeNotifierProvider<AuthProvider>(
    create: (_) => _FakeAuth(api),
    child: MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('uz'),
      home: const ChatScreen(jobId: 42),
    ),
  );
}

void main() {
  testWidgets('shows error message and retry button when API throws exception',
      (tester) async {
    final api =
        ApiClient(FakeTokenStore(), client: _ThrowingHttpClient());
    await tester.pumpWidget(_pumpChatScreen(api));
    // Pump to let _init() execute and settle to show the error state
    await tester.pumpAndSettle();

    // Expect error text to be visible
    expect(find.textContaining('Connection refused'), findsOneWidget);
    // Expect NO spinner (if there's no error, spinner shows)
    expect(find.byType(CircularProgressIndicator), findsNothing);
    // Expect retry button
    expect(find.text('Retry'), findsOneWidget);
  });
}
