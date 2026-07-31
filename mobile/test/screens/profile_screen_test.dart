// mobile/test/screens/profile_screen_test.dart
//
// Task 16 (Profile redesign): failing-first tests pinning the restyled
// screen — glass hero header with initials avatar, verified badge gated on
// is_myid_verified, restyled daily-rate dialog with a live formatSom
// preview, and logout routed through showConfirmDialog. CRITICAL: logout
// must call AuthProvider.logout() exactly once on confirm, and must NEVER
// be called on dismiss/cancel — that method carries the beforeLogout
// teardown choreography (push unregister + realtime disconnect) that this
// screen must not reimplement or bypass.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:terrajobs/core/api_exception.dart';
import 'package:terrajobs/core/app_keys.dart';
import 'package:terrajobs/core/format.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/screens/profile_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';
import 'package:terrajobs/ui/components/app_button.dart';
import 'package:terrajobs/ui/components/app_text_field.dart';
import 'package:terrajobs/ui/components/glass_card.dart';

import '../helpers/test_stubs.dart';

// ---------------------------------------------------------------------------
// Controllable fake AuthProvider — overrides logout() (so the choreography
// itself is never exercised here; only that the screen calls it) and
// updateWorkerProfile() (so the daily-rate save path is fully controllable
// without touching the network).
// ---------------------------------------------------------------------------
class FakeAuthProvider extends AuthProvider {
  FakeAuthProvider(AppUser initialUser)
      : super(fakeApiClient(), FakeTokenStore()) {
    loading = false;
    user = initialUser;
  }

  int logoutCallCount = 0;
  int updateWorkerProfileCallCount = 0;
  Map<String, dynamic>? lastUpdateWorkerProfileBody;
  Object? updateWorkerProfileThrows;
  Completer<void>? updateWorkerProfileCompleter;

  int updateMeCallCount = 0;
  String? lastUpdateMeFirstName;
  String? lastUpdateMeLastName;

  @override
  Future<void> logout() async {
    logoutCallCount++;
  }

  @override
  Future<void> updateWorkerProfile(Map<String, dynamic> body) async {
    updateWorkerProfileCallCount++;
    lastUpdateWorkerProfileBody = body;
    if (updateWorkerProfileCompleter != null) {
      await updateWorkerProfileCompleter!.future;
    }
    if (updateWorkerProfileThrows != null) throw updateWorkerProfileThrows!;
  }

  @override
  Future<void> updateMe({String? firstName, String? lastName}) async {
    updateMeCallCount++;
    lastUpdateMeFirstName = firstName;
    lastUpdateMeLastName = lastName;
  }
}

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

AppUser _workerUser({
  String firstName = 'Abdulloh',
  String? lastName,
  String? avatarUrl,
  String phone = '+998901234567',
  double dailyRate = 50000,
  double ratingAvg = 4.5,
  int ratingCount = 12,
  int jobsCompleted = 8,
  bool isMyidVerified = false,
}) =>
    AppUser(
      id: 1,
      phone: phone,
      role: 'worker',
      firstName: firstName,
      lastName: lastName,
      avatarUrl: avatarUrl,
      workerProfile: WorkerProfile(
        id: 1,
        phone: phone,
        fullName: firstName,
        dailyRate: dailyRate,
        ratingAvg: ratingAvg,
        ratingCount: ratingCount,
        jobsCompleted: jobsCompleted,
        isMyidVerified: isMyidVerified,
        isBlocked: false,
      ),
    );

// ---------------------------------------------------------------------------
// Harness
// ---------------------------------------------------------------------------

Widget _wrap(FakeAuthProvider auth, {Locale locale = const Locale('uz')}) {
  return MultiProvider(
    providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
    child: MaterialApp(
      // Wire the global navigatorKey so AppBanners.show() can reach the
      // overlay (same pattern as wallet_screen_test.dart).
      navigatorKey: navigatorKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const ProfileScreen(),
    ),
  );
}

/// The profile list grew past one viewport in Phase F (change phone / change
/// password entries), so the log-out button at the bottom has to be scrolled
/// into the lazily-built sliver before it can be found or tapped.
Future<void> _scrollToLogOut(WidgetTester tester) async {
  await tester.drag(find.byType(ListView), const Offset(0, -400));
  await tester.pump();
}

