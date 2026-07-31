// mobile/test/screens/home_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/lifecycle.dart';
import 'package:terrajobs/core/push.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/chat_unread_provider.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/providers/locale_provider.dart';
import 'package:terrajobs/providers/notifications_provider.dart';
import 'package:terrajobs/providers/wallet_provider.dart';
import 'package:terrajobs/screens/home_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:provider/provider.dart';

import 'dart:convert';
import 'package:http/http.dart' as http;

import '../helpers/test_stubs.dart';

/// Returns two offered jobs for `?offered_to_me=1`, [] otherwise, {} wallet.
class _OffersStubClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path.endsWith('/wallet/')) {
      return _respond('{}');
    }
    if (path.contains('/jobs/') &&
        request.url.queryParameters['offered_to_me'] == '1') {
      return _respond('[{"id":1,"title":"Offered A","description":"",'
          '"city":"Tashkent","district":"","days":1,"status":"posted"},'
          '{"id":2,"title":"Offered B","description":"","city":"Tashkent",'
          '"district":"","days":1,"status":"posted"}]');
    }
    return _respond('[]');
  }

  static http.StreamedResponse _respond(String json) =>
      http.StreamedResponse(Stream.value(utf8.encode(json)), 200);
}

ApiClient _offersApiClient() =>
    ApiClient(FakeTokenStore(), client: _OffersStubClient());

// Hirer home with two separate job lists seeded into the provider
Widget _pumpHirerWithJobs({
  required String postedTitle,
  required String activeTitle,
}) {
  mockSecureStorage();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(_hirerUser())),
      ChangeNotifierProvider(
        create: (_) => JobsProvider(splitJobsApiClient(
          postedJobJson: '{"id":10,"title":"$postedTitle"}',
          activeJobJson: '{"id":20,"title":"$activeTitle"}',
        )),
      ),
      ChangeNotifierProvider(create: (_) => WalletProvider(fakeApiClient())),
      ChangeNotifierProvider(create: (_) => NotificationsProvider(fakeApiClient())),
      ChangeNotifierProvider(create: (_) => ChatUnreadProvider(fakeApiClient())),
      ChangeNotifierProvider(create: (_) => LocaleProvider()),
      Provider<AppLifecycleManager>(
        create: (_) => AppLifecycleManager(onPause: () {}, onResume: () {}),
        dispose: (_, m) => m.dispose(),
      ),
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
      locale: const Locale('en'),
      home: const HomeScreen(),
    ),
  );
}

// Minimal fake ----------------------------------------------------------------
class _FakeAuth extends AuthProvider {
  _FakeAuth(AppUser appUser) : super(fakeApiClient(), FakeTokenStore()) {
    user = appUser;
    loading = false;
  }
}

AppUser _workerUser() => AppUser(
  id: 1, phone: '+998901234567', role: 'worker', firstName: 'Test');
AppUser _hirerUser() => AppUser(
  id: 2, phone: '+998901234568', role: 'hirer', firstName: 'Hirer');

Widget _pump(AppUser appUser) {
  mockSecureStorage();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(appUser)),
      ChangeNotifierProvider(create: (_) => JobsProvider(fakeApiClient())),
      ChangeNotifierProvider(create: (_) => WalletProvider(fakeApiClient())),
      ChangeNotifierProvider(create: (_) => NotificationsProvider(fakeApiClient())),
      ChangeNotifierProvider(create: (_) => ChatUnreadProvider(fakeApiClient())),
      ChangeNotifierProvider(create: (_) => LocaleProvider()),
      Provider<AppLifecycleManager>(
        create: (_) => AppLifecycleManager(onPause: () {}, onResume: () {}),
        dispose: (_, m) => m.dispose(),
      ),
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
      home: const HomeScreen(),
    ),
  );
}

Widget _pumpWorkerWithOffers() {
  mockSecureStorage();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(_workerUser())),
      ChangeNotifierProvider(create: (_) => JobsProvider(_offersApiClient())),
      ChangeNotifierProvider(create: (_) => WalletProvider(fakeApiClient())),
      ChangeNotifierProvider(create: (_) => NotificationsProvider(fakeApiClient())),
      ChangeNotifierProvider(create: (_) => ChatUnreadProvider(fakeApiClient())),
      ChangeNotifierProvider(create: (_) => LocaleProvider()),
      Provider<AppLifecycleManager>(
        create: (_) => AppLifecycleManager(onPause: () {}, onResume: () {}),
        dispose: (_, m) => m.dispose(),
      ),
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
      home: const HomeScreen(),
    ),
  );
}

