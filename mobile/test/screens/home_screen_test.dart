// mobile/test/screens/home_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/lifecycle.dart';
import 'package:handsman/l10n/gen/app_localizations.dart';
import 'package:handsman/models/user.dart';
import 'package:handsman/providers/auth_provider.dart';
import 'package:handsman/providers/jobs_provider.dart';
import 'package:handsman/providers/locale_provider.dart';
import 'package:handsman/providers/notifications_provider.dart';
import 'package:handsman/providers/wallet_provider.dart';
import 'package:handsman/screens/home_screen.dart';
import 'package:handsman/ui/app_theme.dart';
import 'package:provider/provider.dart';

import '../helpers/test_stubs.dart';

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
  testWidgets('worker sees 5 nav destinations', (tester) async {
    await tester.pumpWidget(_pump(_workerUser()));
    await tester.pump();
    // NavigationBar renders NavigationDestination labels
    // "Ish topish" appears in both the AppBar title and nav bar
    expect(find.text('Ish topish'), findsWidgets);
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
}
