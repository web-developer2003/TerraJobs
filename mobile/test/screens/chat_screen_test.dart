// mobile/test/screens/chat_screen_test.dart
import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/token_store.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/chat.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/chat_unread_provider.dart';
import 'package:terrajobs/screens/chat_screen.dart'
    show ChatScreen, BubbleRowForTest, DaySeparatorForTest, buildChatItems;
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/tokens.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../helpers/fake_socket.dart';
import '../helpers/test_stubs.dart';

// ── Fake HTTP client that throws an error on the conversation endpoint ──

class _ThrowingHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw Exception('Network error: Connection refused');
  }
}

// ── Stub for Issue 1: conversationId skips the resolve round-trip ─────────

/// Fails the `/jobs/.../conversation/` resolve endpoint if it's ever hit
/// (proving the conversationId-provided path skips it), and fails the
/// messages fetch too — this keeps the test from ever reaching the real
/// WebSocketChannel.connect() in _connectSocket(), matching how every other
/// test in this file avoids exercising that path.
class _ConversationIdStubClient extends http.BaseClient {
  bool jobsEndpointHit = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path.contains('/jobs/')) {
      jobsEndpointHit = true;
      return http.StreamedResponse(
          Stream.value(utf8.encode('{"detail":"should not be called"}')),
          403);
    }
    return http.StreamedResponse(Stream.value(utf8.encode('{}')), 500);
  }
}

// ── Stub for Issue 1 + 7b: withUserId forwarded as ?with= ─────────────────

/// The resolve endpoint 403s unless `?with=` is present (mirrors
/// chat/services.py's "Hirer must specify which worker" PermissionError),
/// then 200s with a conversation id. The messages fetch for that
/// conversation deliberately fails (500) so the test asserts the error view
/// without ever reaching the real socket connect.
class _ResolveWithStubClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path.contains('/conversation/')) {
      final withParam = request.url.queryParameters['with'];
      if (withParam == null) {
        return http.StreamedResponse(
          Stream.value(utf8.encode(
              '{"detail":"Hirer must specify which worker to chat with (?with=<user_id>)."}')),
          403,
        );
      }
      return http.StreamedResponse(
          Stream.value(utf8.encode('{"id": 77}')), 200);
    }
    return http.StreamedResponse(Stream.value(utf8.encode('{}')), 500);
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
      required email,
      required password,
      required role,
      firstName = ''}) async {}
  @override
  Future<void> verifyEmail({required phone, required code}) async {}
  @override
  Future<void> resendCode(phone) async {}
  @override
  Future<void> refreshUser() async {}
  @override
  Future<void> updateWorkerProfile(_) async {}
  @override
  Future<void> verifyMyId() async {}
  @override
  Future<void> updateMe({String? firstName, String? lastName}) async {}
  @override
  Future<void> uploadAvatar(XFile image) async {}
  @override
  Future<void> removeAvatar() async {}
  @override
  Future<void> changePassword(
      {required String currentPassword, required String newPassword}) async {}
  @override
  Future<void> updatePhone({required String phone}) async {}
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