void main() {
  testWidgets('worker Offers tab shows a badge with the pending-offer count',
      (tester) async {
    await tester.pumpWidget(_pumpWorkerWithOffers());
    await tester.pump(); // fire HomeScreen post-frame loadOffers
    await tester.pump(const Duration(milliseconds: 50)); // resolve the future
    // Offers tab is present and the badge shows "2".
    expect(find.text('Takliflar'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('worker sees 6 nav destinations incl. Offers', (tester) async {
    await tester.pumpWidget(_pump(_workerUser()));
    await tester.pump();
    // NavigationBar renders NavigationDestination labels
    // "Ish topish" appears in both the AppBar title and nav bar
    expect(find.text('Ish topish'), findsWidgets);
    expect(find.text('Takliflar'), findsOneWidget); // Offers tab (GM-A2 #2)
    expect(find.text('Faol'), findsWidgets);   // two tabs have "Faol" label in uz
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Hamyon'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
  });

  testWidgets('hirer sees 4 nav destinations + FAB', (tester) async {
    await tester.pumpWidget(_pump(_hirerUser()));
    await tester.pump();
    expect(find.text("E'lonlarim"), findsWidgets);  // AppBar + nav bar
    expect(find.text('Faol'), findsWidgets);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
    // FAB present on hirer index 0
    expect(find.text("E'lon berish"), findsOneWidget);
  });

  testWidgets('hirer has no Wallet destination', (tester) async {
    await tester.pumpWidget(_pump(_hirerUser()));
    await tester.pump();
    expect(find.text('Hamyon'), findsNothing);
  });

  testWidgets('tapping hirer tab 1 moves index to 1', (tester) async {
    await tester.pumpWidget(_pump(_hirerUser()));
    await tester.pump();
    // Simulate selecting destination index 1 by finding the NavigationBar
    // and triggering its onDestinationSelected callback directly.
    final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    navBar.onDestinationSelected!(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // FAB is hidden on non-zero index (no animation frames remain)
    expect(find.text("E'lon berish"), findsNothing);
  });

  // C1 regression: hirer's two tabs must read from separate provider fields
  // so an IndexedStack (both alive simultaneously) cannot clobber each other.
  testWidgets('hirer tab0 shows posted job, tab1 shows active job independently',
      (tester) async {
    await tester.pumpWidget(_pumpHirerWithJobs(
      postedTitle: 'Posted Job Title',
      activeTitle: 'Active Job Title',
    ));
    // Let both initState postFrameCallbacks fire and their futures resolve.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Tab 0 (_PostedJobsTab) is visible by default — should show posted job.
    expect(find.text('Posted Job Title'), findsOneWidget);
    expect(find.text('Active Job Title'), findsNothing);

    // Switch to tab 1 (_HirerActiveTab).
    final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    navBar.onDestinationSelected!(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Tab 1 should show active job, tab 0 content no longer visible.
    expect(find.text('Active Job Title'), findsOneWidget);
    expect(find.text('Posted Job Title'), findsNothing);
  });

  testWidgets('denied push permission shows the dismissible hint on the tab shell',
      (tester) async {
    mockSecureStorage();
    final push = PushService(fakeApiClient());
    // ignore: invalid_use_of_visible_for_testing_member
    push.debugSetPermissionStatus(PushPermissionStatus.denied);
    final notifications = NotificationsProvider(fakeApiClient(), push: push);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(_workerUser())),
        ChangeNotifierProvider(create: (_) => JobsProvider(fakeApiClient())),
        ChangeNotifierProvider(create: (_) => WalletProvider(fakeApiClient())),
        ChangeNotifierProvider<NotificationsProvider>.value(value: notifications),
        ChangeNotifierProvider(create: (_) => ChatUnreadProvider(fakeApiClient())),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        Provider<AppLifecycleManager>(
          create: (_) => AppLifecycleManager(onPause: () {}, onResume: () {}),
          dispose: (_, m) => m.dispose(),
        ),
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
        locale: const Locale('en'),
        home: const HomeScreen(),
      ),
    ));
    await tester.pump();
    expect(find.text('Turn on notifications'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(find.text('Turn on notifications'), findsNothing);
  });
}
