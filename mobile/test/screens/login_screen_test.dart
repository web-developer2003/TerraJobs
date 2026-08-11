// mobile/test/screens/login_screen_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:terrajobs/core/api_exception.dart';
import 'package:terrajobs/core/app_keys.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/screens/login_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';
import 'package:terrajobs/ui/components/app_button.dart';
import 'package:terrajobs/ui/components/app_text_field.dart';
import 'package:terrajobs/ui/components/branded_loader.dart';

import '../helpers/test_stubs.dart';

// ---------------------------------------------------------------------------
// Controllable fake AuthProvider
// ---------------------------------------------------------------------------

/// A [FakeAuthProvider] whose [login] behaviour is set per-test via [stub].
class FakeAuthProvider extends AuthProvider {
  FakeAuthProvider() : super(fakeApiClient(), FakeTokenStore()) {
    loading = false;
  }

  /// Called by [login]; defaults to success (no-op).
  Future<void> Function(String phone, String password) stub =
      (_, __) async {};

  @override
  Future<void> login(String phone, String password) => stub(phone, password);
}

// ---------------------------------------------------------------------------
// Harness
// ---------------------------------------------------------------------------

Widget _wrap(FakeAuthProvider auth) => MultiProvider(
      providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
      child: MaterialApp(
        // Wire the global navigatorKey so AppBanners.show() can reach the overlay.
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('uz'), Locale('ru')],
        home: const LoginScreen(),
      ),
    );

void main() {
  late FakeAuthProvider auth;

  setUp(() {
    mockSecureStorage();
    auth = FakeAuthProvider();
    AppBanners.resetForTest();
  });

  // ── 1. Renders expected widgets ──────────────────────────────────────────
  testWidgets('renders logo mark, phone field, password field, login button',
      (tester) async {
    await tester.pumpWidget(_wrap(auth));
    await tester.pump(const Duration(milliseconds: 500)); // entrance anim

    // Logo mark — a static asset, deliberately not the pulsing BrandedLoader,
    // which on a login hero reads as a perpetual loading state.
    expect(
      find.byWidgetPredicate((w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName == 'assets/brand/logo_mark.png'),
      findsOneWidget,
    );
    expect(find.byType(BrandedLoader), findsNothing);

    // Phone field: label contains phone-related text
    expect(find.widgetWithText(AppTextField, 'Phone'), findsOneWidget);

    // Password field
    expect(find.widgetWithText(AppTextField, 'Password'), findsOneWidget);

    // Primary button
    expect(find.widgetWithText(AppButton, 'Log in'), findsOneWidget);
  });

  // ── 2. Phone validator rejects short numbers ─────────────────────────────
  testWidgets('phone validator rejects fewer than 9 subscriber digits',
      (tester) async {
    await tester.pumpWidget(_wrap(auth));
    await tester.pump(const Duration(milliseconds: 500));

    // Tap the submit button with an empty phone
    await tester.tap(find.widgetWithText(AppButton, 'Log in'));
    await tester.pump();

    expect(find.textContaining('phone'), findsWidgets);
  });

  // ── 3. ValidationException shows inline field errors ─────────────────────
  testWidgets('shows ValidationException field errors inline', (tester) async {
    auth.stub = (_, __) async {
      throw const ValidationException(
        'Validation failed',
        fieldErrors: {
          'phone': ['No account with this phone.']
        },
        statusCode: 400,
      );
    };

    await tester.pumpWidget(_wrap(auth));
    await tester.pump(const Duration(milliseconds: 500));

    // Fill a valid phone
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Phone'), '+998 90 123 45 67');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Password'), 'secret');
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Log in'));
    await tester.pump(); // kick off async
    await tester.pump(); // settle

    expect(find.textContaining('No account with this phone'), findsOneWidget);
  });

  // ── 4. Loading state while login is in flight ─────────────────────────────
  testWidgets('button shows loading=true while login is in flight',
      (tester) async {
    final completer = Completer<void>();
    auth.stub = (_, __) => completer.future;

    await tester.pumpWidget(_wrap(auth));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Phone'), '+998 90 123 45 67');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Password'), 'secret');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Log in'));
    await tester.pump();

    final btn = tester.widget<AppButton>(find.byType(AppButton).first);
    expect(btn.loading, isTrue);

    completer.complete();
    await tester.pump();
  });

  // ── 5. NetworkException via AppBanners ────────────────────────────────────
  testWidgets('NetworkException surfaces via AppBanners (not inline)',
      (tester) async {
    auth.stub =
        (_, __) async => throw const NetworkException('No internet');

    await tester.pumpWidget(_wrap(auth));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Phone'), '+998 90 123 45 67');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Password'), 'secret');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Log in'));
    await tester.pump(); // kick off async
    await tester.pump(); // settle state
    await tester.pump(const Duration(milliseconds: 300)); // banner slide-in

    // AppBanners inserts into the Overlay; its content uses Text
    expect(find.textContaining('No internet'), findsOneWidget);
  });

  // ── 6. Password obscure toggle ────────────────────────────────────────────
  testWidgets('password obscure toggle reveals text', (tester) async {
    await tester.pumpWidget(_wrap(auth));
    await tester.pump(const Duration(milliseconds: 500));

    final pwField = find.widgetWithText(AppTextField, 'Password').first;
    // Tap the visibility icon button
    await tester.tap(find.descendant(
        of: pwField, matching: find.byIcon(Icons.visibility_outlined)));
    await tester.pump();

    // TextFormField delegates obscureText to the inner TextField.
    final textField = tester.widget<TextField>(find.descendant(
        of: pwField, matching: find.byType(TextField)));
    expect(textField.obscureText, isFalse);
  });
}
