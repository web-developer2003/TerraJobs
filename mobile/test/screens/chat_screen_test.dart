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
    show ChatScreen, BubbleRowForTest, DaySeparatorForTest, buildChatItems;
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
  });

  group('buildChatItems grouping algorithm', () {
    test('calendar boundary: messages on different days get separator between them', () {
      // Two messages clearly on different calendar days (48 hours apart in UTC).
      // This tests that the algorithm correctly identifies different-day boundaries.
      // After .toLocal() conversion, these will still be on different calendar days.
      final m1 = Message(
        id: 1,
        senderId: 1,
        text: 'First day',
        createdAt: '2026-07-01T12:00:00Z',
      );
      final m2 = Message(
        id: 2,
        senderId: 2,
        text: 'Third day',
        createdAt: '2026-07-03T12:00:00Z',
      );
      final items = buildChatItems([m1, m2]);

      // The algorithm adds a marker at the start of each unique calendar day.
      // Since m1 and m2 are on different days, we expect:
      // DateTime(day1), m1, DateTime(day2), m2
      expect(items.length, 4, reason: 'Should have 2 markers + 2 messages');

      expect(items[0], isA<DateTime>());
      final day1Marker = items[0] as DateTime;
      expect(day1Marker.year, 2026);
      expect(day1Marker.month, 7);

      expect(items[1], equals(m1));

      expect(items[2], isA<DateTime>());
      final day2Marker = items[2] as DateTime;
      expect(day2Marker.year, 2026);
      expect(day2Marker.month, 7);
      // Verify they are different days
      expect(day1Marker.day, isNot(day2Marker.day));

      expect(items[3], equals(m2));
    });

    test('same calendar day: messages hours apart have no separator between them', () {
      // Two messages on the same calendar day, hours apart.
      // Using times that stay on the same calendar day in any timezone offset.
      // This is a negative test to ensure messages on the same day are not separated.
      final m1 = Message(
        id: 1,
        senderId: 1,
        text: 'Morning',
        createdAt: '2026-07-01T12:00:00Z',
      );
      final m2 = Message(
        id: 2,
        senderId: 2,
        text: 'Afternoon',
        createdAt: '2026-07-01T14:00:00Z',
      );
      final items = buildChatItems([m1, m2]);

      // Expected: DateTime(day), m1, m2 (only 1 marker, not 2)
      // Both messages parse to the same calendar day after .toLocal(), so no separator between them
      expect(items.length, 3, reason: 'Should have 1 marker + 2 messages');

      expect(items[0], isA<DateTime>());
      final marker = items[0] as DateTime;
      expect(marker.year, 2026);
      expect(marker.month, 7);

      expect(items[1], equals(m1));
      expect(items[2], equals(m2));
    });
  });
}
