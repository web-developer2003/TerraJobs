// mobile/test/screens/account_settings_test.dart
//
// Phase F, Task GM-B — the three account features:
//   A) Settings > Notifications: three switches fed by
//      GET /me/notification-settings/; a toggle PATCHes only that key and a
//      failed PATCH reverts the switch.
//   B) Profile > Change password entry (dialog + client-side checks).
//   C) Profile > Change phone entry, and the login screen's HONESTLY GATED
//      "Forgot password?" notice — it must never claim a reset was sent and
//      must never hit the network.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/app_keys.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/locale_provider.dart';
import 'package:terrajobs/providers/theme_provider.dart';
import 'package:terrajobs/screens/login_screen.dart';
import 'package:terrajobs/screens/profile_screen.dart';
import 'package:terrajobs/screens/settings_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';
import 'package:terrajobs/ui/components/app_text_field.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../helpers/test_stubs.dart';

AppUser _user({String phone = '+998901234567'}) =>
    AppUser(id: 1, phone: phone, role: 'worker', firstName: 'Abdulloh');

/// AuthProvider on top of a MockClient, so screens exercise the real
/// provider methods (changePassword / updatePhone / notification settings).
AuthProvider _auth(MockClientHandler handler) {
  final tokens = FakeTokenStore()..accessToken = 'a';
  return AuthProvider(ApiClient(tokens, client: MockClient(handler)), tokens)
    ..loading = false
    ..user = _user();
}

Widget _app(Widget home, AuthProvider auth) {
  mockSecureStorage();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ChangeNotifierProvider(create: (_) => LocaleProvider()),
    ],
    child: MaterialApp(
      navigatorKey: navigatorKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  );
}

http.Response _settings({
  bool chat = true,
  bool offers = true,
  bool jobStatus = true,
}) =>
    http.Response(
      jsonEncode({'chat': chat, 'offers': offers, 'job_status': jobStatus}),
      200,
    );

