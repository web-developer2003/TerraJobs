// mobile/test/screens/notifications_screen_test.dart
//
// Task 18 (Notifications redesign): failing-first tests pinning the
// restyled screen — token-colored kind icons (no hard-coded Colors.blue /
// black54 / white), unread dot + surface tint, localized relative time,
// SkeletonList/EmptyState states, and markRead/markAllRead wrapped in
// try/catch so a failure surfaces via AppBanners WITHOUT blocking
// navigation to the job.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:terrajobs/core/api_exception.dart';
import 'package:terrajobs/core/app_keys.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/models/notification.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/providers/notifications_provider.dart';
import 'package:terrajobs/screens/job_detail_screen.dart';
import 'package:terrajobs/screens/notifications_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';
import 'package:terrajobs/ui/components/empty_state.dart';
import 'package:terrajobs/ui/components/skeleton.dart';
import 'package:terrajobs/ui/tokens.dart';

import '../helpers/test_stubs.dart';

// ---------------------------------------------------------------------------
// Controllable fake NotificationsProvider — extends the real class (it's a
// concrete ChangeNotifier, not an interface) so `items`/`loading` (plain
// public fields) can be set directly by tests, and `loadList`/`markRead`/
// `markAllRead` are overridden so no real network call happens and failures
// are scriptable via the `*Throws` fields.
// ---------------------------------------------------------------------------
class FakeNotificationsProvider extends NotificationsProvider {
  FakeNotificationsProvider() : super(fakeApiClient());

  int loadListCalls = 0;
  int markReadCalls = 0;
  int markAllReadCalls = 0;
  int? lastMarkReadId;
  Object? markReadThrows;
  Object? markAllReadThrows;

  @override
  Future<void> loadList({bool reset = false}) async {
    loadListCalls++;
  }

  @override
  Future<void> markRead(int id) async {
    markReadCalls++;
    lastMarkReadId = id;
    if (markReadThrows != null) throw markReadThrows!;
    items = [
      for (final n in items)
        n.id == id && !n.isRead ? n.copyWith(readAt: DateTime.now()) : n,
    ];
    notifyListeners();
  }

  @override
  Future<void> markAllRead() async {
    markAllReadCalls++;
    if (markAllReadThrows != null) throw markAllReadThrows!;
    items = [for (final n in items) n.copyWith(readAt: DateTime.now())];
    notifyListeners();
  }
}

/// Minimal fake JobsProvider so the navigation test can let JobDetailScreen
/// actually build (it reads JobsProvider/AuthProvider from context) without
/// hitting the network.
class FakeJobsProviderForNav extends JobsProvider {
  FakeJobsProviderForNav() : super(fakeApiClient());

  @override
  Future<Job> loadJob(int id) async => Job(
        id: id,
        title: 'Fixture job',
        description: '',
        city: 'Tashkent',
        district: '',
        days: 1,
        status: 'posted',
      );
}

AppNotification _note({
  int id = 1,
  String title = 'Title',
  String body = 'Body',
  String kind = 'offer',
  int? jobId = 7,
  DateTime? createdAt,
  bool isRead = false,
}) {
  final data = <String, dynamic>{'type': kind};
  if (jobId != null) data['job_id'] = jobId;
  return AppNotification(
    id: id,
    title: title,
    body: body,
    data: data,
    createdAt:
        createdAt ?? DateTime.now().subtract(const Duration(minutes: 1)),
    readAt: isRead ? DateTime.now() : null,
  );
}

Widget _wrap(FakeNotificationsProvider provider) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<NotificationsProvider>.value(value: provider),
    ],
    child: MaterialApp(
      // Wire the global navigatorKey so AppBanners.show() can reach the
      // overlay (same pattern as wallet_screen_test.dart).
      navigatorKey: navigatorKey,
      theme: AppTheme.light(),
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const NotificationsScreen(),
    ),
  );
}

