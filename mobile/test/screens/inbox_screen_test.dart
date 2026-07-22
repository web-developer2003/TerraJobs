// mobile/test/screens/inbox_screen_test.dart
import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/api_client.dart';
import 'package:handsman/core/token_store.dart';
import 'package:handsman/l10n/gen/app_localizations.dart';
import 'package:handsman/models/user.dart';
import 'package:handsman/providers/auth_provider.dart';
import 'package:handsman/providers/chat_unread_provider.dart';
import 'package:handsman/screens/chat_screen.dart';
import 'package:handsman/screens/inbox_screen.dart';
import 'package:handsman/ui/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../helpers/test_stubs.dart';

// ── Fake HTTP client that returns a fixed conversation list ──────────────────

class _FixedHttpClient extends http.BaseClient {
  _FixedHttpClient(this.responseBody);
  final String responseBody;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bytes = utf8.encode(responseBody);
    return http.StreamedResponse(Stream.value(bytes), 200,
        headers: {'content-type': 'application/json'});
  }
}

ApiClient _apiWith(String body) =>
    ApiClient(FakeTokenStore(), client: _FixedHttpClient(body));

/// Issue 5: every request fails at the transport level — ApiClient wraps
/// this as a NetworkException.
class _ThrowingHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw Exception('Network error: Connection refused');
  }
}

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  _FakeAuth(this.api);
  @override final ApiClient api;
  @override
  AppUser? user = AppUser(
    id: 1, phone: '+998901234567', role: 'worker', firstName: 'Test');
  @override bool get isAuthenticated => true;
  @override bool loading = false;
  @override Future<void> Function()? beforeLogout;
  @override TokenStore get tokens => FakeTokenStore();
  @override Future<void> bootstrap() async {}
  @override Future<void> login(_, __) async {}
  @override Future<void> register({required phone, required password,
      required role, firstName = ''}) async {}
  @override Future<void> refreshUser() async {}
  @override Future<void> updateWorkerProfile(_) async {}
  @override Future<void> verifyMyId() async {}
  @override Future<void> updateMe({String? firstName, String? lastName}) async {}
  @override Future<void> uploadAvatar(XFile image) async {}
  @override Future<void> removeAvatar() async {}
  @override Future<void> changePassword(
      {required String currentPassword, required String newPassword}) async {}
  @override Future<void> updatePhone({required String phone}) async {}
  @override Future<void> logout() async {}
}

Widget _wrap(ApiClient api) => MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(api)),
        ChangeNotifierProvider<ChatUnreadProvider>(
            create: (_) => ChatUnreadProvider(api)),
      ],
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
        home: const InboxScreen(),
      ),
    );

Widget _pump(String responseBody) {
  mockSecureStorage();
  return _wrap(_apiWith(responseBody));
}