Widget _pumpChat(ApiClient api, Widget chat) {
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
      home: chat,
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
    // Expect retry button — localized (Issue 7a); locale is uz.
    expect(find.text('Qayta urinish'), findsOneWidget);
  });

  // Issue 1: conversationId (already known by the caller, e.g. the inbox)
  // skips the `/jobs/.../conversation/` resolve entirely.
  testWidgets(
      'conversationId provided skips the /jobs/.../conversation/ resolve',
      (tester) async {
    final stub = _ConversationIdStubClient();
    final api = ApiClient(FakeTokenStore(), client: stub);
    await tester.pumpWidget(
        _pumpChat(api, const ChatScreen(jobId: 42, conversationId: 99)));
    await tester.pumpAndSettle();

    expect(stub.jobsEndpointHit, isFalse);
    // Messages fetch (for conversation 99, no resolve involved) failed —
    // the error view must be visible (see the next test for Issue 7b).
    expect(find.textContaining('Server error'), findsOneWidget);
  });

  // Issue 1 + Issue 7b: withUserId is forwarded to the resolve call as
  // `?with=`, avoiding the hirer-must-specify 403. The error view must show
  // for a failure that happens AFTER the conversation resolves (previously
  // gated on `_conversationId == null`, which hid this exact failure).
  testWidgets(
      'withUserId avoids the 403; error view shows even though the '
      'conversation already resolved', (tester) async {
    final api = ApiClient(FakeTokenStore(), client: _ResolveWithStubClient());
    await tester.pumpWidget(
        _pumpChat(api, const ChatScreen(jobId: 42, withUserId: 5)));
    await tester.pumpAndSettle();

    // Resolve succeeded (with `with=5`) — its 403 detail must be absent.
    expect(find.textContaining('Hirer must specify'), findsNothing);
    // The subsequent messages fetch failed — error view shows regardless.
    expect(find.textContaining('Server error'), findsOneWidget);
    expect(find.text('Qayta urinish'), findsOneWidget);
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

  // ── Task G2: live thread, echo dedupe and read receipts ─────────────────
  group('live conversation socket', () {
    /// History is empty; every other call succeeds with `{}` so the screen
    /// reaches _connectSocket and the injected fake channel takes over.
    Future<FakeWebSocketChannel> pumpLiveChat(WidgetTester tester) async {
      mockSecureStorage();
      final api = ApiClient(FakeTokenStore(), client: _EmptyHistoryClient());
      final connector = FakeConnector();
      final chatUnread = ChatUnreadProvider(api);
      addTearDown(chatUnread.dispose);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(api)),
          ChangeNotifierProvider<ChatUnreadProvider>.value(value: chatUnread),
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
          home: ChatScreen(
            jobId: 42,
            conversationId: 99,
            connector: connector.call,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(connector.channels, hasLength(1),
          reason: 'the conversation socket was opened');
      return connector.channels.single;
    }

    Map<String, dynamic> messageFrame(int id, {int sender = 1}) => {
          'id': id,
          'conversation': 99,
          'sender': sender,
          'text': 'Salom',
          'created_at': '2026-07-01T10:00:00Z',
        };

    // REGRESSION (G2): REST sends now broadcast to the conversation group as
    // well, so the sender receives an echo of the message it already has on
    // screen. Without id-dedupe that renders a second identical bubble.
    testWidgets('an echoed message is deduped by id — exactly one bubble',
        (tester) async {
      final channel = await pumpLiveChat(tester);

      await tester.enterText(find.byType(TextField), 'Salom');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump();
      expect(channel.sent, hasLength(1), reason: 'sent over the socket once');

      // The server's broadcast of that very message…
      channel.serverSends(messageFrame(10));
      await tester.pumpAndSettle();
      expect(find.text('Salom'), findsOneWidget);

      // …and the second delivery of the same message (REST broadcast echo).
      channel.serverSends(messageFrame(10));
      await tester.pumpAndSettle();
      expect(find.text('Salom'), findsOneWidget,
          reason: 'the echo must not create a second bubble');

      // A genuinely different message still appends.
      channel.serverSends({...messageFrame(11), 'text': 'Ikkinchi'});
      await tester.pumpAndSettle();
      expect(find.text('Ikkinchi'), findsOneWidget);
    });

    testWidgets('a messages_read frame flips own bubbles to the read tick',
        (tester) async {
      final channel = await pumpLiveChat(tester);

      channel.serverSends(messageFrame(10)); // sender == me (id 1)
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.done), findsOneWidget,
          reason: 'single tick = sent');
      expect(find.byIcon(Icons.done_all), findsNothing);

      channel.serverSends({
        'type': 'messages_read',
        'conversation_id': 99,
        'reader_id': 2,
        'message_ids': [10],
        'read_at': '2026-07-01T10:01:00Z',
      });
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.done_all), findsOneWidget,
          reason: 'double tick = read');
      expect(find.byIcon(Icons.done), findsNothing);
    });

    testWidgets('incoming bubbles from the other side carry no ticks',
        (tester) async {
      final channel = await pumpLiveChat(tester);

      channel.serverSends(messageFrame(12, sender: 2));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.done), findsNothing);
      expect(find.byIcon(Icons.done_all), findsNothing);
    });

    testWidgets('the open thread is registered with the chat badge provider',
        (tester) async {
      mockSecureStorage();
      final api = ApiClient(FakeTokenStore(), client: _EmptyHistoryClient());
      final connector = FakeConnector();
      final chatUnread = ChatUnreadProvider(api);
      addTearDown(chatUnread.dispose);
      final app = MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(api)),
          ChangeNotifierProvider<ChatUnreadProvider>.value(value: chatUnread),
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
          home: ChatScreen(
              jobId: 42, conversationId: 99, connector: connector.call),
        ),
      );
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(chatUnread.activeConversationId, 99);

      // Leaving the screen releases it (so the badge counts again).
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(chatUnread.activeConversationId, isNull);
    });
  });

  // ── Lifecycle race: backing out while _init is still awaiting ────────────
  //
  // _init awaits the conversation resolve + the history GET, then pinned the
  // thread on ChatUnreadProvider and opened the websocket unconditionally.
  // If the user popped the route during those awaits, dispose() had already
  // run — and could not undo either, because _conversationId/_channel were
  // still null. The result was a permanently pinned activeConversationId
  // (that conversation's unread badge and inbox increment stayed suppressed
  // until it was reopened) plus an orphan socket nobody closes, which keeps
  // the user in the `chat_<id>` group so the server keeps marking incoming
  // messages read and emitting false ✓✓ receipts to the sender.
  group('unmount during _init', () {
    Widget app({
      required ApiClient api,
      required ChatUnreadProvider chatUnread,
      required Widget home,
    }) =>
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(api)),
            ChangeNotifierProvider<ChatUnreadProvider>.value(value: chatUnread),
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
            home: home,
          ),
        );

    testWidgets(
        'backing out mid-load opens no socket, pins no conversation and '
        'throws no setState-after-dispose', (tester) async {
      mockSecureStorage();
      final api = ApiClient(FakeTokenStore(),
          client: _SlowHistoryClient(const Duration(milliseconds: 200)));
      final connector = FakeConnector();
      final chatUnread = ChatUnreadProvider(api);
      addTearDown(chatUnread.dispose);

      await tester.pumpWidget(app(
        api: api,
        chatUnread: chatUnread,
        home: ChatScreen(
            jobId: 42, conversationId: 99, connector: connector.call),
      ));
      // One frame: _init has issued the history GET and is awaiting it.
      await tester.pump();
      expect(connector.channels, isEmpty,
          reason: 'the socket only opens after the history lands');

      // The user backs out before the response arrives.
      await tester.pumpWidget(app(
          api: api, chatUnread: chatUnread, home: const SizedBox.shrink()));
      await tester.pump();

      // …and now the in-flight GET completes, resuming the continuation.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(connector.channels, isEmpty,
          reason: 'no orphan websocket is opened after dispose');
      expect(chatUnread.activeConversationId, isNull,
          reason: 'a dead State must not keep the thread pinned');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a socket frame racing dispose does not throw', (tester) async {
      mockSecureStorage();
      final api = ApiClient(FakeTokenStore(), client: _EmptyHistoryClient());
      final connector = FakeConnector();
      final chatUnread = ChatUnreadProvider(api);
      addTearDown(chatUnread.dispose);

      await tester.pumpWidget(app(
        api: api,
        chatUnread: chatUnread,
        home: ChatScreen(
            jobId: 42, conversationId: 99, connector: connector.call),
      ));
      await tester.pumpAndSettle();
      final channel = connector.channels.single;

      // Frame in flight at the exact moment the route is popped.
      channel.serverSends({
        'id': 7,
        'conversation': 99,
        'sender': 2,
        'text': 'Salom',
        'created_at': '2026-07-01T10:00:00Z',
      });
      await tester.pumpWidget(app(
          api: api, chatUnread: chatUnread, home: const SizedBox.shrink()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(chatUnread.activeConversationId, isNull);
    });
  });
}

/// History endpoint returns an empty page; everything else 200s with `{}`.
///
/// The page is the real DRF envelope (`{"count":…,"results":[…]}`), not a bare
/// array — a bare array is a shape the server never sends, and stubbing it
/// leaves _init's envelope-unwrapping branch untested.
const String _emptyPage = '{"count":0,"next":null,"previous":null,"results":[]}';

class _EmptyHistoryClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = request.url.path.endsWith('/messages/') ? _emptyPage : '{}';
    return http.StreamedResponse(Stream.value(utf8.encode(body)), 200,
        headers: {'content-type': 'application/json'});
  }
}

/// Same responses as [_EmptyHistoryClient], but every request takes [delay] —
/// long enough for a test to unmount the screen while the history GET is
/// still in flight.
class _SlowHistoryClient extends http.BaseClient {
  _SlowHistoryClient(this.delay);
  final Duration delay;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await Future<void>.delayed(delay);
    final body = request.url.path.endsWith('/messages/') ? _emptyPage : '{}';
    return http.StreamedResponse(Stream.value(utf8.encode(body)), 200,
        headers: {'content-type': 'application/json'});
  }
}
