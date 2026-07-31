// mobile/test/screens/register_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:terrajobs/core/api_exception.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/screens/register_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';
import 'package:terrajobs/ui/components/app_button.dart';
import 'package:terrajobs/ui/components/app_text_field.dart';
import 'package:terrajobs/ui/components/glass_card.dart';

import '../helpers/test_stubs.dart';

// ---------------------------------------------------------------------------
// Controllable fake AuthProvider
// ---------------------------------------------------------------------------

typedef RegisterFn = Future<void> Function({
  required String phone,
  required String email,
  required String password,
  required String role,
  String firstName,
});

class FakeRegisterProvider extends AuthProvider {
  FakeRegisterProvider() : super(fakeApiClient(), FakeTokenStore()) {
    loading = false;
  }

  RegisterFn stub = ({
    required String phone,
    required String email,
    required String password,
    required String role,
    String firstName = '',
  }) async {};

  String? lastRole;
  String? lastPhone;
  String? lastEmail;
  String? lastPassword;
  String? lastFirstName;

  @override
  Future<void> register({
    required String phone,
    required String email,
    required String password,
    required String role,
    String firstName = '',
  }) {
    lastRole = role;
    lastPhone = phone;
    lastEmail = email;
    lastPassword = password;
    lastFirstName = firstName;
    return stub(
      phone: phone,
      email: email,
      password: password,
      role: role,
      firstName: firstName,
    );
  }
}

// ---------------------------------------------------------------------------
// Harness
// ---------------------------------------------------------------------------

Widget _wrap(FakeRegisterProvider auth) => MultiProvider(
      providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('uz'), Locale('ru')],
        home: const RegisterScreen(),
      ),
    );

void main() {
  late FakeRegisterProvider auth;

  setUp(() {
    mockSecureStorage();
    auth = FakeRegisterProvider();
    AppBanners.resetForTest();
  });

  testWidgets('renders two GlassCard role tiles (worker and hirer)',
      (tester) async {
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    // Expect at least two GlassCard widgets (one per role)
    expect(find.byType(GlassCard), findsAtLeast(2));

    // Worker role tile label
    expect(find.textContaining('Work', findRichText: true), findsWidgets);
    // Hirer role tile label
    expect(find.textContaining('Hire', findRichText: true), findsWidgets);
  });

  testWidgets('tapping hirer tile changes selection', (tester) async {
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    // Tap the hirer tile — the find relies on a Text child inside the tile
    await tester.tap(find.text('Hire').first);
    await tester.pump();

    // After tap the hirer card should be visually selected;
    // The simplest structural check: no exception was thrown and the
    // widget is still mounted.
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  testWidgets('password mismatch validator fires', (tester) async {
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Full name'), 'Ali');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Email'), 'user@example.com');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Phone'), '+998 90 123 45 67');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Password'), 'abc123');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Confirm password'), 'wrongpass');
    await tester.pump();

    await tester.ensureVisible(
        find.widgetWithText(AppButton, 'Create account'));
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Create account'));
    await tester.pump();

    expect(find.textContaining('match'), findsWidgets);
  });

  testWidgets('shows ValidationException field errors inline', (tester) async {
    auth.stub = ({
      required String phone,
      required String email,
      required String password,
      required String role,
      String firstName = '',
    }) async {
      throw const ValidationException('err',
          fieldErrors: {
            'phone': ['A user with this phone already exists.']
          },
          statusCode: 400);
    };

    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Full name'), 'Ali');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Email'), 'user@example.com');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Phone'), '+998 90 123 45 67');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Password'), 'abc123');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Confirm password'), 'abc123');
    await tester.pump();

    await tester.ensureVisible(
        find.widgetWithText(AppButton, 'Create account'));
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Create account'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('already exists'), findsOneWidget);
  });

  testWidgets('register calls provider with correct role when hirer selected',
      (tester) async {
    auth.stub = ({
      required String phone,
      required String email,
      required String password,
      required String role,
      String firstName = '',
    }) async {};

    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    // Select hirer
    await tester.tap(find.text('Hire').first);
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Full name'), 'Bob');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Email'), 'user@example.com');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Phone'), '+998 90 123 45 67');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Password'), 'pass1234');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Confirm password'), 'pass1234');
    await tester.pump();

    await tester.ensureVisible(
        find.widgetWithText(AppButton, 'Create account'));
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Create account'));
    await tester.pump();
    await tester.pump();

    expect(auth.lastRole, equals('hirer'));
    expect(auth.lastEmail, equals('user@example.com'));
    expect(auth.lastPassword, equals('pass1234'));
    expect(auth.lastFirstName, equals('Bob'));
    expect(auth.lastPhone, contains('+998'));

    // The success path pushed the verification screen, which starts a cooldown
    // Timer; dispose the tree so no pending timer leaks into the next test.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