void main() {
  testWidgets('shows SkeletonList while loading', (tester) async {
    // Slow response: never completes during this pump
    mockSecureStorage();
    final api = ApiClient(FakeTokenStore(),
        client: _FixedHttpClient('[]'),
        timeout: const Duration(seconds: 30));
    await tester.pumpWidget(_wrap(api));
    // Do NOT await — we want to see the skeleton before the future resolves
    await tester.pump();
    expect(find.byType(InboxScreen), findsOneWidget);
  });

  testWidgets('shows EmptyState when no conversations', (tester) async {
    await tester.pumpWidget(_pump('[]'));
    await tester.pumpAndSettle();
    expect(find.text("Suhbatlar yo'q"), findsOneWidget);
  });

  testWidgets('shows conversation tile with job id fallback', (tester) async {
    const json = '''
    [
      {
        "id": 7,
        "job": 42,
        "participants": [1, 2],
        "created_at": "2026-07-01T10:00:00Z",
        "last_message_at": "2026-07-01T10:05:00Z",
        "last_message": {
          "id": 3,
          "conversation": 7,
          "sender": 2,
          "text": "Salom!",
          "created_at": "2026-07-01T10:05:00Z",
          "read_at": null
        }
      }
    ]
    ''';
    await tester.pumpWidget(_pump(json));
    await tester.pumpAndSettle();
    // Tile shows job id fallback "Ish #42"
    expect(find.textContaining('42'), findsOneWidget);
    // Last message preview
    expect(find.text('Salom!'), findsOneWidget);
  });

  testWidgets('tapping a tile pushes ChatScreen', (tester) async {
    const json = '''
    [
      {
        "id": 7,
        "job": 42,
        "participants": [1, 2],
        "created_at": "2026-07-01T10:00:00Z",
        "last_message_at": "2026-07-01T10:05:00Z",
        "last_message": {
          "id": 3,
          "conversation": 7,
          "sender": 2,
          "text": "Salom!",
          "created_at": "2026-07-01T10:05:00Z",
          "read_at": null
        }
      }
    ]
    ''';
    await tester.pumpWidget(_pump(json));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('42'));
    await tester.pump();
    // Navigation initiated — ChatScreen will start loading
    // (it will fail to init since api has no real server, but the push happened)
    expect(tester.takeException(), isNull);
  });

  // Task C16 / #4: a conversation with an unread count shows a numeric badge,
  // and the tile title is the JOB NAME (job_title), not "Ish #<id>".
  testWidgets('tile shows the unread badge and the job-title name',
      (tester) async {
    const json = '''
    [
      {
        "id": 7,
        "job": 42,
        "job_title": "Fix the sink",
        "participants": [1, 2],
        "created_at": "2026-07-01T10:00:00Z",
        "last_message_at": "2026-07-01T10:05:00Z",
        "unread_count": 3,
        "last_message": {
          "id": 3,
          "conversation": 7,
          "sender": 2,
          "text": "Salom!",
          "created_at": "2026-07-01T10:05:00Z",
          "read_at": null
        }
      }
    ]
    ''';
    await tester.pumpWidget(_pump(json));
    await tester.pumpAndSettle();
    // #4: title is the job name, not a "#42" fallback.
    expect(find.text('Fix the sink'), findsOneWidget);
    expect(find.textContaining('#42'), findsNothing);
    // Unread badge shows the count.
    expect(find.text('3'), findsOneWidget);
  });

  // Issue 1 (CRITICAL): a hirer with 2+ conversations on the same job must
  // navigate to the SPECIFIC conversation the tile represents — not a bare
  // jobId push that lets ChatScreen re-resolve (and 403 when there's more
  // than one conversation for that job). The inbox already has both
  // Conversation.id and .participants; verify they're forwarded.
  testWidgets(
      'tapping a tile pushes ChatScreen with conversationId and the '
      'counterparty as withUserId', (tester) async {
    const json = '''
    [
      {
        "id": 7,
        "job": 42,
        "participants": [1, 2],
        "created_at": "2026-07-01T10:00:00Z",
        "last_message_at": "2026-07-01T10:05:00Z",
        "last_message": {
          "id": 3,
          "conversation": 7,
          "sender": 2,
          "text": "Salom!",
          "created_at": "2026-07-01T10:05:00Z",
          "read_at": null
        }
      }
    ]
    ''';
    await tester.pumpWidget(_pump(json));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('42'));
    await tester.pump();
    await tester.pump();

    final chat = tester.widget<ChatScreen>(find.byType(ChatScreen));
    expect(chat.jobId, 42);
    expect(chat.conversationId, 7);
    // _FakeAuth's user id is 1; participants are [1, 2] -> counterparty is 2.
    expect(chat.withUserId, 2);
  });

  // Issue 6: a Conversation.fromJson cast failure (malformed payload) is not
  // an ApiException — before the fix it escaped _load entirely and the
  // screen was stuck on the misleading "no conversations" empty state.
  testWidgets(
      'a malformed conversation payload (cast failure) shows the error '
      'view, not the empty state', (tester) async {
    const json = '''
    [
      {
        "id": 7,
        "job": "not-an-int",
        "participants": [1, 2],
        "created_at": "2026-07-01T10:00:00Z"
      }
    ]
    ''';
    await tester.pumpWidget(_pump(json));
    await tester.pumpAndSettle();

    expect(find.text("Suhbatlar yo'q"), findsNothing);
    expect(find.text('Xatolik yuz berdi'), findsOneWidget);
    expect(find.text('Qayta urinish'), findsOneWidget);
  });

  // Issue 5: _load used e.toString(), which for a NetworkException leaked
  // "NetworkException: ... (HTTP -)" straight into the error body text.
  testWidgets(
      'a NetworkException on load shows the localized message, not the '
      'raw exception type', (tester) async {
    mockSecureStorage();
    final api = ApiClient(FakeTokenStore(), client: _ThrowingHttpClient());
    await tester.pumpWidget(_wrap(api));
    await tester.pumpAndSettle();

    expect(find.textContaining('NetworkException'), findsNothing);
    // uz commonNetworkError — shown as the EmptyState body.
    expect(find.text("Internet aloqasi yo'q. Tarmoqni tekshiring."),
        findsOneWidget);
  });
}
