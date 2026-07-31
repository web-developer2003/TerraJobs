// mobile/test/screens/offers_filters_test.dart
//
// Task GM-A2: feed filter sheet + active-tab status chips wiring.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/chat_unread_provider.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/providers/locale_provider.dart';
import 'package:terrajobs/providers/notifications_provider.dart';
import 'package:terrajobs/providers/wallet_provider.dart';
import 'package:terrajobs/core/lifecycle.dart';
import 'package:terrajobs/screens/home_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/widgets/feed_filter_sheet.dart';
import 'package:provider/provider.dart';

import '../helpers/test_stubs.dart';

Widget _l10nWrap(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

// Captures the arguments the tabs pass to the provider without any network.
class _CapturingJobsProvider extends JobsProvider {
  _CapturingJobsProvider() : super(fakeApiClient());

  Map<String, Object?>? feedArgs;
  String? activeStatusArg;
  bool activeCalled = false;

  @override
  Future<void> loadFeed({
    int? category,
    String? city,
    int? minPrice,
    int? maxPrice,
    int? days,
    String? search,
    String? ordering,
  }) async {
    feedArgs = {
      'category': category,
      'minPrice': minPrice,
      'maxPrice': maxPrice,
      'days': days,
      'search': search,
      'ordering': ordering,
    };
    notifyListeners();
  }

  @override
  Future<void> loadMyJobsActive(String role, {String? status}) async {
    activeCalled = true;
    activeStatusArg = status;
    notifyListeners();
  }

  @override
  Future<void> loadCategories() async {
    categories = [
      Category(id: 1, name: 'Plumbing'),
      Category(id: 2, name: 'Electrical'),
    ];
    notifyListeners();
  }

  @override
  Future<void> loadOffers() async {/* no-op: keeps the badge at 0 */}
}

AppUser _worker() =>
    AppUser(id: 1, phone: '+998901234567', role: 'worker', firstName: 'T');

class _FakeAuth extends AuthProvider {
  _FakeAuth(AppUser u) : super(fakeApiClient(), FakeTokenStore()) {
    user = u;
    loading = false;
  }
}

Widget _pumpHome(_CapturingJobsProvider jobs) {
  mockSecureStorage();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(_worker())),
      ChangeNotifierProvider<JobsProvider>.value(value: jobs),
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

void main() {
  testWidgets('FeedFilterSheet Apply reports the edited filters', (tester) async {
    FeedFilters? applied;
    await tester.pumpWidget(_l10nWrap(FeedFilterSheet(
      initial: FeedFilters.none,
      categories: [
        Category(id: 1, name: 'Plumbing'),
        Category(id: 2, name: 'Electrical'),
      ],
      onApply: (f) => applied = f,
      onReset: () {},
    )));
    await tester.pump();

    // search (field 0), min (1), max (2), days (3)
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'sink');
    await tester.enterText(fields.at(1), '100000');
    await tester.enterText(fields.at(3), '5');

    await tester.ensureVisible(find.text('Plumbing'));
    await tester.tap(find.text('Plumbing'));
    await tester.pump();

    await tester.ensureVisible(find.text('Price: high to low'));
    await tester.tap(find.text('Price: high to low'));
    await tester.pump();

    await tester.ensureVisible(find.text('Apply'));
    await tester.tap(find.text('Apply'));
    await tester.pump();

    expect(applied, isNotNull);
    expect(applied!.search, 'sink');
    expect(applied!.minPrice, 100000);
    expect(applied!.days, 5);
    expect(applied!.category?.id, 1);
    expect(applied!.ordering, FeedFilters.orderPriceHigh);
    expect(applied!.isActive, isTrue);
  });

  testWidgets('feed filter icon opens the sheet and Apply calls loadFeed',
      (tester) async {
    final jobs = _CapturingJobsProvider();
    await tester.pumpWidget(_pumpHome(jobs));
    await tester.pump(); // post-frame: loadCategories + initial loadFeed
    await tester.pump(const Duration(milliseconds: 50));

    // Open the filter sheet from the Feed app bar.
    await tester.tap(find.byIcon(Icons.tune));
    await tester.pumpAndSettle();
    expect(find.byType(FeedFilterSheet), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'roof');
    await tester.ensureVisible(find.text('Apply'));
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(jobs.feedArgs, isNotNull);
    expect(jobs.feedArgs!['search'], 'roof');
  });

  testWidgets('active-tab status chip calls loadMyJobsActive with the status',
      (tester) async {
    final jobs = _CapturingJobsProvider();
    await tester.pumpWidget(_pumpHome(jobs));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Move to the worker Active tab (index 2: Feed, Offers, Active, ...).
    final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    navBar.onDestinationSelected!(2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    jobs.activeStatusArg = null;
    jobs.activeCalled = false;

    await tester.tap(find.text('In progress'));
    await tester.pump();

    expect(jobs.activeCalled, isTrue);
    expect(jobs.activeStatusArg, 'in_progress');
  });
}