void main() {
  setUp(AppBanners.resetForTest);

  // ══ A) Notification settings ═══════════════════════════════════════════
  group('settings > notifications', () {
    testWidgets('renders three switches seeded from the GET', (tester) async {
      final auth = _auth((_) async => _settings(offers: false));
      await tester.pumpWidget(_app(const SettingsScreen(), auth));
      await tester.pump(); // resolve the GET

      final loc =
          AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
      // The section header renders its label uppercased.
      expect(find.text(loc.settingsNotifications.toUpperCase()), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNWidgets(3));
      expect(find.text(loc.notifChat), findsOneWidget);
      expect(find.text(loc.notifOffers), findsOneWidget);
      expect(find.text(loc.notifJobStatus), findsOneWidget);

      final offersTile = tester.widget<SwitchListTile>(
          find.widgetWithText(SwitchListTile, loc.notifOffers));
      expect(offersTile.value, isFalse, reason: 'seeded from the GET body');
    });

    testWidgets('toggling a switch PATCHes only that key', (tester) async {
      http.Request? patched;
      final auth = _auth((request) async {
        if (request.method == 'PATCH') {
          patched = request;
          return _settings(chat: false);
        }
        return _settings();
      });
      await tester.pumpWidget(_app(const SettingsScreen(), auth));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
      await tester.tap(find.widgetWithText(SwitchListTile, loc.notifChat));
      await tester.pump();
      await tester.pump();

      expect(patched, isNotNull);
      expect(patched!.url.path, '/api/me/notification-settings/');
      expect(jsonDecode(patched!.body), {'chat': false});
    });

    testWidgets('a failed PATCH reverts the switch', (tester) async {
      final auth = _auth((request) async {
        if (request.method == 'PATCH') {
          return http.Response(jsonEncode({'detail': 'nope'}), 500);
        }
        return _settings();
      });
      await tester.pumpWidget(_app(const SettingsScreen(), auth));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
      final tile = find.widgetWithText(SwitchListTile, loc.notifChat);
      expect(tester.widget<SwitchListTile>(tile).value, isTrue);

      await tester.ensureVisible(tile);
      await tester.pump();
      await tester.tap(tile);
      await tester.pump(); // optimistic flip
      await tester.pump(); // PATCH rejects -> revert

      expect(tester.widget<SwitchListTile>(tile).value, isTrue,
          reason: 'the optimistic flip must be rolled back');
      await tester.pump(); // banner overlay inserted
      await tester.pump(const Duration(milliseconds: 300)); // slide-in
      expect(find.text(loc.notifSettingsSaveError), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed GET shows an error with a retry', (tester) async {
      final auth =
          _auth((_) async => http.Response(jsonEncode({'detail': 'x'}), 500));
      await tester.pumpWidget(_app(const SettingsScreen(), auth));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
      expect(find.text(loc.notifSettingsError), findsOneWidget);
      expect(find.text(loc.commonRetry), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
    });
  });

  // ══ B) Change password ═════════════════════════════════════════════════
  group('profile > change password', () {
    testWidgets('entry opens a three-field dialog and posts on save',
        (tester) async {
      http.Request? posted;
      final auth = _auth((request) async {
        posted = request;
        return http.Response(jsonEncode({'detail': 'Password changed.'}), 200);
      });
      await tester.pumpWidget(_app(const ProfileScreen(), auth));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
      expect(find.text(loc.profileChangePassword), findsOneWidget);

      await tester.tap(find.text(loc.profileChangePassword));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      final fields = find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(AppTextField));
      expect(fields, findsNWidgets(3));

      await tester.enterText(fields.at(0), 'old-password');
      await tester.enterText(fields.at(1), 'new-password-1');
      await tester.enterText(fields.at(2), 'new-password-1');
      await tester.tap(find.text(loc.commonSave));
      await tester.pump();
      await tester.pump();

      expect(posted!.url.path, '/api/me/change-password/');
      expect(jsonDecode(posted!.body), {
        'current_password': 'old-password',
        'new_password': 'new-password-1',
      });
    });

    testWidgets('a mismatched confirmation is caught client-side (no request)',
        (tester) async {
      var calls = 0;
      final auth = _auth((_) async {
        calls++;
        return http.Response('{}', 200);
      });
      await tester.pumpWidget(_app(const ProfileScreen(), auth));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
      await tester.tap(find.text(loc.profileChangePassword));
      await tester.pumpAndSettle();

      final fields = find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(AppTextField));
      await tester.enterText(fields.at(0), 'old-password');
      await tester.enterText(fields.at(1), 'new-password-1');
      await tester.enterText(fields.at(2), 'different-one');
      await tester.tap(find.text(loc.commonSave));
      await tester.pump();

      expect(find.text(loc.passwordMismatch), findsOneWidget);
      expect(calls, 0);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('a short new password is caught client-side', (tester) async {
      var calls = 0;
      final auth = _auth((_) async {
        calls++;
        return http.Response('{}', 200);
      });
      await tester.pumpWidget(_app(const ProfileScreen(), auth));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
      await tester.tap(find.text(loc.profileChangePassword));
      await tester.pumpAndSettle();

      final fields = find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(AppTextField));
      await tester.enterText(fields.at(0), 'old-password');
      await tester.enterText(fields.at(1), 'short');
      await tester.enterText(fields.at(2), 'short');
      await tester.tap(find.text(loc.commonSave));
      await tester.pump();

      expect(find.text(loc.passwordTooShort), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('a wrong current password shows the localized message',
        (tester) async {
      final auth = _auth((_) async => http.Response(
          jsonEncode({'detail': 'Current password is incorrect.'}), 400));
      await tester.pumpWidget(_app(const ProfileScreen(), auth));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
      await tester.tap(find.text(loc.profileChangePassword));
      await tester.pumpAndSettle();

      final fields = find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(AppTextField));
      await tester.enterText(fields.at(0), 'wrong-password');
      await tester.enterText(fields.at(1), 'new-password-1');
      await tester.enterText(fields.at(2), 'new-password-1');
      await tester.tap(find.text(loc.commonSave));
      await tester.pump();
      await tester.pump();

      expect(find.text(loc.passwordWrongCurrent), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('a weak new password maps to the localized strength message',
        (tester) async {
      final auth = _auth((_) async => http.Response(
            jsonEncode({
              'new_password': ['This password is too common.']
            }),
            400,
          ));
      await tester.pumpWidget(_app(const ProfileScreen(), auth));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
      await tester.tap(find.text(loc.profileChangePassword));
      await tester.pumpAndSettle();

      final fields = find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(AppTextField));
      await tester.enterText(fields.at(0), 'old-password');
      await tester.enterText(fields.at(1), 'password1234');
      await tester.enterText(fields.at(2), 'password1234');
      await tester.tap(find.text(loc.commonSave));
      await tester.pump();
      await tester.pump();

      expect(find.text(loc.passwordTooWeak), findsOneWidget);
    });
  });

  // ══ C) Change phone ════════════════════════════════════════════════════
  group('profile > change phone', () {
    testWidgets('entry opens a phone dialog and PATCHes /me/', (tester) async {
      http.Request? patched;
      final auth = _auth((request) async {
        patched = request;
        return http.Response(
          jsonEncode({
            'id': 1,
            'phone': '+998911112233',
            'role': 'worker',
            'first_name': 'Abdulloh',
          }),
          200,
        );
      });
      await tester.pumpWidget(_app(const ProfileScreen(), auth));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
      expect(find.text(loc.profileChangePhone), findsOneWidget);

      await tester.tap(find.text(loc.profileChangePhone));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.enterText(
          find.descendant(
              of: find.byType(AlertDialog), matching: find.byType(AppTextField)),
          '911112233');
      await tester.tap(find.text(loc.commonSave));
      await tester.pump();
      await tester.pump();

      expect(patched!.method, 'PATCH');
      expect(patched!.url.path, '/api/me/');
      expect(jsonDecode(patched!.body), {'phone': '+998911112233'});
      expect(auth.user!.phone, '+998911112233');
    });

    testWidgets('a collision shows "phone already in use" inline',
        (tester) async {
      final auth = _auth((_) async => http.Response(
            jsonEncode({
              'phone': ['user with this phone already exists.']
            }),
            400,
          ));
      await tester.pumpWidget(_app(const ProfileScreen(), auth));
      await tester.pump();

      final loc =
          AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
      await tester.tap(find.text(loc.profileChangePhone));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.descendant(
              of: find.byType(AlertDialog), matching: find.byType(AppTextField)),
          '911112233');
      await tester.tap(find.text(loc.commonSave));
      await tester.pump();
      await tester.pump();

      expect(find.text(loc.phoneInUse), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  // ══ D) Forgot password — honestly gated ════════════════════════════════
  group('login > forgot password', () {
    testWidgets('opens an SMS-gated notice and makes NO request',
        (tester) async {
      var calls = 0;
      final auth = _auth((_) async {
        calls++;
        return http.Response('{}', 200);
      });
      await tester.pumpWidget(_app(const LoginScreen(), auth));
      await tester.pump();

      final loc = AppLocalizations.of(tester.element(find.byType(LoginScreen)));
      expect(find.text(loc.forgotPassword), findsOneWidget);

      await tester.tap(find.text(loc.forgotPassword));
      // BrandedLoader animates forever on this screen, so pumpAndSettle would
      // never return — pump the dialog transition explicitly instead.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // The notice states the feature is not enabled yet...
      expect(find.text(loc.forgotPasswordSmsSoon), findsOneWidget);
      // ...and nothing was sent anywhere.
      expect(calls, 0);

      await tester.tap(find.text(loc.commonOk));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(AlertDialog), findsNothing);
    });
  });
}