void main() {
  setUp(() {
    AppBanners.resetForTest();
  });

  // ── 1. Initials avatar in the header ──────────────────────────────────
  testWidgets('profileScreen_header_showsInitialsAvatar', (tester) async {
    final auth = FakeAuthProvider(_workerUser(firstName: 'Abdulloh'));
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    final avatar = find.byType(CircleAvatar);
    expect(avatar, findsOneWidget);
    expect(find.descendant(of: avatar, matching: find.text('A')),
        findsOneWidget);
  });

  // ── 2. Header region is a GlassCard ───────────────────────────────────
  testWidgets('profileScreen_header_isGlassCard', (tester) async {
    final auth = FakeAuthProvider(_workerUser());
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    expect(find.byType(GlassCard), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  // ── 3. Worker section shows formatted rate and rating ─────────────────
  testWidgets('profileScreen_workerSection_showsRatingAndRate', (tester) async {
    final auth =
        FakeAuthProvider(_workerUser(dailyRate: 75000, ratingAvg: 4.5));
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    expect(find.textContaining(formatSom(75000, 'uz')), findsOneWidget);
    expect(find.textContaining('4.5'), findsOneWidget);
  });

  // ── 4. Verified badge shown when is_myid_verified ─────────────────────
  testWidgets('profileScreen_verifiedBadge_shownWhenMyIdVerified',
      (tester) async {
    final auth = FakeAuthProvider(_workerUser(isMyidVerified: true));
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    expect(find.byIcon(Icons.verified_rounded), findsOneWidget);
  });

  // ── 5. Verified badge hidden when not verified ────────────────────────
  testWidgets('profileScreen_verifiedBadge_hiddenWhenNotVerified',
      (tester) async {
    final auth = FakeAuthProvider(_workerUser(isMyidVerified: false));
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    expect(find.byIcon(Icons.verified_rounded), findsNothing);
  });

  // ── 6. Log-out button routes through showConfirmDialog; dismiss is a
  //      no-op (must NOT call AuthProvider.logout()) ─────────────────────
  testWidgets('profileScreen_logoutButton_callsShowConfirmDialog',
      (tester) async {
    final auth = FakeAuthProvider(_workerUser());
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
    await _scrollToLogOut(tester);
    await tester.tap(find.text(loc.profileLogOut));
    await tester.pump();

    expect(find.text(loc.profileLogOutConfirmTitle), findsOneWidget);

    await tester.tap(find.text(loc.profileLogOutConfirmCancel));
    await tester.pump();

    expect(auth.logoutCallCount, 0);
  });

  // ── 7. Confirming the dialog calls AuthProvider.logout() exactly once ─
  testWidgets('profileScreen_logoutDialog_confirming_callsAuthLogout',
      (tester) async {
    final auth = FakeAuthProvider(_workerUser());
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
    await _scrollToLogOut(tester);
    await tester.tap(find.text(loc.profileLogOut));
    await tester.pump();
    // profileLogOutConfirmAction may share copy with profileLogOut in some
    // locales (e.g. uz: both "Chiqish") — target the dialog's FilledButton
    // specifically so the tap is unambiguous.
    await tester.tap(find.widgetWithText(FilledButton, loc.profileLogOutConfirmAction));
    await tester.pump();

    expect(auth.logoutCallCount, 1);
  });

  // ── 8. Edit-rate dialog shows a live formatSom preview ────────────────
  testWidgets('profileScreen_editRateDialog_showsFormatSomPreview',
      (tester) async {
    final auth = FakeAuthProvider(_workerUser(dailyRate: 50000));
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
    await tester.tap(find.text(loc.profileDailyRate));
    await tester.pump();

    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.enterText(find.byType(AppTextField), '75000');
    await tester.pump();

    expect(find.textContaining(formatSom(75000, 'uz')), findsOneWidget);
  });

  // ── 9. Saving the rate calls updateWorkerProfile with the new value ───
  testWidgets('profileScreen_editRateDialog_save_callsUpdateWorkerProfile',
      (tester) async {
    final auth = FakeAuthProvider(_workerUser(dailyRate: 50000));
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
    await tester.tap(find.text(loc.profileDailyRate));
    await tester.pump();
    await tester.enterText(find.byType(AppTextField), '75000');
    await tester.pump();
    await tester.tap(find.text(loc.profileEditRateSave));
    await tester.pump();
    await tester.pump();

    expect(auth.updateWorkerProfileCallCount, 1);
    expect(auth.lastUpdateWorkerProfileBody, {'daily_rate': 75000.0});
  });

  // ── 10. A typed exception from the rate save surfaces via AppBanners ──
  testWidgets('profileScreen_editRateDialog_apiError_showsBanner',
      (tester) async {
    final auth = FakeAuthProvider(_workerUser(dailyRate: 50000))
      ..updateWorkerProfileThrows = const ApiRequestException('Rate too high');
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
    await tester.tap(find.text(loc.profileDailyRate));
    await tester.pump();
    await tester.enterText(find.byType(AppTextField), '75000');
    await tester.pump();
    await tester.tap(find.text(loc.profileEditRateSave));
    await tester.pump(); // pop dialog, resolve showDialog future
    await tester.pump(); // await updateWorkerProfile throws
    await tester.pump(const Duration(milliseconds: 300)); // banner slide-in

    expect(find.textContaining('Rate too high'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // ── 11. Renders without crashing in dark mode / other locales ─────────
  testWidgets('profileScreen_rendersInDarkMode_noException', (tester) async {
    final auth = FakeAuthProvider(_workerUser(isMyidVerified: true));
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.dark,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ProfileScreen(),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    testWidgets('profileScreen_localizes_${locale.languageCode}',
        (tester) async {
      final auth = FakeAuthProvider(_workerUser());
      await tester.pumpWidget(_wrap(auth, locale: locale));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
      expect(find.text(loc.profileTitle), findsOneWidget);
      await _scrollToLogOut(tester);
      expect(find.text(loc.profileLogOut), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  // ── 12. Save button is busy-gated: shows loading, second tap does nothing,
  //      completes on provider resolution ────────────────────────────────
  testWidgets('profileScreen_editRateDialog_saveButton_busyGuard',
      (tester) async {
    final saveCompleter = Completer<void>();
    final auth = FakeAuthProvider(_workerUser(dailyRate: 50000));
    auth.updateWorkerProfileCompleter = saveCompleter;

    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
    await tester.tap(find.text(loc.profileDailyRate));
    await tester.pump();
    await tester.enterText(find.byType(AppTextField), '75000');
    await tester.pump();

    // Tap Save (the AppButton is the second button in the dialog actions)
    final appButtonFinder = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(AppButton),
    );
    await tester.tap(appButtonFinder);
    await tester.pump();

    // Call count should be 1
    expect(auth.updateWorkerProfileCallCount, 1);

    // Second tap should do nothing (button is disabled)
    await tester.tap(appButtonFinder, warnIfMissed: false);
    await tester.pump();

    // Call count should still be 1
    expect(auth.updateWorkerProfileCallCount, 1);

    // Complete the future
    saveCompleter.complete();
    await tester.pump();

    // Dialog should pop
    expect(find.byType(AlertDialog), findsNothing);
  });

  // ── 13. Avatar renders a network image when avatarUrl is present ───────
  testWidgets('profileScreen_avatar_showsNetworkImage_whenAvatarUrlPresent',
      (tester) async {
    final auth = FakeAuthProvider(
        _workerUser(avatarUrl: 'https://cdn.example.com/avatars/a.jpg'));
    await tester.pumpWidget(_wrap(auth));
    // Read the freshly-built avatar before any (failed) network fetch can
    // flip it to the initials fallback.
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.backgroundImage, isA<NetworkImage>());
    expect((avatar.backgroundImage as NetworkImage).url,
        'https://cdn.example.com/avatars/a.jpg');
    // Camera badge affordance.
    expect(find.byIcon(Icons.camera_alt_rounded), findsOneWidget);
  });

  // ── 14. Full name (first + last) shown in the header ──────────────────
  testWidgets('profileScreen_header_showsFullName', (tester) async {
    final auth =
        FakeAuthProvider(_workerUser(firstName: 'Abdulloh', lastName: 'Karimov'));
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    expect(find.text('Abdulloh Karimov'), findsOneWidget);
  });

  // ── 15. Edit-name action present and opens a first/last name dialog ────
  testWidgets('profileScreen_editName_actionOpensDialogAndSavesViaUpdateMe',
      (tester) async {
    final auth =
        FakeAuthProvider(_workerUser(firstName: 'Abdulloh', lastName: 'Old'));
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
    // Affordance exists.
    expect(find.text(loc.profileEditName), findsOneWidget);

    await tester.tap(find.text(loc.profileEditName));
    await tester.pump();

    // Dialog with two name fields.
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(AppTextField), findsNWidgets(2));

    await tester.enterText(find.byType(AppTextField).first, 'Bekzod');
    await tester.enterText(find.byType(AppTextField).last, 'Yusupov');
    await tester.tap(find.text(loc.profileEditNameSave));
    await tester.pump();
    await tester.pump();

    expect(auth.updateMeCallCount, 1);
    expect(auth.lastUpdateMeFirstName, 'Bekzod');
    expect(auth.lastUpdateMeLastName, 'Yusupov');
  });
}
