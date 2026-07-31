// mobile/test/screens/settings_screen_test.dart
//
// Task 17 (Settings redesign): failing-first tests pinning the restyled
// screen — token-styled option-group tiles for theme (system/light/dark)
// and language (uz/ru/en), zero emoji flag glyphs, and an instant
// (unawaited) locale switch. CRITICAL: ThemeProvider.setMode and
// LocaleProvider.setLang must be invoked exactly as before (no wrapping,
// no extra awaits gating the call) — B-1 wired MaterialApp to rebuild off
// LocaleProvider via context.watch, and this screen must not break that by
// deferring the call behind a Future.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/locale_provider.dart';
import 'package:terrajobs/providers/theme_provider.dart';
import 'package:terrajobs/screens/settings_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';

import '../helpers/test_stubs.dart';

// ---------------------------------------------------------------------------
// Controllable fakes. The real providers' constructors kick off an async
// `_load()` read from flutter_secure_storage (mocked via mockSecureStorage()
// below); these subclasses shadow the mutable state with a plain field and
// override the setters so tests can both preset the active mode/lang and
// assert call counts without touching storage.
// ---------------------------------------------------------------------------
class FakeThemeProvider extends ThemeProvider {
  @override
  ThemeMode mode = ThemeMode.system;

  int setModeCallCount = 0;
  ThemeMode? lastSetMode;

  @override
  Future<void> setMode(ThemeMode m) async {
    setModeCallCount++;
    lastSetMode = m;
    mode = m;
    notifyListeners();
  }
}

class FakeLocaleProvider extends LocaleProvider {
  @override
  String lang = 'en';

  int setLangCallCount = 0;
  String? lastSetLang;

  @override
  Future<void> setLang(String code) async {
    setLangCallCount++;
    lastSetLang = code;
    lang = code;
    notifyListeners();
  }
}

Widget _wrap({FakeThemeProvider? theme, FakeLocaleProvider? locale}) {
  mockSecureStorage();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>.value(
          value: theme ?? FakeThemeProvider()),
      ChangeNotifierProvider<LocaleProvider>.value(
          value: locale ?? FakeLocaleProvider()),
      // The Notifications section reads the session ApiClient off AuthProvider
      // (Phase F #6). The stub client answers /me/notification-settings/ with
      // all-true defaults.
      ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(fakeApiClient(), FakeTokenStore())),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const SettingsScreen(),
    ),
  );
}

void main() {
  // ── 1. Three theme options render with the expected icons ─────────────
  testWidgets('settingsScreen_renders_threeThemeOptions', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pump();

    expect(find.byIcon(Icons.brightness_auto_outlined), findsOneWidget);
    expect(find.byIcon(Icons.light_mode_outlined), findsOneWidget);
    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
  });

  // ── 2. Three language options render; no emoji flag text anywhere ─────
  testWidgets('settingsScreen_renders_threeLanguageOptions_noEmojiText',
      (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
    expect(find.text(loc.settingsLangEn), findsOneWidget);
    expect(find.text(loc.settingsLangUz), findsOneWidget);
    expect(find.text(loc.settingsLangRu), findsOneWidget);

    expect(
      find.byWidgetPredicate(
          (w) => w is Text && (w.data ?? '').contains('🇬🇧')),
      findsNothing,
    );
    // Belt-and-braces: no emoji flag glyph for any of the three locales.
    for (final flag in ['🇬🇧', '🇺🇿', '🇷🇺']) {
      expect(
        find.byWidgetPredicate(
            (w) => w is Text && (w.data ?? '').contains(flag)),
        findsNothing,
      );
    }
  });

  // ── 3. Tapping the light-theme tile calls ThemeProvider.setMode ───────
  testWidgets('settingsScreen_tappingLightTheme_callsSetMode', (tester) async {
    final theme = FakeThemeProvider();
    await tester.pumpWidget(_wrap(theme: theme));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
    await tester.tap(find.text(loc.settingsThemeLight));
    await tester.pump();

    expect(theme.setModeCallCount, 1);
    expect(theme.lastSetMode, ThemeMode.light);
  });

  // ── 4. Tapping the uz-language tile calls LocaleProvider.setLang ──────
  testWidgets('settingsScreen_tappingUzLang_callsSetLang', (tester) async {
    final locale = FakeLocaleProvider();
    await tester.pumpWidget(_wrap(locale: locale));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
    await tester.tap(find.text(loc.settingsLangUz));
    await tester.pump();

    expect(locale.setLangCallCount, 1);
    expect(locale.lastSetLang, 'uz');
  });

  // ── 5. The active theme tile shows a checkmark adjacent to its label ──
  testWidgets('settingsScreen_selectedTile_hasCheckmark', (tester) async {
    final theme = FakeThemeProvider()..mode = ThemeMode.light;
    await tester.pumpWidget(_wrap(theme: theme));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
    final lightTileRow = find
        .ancestor(of: find.text(loc.settingsThemeLight), matching: find.byType(Row))
        .first;
    expect(
      find.descendant(
          of: lightTileRow, matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
  });

  // ── 6. Locale switch is instant: setLang fires before any pump ────────
  testWidgets('settingsScreen_instantLocaleSwitch', (tester) async {
    final locale = FakeLocaleProvider();
    await tester.pumpWidget(_wrap(locale: locale));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(SettingsScreen)));
    await tester.tap(find.text(loc.settingsLangUz));
    // Deliberately no `tester.pump()` here yet — the tap's onTap callback
    // must call setLang synchronously (fire-and-forget on the async method),
    // not gate it behind an awaited future.
    expect(locale.setLangCallCount, 1);
    expect(locale.lastSetLang, 'uz');

    await tester.pump();
  });
}