void main() {
  setUp(() {
    AppBanners.resetForTest();
  });

  testWidgets('notificationsScreen_showsSkeletonList_whileLoading',
      (tester) async {
    final provider = FakeNotificationsProvider()
      ..loading = true
      ..items = [];
    addTearDown(provider.dispose);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    expect(find.byType(SkeletonList), findsOneWidget);
  });

  testWidgets('notificationsScreen_showsEmptyState_whenNoItems',
      (tester) async {
    final provider = FakeNotificationsProvider()
      ..loading = false
      ..items = [];
    addTearDown(provider.dispose);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    expect(find.byType(EmptyState), findsOneWidget);
    final t = AppLocalizations.of(
        tester.element(find.byType(NotificationsScreen)));
    expect(find.text(t.notificationsEmpty), findsOneWidget);
  });

  testWidgets('notificationsScreen_unreadItem_hasUnreadDot', (tester) async {
    final provider = FakeNotificationsProvider()
      ..loading = false
      ..items = [_note(isRead: false)];
    addTearDown(provider.dispose);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    // The unread dot is a small (10x10) circular container — distinct from
    // the 40x40 circular icon background, which is present either way.
    expect(
      find.byWidgetPredicate((w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).shape == BoxShape.circle &&
          w.constraints?.maxWidth == 10 &&
          w.constraints?.maxHeight == 10),
      findsOneWidget,
    );
  });

  testWidgets('notificationsScreen_readItem_noUnreadDot', (tester) async {
    final provider = FakeNotificationsProvider()
      ..loading = false
      ..items = [_note(isRead: true)];
    addTearDown(provider.dispose);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    expect(
      find.byWidgetPredicate((w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).shape == BoxShape.circle &&
          w.constraints?.maxWidth == 10 &&
          w.constraints?.maxHeight == 10),
      findsNothing,
    );
  });

  testWidgets('notificationsScreen_kindIcon_coloredByToken_offer',
      (tester) async {
    final provider = FakeNotificationsProvider()
      ..loading = false
      ..items = [_note(kind: 'offer', isRead: true)];
    addTearDown(provider.dispose);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    final finder = find.byIcon(Icons.handshake_outlined);
    expect(finder, findsOneWidget);
    final icon = tester.widget<Icon>(finder);
    final tokens = AppTokens.of(tester.element(finder));
    expect(icon.color, tokens.primary);
    expect(icon.color, isNot(equals(Colors.blue)));
  });

  testWidgets('notificationsScreen_kindIcon_coloredByToken_chat',
      (tester) async {
    final provider = FakeNotificationsProvider()
      ..loading = false
      ..items = [_note(kind: 'chat', isRead: true)];
    addTearDown(provider.dispose);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    final finder = find.byIcon(Icons.chat_bubble_outline_rounded);
    expect(finder, findsOneWidget);
    final icon = tester.widget<Icon>(finder);
    final tokens = AppTokens.of(tester.element(finder));
    expect(icon.color, tokens.info);
  });

  testWidgets('notificationsScreen_markAllRead_errorShowsBanner',
      (tester) async {
    final provider = FakeNotificationsProvider()
      ..loading = false
      ..items = [_note(isRead: false)]
      ..markAllReadThrows =
          const ServerException('network error', statusCode: 500);
    addTearDown(provider.dispose);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    final t = AppLocalizations.of(
        tester.element(find.byType(NotificationsScreen)));
    await tester.tap(find.text(t.notificationsMarkAllRead));
    await tester.pump(); // enter _markAllRead, await the throwing call
    await tester.pump(const Duration(milliseconds: 300)); // banner slide-in

    expect(provider.markAllReadCalls, 1);
    expect(find.text(t.notificationsError), findsOneWidget);
    expect(find.textContaining('network error'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('notificationsScreen_relativeTime_minutes', (tester) async {
    final provider = FakeNotificationsProvider()
      ..loading = false
      ..items = [
        _note(createdAt: DateTime.now().subtract(const Duration(minutes: 5)))
      ];
    addTearDown(provider.dispose);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    expect(
      find.byWidgetPredicate(
          (w) => w is Text && (w.data ?? '').contains('5m')),
      findsOneWidget,
    );
  });

  // ── Self-review: a markRead failure must NOT block opening the job ───────
  testWidgets(
      'notificationsScreen_markReadFails_stillNavigatesAndShowsBanner',
      (tester) async {
    final provider = FakeNotificationsProvider()
      ..loading = false
      ..items = [_note(id: 5, jobId: 42, isRead: false)]
      ..markReadThrows =
          const ServerException('network error', statusCode: 500);
    addTearDown(provider.dispose);

    final auth = AuthProvider(fakeApiClient(), FakeTokenStore())
      ..user = AppUser(
          id: 1, phone: '+998900000000', role: 'worker', firstName: 'T');
    final jobs = FakeJobsProviderForNav();
    addTearDown(auth.dispose);
    addTearDown(jobs.dispose);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<NotificationsProvider>.value(value: provider),
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<JobsProvider>.value(value: jobs),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const NotificationsScreen(),
      ),
    ));
    await tester.pump();

    await tester.tap(find.text('Title'));
    await tester.pump(); // _open(): await markRead throws, catch, banner
    await tester.pump(); // navigation push
    await tester.pump(const Duration(milliseconds: 300)); // banner slide-in

    expect(provider.markReadCalls, 1);
    expect(find.byType(JobDetailScreen), findsOneWidget,
        reason: 'navigation must proceed even though markRead failed');
    expect(find.textContaining('network error'), findsOneWidget,
        reason: 'the markRead failure must still surface a banner');
    expect(tester.takeException(), isNull);
  });
}
