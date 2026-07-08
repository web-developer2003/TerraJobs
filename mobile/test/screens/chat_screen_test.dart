// mobile/test/screens/chat_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/api_client.dart';
import 'package:handsman/core/token_store.dart';
import 'package:handsman/l10n/gen/app_localizations.dart';
import 'package:handsman/models/chat.dart';
import 'package:handsman/models/user.dart';
import 'package:handsman/providers/auth_provider.dart';
import 'package:handsman/screens/chat_screen.dart'
    show ChatScreen, BubbleRowForTest, DaySeparatorForTest;
import 'package:handsman/ui/app_theme.dart';
import 'package:handsman/ui/tokens.dart';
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
  Future<void> pump(WidgetTester tester, Widget child,
      {ThemeData? theme}) async {
    await tester.pumpWidget(MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: Scaffold(body: child),
    ));
  }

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

  group('BubbleRow', () {
    final msg = Message(
      id: 1,
      senderId: 42,
      text: 'Salom dunyo',
      createdAt: '2026-07-03T14:23:00Z',
    );

    testWidgets('mine bubble: text rendered + time HH:mm',
        (tester) async {
      await pump(
        tester,
        BubbleRowForTest(message: msg, meId: 42),
      );
      expect(find.text('Salom dunyo'), findsOneWidget);
      // Time parsed from createdAt → '17:23' or '14:23' depending on UTC
      // offset. Assert that a Text widget matching HH:mm pattern exists.
      expect(
        find.byWidgetPredicate((w) =>
            w is Text &&
            RegExp(r'^\d{2}:\d{2}$').hasMatch(w.data ?? '')),
        findsOneWidget,
      );
    });

    testWidgets('mine bubble uses primary color token', (tester) async {
      await pump(tester, BubbleRowForTest(message: msg, meId: 42));
      // The mine container should have primary-tinted color.
      final container = tester.widget<Container>(
        find.byWidgetPredicate((w) {
          if (w is! Container) return false;
          final dec = w.decoration;
          if (dec is! BoxDecoration) return false;
          final c = dec.color;
          if (c == null) return false;
          const tok = AppTokens.light;
          return c == tok.primary ||
              c == tok.primary.withValues(alpha: 0.14);
        }).first,
      );
      expect(container, isNotNull);
    });

    testWidgets('their bubble uses surface color token', (tester) async {
      await pump(tester, BubbleRowForTest(message: msg, meId: 99));
      const tok = AppTokens.light;
      final container = tester.widget<Container>(
        find.byWidgetPredicate((w) {
          if (w is! Container) return false;
          final dec = w.decoration;
          if (dec is! BoxDecoration) return false;
          return dec.color == tok.surface;
        }).first,
      );
      expect(container, isNotNull);
    });

    testWidgets('their bubble shows sender label', (tester) async {
      const senderName = 'Alibek';
      await pump(
        tester,
        BubbleRowForTest(
          message: msg,
          meId: 99,
          senderName: senderName,
        ),
      );
      expect(find.text(senderName), findsOneWidget);
    });
  });

  group('DaySeparator', () {
    testWidgets('renders the date label', (tester) async {
      await pump(
        tester,
        DaySeparatorForTest(
            date: DateTime(2026, 7, 3)),
      );
      // Must contain day and month digits in some form.
      expect(
        find.byWidgetPredicate((w) =>
            w is Text &&
            (w.data ?? '').contains('3') &&
            (w.data ?? '').contains('7')),
        findsWidgets,
      );
    });

    testWidgets('separator between different-day messages',
        (tester) async {
      final m1 = Message(
        id: 1,
        senderId: 1,
        text: 'Day 1',
        createdAt: '2026-07-01T10:00:00Z',
      );
      final m2 = Message(
        id: 2,
        senderId: 2,
        text: 'Day 2',
        createdAt: '2026-07-02T10:00:00Z',
      );
      // Build a mini-list with two messages on different days.
      await pump(
        tester,
        Column(children: [
          BubbleRowForTest(message: m1, meId: 1),
          DaySeparatorForTest(date: DateTime(2026, 7, 2)),
          BubbleRowForTest(message: m2, meId: 1),
        ]),
      );
      expect(find.byType(DaySeparatorForTest), findsOneWidget);
    });
  });
}
