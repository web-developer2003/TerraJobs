# TerraJobs Phase A — Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Spec:** `docs/superpowers/specs/2026-07-03-terrajobs-overhaul-design.md` (Phase A row of §14, detailed in §2, §5, §11-critical, §12)

**Goal:** Build the design-system foundation (dual-personality theme: light soft-glass / dark midnight-aurora), harden the client core (ApiClient, reconnecting sockets, app lifecycle, provider state), close the critical backend security holes (payment callback, wallet idempotency, jobs API), and make the app runnable on a physical iPhone and buildable for Android release.

**Architecture:** New `mobile/lib/ui/` layer (tokens as a `ThemeExtension`, `AppTheme`, reusable components) replaces the ad-hoc `_theme()`; new `mobile/lib/core/reconnecting_socket.dart` becomes the single realtime transport under the existing `RealtimeService` API; backend fixes stay inside the existing service-layer seams (`wallet/payments.py`, `wallet/services.py`, `jobs/views.py`) plus one new DRF exception handler. No screen redesigns yet (Phase B) — existing screens keep working on the new theme.

**Tech Stack:** Flutter 3.44.0 / Dart 3.12, Provider + http + web_socket_channel (unchanged), Manrope variable font, flutter_launcher_icons + flutter_native_splash (dev deps), Django 4 + DRF + SimpleJWT + Channels, SQLite (dev).

## Global Constraints

- Flutter 3.44.0 stable (Dart 3.12); Android AGP 9.0.1 / Kotlin 2.3.20 / Gradle 9.1 / Java 17 — any new package must be compatible with these exact versions.
- Keep the state/networking stack: `provider`, `http`, `web_socket_channel`. No dio/riverpod/bloc.
- Allowed new mobile deps ONLY: `fake_async` (dev), `flutter_launcher_icons` (dev), `flutter_native_splash` (dev). Shimmer is hand-rolled; no `shimmer` package.
- `BackdropFilter` blur only where a task explicitly says `blur: true` usage — never inside scrolling lists.
- User-visible strings in new reusable components are constructor parameters — no hard-coded English inside `lib/ui/components/` (full l10n lands in Phase B). iOS permission strings are Uzbek (OS-dialog strings, exempt).
- Every component/theme must render correctly in BOTH light and dark modes via `AppTokens`.
- Design tokens (locked): light page `#EEF2F6`, light primary `#2D7FF9`; dark page `#0E0B24` with gradient `#0E0B24 → #231655 (55%) → #0B0A1C` at 165°, dark primary `#7C5CFF`, dark accent `#4FD1FF`. Font family name: `Manrope`. Bundle/application id: `uz.terrajobs.app`. Android `minSdk = 24`.
- Test commands: Flutter — `cd mobile && flutter test <path>`; backend — `cd backend && .venv/bin/python manage.py test <dotted.path> -v 2`. `flutter analyze` must stay clean after every task.
- All existing tests keep passing after every task. One commit per task.
- NEVER run `flutter create .` — it clobbers customized platform files (`.metadata` unmanaged_files protects only `lib/main.dart` and `project.pbxproj`).

## Execution notes

- **Execute tasks strictly in numeric order (1 → 25).** Later tasks' "Modify" hunks are written against the codebase state produced by earlier tasks (e.g. Task 15 edits the `main.dart` that Task 3 produced; Tasks 17→18→19 edit `wallet/tests.py` cumulatively; Task 21 assumes Task 20's `jobs/views.py`).
- Task 9's icon/splash generators may add unrelated keys to platform files; Task 22/23 hunks anchor on stable keys — if an anchor drifted, apply the edit by intent (the task's Interfaces block is the contract).
- Workstream boundaries (for review batching): Tasks 1–9 design system · 10–16 client core · 17–21 backend security · 22–25 platform/docs/gate.

## Task index

| # | Task | Area |
|---|------|------|
| 1 | Manrope font asset + base typography | Design system |
| 2 | `lib/ui/tokens.dart` — AppTokens ThemeExtension | Design system |
| 3 | `lib/ui/app_theme.dart` + wire into `main.dart` | Design system |
| 4 | GlassCard + AppMotion + AppButton | Design system |
| 5 | AppTextField + UzPhoneInputFormatter | Design system |
| 6 | Skeleton loaders + BrandedLoader | Design system |
| 7 | AppBanners overlay service + NotificationsProvider migration | Design system |
| 8 | EmptyState + showConfirmDialog + StatusChip | Design system |
| 9 | Branding — icon/splash renderer + launcher icons + native splash | Design system |
| 10 | Typed ApiException hierarchy + `_decode` hardening | Client core |
| 11 | ApiClient reliability (timeouts, single-flight refresh, upload retry) | Client core |
| 12 | Auth invalidation seam + centralized logout teardown | Client core |
| 13 | ReconnectingSocket base class | Client core |
| 14 | RealtimeService on ReconnectingSocket + resync | Client core |
| 15 | App lifecycle manager + auth-driven bootstrap | Client core |
| 16 | Provider state contract (per-list loading/error, copyWith) | Client core |
| 17 | Payment callback gating + signature seam | Backend security |
| 18 | `confirm_topup` hardening (state machine, amount, pk idempotency) | Backend security |
| 19 | `_apply` idempotency race fix | Backend security |
| 20 | JobViewSet lockdown + `post_job` routing | Backend security |
| 21 | Project-wide DRF exception handler | Backend security |
| 22 | iOS runability (bundle id, Info.plist, ATS) | Platform |
| 23 | Android runability (permissions, cleartext debug, minSdk) | Platform |
| 24 | Config fail-fast + LAN/iPhone testing docs | Platform |
| 25 | Phase gate — full verification pass | Platform |

---
# Workstream 1 — Design System Foundation (Tasks 1–9)

**Spec:** `docs/superpowers/specs/2026-07-03-terrajobs-overhaul-design.md` §2 (design system), §2.5 (perf budget), §13 (testing).

**Conventions for every task below:**

- All `flutter` / `dart` commands run from `/Users/machouse/Desktop/Projects/terrajobs/mobile`.
- All `git` commands run from the repo root `/Users/machouse/Desktop/Projects/terrajobs` (paths in `git add` are relative to the root).
- Flutter 3.44.0 stable, Dart 3.12. Lints: `flutter_lints` 4 + `prefer_const_constructors` + `avoid_print` (see `mobile/analysis_options.yaml`) — `flutter analyze` must end with `No issues found!` after each task.
- User-visible strings inside `lib/ui/` components are **always constructor parameters** — the Uzbek/English literals you see in *tests* and in `notifications_provider.dart` live at call sites, never inside components (full l10n lands in Phase B).
- `FontVariation` and `ImageFilter` are re-exported by `package:flutter/material.dart` on this SDK (verified in `painting/basic_types.dart` and `widgets/basic.dart`) — do **not** add `import 'dart:ui'` for them, it would trip the `unnecessary_import` lint.
- `ThemeData(cardTheme:)` takes `CardThemeData` on this SDK; `inputDecorationTheme:` accepts `InputDecorationThemeData` (use the new name).

---

### Task 1: Manrope font asset + base typography

**Files:**
- Create: `mobile/assets/fonts/Manrope.ttf` (downloaded binary)
- Create: `mobile/assets/fonts/OFL.txt` (font license, required by the OFL)
- Modify: `mobile/pubspec.yaml` (lines 29–30, the `flutter:` block)
- Test: `mobile/test/ui/typography_test.dart`

**Interfaces:**
- Consumes: nothing (first task).
- Produces: bundled font family **`'Manrope'`** (variable font, `wght` axis 200–800) that Tasks 3–8 reference via `fontFamily: 'Manrope'` + `FontVariation('wght', n)`.

- [ ] **Step 1: Write the failing test**

  Create `mobile/test/ui/typography_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter/services.dart';
  import 'package:flutter_test/flutter_test.dart';

  void main() {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('Manrope variable font is bundled and non-trivial (>100KB)', () async {
      final data = await rootBundle.load('assets/fonts/Manrope.ttf');
      expect(data.lengthInBytes, greaterThan(100 * 1024));
    });

    test('ThemeData built with the Manrope family reports it on textTheme', () {
      final theme = ThemeData(fontFamily: 'Manrope');
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Manrope');
      expect(theme.textTheme.titleLarge?.fontFamily, 'Manrope');
    });
  }
  ```

- [ ] **Step 2: Run test to verify it fails**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/typography_test.dart
  ```

  Expected: the first test fails with `Unable to load asset: "assets/fonts/Manrope.ttf"` (FlutterError), ending in `Some tests failed.`

- [ ] **Step 3: Download the font + declare it in pubspec**

  ```bash
  mkdir -p /Users/machouse/Desktop/Projects/terrajobs/mobile/assets/fonts
  curl -L -o /Users/machouse/Desktop/Projects/terrajobs/mobile/assets/fonts/Manrope.ttf "https://raw.githubusercontent.com/google/fonts/main/ofl/manrope/Manrope%5Bwght%5D.ttf"
  curl -L -o /Users/machouse/Desktop/Projects/terrajobs/mobile/assets/fonts/OFL.txt "https://raw.githubusercontent.com/google/fonts/main/ofl/manrope/OFL.txt"
  stat -f%z /Users/machouse/Desktop/Projects/terrajobs/mobile/assets/fonts/Manrope.ttf
  ```

  Expected: `stat` prints a number **greater than 100000** (the variable TTF is ~200KB). If it prints a few hundred bytes, the download failed (check the URL / network) — do not proceed.

  Then edit `mobile/pubspec.yaml` — replace the final block:

  ```yaml
  flutter:
    uses-material-design: true
  ```

  with:

  ```yaml
  flutter:
    uses-material-design: true
    fonts:
      - family: Manrope
        fonts:
          - asset: assets/fonts/Manrope.ttf
  ```

- [ ] **Step 4: Run test to verify it passes**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/typography_test.dart
  ```

  Expected: `00:0X +2: All tests passed!`

- [ ] **Step 5: Commit**

  ```bash
  git add mobile/assets/fonts/Manrope.ttf mobile/assets/fonts/OFL.txt mobile/pubspec.yaml mobile/test/ui/typography_test.dart
  git commit -m "feat(mobile): bundle Manrope variable font as the app typeface"
  ```

---

### Task 2: `lib/ui/tokens.dart` — AppTokens ThemeExtension

**Files:**
- Create: `mobile/lib/ui/tokens.dart`
- Test: `mobile/test/ui/tokens_test.dart`

**Interfaces:**
- Consumes: nothing.
- Produces (LOCKED contract — all workstreams use these exact names):
  - `enum AppMode { light, dark }`
  - `class AppTokens extends ThemeExtension<AppTokens>` with fields `pageBackground, pageGradient, surface, surfaceStrong, border, primary, accent, textPrimary, textSecondary, textMuted, success, warning, danger, info`
  - `static const AppTokens light` / `static const AppTokens dark`
  - `Color jobStatusColor(String status)`
  - `static AppTokens of(BuildContext context)`
  - `AppTokens copyWith({...})`, `AppTokens lerp(ThemeExtension<AppTokens>? other, double t)`

- [ ] **Step 1: Write the failing test**

  Create `mobile/test/ui/tokens_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/ui/tokens.dart';

  void main() {
    group('jobStatusColor', () {
      test('maps every job status to its semantic token (light)', () {
        const t = AppTokens.light;
        expect(t.jobStatusColor('posted'), t.info);
        expect(t.jobStatusColor('attached'), t.warning);
        expect(t.jobStatusColor('in_progress'), t.primary);
        expect(t.jobStatusColor('proof_uploaded'), t.accent);
        expect(t.jobStatusColor('completed'), t.success);
        expect(t.jobStatusColor('cancelled'), t.textMuted);
        expect(t.jobStatusColor('disputed'), t.danger);
        expect(t.jobStatusColor('expired'), t.textMuted);
        expect(t.jobStatusColor('unknown_future_status'), t.textMuted);
      });

      test('maps against the dark palette too', () {
        const t = AppTokens.dark;
        expect(t.jobStatusColor('in_progress'), t.primary);
        expect(t.jobStatusColor('proof_uploaded'), t.accent);
        expect(t.jobStatusColor('disputed'), t.danger);
      });
    });

    group('lerp', () {
      test('midpoint blends color fields channel-wise', () {
        final mid = AppTokens.light.lerp(AppTokens.dark, 0.5);
        expect(mid.primary,
            Color.lerp(AppTokens.light.primary, AppTokens.dark.primary, 0.5));
        expect(
            mid.pageBackground,
            Color.lerp(AppTokens.light.pageBackground,
                AppTokens.dark.pageBackground, 0.5));
        expect(
            mid.textPrimary,
            Color.lerp(
                AppTokens.light.textPrimary, AppTokens.dark.textPrimary, 0.5));
        expect(mid.border,
            Color.lerp(AppTokens.light.border, AppTokens.dark.border, 0.5));
        expect(mid.pageGradient,
            Gradient.lerp(null, AppTokens.dark.pageGradient, 0.5));
      });

      test('t=0 keeps start values; non-AppTokens other returns this', () {
        expect(AppTokens.light.lerp(AppTokens.dark, 0).primary,
            AppTokens.light.primary);
        expect(AppTokens.light.lerp(null, 0.5), same(AppTokens.light));
      });
    });

    test('copyWith overrides only the given fields', () {
      final t = AppTokens.light.copyWith(primary: const Color(0xFF123456));
      expect(t.primary, const Color(0xFF123456));
      expect(t.surface, AppTokens.light.surface);
      expect(t.accent, AppTokens.light.accent);
      expect(t.danger, AppTokens.light.danger);
    });

    test('modes carry the contract palette', () {
      expect(AppTokens.light.pageBackground, const Color(0xFFEEF2F6));
      expect(AppTokens.light.pageGradient, isNull);
      expect(AppTokens.light.primary, const Color(0xFF2D7FF9));
      expect(AppTokens.dark.pageBackground, const Color(0xFF0E0B24));
      expect(AppTokens.dark.pageGradient, isA<LinearGradient>());
      expect(AppTokens.dark.primary, const Color(0xFF7C5CFF));
      expect(AppTokens.dark.accent, const Color(0xFF4FD1FF));
      expect(AppMode.values, hasLength(2));
    });
  }
  ```

- [ ] **Step 2: Run test to verify it fails**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/tokens_test.dart
  ```

  Expected: compile failure — `Error when reading 'lib/ui/tokens.dart': No such file or directory` / `Compilation failed`.

- [ ] **Step 3: Write the implementation**

  Create `mobile/lib/ui/tokens.dart`:

  ```dart
  import 'package:flutter/material.dart';

  /// The two visual personalities of the app (spec §2.1).
  enum AppMode { light, dark }

  /// Semantic design tokens, exposed as a [ThemeExtension] so widgets read
  /// them via `AppTokens.of(context)` and theme switches lerp smoothly.
  ///
  /// Light = "soft glass" (iOS-style, near-white). Dark = "midnight aurora"
  /// (indigo gradient + neon glass). Never hard-code `Colors.*` in screens —
  /// always go through these tokens.
  @immutable
  class AppTokens extends ThemeExtension<AppTokens> {
    const AppTokens({
      required this.pageBackground,
      required this.pageGradient,
      required this.surface,
      required this.surfaceStrong,
      required this.border,
      required this.primary,
      required this.accent,
      required this.textPrimary,
      required this.textSecondary,
      required this.textMuted,
      required this.success,
      required this.warning,
      required this.danger,
      required this.info,
    });

    final Color pageBackground;

    /// Non-null only in dark mode: the midnight-aurora page gradient.
    final Gradient? pageGradient;

    /// Translucent card fill for scrolling lists (no BackdropFilter there —
    /// perf budget, spec §2.5).
    final Color surface;

    /// Stronger glass fill for static hero surfaces, banners, nav pill.
    final Color surfaceStrong;

    final Color border;
    final Color primary;
    final Color accent;
    final Color textPrimary;
    final Color textSecondary;
    final Color textMuted;
    final Color success;
    final Color warning;
    final Color danger;
    final Color info;

    static const AppTokens light = AppTokens(
      pageBackground: Color(0xFFEEF2F6),
      pageGradient: null,
      surface: Color(0xD9FFFFFF), // white @ 85%
      surfaceStrong: Color(0xEBFFFFFF), // white @ 92%
      border: Color(0xFFE3E8EF),
      primary: Color(0xFF2D7FF9),
      accent: Color(0xFF2D7FF9),
      textPrimary: Color(0xFF0F1720),
      textSecondary: Color(0xFF7A8698),
      textMuted: Color(0xFFA6B0C0),
      success: Color(0xFF12B76A),
      warning: Color(0xFFF59E0B),
      danger: Color(0xFFEF4444),
      info: Color(0xFF3B82F6),
    );

    static const AppTokens dark = AppTokens(
      pageBackground: Color(0xFF0E0B24),
      // ≈165° (CSS) sweep: #0E0B24 → #231655 at 55% → #0B0A1C.
      pageGradient: LinearGradient(
        begin: Alignment(-0.26, -1.0),
        end: Alignment(0.26, 1.0),
        stops: [0.0, 0.55, 1.0],
        colors: [Color(0xFF0E0B24), Color(0xFF231655), Color(0xFF0B0A1C)],
      ),
      surface: Color(0x12FFFFFF), // white @ 7%
      surfaceStrong: Color(0x1FFFFFFF), // white @ 12%
      border: Color(0x24FFFFFF), // white @ 14%
      primary: Color(0xFF7C5CFF),
      accent: Color(0xFF4FD1FF),
      textPrimary: Color(0xFFF4F2FF),
      textSecondary: Color(0xB8F4F2FF), // @ 72%
      textMuted: Color(0x73F4F2FF), // @ 45%
      success: Color(0xFF34D399),
      warning: Color(0xFFFBBF24),
      danger: Color(0xFFF87171),
      info: Color(0xFF60A5FA),
    );

    /// One shared status→color map for job statuses. Replaces the divergent
    /// maps in job_card.dart / job_detail_screen.dart.
    Color jobStatusColor(String status) {
      switch (status) {
        case 'posted':
          return info;
        case 'attached':
          return warning;
        case 'in_progress':
          return primary;
        case 'proof_uploaded':
          return accent;
        case 'completed':
          return success;
        case 'cancelled':
          return textMuted;
        case 'disputed':
          return danger;
        case 'expired':
          return textMuted;
        default:
          return textMuted;
      }
    }

    static AppTokens of(BuildContext context) =>
        Theme.of(context).extension<AppTokens>()!;

    @override
    AppTokens copyWith({
      Color? pageBackground,
      Gradient? pageGradient,
      Color? surface,
      Color? surfaceStrong,
      Color? border,
      Color? primary,
      Color? accent,
      Color? textPrimary,
      Color? textSecondary,
      Color? textMuted,
      Color? success,
      Color? warning,
      Color? danger,
      Color? info,
    }) {
      return AppTokens(
        pageBackground: pageBackground ?? this.pageBackground,
        pageGradient: pageGradient ?? this.pageGradient,
        surface: surface ?? this.surface,
        surfaceStrong: surfaceStrong ?? this.surfaceStrong,
        border: border ?? this.border,
        primary: primary ?? this.primary,
        accent: accent ?? this.accent,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        textMuted: textMuted ?? this.textMuted,
        success: success ?? this.success,
        warning: warning ?? this.warning,
        danger: danger ?? this.danger,
        info: info ?? this.info,
      );
    }

    @override
    AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
      if (other is! AppTokens) return this;
      return AppTokens(
        pageBackground: Color.lerp(pageBackground, other.pageBackground, t)!,
        pageGradient: Gradient.lerp(pageGradient, other.pageGradient, t),
        surface: Color.lerp(surface, other.surface, t)!,
        surfaceStrong: Color.lerp(surfaceStrong, other.surfaceStrong, t)!,
        border: Color.lerp(border, other.border, t)!,
        primary: Color.lerp(primary, other.primary, t)!,
        accent: Color.lerp(accent, other.accent, t)!,
        textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
        textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
        textMuted: Color.lerp(textMuted, other.textMuted, t)!,
        success: Color.lerp(success, other.success, t)!,
        warning: Color.lerp(warning, other.warning, t)!,
        danger: Color.lerp(danger, other.danger, t)!,
        info: Color.lerp(info, other.info, t)!,
      );
    }
  }
  ```

- [ ] **Step 4: Run test to verify it passes**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/tokens_test.dart
  ```

  Expected: `All tests passed!` (7 tests).

- [ ] **Step 5: Commit**

  ```bash
  git add mobile/lib/ui/tokens.dart mobile/test/ui/tokens_test.dart
  git commit -m "feat(mobile): AppTokens ThemeExtension with light/dark palettes and job-status color map"
  ```

---

### Task 3: `lib/ui/app_theme.dart` + wire into `main.dart`

**Files:**
- Create: `mobile/lib/ui/app_theme.dart`
- Modify: `mobile/lib/main.dart` (imports at line 15; `TerraJobsApp` class, lines 36–89 — the `_theme()` method at lines 39–64 is deleted)
- Test: `mobile/test/ui/app_theme_test.dart`

**Interfaces:**
- Consumes: `AppTokens` (Task 2), `'Manrope'` font family (Task 1).
- Produces:
  - `class AppTheme { static ThemeData light(); static ThemeData dark(); }`
  - `static TextStyle AppTheme.text({required double size, required int weight, required Color color, double? height})` — the one helper later tasks use for ad-hoc Manrope styles.
  - Both `ThemeData`s carry `extensions: [AppTokens.light|dark]`, so `AppTokens.of(context)` works everywhere below MaterialApp.

- [ ] **Step 1: Write the failing test**

  Create `mobile/test/ui/app_theme_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/tokens.dart';

  void main() {
    testWidgets('AppTokens.of resolves from the light theme', (tester) async {
      late AppTokens tokens;
      late Brightness brightness;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Builder(builder: (context) {
          tokens = AppTokens.of(context);
          brightness = Theme.of(context).brightness;
          return const SizedBox.shrink();
        }),
      ));
      expect(tokens.primary, const Color(0xFF2D7FF9));
      expect(tokens.pageGradient, isNull);
      expect(brightness, Brightness.light);
    });

    testWidgets('AppTokens.of resolves from the dark theme', (tester) async {
      late AppTokens tokens;
      late Brightness brightness;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: Builder(builder: (context) {
          tokens = AppTokens.of(context);
          brightness = Theme.of(context).brightness;
          return const SizedBox.shrink();
        }),
      ));
      expect(tokens.primary, const Color(0xFF7C5CFF));
      expect(tokens.pageGradient, isNotNull);
      expect(brightness, Brightness.dark);
    });

    test('brightness differs between the two themes', () {
      expect(AppTheme.light().brightness, Brightness.light);
      expect(AppTheme.dark().brightness, Brightness.dark);
    });

    test('text theme is Manrope with a variable wght axis', () {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final body = theme.textTheme.bodyMedium!;
        expect(body.fontFamily, 'Manrope');
        expect(body.fontVariations, isNotEmpty);
        expect(body.fontVariations!.single.axis, 'wght');
        expect(theme.textTheme.titleLarge!.fontFamily, 'Manrope');
      }
    });

    test('page transitions are Cupertino on Android and iOS', () {
      final builders = AppTheme.light().pageTransitionsTheme.builders;
      expect(builders[TargetPlatform.android],
          isA<CupertinoPageTransitionsBuilder>());
      expect(
          builders[TargetPlatform.iOS], isA<CupertinoPageTransitionsBuilder>());
    });

    test('scaffold background comes from tokens', () {
      expect(AppTheme.light().scaffoldBackgroundColor,
          AppTokens.light.pageBackground);
      expect(AppTheme.dark().scaffoldBackgroundColor,
          AppTokens.dark.pageBackground);
    });
  }
  ```

- [ ] **Step 2: Run test to verify it fails**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/app_theme_test.dart
  ```

  Expected: compile failure — `Error when reading 'lib/ui/app_theme.dart': No such file or directory`.

- [ ] **Step 3: Write the implementation**

  Create `mobile/lib/ui/app_theme.dart`:

  ```dart
  import 'package:flutter/material.dart';

  import 'tokens.dart';

  /// Builds the light / dark [ThemeData] from [AppTokens].
  ///
  /// Every component theme here derives from tokens — no raw colors.
  class AppTheme {
    AppTheme._();

    static ThemeData light() => _build(AppTokens.light, Brightness.light);
    static ThemeData dark() => _build(AppTokens.dark, Brightness.dark);

    /// Manrope style helper. Weight is applied through BOTH [FontWeight]
    /// (fallback for engines ignoring axes) and the `wght` [FontVariation]
    /// (the variable-font axis that actually renders). Weight must be a
    /// multiple of 100 within Manrope's 200–800 range.
    static TextStyle text({
      required double size,
      required int weight,
      required Color color,
      double? height,
    }) {
      return TextStyle(
        fontFamily: 'Manrope',
        fontSize: size,
        fontWeight: FontWeight.values[(weight ~/ 100) - 1],
        fontVariations: [FontVariation('wght', weight.toDouble())],
        color: color,
        height: height,
      );
    }

    static ThemeData _build(AppTokens t, Brightness brightness) {
      final scheme = ColorScheme.fromSeed(
        seedColor: t.primary,
        brightness: brightness,
      ).copyWith(
        primary: t.primary,
        secondary: t.accent,
        error: t.danger,
        onSurface: t.textPrimary,
        outline: t.border,
      );

      final textTheme = TextTheme(
        displayLarge: text(size: 40, weight: 800, color: t.textPrimary, height: 1.1),
        displayMedium: text(size: 34, weight: 800, color: t.textPrimary, height: 1.1),
        displaySmall: text(size: 28, weight: 800, color: t.textPrimary, height: 1.15),
        headlineLarge: text(size: 26, weight: 800, color: t.textPrimary, height: 1.2),
        headlineMedium: text(size: 22, weight: 700, color: t.textPrimary, height: 1.2),
        headlineSmall: text(size: 20, weight: 700, color: t.textPrimary, height: 1.25),
        titleLarge: text(size: 18, weight: 700, color: t.textPrimary, height: 1.3),
        titleMedium: text(size: 16, weight: 600, color: t.textPrimary, height: 1.3),
        titleSmall: text(size: 14, weight: 600, color: t.textPrimary, height: 1.3),
        bodyLarge: text(size: 16, weight: 500, color: t.textPrimary, height: 1.45),
        bodyMedium: text(size: 14, weight: 500, color: t.textPrimary, height: 1.45),
        bodySmall: text(size: 12, weight: 500, color: t.textSecondary, height: 1.4),
        labelLarge: text(size: 15, weight: 700, color: t.textPrimary),
        labelMedium: text(size: 13, weight: 600, color: t.textSecondary),
        labelSmall: text(size: 11, weight: 600, color: t.textMuted),
      );

      OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
          OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: color, width: width),
          );

      return ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: scheme,
        extensions: [t],
        fontFamily: 'Manrope',
        textTheme: textTheme,
        scaffoldBackgroundColor: t.pageBackground,
        dividerColor: t.border,
        // iOS-style push everywhere; existing Navigator.push call sites keep
        // working (spec §2.4).
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        }),
        appBarTheme: AppBarTheme(
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: Colors.transparent,
          foregroundColor: t.textPrimary,
          titleTextStyle: text(size: 18, weight: 700, color: t.textPrimary),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            backgroundColor: t.primary,
            foregroundColor: Colors.white,
            textStyle: text(size: 15, weight: 700, color: Colors.white),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationThemeData(
          filled: true,
          fillColor: t.surface,
          hintStyle: text(size: 14, weight: 500, color: t.textMuted),
          labelStyle: text(size: 14, weight: 500, color: t.textSecondary),
          border: inputBorder(t.border),
          enabledBorder: inputBorder(t.border),
          focusedBorder: inputBorder(t.primary, 1.5),
          errorBorder: inputBorder(t.danger),
          focusedErrorBorder: inputBorder(t.danger, 1.5),
        ),
        cardTheme: CardThemeData(
          color: t.surface,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: t.border),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: t.surfaceStrong,
          elevation: 0,
          indicatorColor: t.primary.withValues(alpha: 0.14),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? t.primary
                  : t.textSecondary,
            ),
          ),
          labelTextStyle: WidgetStatePropertyAll(
            text(size: 12, weight: 600, color: t.textSecondary),
          ),
        ),
        progressIndicatorTheme: ProgressIndicatorThemeData(color: t.primary),
      );
    }
  }
  ```

- [ ] **Step 4: Run test to verify it passes**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/app_theme_test.dart
  ```

  Expected: `All tests passed!` (6 tests).

- [ ] **Step 5: Wire into `main.dart`**

  In `mobile/lib/main.dart`, add the import after line 15 (`import 'screens/login_screen.dart';`):

  ```dart
  import 'screens/login_screen.dart';
  import 'ui/app_theme.dart';
  ```

  Then replace the entire `TerraJobsApp` class (lines 36–89, including the whole `_theme()` method) with:

  ```dart
  class TerraJobsApp extends StatelessWidget {
    const TerraJobsApp({super.key});

    @override
    Widget build(BuildContext context) {
      final themeMode = context.watch<ThemeProvider>().mode;
      return MaterialApp(
        title: 'TerraJobs',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: scaffoldMessengerKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        home: const _Root(),
        // Lets the live-notification banner deep-link into a job from anywhere.
        onGenerateRoute: (settings) {
          if (settings.name == '/job' && settings.arguments is int) {
            return MaterialPageRoute(
              builder: (_) => JobDetailScreen(jobId: settings.arguments as int),
            );
          }
          return null;
        },
      );
    }
  }
  ```

  (ThemeProvider mode switching is untouched — only the theme source changed.)

- [ ] **Step 6: Verify analyze + full test suite**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter analyze && flutter test
  ```

  Expected: `No issues found!` then `All tests passed!`

- [ ] **Step 7: Commit**

  ```bash
  git add mobile/lib/ui/app_theme.dart mobile/lib/main.dart mobile/test/ui/app_theme_test.dart
  git commit -m "feat(mobile): AppTheme light/dark built from tokens, wired into MaterialApp"
  ```

---

### Task 4: GlassCard + AppMotion + AppButton

**Files:**
- Create: `mobile/lib/ui/motion.dart`
- Create: `mobile/lib/ui/components/glass_card.dart`
- Create: `mobile/lib/ui/components/app_button.dart`
- Test: `mobile/test/ui/components/glass_card_test.dart`
- Test: `mobile/test/ui/components/app_button_test.dart`

**Interfaces:**
- Consumes: `AppTokens.of(context)` (Task 2), `AppTheme` (Task 3, in tests).
- Produces (LOCKED for AppMotion):
  - `class AppMotion { static const fast = Duration(milliseconds: 150); static const base = Duration(milliseconds: 250); static const slow = Duration(milliseconds: 400); static const curve = Curves.easeOutCubic; }`
  - `GlassCard({required Widget child, EdgeInsetsGeometry padding = const EdgeInsets.all(16), bool blur = false, VoidCallback? onTap})`
  - `AppButton.primary({required String label, VoidCallback? onPressed, bool loading = false, IconData? icon})` and `AppButton.secondary(...)` (same params)

- [ ] **Step 1: Create `mobile/lib/ui/motion.dart`** (contract-fixed, trivial — no dedicated test; exercised by AppButton tests)

  ```dart
  import 'package:flutter/material.dart';

  /// Shared motion constants (spec §2.4). Animate only transform/opacity.
  class AppMotion {
    AppMotion._();

    static const fast = Duration(milliseconds: 150);
    static const base = Duration(milliseconds: 250);
    static const slow = Duration(milliseconds: 400);
    static const curve = Curves.easeOutCubic;
  }
  ```

- [ ] **Step 2: Write the failing GlassCard test**

  Create `mobile/test/ui/components/glass_card_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/components/glass_card.dart';

  void main() {
    Future<void> pump(WidgetTester tester, Widget child,
        {ThemeData? theme}) async {
      await tester.pumpWidget(MaterialApp(
        theme: theme ?? AppTheme.light(),
        home: Scaffold(body: Center(child: child)),
      ));
    }

    testWidgets('renders child on a translucent fill without blur by default',
        (tester) async {
      await pump(tester, const GlassCard(child: Text('Salom')));
      expect(find.text('Salom'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets('blur: true adds a BackdropFilter', (tester) async {
      await pump(tester, const GlassCard(blur: true, child: Text('Hero')));
      expect(find.descendant(
        of: find.byType(GlassCard),
        matching: find.byType(BackdropFilter),
      ), findsOneWidget);
    });

    testWidgets('onTap fires', (tester) async {
      var taps = 0;
      await pump(
          tester, GlassCard(onTap: () => taps++, child: const Text('Bos')));
      await tester.tap(find.text('Bos'));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('renders in dark mode', (tester) async {
      await pump(tester, const GlassCard(child: Text('Tungi')),
          theme: AppTheme.dark());
      expect(find.text('Tungi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  ```

- [ ] **Step 3: Run test to verify it fails**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/glass_card_test.dart
  ```

  Expected: compile failure — `Error when reading 'lib/ui/components/glass_card.dart': No such file or directory`.

- [ ] **Step 4: Write GlassCard**

  Create `mobile/lib/ui/components/glass_card.dart`:

  ```dart
  import 'package:flutter/material.dart';

  import '../tokens.dart';

  /// Frosted-glass card.
  ///
  /// [blur] adds a real [BackdropFilter] and is allowed ONLY on static hero
  /// surfaces (nav pill, app bar, balance card, banners). Scrolling list items
  /// must keep the default translucent fill — perf budget, spec §2.5.
  class GlassCard extends StatelessWidget {
    const GlassCard({
      super.key,
      required this.child,
      this.padding = const EdgeInsets.all(16),
      this.blur = false,
      this.onTap,
    });

    final Widget child;
    final EdgeInsetsGeometry padding;
    final bool blur;
    final VoidCallback? onTap;

    static const BorderRadius _radius = BorderRadius.all(Radius.circular(16));

    @override
    Widget build(BuildContext context) {
      final t = AppTokens.of(context);

      Widget card = Container(
        padding: padding,
        decoration: BoxDecoration(
          color: blur ? t.surfaceStrong : t.surface,
          borderRadius: _radius,
          border: Border.all(color: t.border),
        ),
        child: child,
      );

      if (blur) {
        card = ClipRRect(
          borderRadius: _radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: card,
          ),
        );
      }

      if (onTap != null) {
        card = Material(
          color: Colors.transparent,
          child: InkWell(borderRadius: _radius, onTap: onTap, child: card),
        );
      }
      return card;
    }
  }
  ```

- [ ] **Step 5: Run GlassCard test to verify it passes**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/glass_card_test.dart
  ```

  Expected: `All tests passed!` (4 tests).

- [ ] **Step 6: Write the failing AppButton test**

  Create `mobile/test/ui/components/app_button_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/components/app_button.dart';

  void main() {
    testWidgets('primary button fires onPressed', (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppButton.primary(label: 'Davom etish', onPressed: () => taps++),
        ),
      ));
      await tester.tap(find.text('Davom etish'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(taps, 1);
    });

    testWidgets('loading replaces the label with a 20x20 loader and blocks taps',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppButton.primary(
            label: 'Yuborish',
            loading: true,
            onPressed: () => taps++,
          ),
        ),
      ));
      expect(find.text('Yuborish'), findsNothing);
      final loader = find.byType(CircularProgressIndicator);
      expect(loader, findsOneWidget);
      final box = tester.widget<SizedBox>(
        find.ancestor(of: loader, matching: find.byType(SizedBox)).first,
      );
      expect(box.width, 20);
      expect(box.height, 20);
      await tester.tap(find.byType(AppButton), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 200));
      expect(taps, 0);
    });

    testWidgets('null onPressed disables the button', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: AppButton.primary(label: 'Kutish')),
      ));
      await tester.tap(find.text('Kutish'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    });

    testWidgets('secondary variant renders in dark mode', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: AppButton.secondary(label: 'Bekor qilish', icon: Icons.close),
        ),
      ));
      expect(find.text('Bekor qilish'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  ```

- [ ] **Step 7: Run test to verify it fails**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/app_button_test.dart
  ```

  Expected: compile failure — `Error when reading 'lib/ui/components/app_button.dart': No such file or directory`.

- [ ] **Step 8: Write AppButton**

  Create `mobile/lib/ui/components/app_button.dart`:

  ```dart
  import 'package:flutter/material.dart';

  import '../motion.dart';
  import '../tokens.dart';

  enum _AppButtonVariant { primary, secondary }

  /// Primary / secondary action button with a pressed-scale micro-animation
  /// (0.97 via AnimatedScale) and a built-in 20x20 loader that replaces the
  /// label while [loading] is true (taps are ignored during loading).
  class AppButton extends StatefulWidget {
    const AppButton.primary({
      super.key,
      required this.label,
      this.onPressed,
      this.loading = false,
      this.icon,
    }) : _variant = _AppButtonVariant.primary;

    const AppButton.secondary({
      super.key,
      required this.label,
      this.onPressed,
      this.loading = false,
      this.icon,
    }) : _variant = _AppButtonVariant.secondary;

    final String label;
    final VoidCallback? onPressed;
    final bool loading;
    final IconData? icon;
    final _AppButtonVariant _variant;

    @override
    State<AppButton> createState() => _AppButtonState();
  }

  class _AppButtonState extends State<AppButton> {
    bool _pressed = false;

    @override
    Widget build(BuildContext context) {
      final t = AppTokens.of(context);
      final isPrimary = widget._variant == _AppButtonVariant.primary;
      final enabled = widget.onPressed != null && !widget.loading;
      final fg = isPrimary ? Colors.white : t.primary;

      return AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: AppMotion.fast,
        curve: AppMotion.curve,
        child: GestureDetector(
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: () => setState(() => _pressed = false),
          onTap: enabled ? widget.onPressed : null,
          child: AnimatedOpacity(
            opacity: enabled || widget.loading ? 1.0 : 0.55,
            duration: AppMotion.fast,
            child: Container(
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isPrimary ? t.primary : t.surface,
                border: isPrimary ? null : Border.all(color: t.border),
                borderRadius: const BorderRadius.all(Radius.circular(14)),
              ),
              child: widget.loading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(fg),
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.icon != null) ...[
                          Icon(widget.icon, size: 18, color: fg),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          widget.label,
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            fontVariations: const [FontVariation('wght', 700)],
                            color: fg,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      );
    }
  }
  ```

- [ ] **Step 9: Run test to verify it passes**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/app_button_test.dart && flutter analyze
  ```

  Expected: `All tests passed!` (4 tests), then `No issues found!`

- [ ] **Step 10: Commit**

  ```bash
  git add mobile/lib/ui/motion.dart mobile/lib/ui/components/glass_card.dart mobile/lib/ui/components/app_button.dart mobile/test/ui/components/glass_card_test.dart mobile/test/ui/components/app_button_test.dart
  git commit -m "feat(mobile): GlassCard, AppMotion and AppButton design-system components"
  ```

---

### Task 5: AppTextField + UzPhoneInputFormatter

**Files:**
- Create: `mobile/lib/ui/components/app_text_field.dart`
- Test: `mobile/test/ui/components/app_text_field_test.dart`

**Interfaces:**
- Consumes: `AppTokens.of(context)` (Task 2), input theme from `AppTheme` (Task 3).
- Produces:
  - `AppTextField({TextEditingController? controller, required String label, String? hint, String? Function(String?)? validator, TextInputType? keyboardType, bool obscure = false, Widget? prefix, List<TextInputFormatter>? inputFormatters})`
  - `class UzPhoneInputFormatter extends TextInputFormatter` — formats digit input to `+998 90 123 45 67`.

- [ ] **Step 1: Write the failing test**

  Create `mobile/test/ui/components/app_text_field_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/components/app_text_field.dart';

  TextEditingValue fmt(String oldText, String newText) {
    return UzPhoneInputFormatter().formatEditUpdate(
      TextEditingValue(text: oldText),
      TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
      ),
    );
  }

  void main() {
    group('UzPhoneInputFormatter', () {
      test('typing digits builds the mask incrementally', () {
        expect(fmt('', '9').text, '+998 9');
        expect(fmt('+998 9', '+998 90').text, '+998 90');
        expect(fmt('+998 90', '+998 901').text, '+998 90 1');
        expect(fmt('+998 90 123 45 6', '+998 90 123 45 67').text,
            '+998 90 123 45 67');
      });

      test('cursor lands at the end after formatting', () {
        final v = fmt('', '9');
        expect(v.selection.baseOffset, v.text.length);
      });

      test('deleting walks back through the mask', () {
        expect(fmt('+998 90 123 45 67', '+998 90 123 45 6').text,
            '+998 90 123 45 6');
        expect(fmt('+998 90', '+998 9').text, '+998 9');
        // Deleting the last subscriber digit clears the field entirely.
        expect(fmt('+998 9', '+998 ').text, '');
      });

      test('pasting a full number normalises it', () {
        expect(fmt('', '+998901234567').text, '+998 90 123 45 67');
        expect(fmt('', '998901234567').text, '+998 90 123 45 67');
        expect(fmt('', '90 123-45-67').text, '+998 90 123 45 67');
        // Overflow input is clipped to 9 subscriber digits.
        expect(fmt('', '99890123456789').text, '+998 90 123 45 67');
      });
    });

    group('AppTextField', () {
      testWidgets('renders label and forwards input to the controller',
          (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: AppTextField(controller: controller, label: 'Ism'),
          ),
        ));
        expect(find.text('Ism'), findsOneWidget);
        await tester.enterText(find.byType(TextFormField), 'Jamshid');
        expect(controller.text, 'Jamshid');
      });

      testWidgets('obscure shows a working visibility toggle', (tester) async {
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(
            body: AppTextField(label: 'Parol', obscure: true),
          ),
        ));
        EditableText editable() =>
            tester.widget<EditableText>(find.byType(EditableText));
        expect(editable().obscureText, isTrue);
        await tester.tap(find.byType(IconButton));
        await tester.pump();
        expect(editable().obscureText, isFalse);
        await tester.tap(find.byType(IconButton));
        await tester.pump();
        expect(editable().obscureText, isTrue);
      });
    });
  }
  ```

- [ ] **Step 2: Run test to verify it fails**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/app_text_field_test.dart
  ```

  Expected: compile failure — `Error when reading 'lib/ui/components/app_text_field.dart': No such file or directory`.

- [ ] **Step 3: Write the implementation**

  Create `mobile/lib/ui/components/app_text_field.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter/services.dart';

  import '../tokens.dart';

  /// Themed text field. All user-visible strings ([label], [hint], validator
  /// messages) are passed in by the caller — no hard-coded copy here.
  class AppTextField extends StatefulWidget {
    const AppTextField({
      super.key,
      this.controller,
      required this.label,
      this.hint,
      this.validator,
      this.keyboardType,
      this.obscure = false,
      this.prefix,
      this.inputFormatters,
    });

    final TextEditingController? controller;
    final String label;
    final String? hint;
    final String? Function(String?)? validator;
    final TextInputType? keyboardType;
    final bool obscure;
    final Widget? prefix;
    final List<TextInputFormatter>? inputFormatters;

    @override
    State<AppTextField> createState() => _AppTextFieldState();
  }

  class _AppTextFieldState extends State<AppTextField> {
    late bool _obscured = widget.obscure;

    @override
    Widget build(BuildContext context) {
      final t = AppTokens.of(context);
      return TextFormField(
        controller: widget.controller,
        validator: widget.validator,
        keyboardType: widget.keyboardType,
        obscureText: _obscured,
        inputFormatters: widget.inputFormatters,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          prefixIcon: widget.prefix,
          suffixIcon: widget.obscure
              ? IconButton(
                  icon: Icon(
                    _obscured
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: t.textSecondary,
                  ),
                  onPressed: () => setState(() => _obscured = !_obscured),
                )
              : null,
        ),
      );
    }
  }

  /// Formats raw digit input into an Uzbek phone mask: `+998 90 123 45 67`.
  ///
  /// The rendered `+998 ` prefix is treated as chrome, not data. A pasted
  /// number may carry the country code (stripped when the digit count
  /// overflows 9). Known limitation: the cursor always snaps to the end
  /// (mid-string edits reformat right-aligned).
  class UzPhoneInputFormatter extends TextInputFormatter {
    static const _groups = [2, 3, 2, 2];

    @override
    TextEditingValue formatEditUpdate(
        TextEditingValue oldValue, TextEditingValue newValue) {
      var text = newValue.text;
      // Drop the rendered prefix so its digits are never mistaken for input.
      if (text.startsWith('+998')) text = text.substring(4);

      var digits = text.replaceAll(RegExp(r'\D'), '');
      // Pasted full numbers carry the country code; typed input can never
      // legitimately exceed 9 subscriber digits, so strip 998 on overflow.
      if (digits.length > 9 && digits.startsWith('998')) {
        digits = digits.substring(3);
      }
      if (digits.length > 9) digits = digits.substring(0, 9);
      if (digits.isEmpty) return const TextEditingValue(text: '');

      final buf = StringBuffer('+998');
      var i = 0;
      for (final g in _groups) {
        if (i >= digits.length) break;
        final end = (i + g < digits.length) ? i + g : digits.length;
        buf.write(' ');
        buf.write(digits.substring(i, end));
        i = end;
      }
      final formatted = buf.toString();
      return TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }
  ```

- [ ] **Step 4: Run test to verify it passes**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/app_text_field_test.dart && flutter analyze
  ```

  Expected: `All tests passed!` (6 tests), then `No issues found!`

- [ ] **Step 5: Commit**

  ```bash
  git add mobile/lib/ui/components/app_text_field.dart mobile/test/ui/components/app_text_field_test.dart
  git commit -m "feat(mobile): AppTextField with visibility toggle and +998 phone mask formatter"
  ```

---

### Task 6: Skeleton loaders + BrandedLoader

**Files:**
- Create: `mobile/lib/ui/components/skeleton.dart`
- Create: `mobile/lib/ui/components/branded_loader.dart`
- Test: `mobile/test/ui/components/skeleton_test.dart`
- Test: `mobile/test/ui/components/branded_loader_test.dart`

**Interfaces:**
- Consumes: `AppTokens.of(context)` (Task 2).
- Produces:
  - `Skeleton.box({double? width, double height = 64, double radius = 12})` / `Skeleton.line({double? width, double height = 12, double radius = 6})`
  - `SkeletonList({int itemCount = 6, double itemHeight = 84})`
  - `ShimmerSweep({required Widget child})` (the in-house shimmer engine — no shimmer package)
  - `BrandedLoader({double size = 56})`

- [ ] **Step 1: Write the failing skeleton test**

  Create `mobile/test/ui/components/skeleton_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/components/skeleton.dart';

  void main() {
    testWidgets('SkeletonList renders itemCount shimmering boxes',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: SkeletonList(itemCount: 4, itemHeight: 72)),
      ));
      expect(find.byType(Skeleton), findsNWidgets(4));
      // Animation ticks without settling (repeating controller): pump frames
      // manually — pumpAndSettle would never return.
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Skeleton.line renders standalone in dark mode',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: Skeleton.line(width: 120)),
      ));
      expect(find.byType(Skeleton), findsOneWidget);
      expect(find.byType(ShimmerSweep), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });
  }
  ```

- [ ] **Step 2: Run test to verify it fails**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/skeleton_test.dart
  ```

  Expected: compile failure — `Error when reading 'lib/ui/components/skeleton.dart': No such file or directory`.

- [ ] **Step 3: Write skeleton.dart**

  Create `mobile/lib/ui/components/skeleton.dart`:

  ```dart
  import 'package:flutter/material.dart';

  import '../tokens.dart';

  /// Placeholder shape with an in-house shimmer sweep (no shimmer package).
  class Skeleton extends StatelessWidget {
    const Skeleton.box({super.key, this.width, this.height = 64, this.radius = 12});

    const Skeleton.line({super.key, this.width, this.height = 12, this.radius = 6});

    final double? width;
    final double height;
    final double radius;

    @override
    Widget build(BuildContext context) {
      final t = AppTokens.of(context);
      return ShimmerSweep(
        child: Container(
          width: width ?? double.infinity,
          height: height,
          decoration: BoxDecoration(
            color: t.textMuted.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      );
    }
  }

  /// A non-scrollable column of skeleton boxes sized like a list.
  class SkeletonList extends StatelessWidget {
    const SkeletonList({super.key, this.itemCount = 6, this.itemHeight = 84});

    final int itemCount;
    final double itemHeight;

    @override
    Widget build(BuildContext context) {
      return ListView.separated(
        padding: const EdgeInsets.all(16),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => Skeleton.box(height: itemHeight, radius: 16),
      );
    }
  }

  /// Sweeps a soft highlight across [child] on a repeating 1.2s loop.
  /// Built with AnimationController + ShaderMask (transform-only animation,
  /// spec §2.4/§2.5).
  class ShimmerSweep extends StatefulWidget {
    const ShimmerSweep({super.key, required this.child});

    final Widget child;

    @override
    State<ShimmerSweep> createState() => _ShimmerSweepState();
  }

  class _ShimmerSweepState extends State<ShimmerSweep>
      with SingleTickerProviderStateMixin {
    late final AnimationController _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    @override
    void dispose() {
      _controller.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      final t = AppTokens.of(context);
      final highlight = t.textMuted.withValues(alpha: 0.10);
      return AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              // Slide the highlight band from off-left to off-right.
              final dx = bounds.width * (_controller.value * 4 - 2);
              return LinearGradient(
                colors: [Colors.transparent, highlight, Colors.transparent],
                stops: const [0.35, 0.5, 0.65],
                transform: _SlideGradientTransform(dx),
              ).createShader(bounds);
            },
            child: child,
          );
        },
        child: widget.child,
      );
    }
  }

  class _SlideGradientTransform extends GradientTransform {
    const _SlideGradientTransform(this.dx);

    final double dx;

    @override
    Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
        Matrix4.translationValues(dx, 0, 0);
  }
  ```

- [ ] **Step 4: Run skeleton test to verify it passes**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/skeleton_test.dart
  ```

  Expected: `All tests passed!` (2 tests).

- [ ] **Step 5: Write the failing BrandedLoader test**

  Create `mobile/test/ui/components/branded_loader_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/components/branded_loader.dart';

  void main() {
    testWidgets('BrandedLoader pulses (scale changes between frames)',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: Center(child: BrandedLoader())),
      ));
      final transformFinder = find.descendant(
        of: find.byType(BrandedLoader),
        matching: find.byType(Transform),
      );
      double scaleNow() =>
          tester.widget<Transform>(transformFinder).transform.storage[0];

      final s1 = scaleNow();
      // pumpAndSettle-free: the controller repeats forever, so tick manually.
      await tester.pump(const Duration(milliseconds: 300));
      final s2 = scaleNow();
      expect(s1, isNot(equals(s2)));
      expect(find.byType(CustomPaint), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders in dark mode at a custom size', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: Center(child: BrandedLoader(size: 80))),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    });
  }
  ```

- [ ] **Step 6: Run test to verify it fails**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/branded_loader_test.dart
  ```

  Expected: compile failure — `Error when reading 'lib/ui/components/branded_loader.dart': No such file or directory`.

- [ ] **Step 7: Write branded_loader.dart**

  Create `mobile/lib/ui/components/branded_loader.dart`:

  ```dart
  import 'package:flutter/material.dart';

  import '../tokens.dart';

  /// Branded pulse loader: the TerraJobs logo mark (rounded square + stylized
  /// H strokes) looping a gentle scale/opacity pulse. Transform/opacity only.
  class BrandedLoader extends StatefulWidget {
    const BrandedLoader({super.key, this.size = 56});

    final double size;

    @override
    State<BrandedLoader> createState() => _BrandedLoaderState();
  }

  class _BrandedLoaderState extends State<BrandedLoader>
      with SingleTickerProviderStateMixin {
    late final AnimationController _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);

    @override
    void dispose() {
      _controller.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      final t = AppTokens.of(context);
      return AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final v = Curves.easeInOut.transform(_controller.value);
          return Transform.scale(
            scale: 0.88 + 0.12 * v,
            child: Opacity(opacity: 0.55 + 0.45 * v, child: child),
          );
        },
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _LogoMarkPainter(base: t.primary, stroke: t.accent),
        ),
      );
    }
  }

  class _LogoMarkPainter extends CustomPainter {
    const _LogoMarkPainter({required this.base, required this.stroke});

    final Color base;
    final Color stroke;

    @override
    void paint(Canvas canvas, Size size) {
      final s = size.shortestSide;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset.zero & Size(s, s),
          Radius.circular(s * 0.24),
        ),
        Paint()..color = base,
      );

      final p = Paint()
        ..color = stroke
        ..strokeWidth = s * 0.14
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      final left = s * 0.32;
      final right = s * 0.68;
      canvas.drawLine(Offset(left, s * 0.28), Offset(left, s * 0.72), p);
      canvas.drawLine(Offset(right, s * 0.28), Offset(right, s * 0.72), p);
      canvas.drawLine(Offset(left, s * 0.5), Offset(right, s * 0.5), p);
    }

    @override
    bool shouldRepaint(_LogoMarkPainter oldDelegate) =>
        oldDelegate.base != base || oldDelegate.stroke != stroke;
  }
  ```

- [ ] **Step 8: Run test to verify it passes**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/branded_loader_test.dart && flutter analyze
  ```

  Expected: `All tests passed!` (2 tests), then `No issues found!`

- [ ] **Step 9: Commit**

  ```bash
  git add mobile/lib/ui/components/skeleton.dart mobile/lib/ui/components/branded_loader.dart mobile/test/ui/components/skeleton_test.dart mobile/test/ui/components/branded_loader_test.dart
  git commit -m "feat(mobile): in-house shimmer skeletons and branded pulse loader"
  ```

---

### Task 7: AppBanners overlay service + NotificationsProvider migration

**Files:**
- Create: `mobile/lib/ui/components/app_banner.dart`
- Modify: `mobile/lib/providers/notifications_provider.dart` (imports lines 1–9; `_showBanner`, lines 68–100)
- Test: `mobile/test/ui/components/app_banner_test.dart`

**Interfaces:**
- Consumes: global `navigatorKey` from `lib/core/app_keys.dart` (existing), `AppTokens` (Task 2), `AppMotion` (Task 4), `RealtimeEvent` from `lib/core/realtime.dart` (existing: `e.title`, `e.body`, `e.jobId`, `e.raw['notification']`).
- Produces:
  - `AppBanners.show({required String title, String? body, String? actionLabel, VoidCallback? onAction, String? id})` — context-free (uses `navigatorKey.currentState!.overlay`), top-drop glass banner, slide+fade in, 4s auto-dismiss, swipe-up dismiss, dedup by `id`, queue depth 1 (newest replaces).
  - `AppBanners.resetForTest()` (`@visibleForTesting`).
- Behavior preserved from the old SnackBar path: the "View" action deep-links via `navigatorKey ... pushNamed('/job', arguments: jobId)`. Behavior removed: `messenger.clearSnackBars()` (no longer clears unrelated snackbars).

- [ ] **Step 1: Write the failing test**

  Create `mobile/test/ui/components/app_banner_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/core/app_keys.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/components/app_banner.dart';

  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigatorKey,
      theme: AppTheme.light(),
      home: const Scaffold(body: SizedBox.shrink()),
    ));
  }

  void main() {
    setUp(AppBanners.resetForTest);

    testWidgets('shows a banner and auto-dismisses after 4 seconds',
        (tester) async {
      await pumpHost(tester);
      AppBanners.show(title: 'Yangi taklif', body: 'Sizga ish taklif qilindi');
      await tester.pump(); // insert overlay entry
      await tester.pump(const Duration(milliseconds: 300)); // slide-in done
      expect(find.text('Yangi taklif'), findsOneWidget);
      expect(find.text('Sizga ish taklif qilindi'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4)); // auto-dismiss fires
      await tester.pump(const Duration(milliseconds: 300)); // slide-out done
      await tester.pump(); // overlay rebuild after entry removal
      expect(find.text('Yangi taklif'), findsNothing);
    });

    testWidgets('dedups by id while the banner is visible', (tester) async {
      await pumpHost(tester);
      AppBanners.show(id: 'n-1', title: 'Birinchi');
      await tester.pump();
      AppBanners.show(id: 'n-1', title: 'Takror');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Birinchi'), findsOneWidget);
      expect(find.text('Takror'), findsNothing);
      // Drain the auto-dismiss timer so the test ends clean.
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
    });

    testWidgets('newest banner replaces the current one (queue depth 1)',
        (tester) async {
      await pumpHost(tester);
      AppBanners.show(id: 'a', title: 'Eski');
      await tester.pump();
      AppBanners.show(id: 'b', title: 'Yangi');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Eski'), findsNothing);
      expect(find.text('Yangi'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
    });

    testWidgets('action fires the callback and closes the banner',
        (tester) async {
      await pumpHost(tester);
      var opened = false;
      AppBanners.show(
        title: 'Xabar',
        actionLabel: "Ko'rish",
        onAction: () => opened = true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text("Ko'rish"));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(opened, isTrue);
      expect(find.text('Xabar'), findsNothing);
    });
  }
  ```

- [ ] **Step 2: Run test to verify it fails**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/app_banner_test.dart
  ```

  Expected: compile failure — `Error when reading 'lib/ui/components/app_banner.dart': No such file or directory`.

- [ ] **Step 3: Write app_banner.dart**

  Create `mobile/lib/ui/components/app_banner.dart`:

  ```dart
  import 'dart:async';

  import 'package:flutter/material.dart';

  import '../../core/app_keys.dart';
  import '../motion.dart';
  import '../tokens.dart';

  /// Context-free top-drop glass banner service (replaces the SnackBar hack in
  /// NotificationsProvider). Rendered into the root navigator's [Overlay] via
  /// the global [navigatorKey], so providers can call it without a context.
  ///
  /// Semantics: slide+fade in, auto-dismiss after 4s, swipe-up to dismiss,
  /// dedup by [show]'s `id`, queue depth 1 (newest replaces current).
  /// BackdropFilter is allowed here — banners are inside the blur budget
  /// (spec §2.5).
  class AppBanners {
    AppBanners._();

    static OverlayEntry? _entry;
    static String? _currentId;

    static void show({
      required String title,
      String? body,
      String? actionLabel,
      VoidCallback? onAction,
      String? id,
    }) {
      final overlay = navigatorKey.currentState?.overlay;
      if (overlay == null) return;

      // Dedup: the same id while its banner is still visible is a no-op
      // (single dedup point for WS + FCM foreground duplicates, spec §6.1).
      if (id != null && _entry != null && id == _currentId) return;

      // Queue depth 1: the newest banner replaces whatever is showing.
      _entry?.remove();
      _entry = null;
      _currentId = id;

      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (_) => _AppBannerView(
          title: title,
          body: body,
          actionLabel: actionLabel,
          onAction: onAction,
          onClosed: () {
            if (identical(_entry, entry)) {
              _entry = null;
              _currentId = null;
            }
            entry.remove();
          },
        ),
      );
      _entry = entry;
      overlay.insert(entry);
    }

    /// Forget the current entry WITHOUT touching the (possibly already
    /// disposed) overlay. Call from setUp in widget tests.
    @visibleForTesting
    static void resetForTest() {
      _entry = null;
      _currentId = null;
    }
  }

  class _AppBannerView extends StatefulWidget {
    const _AppBannerView({
      required this.title,
      this.body,
      this.actionLabel,
      this.onAction,
      required this.onClosed,
    });

    final String title;
    final String? body;
    final String? actionLabel;
    final VoidCallback? onAction;
    final VoidCallback onClosed;

    @override
    State<_AppBannerView> createState() => _AppBannerViewState();
  }

  class _AppBannerViewState extends State<_AppBannerView>
      with SingleTickerProviderStateMixin {
    late final AnimationController _controller = AnimationController(
      vsync: this,
      duration: AppMotion.base,
    );
    late final Animation<Offset> _slide = Tween<Offset>(
      begin: const Offset(0, -1.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: AppMotion.curve));

    Timer? _autoDismiss;
    bool _closing = false;

    @override
    void initState() {
      super.initState();
      _controller.forward();
      _autoDismiss = Timer(const Duration(seconds: 4), _close);
    }

    Future<void> _close() async {
      if (_closing || !mounted) return;
      _closing = true;
      _autoDismiss?.cancel();
      await _controller.reverse();
      if (mounted) widget.onClosed();
    }

    @override
    void dispose() {
      _autoDismiss?.cancel();
      _controller.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      final t = AppTokens.of(context);
      final theme = Theme.of(context);
      return Positioned(
        top: 0,
        left: 12,
        right: 12,
        child: SafeArea(
          child: SlideTransition(
            position: _slide,
            child: FadeTransition(
              opacity: _controller,
              child: GestureDetector(
                onVerticalDragEnd: (details) {
                  if ((details.primaryVelocity ?? 0) < -100) _close();
                },
                child: Material(
                  color: Colors.transparent,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.all(Radius.circular(16)),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                        decoration: BoxDecoration(
                          color: t.surfaceStrong,
                          borderRadius:
                              const BorderRadius.all(Radius.circular(16)),
                          border: Border.all(color: t.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    widget.title,
                                    style: theme.textTheme.titleSmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (widget.body != null)
                                    Text(
                                      widget.body!,
                                      style: theme.textTheme.bodySmall,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                ],
                              ),
                            ),
                            if (widget.actionLabel != null)
                              TextButton(
                                onPressed: () {
                                  widget.onAction?.call();
                                  _close();
                                },
                                child: Text(
                                  widget.actionLabel!,
                                  style: TextStyle(color: t.primary),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
  }
  ```

- [ ] **Step 4: Run test to verify it passes**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/app_banner_test.dart
  ```

  Expected: `All tests passed!` (4 tests).

- [ ] **Step 5: Migrate NotificationsProvider off the SnackBar hack**

  In `mobile/lib/providers/notifications_provider.dart`, add one import after line 9 (`import '../models/notification.dart';`):

  ```dart
  import '../models/notification.dart';
  import '../ui/components/app_banner.dart';
  ```

  Then replace the whole `_showBanner` method (lines 68–100 — from `/// Show a tappable in-app banner for a live event.` through the closing `}` right before `/// Start polling the unread-count endpoint...`), i.e. delete:

  ```dart
    /// Show a tappable in-app banner for a live event.
    void _showBanner(RealtimeEvent e) {
      final messenger = scaffoldMessengerKey.currentState;
      if (messenger == null) return;
      final title = e.title ?? 'Notification';
      final body = e.body ?? '';
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              if (body.isNotEmpty) Text(body),
            ],
          ),
          action: e.jobId != null
              ? SnackBarAction(
                  label: 'View',
                  onPressed: () {
                    final nav = navigatorKey.currentState;
                    if (nav != null) {
                      nav.pushNamed('/job', arguments: e.jobId);
                    }
                  },
                )
              : null,
        ),
      );
    }
  ```

  and insert:

  ```dart
    /// Show a tappable in-app banner for a live event. Dedup key is the
    /// notification id, so a WS frame and a future FCM foreground message for
    /// the same notification produce ONE banner. The "View" action keeps the
    /// existing /job deep-link. (Strings here move to l10n in Phase B.)
    void _showBanner(RealtimeEvent e) {
      final note = e.raw['notification'];
      final body = e.body;
      final jobId = e.jobId;
      AppBanners.show(
        id: note is Map ? note['id']?.toString() : null,
        title: e.title ?? 'Notification',
        body: (body == null || body.isEmpty) ? null : body,
        actionLabel: jobId != null ? 'View' : null,
        onAction: jobId != null
            ? () => navigatorKey.currentState?.pushNamed('/job', arguments: jobId)
            : null,
      );
    }
  ```

  Note: `import '../core/app_keys.dart';` (line 6) stays — `navigatorKey` is still used. `scaffoldMessengerKey` is no longer referenced in this file (it remains set on MaterialApp for other callers).

- [ ] **Step 6: Verify analyze + full suite**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter analyze && flutter test
  ```

  Expected: `No issues found!` then `All tests passed!`

- [ ] **Step 7: Commit**

  ```bash
  git add mobile/lib/ui/components/app_banner.dart mobile/lib/providers/notifications_provider.dart mobile/test/ui/components/app_banner_test.dart
  git commit -m "feat(mobile): top-drop glass banner service; NotificationsProvider drops the SnackBar hack"
  ```

---

### Task 8: EmptyState + showConfirmDialog + StatusChip

**Files:**
- Create: `mobile/lib/ui/components/empty_state.dart`
- Create: `mobile/lib/ui/components/confirm_dialog.dart`
- Create: `mobile/lib/ui/components/status_chip.dart`
- Test: `mobile/test/ui/components/empty_state_test.dart`
- Test: `mobile/test/ui/components/confirm_dialog_test.dart`
- Test: `mobile/test/ui/components/status_chip_test.dart`

**Interfaces:**
- Consumes: `AppTokens` (Task 2, incl. `jobStatusColor`), `AppButton.primary` (Task 4).
- Produces:
  - `EmptyState({required IconData icon, required String title, String? body, String? actionLabel, VoidCallback? onAction})`
  - `Future<bool> showConfirmDialog(BuildContext context, {required String title, required String body, required String confirmLabel, required String cancelLabel, bool destructive = false})` — note: `context` and `cancelLabel` added to the brief's signature (a dialog cannot open without a context, and the cancel string must be a parameter per the no-hard-coded-strings rule).
  - `StatusChip({required String status, String? label})` — `status` is the raw backend value used for color; `label` is the localized display text (falls back to humanized `status`).

- [ ] **Step 1: Write the failing EmptyState test**

  Create `mobile/test/ui/components/empty_state_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/components/empty_state.dart';

  void main() {
    testWidgets('renders icon, title, body and fires the action',
        (tester) async {
      var tapped = false;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: EmptyState(
            icon: Icons.work_outline,
            title: "E'lonlar yo'q",
            body: "Hozircha bu yerda hech narsa yo'q",
            actionLabel: "E'lon berish",
            onAction: () => tapped = true,
          ),
        ),
      ));
      expect(find.byIcon(Icons.work_outline), findsOneWidget);
      expect(find.text("E'lonlar yo'q"), findsOneWidget);
      expect(find.text("Hozircha bu yerda hech narsa yo'q"), findsOneWidget);
      await tester.tap(find.text("E'lon berish"));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, isTrue);
    });

    testWidgets('renders without body/action in dark mode', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: EmptyState(icon: Icons.inbox_outlined, title: "Bo'sh"),
        ),
      ));
      expect(find.text("Bo'sh"), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  ```

- [ ] **Step 2: Run to verify failure, then implement EmptyState**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/empty_state_test.dart
  ```

  Expected: compile failure (`lib/ui/components/empty_state.dart` missing). Then create `mobile/lib/ui/components/empty_state.dart`:

  ```dart
  import 'package:flutter/material.dart';

  import '../tokens.dart';
  import 'app_button.dart';

  /// Centered empty-state block with icon, title, optional body and CTA.
  /// All strings are passed in by the caller.
  class EmptyState extends StatelessWidget {
    const EmptyState({
      super.key,
      required this.icon,
      required this.title,
      this.body,
      this.actionLabel,
      this.onAction,
    });

    final IconData icon;
    final String title;
    final String? body;
    final String? actionLabel;
    final VoidCallback? onAction;

    @override
    Widget build(BuildContext context) {
      final t = AppTokens.of(context);
      final theme = Theme.of(context);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: t.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: t.border),
                ),
                child: Icon(icon, size: 40, color: t.textMuted),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (body != null) ...[
                const SizedBox(height: 8),
                Text(
                  body!,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: t.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 24),
                SizedBox(
                  width: 220,
                  child: AppButton.primary(
                    label: actionLabel!,
                    onPressed: onAction,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
  }
  ```

  Re-run the same test command. Expected: `All tests passed!` (2 tests).

- [ ] **Step 3: Write the failing confirm-dialog test**

  Create `mobile/test/ui/components/confirm_dialog_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/components/confirm_dialog.dart';
  import 'package:terrajobs/ui/tokens.dart';

  void main() {
    Future<void> pumpOpener(
      WidgetTester tester,
      void Function(BuildContext) onOpen,
    ) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => onOpen(context),
              child: const Text('open'),
            ),
          ),
        ),
      ));
    }

    testWidgets('confirm returns true, cancel returns false', (tester) async {
      Future<bool>? result;
      await pumpOpener(tester, (context) {
        result = showConfirmDialog(
          context,
          title: 'Ishni bekor qilish',
          body: "Bu amalni qaytarib bo'lmaydi.",
          confirmLabel: 'Ha, bekor qilish',
          cancelLabel: 'Orqaga',
          destructive: true,
        );
      });

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Ishni bekor qilish'), findsOneWidget);
      await tester.tap(find.text('Ha, bekor qilish'));
      await tester.pumpAndSettle();
      expect(await result, isTrue);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Orqaga'));
      await tester.pumpAndSettle();
      expect(await result, isFalse);
    });

    testWidgets('destructive styles the confirm button with the danger token',
        (tester) async {
      await pumpOpener(tester, (context) {
        showConfirmDialog(
          context,
          title: "O'chirish",
          body: 'Aniqmi?',
          confirmLabel: "Ha, o'chirish",
          cancelLabel: "Yo'q",
          destructive: true,
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(
        button.style?.backgroundColor?.resolve({}),
        AppTokens.light.danger,
      );
      await tester.tap(find.text("Yo'q"));
      await tester.pumpAndSettle();
    });
  }
  ```

- [ ] **Step 4: Run to verify failure, then implement confirm_dialog**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/confirm_dialog_test.dart
  ```

  Expected: compile failure (`lib/ui/components/confirm_dialog.dart` missing). Then create `mobile/lib/ui/components/confirm_dialog.dart`:

  ```dart
  import 'package:flutter/material.dart';

  import '../tokens.dart';

  /// Confirmation dialog required before destructive actions (Cancel job,
  /// Rescind offer — spec §2.3). Resolves to true ONLY when [confirmLabel]
  /// is tapped; cancel and barrier-dismiss both resolve to false. All strings
  /// come from the caller.
  Future<bool> showConfirmDialog(
    BuildContext context, {
    required String title,
    required String body,
    required String confirmLabel,
    required String cancelLabel,
    bool destructive = false,
  }) async {
    final t = AppTokens.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel, style: TextStyle(color: t.textSecondary)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              // The global FilledButton theme is full-width; dialogs need
              // intrinsic width.
              minimumSize: const Size(0, 44),
              backgroundColor: destructive ? t.danger : t.primary,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }
  ```

  Re-run the same test command. Expected: `All tests passed!` (2 tests).

- [ ] **Step 5: Write the failing StatusChip test**

  Create `mobile/test/ui/components/status_chip_test.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/components/status_chip.dart';
  import 'package:terrajobs/ui/tokens.dart';

  void main() {
    testWidgets('colors the localized label via tokens.jobStatusColor',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: StatusChip(status: 'completed', label: 'Yakunlangan'),
        ),
      ));
      final text = tester.widget<Text>(find.text('Yakunlangan'));
      expect(text.style?.color, AppTokens.light.success);
    });

    testWidgets('falls back to the humanised raw status; dark palette',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: StatusChip(status: 'in_progress')),
      ));
      final text = tester.widget<Text>(find.text('in progress'));
      expect(text.style?.color, AppTokens.dark.primary);
    });
  }
  ```

- [ ] **Step 6: Run to verify failure, then implement StatusChip**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/ui/components/status_chip_test.dart
  ```

  Expected: compile failure (`lib/ui/components/status_chip.dart` missing). Then create `mobile/lib/ui/components/status_chip.dart`:

  ```dart
  import 'package:flutter/material.dart';

  import '../tokens.dart';

  /// Pill chip for a job status, colored by the single shared status map
  /// (AppTokens.jobStatusColor). Replaces the divergent per-screen maps.
  class StatusChip extends StatelessWidget {
    const StatusChip({super.key, required this.status, this.label});

    /// Raw backend status value, e.g. 'in_progress' — drives the color.
    final String status;

    /// Localized display text; falls back to the humanised raw status.
    final String? label;

    @override
    Widget build(BuildContext context) {
      final c = AppTokens.of(context).jobStatusColor(status);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.14),
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          border: Border.all(color: c.withValues(alpha: 0.35)),
        ),
        child: Text(
          label ?? status.replaceAll('_', ' '),
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            fontVariations: const [FontVariation('wght', 700)],
            color: c,
          ),
        ),
      );
    }
  }
  ```

  Re-run the same test command. Expected: `All tests passed!` (2 tests).

- [ ] **Step 7: Full verify + commit**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter analyze && flutter test
  ```

  Expected: `No issues found!` then `All tests passed!`

  ```bash
  git add mobile/lib/ui/components/empty_state.dart mobile/lib/ui/components/confirm_dialog.dart mobile/lib/ui/components/status_chip.dart mobile/test/ui/components/empty_state_test.dart mobile/test/ui/components/confirm_dialog_test.dart mobile/test/ui/components/status_chip_test.dart
  git commit -m "feat(mobile): EmptyState, confirm dialog and token-driven StatusChip"
  ```

---

### Task 9: Branding — icon/splash renderer script + launcher icons + native splash

**Files:**
- Create: `scripts/render_brand_assets.py` (repo root)
- Create: `scripts/.gitignore`
- Create (generated): `mobile/assets/brand/app_icon.png` (1024×1024), `mobile/assets/brand/splash_logo.png` (512×512)
- Modify: `mobile/pubspec.yaml` (dev_dependencies lines 24–27; new config blocks at end of file)
- Modify/generated (listed exhaustively in the commit step): Android `mipmap-*` icons, Android splash drawables/styles, iOS `AppIcon.appiconset`, iOS `LaunchImage`/`LaunchBackground` imagesets + `LaunchScreen.storyboard`
- Test: none (no Dart logic); verification = rendered-PNG dimension checks + `dart run` generator success + `flutter analyze` + full `flutter test`

**Interfaces:**
- Consumes: brand palette from the token contract (`#231655` indigo, `#4FD1FF` cyan, `#7C5CFF` violet, light bg `#EEF2F6`, dark bg `#0E0B24`).
- Produces: `mobile/assets/brand/app_icon.png`, `mobile/assets/brand/splash_logo.png`; regenerable via `scripts/.venv/bin/python scripts/render_brand_assets.py`; dev-deps `flutter_launcher_icons`, `flutter_native_splash` with config blocks other workstreams must not duplicate.

- [ ] **Step 1: Write the renderer script**

  Create `scripts/.gitignore`:

  ```
  .venv/
  ```

  Create `scripts/render_brand_assets.py`:

  ```python
  #!/usr/bin/env python3
  """Render TerraJobs brand assets (app icon + splash logo) with Pillow.

  Usage:
      scripts/.venv/bin/python scripts/render_brand_assets.py

  Outputs (overwritten on each run):
      mobile/assets/brand/app_icon.png     1024x1024 launcher icon
      mobile/assets/brand/splash_logo.png   512x512 native-splash mark

  Mark: indigo (#231655) rounded square with a cyan(#4FD1FF)->violet(#7C5CFF)
  gradient "H" monogram. The icon sits on a solid deep-indigo backdrop
  (#0E0B24) because iOS launcher icons must not contain alpha; the splash
  logo keeps transparent corners (the splash background color is supplied
  by flutter_native_splash per mode).
  """
  from pathlib import Path

  from PIL import Image, ImageDraw

  OUT_DIR = Path(__file__).resolve().parents[1] / "mobile" / "assets" / "brand"

  DEEP = (14, 11, 36)       # #0E0B24 — dark page background (icon backdrop)
  INDIGO = (35, 22, 85)     # #231655 — rounded-square fill
  CYAN = (79, 209, 255)     # #4FD1FF — gradient start
  VIOLET = (124, 92, 255)   # #7C5CFF — gradient end


  def horizontal_gradient(size: int, left: tuple, right: tuple) -> Image.Image:
      """Left-to-right RGBA gradient square."""
      mask = Image.linear_gradient("L").rotate(90).resize((size, size))
      a = Image.new("RGBA", (size, size), left + (255,))
      b = Image.new("RGBA", (size, size), right + (255,))
      return Image.composite(b, a, mask)


  def h_monogram_mask(size: int) -> Image.Image:
      """Greyscale mask of a stylized H: two uprights + crossbar, round caps."""
      m = Image.new("L", (size, size), 0)
      d = ImageDraw.Draw(m)
      stroke = size * 0.14
      r = stroke / 2
      top, bottom = size * 0.26, size * 0.74
      left, right = size * 0.30, size * 0.70
      mid = size * 0.50
      d.rounded_rectangle([left - r, top, left + r, bottom], radius=r, fill=255)
      d.rounded_rectangle([right - r, top, right + r, bottom], radius=r, fill=255)
      d.rounded_rectangle([left - r, mid - r, right + r, mid + r], radius=r, fill=255)
      return m


  def render(size: int, corner_ratio: float, filename: str, backdrop=None) -> None:
      bg = backdrop + (255,) if backdrop else (0, 0, 0, 0)
      img = Image.new("RGBA", (size, size), bg)
      d = ImageDraw.Draw(img)
      d.rounded_rectangle(
          [0, 0, size - 1, size - 1],
          radius=int(size * corner_ratio),
          fill=INDIGO + (255,),
      )
      img.paste(horizontal_gradient(size, CYAN, VIOLET), (0, 0), h_monogram_mask(size))
      OUT_DIR.mkdir(parents=True, exist_ok=True)
      img.save(OUT_DIR / filename)
      print(f"wrote {OUT_DIR / filename} ({size}x{size})")


  if __name__ == "__main__":
      render(1024, 0.22, "app_icon.png", backdrop=DEEP)  # no alpha for iOS
      render(512, 0.24, "splash_logo.png")               # transparent corners
  ```

- [ ] **Step 2: Create a scripts venv with Pillow and run the renderer** (backend/.venv has no Pillow — do NOT install into it)

  ```bash
  python3 -m venv /Users/machouse/Desktop/Projects/terrajobs/scripts/.venv
  /Users/machouse/Desktop/Projects/terrajobs/scripts/.venv/bin/pip install pillow
  ```

  Expected: `Successfully installed pillow-<version>`.

  ```bash
  /Users/machouse/Desktop/Projects/terrajobs/scripts/.venv/bin/python /Users/machouse/Desktop/Projects/terrajobs/scripts/render_brand_assets.py
  ```

  Expected output:

  ```
  wrote /Users/machouse/Desktop/Projects/terrajobs/mobile/assets/brand/app_icon.png (1024x1024)
  wrote /Users/machouse/Desktop/Projects/terrajobs/mobile/assets/brand/splash_logo.png (512x512)
  ```

- [ ] **Step 3: Verify the rendered PNGs**

  ```bash
  sips -g pixelWidth -g pixelHeight /Users/machouse/Desktop/Projects/terrajobs/mobile/assets/brand/app_icon.png
  sips -g pixelWidth -g pixelHeight /Users/machouse/Desktop/Projects/terrajobs/mobile/assets/brand/splash_logo.png
  ```

  Expected: `pixelWidth: 1024` / `pixelHeight: 1024`, then `pixelWidth: 512` / `pixelHeight: 512`. Open both files and eyeball: indigo rounded square, cyan→violet H, icon has a solid dark backdrop, splash logo has transparent corners.

- [ ] **Step 4: Add the generator dev-deps + config to pubspec**

  In `mobile/pubspec.yaml`, replace:

  ```yaml
  dev_dependencies:
    flutter_lints: ^4.0.0
    flutter_test:
      sdk: flutter
  ```

  with:

  ```yaml
  dev_dependencies:
    flutter_lints: ^4.0.0
    flutter_test:
      sdk: flutter
    flutter_launcher_icons: ^0.14.4   # generates Android/iOS launcher icons
    flutter_native_splash: ^2.4.6     # generates native splash for both modes
  ```

  Then append at the very end of the file (after the `flutter:` block from Task 1):

  ```yaml
  # --- brand asset generators (inputs rendered by scripts/render_brand_assets.py) ---
  flutter_launcher_icons:
    android: true
    ios: true
    remove_alpha_ios: true
    image_path: "assets/brand/app_icon.png"

  flutter_native_splash:
    color: "#EEF2F6"        # light pageBackground token
    color_dark: "#0E0B24"   # dark pageBackground token
    image: assets/brand/splash_logo.png
    image_dark: assets/brand/splash_logo.png
    web: false
    android_12:
      color: "#EEF2F6"
      color_dark: "#0E0B24"
      image: assets/brand/splash_logo.png
      image_dark: assets/brand/splash_logo.png
  ```

  Then:

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter pub get
  ```

  Expected: `Got dependencies!` (resolves without downgrades; both packages support Flutter 3.44/AGP 9).

- [ ] **Step 5: Generate launcher icons**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && dart run flutter_launcher_icons
  ```

  Expected output ends with: `✓ Successfully generated launcher icons`.

- [ ] **Step 6: Generate the native splash**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && dart run flutter_native_splash:create
  ```

  Expected output ends with: `Native splash complete.` (listing the Android drawables/styles and iOS storyboard it wrote).

- [ ] **Step 7: Verify nothing broke**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter analyze && flutter test
  ```

  Expected: `No issues found!` then `All tests passed!`

  Sanity-check generated files exist:

  ```bash
  ls /Users/machouse/Desktop/Projects/terrajobs/mobile/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png \
     /Users/machouse/Desktop/Projects/terrajobs/mobile/android/app/src/main/res/drawable/launch_background.xml \
     /Users/machouse/Desktop/Projects/terrajobs/mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json \
     /Users/machouse/Desktop/Projects/terrajobs/mobile/ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage.png
  ```

  Expected: all four paths print (no `No such file` errors).

- [ ] **Step 8: Commit — list EVERY generated/modified native file**

  Review `git status` first; the change set must be (nothing else):

  - `scripts/render_brand_assets.py`, `scripts/.gitignore`
  - `mobile/pubspec.yaml`, `mobile/pubspec.lock`
  - `mobile/assets/brand/app_icon.png`, `mobile/assets/brand/splash_logo.png`
  - Launcher icons (flutter_launcher_icons): `mobile/android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`; `mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset/` (regenerated `Contents.json` + all `Icon-App-*.png` sizes)
  - Native splash (flutter_native_splash): `mobile/android/app/src/main/res/drawable/launch_background.xml`, `drawable-v21/launch_background.xml`, `drawable-night/launch_background.xml`, `drawable-night-v21/launch_background.xml`, splash images under `drawable-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/splash.png` and their `drawable-night-*` counterparts, `values/styles.xml`, `values-night/styles.xml`, `values-v31/styles.xml`, `values-night-v31/styles.xml`; `mobile/ios/Runner/Assets.xcassets/LaunchImage.imageset/` (`Contents.json`, `LaunchImage.png`, `LaunchImage@2x.png`, `LaunchImage@3x.png`), `mobile/ios/Runner/Assets.xcassets/LaunchBackground.imageset/` (`Contents.json` + background images), `mobile/ios/Runner/Base.lproj/LaunchScreen.storyboard`, and possibly `mobile/ios/Runner/Info.plist` (status-bar keys)

  (Exact night/dpi variants can differ slightly by generator version — the rule is: commit everything `git status` shows under `mobile/android/app/src/main/res/` and `mobile/ios/Runner/` after Steps 5–6, and nothing outside the list's directories. `scripts/.venv/` must NOT appear — it is ignored.)

  ```bash
  git add scripts/render_brand_assets.py scripts/.gitignore \
          mobile/pubspec.yaml mobile/pubspec.lock \
          mobile/assets/brand \
          mobile/android/app/src/main/res \
          mobile/ios/Runner
  git status   # confirm: only the files listed above are staged
  git commit -m "feat(mobile): branded app icon and native splash (light/dark) rendered from scripts/render_brand_assets.py"
  ```

---

## Workstream completion check

```bash
cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter analyze && flutter test
```

Expected: `No issues found!` and `All tests passed!` (typography 2, tokens 7, app_theme 6, glass_card 4, app_button 4, app_text_field 6, skeleton 2, branded_loader 2, app_banner 4, empty_state 2, confirm_dialog 2, status_chip 2, plus the pre-existing sanity test = 44 tests).
# Workstream 2 — Client core hardening (Tasks 10–16)

All Flutter commands run from `/Users/machouse/Desktop/Projects/terrajobs/mobile`.
All paths below are relative to `/Users/machouse/Desktop/Projects/terrajobs/mobile` unless stated otherwise.

Sequencing: 10 → 11 → 12 → 13 → 14 → 15 → 16 (each task builds on the previous one's code).

Shared conventions used by every task in this workstream:

- Tests use `package:http/testing.dart` `MockClient` (http 1.6.0 is already in pubspec.lock).
- `TestWidgetsFlutterBinding` note: in `flutter test`, `defaultTargetPlatform` is Android, so `AppConfig.apiUrl` is `http://10.0.2.2:8000/api`. Tests therefore assert on `request.url.path` (e.g. `/api/auth/token/refresh/`), never on the full URL.
- `test/helpers/test_stubs.dart` (created in Task 10) provides `FakeTokenStore` (in-memory, no secure-storage plugin) and `mockSecureStorage()` (method-channel stub for widget tests).
- `test/helpers/fake_socket.dart` (created in Task 13) provides `FakeWebSocketChannel` / `FakeConnector` for socket tests.

---

### Task 10: Typed `ApiException` hierarchy + `ApiClient._decode` hardening

**Files:**
- Create: `lib/core/api_exception.dart`
- Create: `test/helpers/test_stubs.dart`
- Modify: `lib/core/api_client.dart` (full rewrite of the 115-line file; the old inline `ApiException` class at lines 10–16 is deleted)
- Test: `test/core/api_client_test.dart`

**Interfaces:**
- Consumes: existing `TokenStore` (`lib/core/token_store.dart`: `accessToken`, `refreshToken`, `save({required String access, required String refresh})`, `clear()`), `AppConfig.apiUrl` (`lib/core/config.dart`).
- Produces (locked contract, plus one extra concrete subclass):
  ```dart
  // lib/core/api_exception.dart
  sealed class ApiException implements Exception { final String message; final int? statusCode; const ApiException(this.message, {this.statusCode}); }
  class NetworkException extends ApiException { const NetworkException(super.message, {super.statusCode}); }
  class ApiTimeoutException extends ApiException { const ApiTimeoutException(super.message, {super.statusCode}); }
  class ServerException extends ApiException { const ServerException(super.message, {super.statusCode}); }
  class ValidationException extends ApiException { final Map<String, List<String>> fieldErrors; const ValidationException(super.message, {required this.fieldErrors, super.statusCode}); }
  class AuthException extends ApiException { const AuthException(super.message, {super.statusCode}); }
  class ApiRequestException extends ApiException { const ApiRequestException(super.message, {super.statusCode}); } // generic 4xx with DRF {'detail': ...} — sealed base requires a concrete type for these
  ```
  ```dart
  // ApiClient constructor gains an injectable client:
  ApiClient(TokenStore tokens, {http.Client? client})
  ```
  ```dart
  // test/helpers/test_stubs.dart
  class FakeTokenStore extends TokenStore { /* in-memory load/save/clear */ }
  void mockSecureStorage() // stubs the flutter_secure_storage MethodChannel
  ```
- `api_client.dart` re-exports `api_exception.dart` (`export 'api_exception.dart';`) so existing `import '../core/api_client.dart';` call sites see the new types without new imports. (Verified: no file outside `lib/core/api_client.dart` references `ApiException` today, so deleting the old class breaks nothing.)

**Steps:**

- [ ] **Step 1: Create the test helpers file** — `test/helpers/test_stubs.dart`:

  ```dart
  import 'package:flutter/services.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/core/token_store.dart';

  /// In-memory TokenStore that never touches flutter_secure_storage, so plain
  /// unit tests need no platform-channel mocks.
  class FakeTokenStore extends TokenStore {
    @override
    Future<void> load() async {}

    @override
    Future<void> save({required String access, required String refresh}) async {
      accessToken = access;
      refreshToken = refresh;
    }

    @override
    Future<void> clear() async {
      accessToken = null;
      refreshToken = null;
    }
  }

  /// Stubs the flutter_secure_storage method channel (used by ThemeProvider and
  /// LocaleProvider constructors) so widget tests can pump the full app.
  void mockSecureStorage() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        if (call.method == 'readAll') return <String, String>{};
        return null; // read -> null, write/delete -> ok
      },
    );
  }
  ```

- [ ] **Step 2: Write the failing tests** — `test/core/api_client_test.dart`:

  ```dart
  import 'dart:convert';

  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/core/api_client.dart';
  import 'package:http/http.dart' as http;
  import 'package:http/testing.dart';

  import '../helpers/test_stubs.dart';

  void main() {
    ApiClient apiWith(MockClient client) =>
        ApiClient(FakeTokenStore()..accessToken = 't', client: client);

    group('ApiClient error mapping', () {
      test('DRF {detail: ...} body becomes ApiRequestException with message',
          () async {
        final api = apiWith(MockClient((_) async =>
            http.Response(jsonEncode({'detail': 'Not found.'}), 404)));
        await expectLater(
          api.get('/jobs/999/'),
          throwsA(isA<ApiRequestException>()
              .having((e) => e.message, 'message', 'Not found.')
              .having((e) => e.statusCode, 'statusCode', 404)),
        );
      });

      test('DRF field-error map becomes ValidationException with fieldErrors',
          () async {
        final api = apiWith(MockClient((_) async => http.Response(
            jsonEncode({
              'phone': ['This field is required.'],
              'password': ['Too short.'],
            }),
            400)));
        await expectLater(
          api.post('/auth/register/', body: {}),
          throwsA(isA<ValidationException>()
              .having((e) => e.fieldErrors['phone'], 'phone errors',
                  ['This field is required.'])
              .having((e) => e.fieldErrors['password'], 'password errors',
                  ['Too short.'])
              .having((e) => e.statusCode, 'statusCode', 400)),
        );
      });

      test('non-JSON 502 HTML body becomes ServerException', () async {
        final api = apiWith(MockClient((_) async =>
            http.Response('<html><body>Bad gateway</body></html>', 502)));
        await expectLater(
          api.get('/jobs/'),
          throwsA(isA<ServerException>()
              .having((e) => e.statusCode, 'statusCode', 502)),
        );
      });

      test('5xx JSON body still becomes ServerException', () async {
        final api = apiWith(MockClient((_) async =>
            http.Response(jsonEncode({'detail': 'boom'}), 500)));
        await expectLater(
            api.get('/jobs/'), throwsA(isA<ServerException>()));
      });

      test('network throw becomes NetworkException', () async {
        final api = apiWith(MockClient(
            (_) async => throw http.ClientException('Connection refused')));
        await expectLater(
            api.get('/jobs/'), throwsA(isA<NetworkException>()));
      });

      test('401 with failed refresh becomes AuthException and clears tokens',
          () async {
        final tokens = FakeTokenStore()
          ..accessToken = 'dead'
          ..refreshToken = 'dead-r';
        final api = ApiClient(tokens, client: MockClient((request) async {
          if (request.url.path == '/api/auth/token/refresh/') {
            return http.Response(
                jsonEncode({'detail': 'Token is invalid'}), 401);
          }
          return http.Response(jsonEncode({'detail': 'auth required'}), 401);
        }));
        await expectLater(api.get('/me/'), throwsA(isA<AuthException>()));
        expect(tokens.accessToken, isNull);
        expect(tokens.refreshToken, isNull);
      });

      test('401 then successful refresh retries and succeeds', () async {
        final tokens = FakeTokenStore()
          ..accessToken = 'old'
          ..refreshToken = 'r1';
        final api = ApiClient(tokens, client: MockClient((request) async {
          if (request.url.path == '/api/auth/token/refresh/') {
            return http.Response(jsonEncode({'access': 'new'}), 200);
          }
          if (request.headers['Authorization'] == 'Bearer old') {
            return http.Response(jsonEncode({'detail': 'expired'}), 401);
          }
          return http.Response(jsonEncode({'ok': true}), 200);
        }));
        expect(await api.get('/me/'), {'ok': true});
        expect(tokens.accessToken, 'new');
      });
    });
  }
  ```

- [ ] **Step 3: Run the test to verify it fails**

  ```
  flutter test test/core/api_client_test.dart
  ```

  Expected: compilation failure — `Error: Error when reading '.../lib/core/api_exception.dart'` does not occur yet because the test imports only `api_client.dart`; instead the compiler reports errors such as `Error: 'ApiRequestException' isn't a type` / `Error: Type 'NetworkException' not found` and `Error: No named parameter with the name 'client'`. The run ends with `Compilation failed` (no tests executed).

- [ ] **Step 4: Create `lib/core/api_exception.dart`** (complete file):

  ```dart
  /// Typed failures surfaced by [ApiClient]. UI code switches on the subtype
  /// to choose the right presentation (retry banner, field errors, logout...).
  ///
  /// The class is sealed: every concrete failure type lives in this file, so
  /// `switch (e)` over an ApiException is exhaustively checked.
  sealed class ApiException implements Exception {
    const ApiException(this.message, {this.statusCode});

    /// Human-readable summary (server-provided detail when available).
    final String message;

    /// HTTP status code, when the failure came from an HTTP response.
    final int? statusCode;

    @override
    String toString() => '$runtimeType: $message (HTTP ${statusCode ?? '-'})';
  }

  /// Could not reach the server at all (DNS, refused, airplane mode...).
  class NetworkException extends ApiException {
    const NetworkException(super.message, {super.statusCode});
  }

  /// The request was sent but no response arrived within the deadline.
  class ApiTimeoutException extends ApiException {
    const ApiTimeoutException(super.message, {super.statusCode});
  }

  /// 5xx response, or an error body that was not valid JSON.
  class ServerException extends ApiException {
    const ServerException(super.message, {super.statusCode});
  }

  /// DRF 400 with a per-field error map, e.g. {"phone": ["required"]}.
  class ValidationException extends ApiException {
    const ValidationException(super.message,
        {required this.fieldErrors, super.statusCode});

    final Map<String, List<String>> fieldErrors;
  }

  /// The session is dead: the access token was rejected and the refresh
  /// token could not mint a new one.
  class AuthException extends ApiException {
    const AuthException(super.message, {super.statusCode});
  }

  /// Any other 4xx client error carrying a DRF {"detail": ...} message
  /// (403 permission denied, 404 not found, 409 conflict, ...).
  class ApiRequestException extends ApiException {
    const ApiRequestException(super.message, {super.statusCode});
  }
  ```

- [ ] **Step 5: Rewrite `lib/core/api_client.dart`** (complete file — replaces everything, including the old `ApiException` at lines 10–16):

  ```dart
  import 'dart:async';
  import 'dart:convert';

  import 'package:cross_file/cross_file.dart';
  import 'package:http/http.dart' as http;
  import 'package:http_parser/http_parser.dart';

  import 'api_exception.dart';
  import 'config.dart';
  import 'token_store.dart';

  export 'api_exception.dart';

  /// Thin HTTP wrapper that attaches the JWT and transparently refreshes it
  /// once on a 401 before retrying the request. Every failure surfaces as a
  /// typed [ApiException] subclass (see api_exception.dart).
  class ApiClient {
    ApiClient(this.tokens, {http.Client? client})
        : _client = client ?? http.Client();

    final TokenStore tokens;
    final http.Client _client;

    Map<String, String> _headers({bool json = true}) => {
          if (json) 'Content-Type': 'application/json',
          if (tokens.accessToken != null)
            'Authorization': 'Bearer ${tokens.accessToken}',
        };

    Uri _uri(String path, [Map<String, dynamic>? query]) {
      final q = query?.map((k, v) => MapEntry(k, '$v'));
      return Uri.parse('${AppConfig.apiUrl}$path').replace(queryParameters: q);
    }

    Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
        _send(() => _client.get(_uri(path, query), headers: _headers()));

    Future<dynamic> post(String path, {Object? body}) => _send(
          () => _client.post(_uri(path),
              headers: _headers(), body: jsonEncode(body ?? {})),
        );

    Future<dynamic> patch(String path, {Object? body}) => _send(
          () => _client.patch(_uri(path),
              headers: _headers(), body: jsonEncode(body ?? {})),
        );

    /// Multipart upload (proof photos). Works on web AND native because XFile
    /// abstracts away the dart:io File and we only use readAsBytes().
    Future<dynamic> uploadFiles(
      String path,
      List<XFile> files, {
      String field = 'images',
      Map<String, String>? fields,
    }) async {
      final request = http.MultipartRequest('POST', _uri(path))
        ..headers.addAll(_headers(json: false));
      fields?.forEach((k, v) => request.fields[k] = v);
      for (final f in files) {
        final bytes = await f.readAsBytes();
        final mime = f.mimeType ?? 'application/octet-stream';
        final parts = mime.split('/');
        request.files.add(http.MultipartFile.fromBytes(
          field,
          bytes,
          filename: f.name,
          contentType: parts.length == 2
              ? MediaType(parts[0], parts[1])
              : MediaType('application', 'octet-stream'),
        ));
      }
      final streamed = await request.send();
      final resp = await http.Response.fromStream(streamed);
      return _decode(resp);
    }

    /// Maps transport-level failures to typed exceptions. Web-safe: catches
    /// http.ClientException (which wraps SocketException on native) instead
    /// of importing dart:io.
    Future<http.Response> _guard(
        Future<http.Response> Function() request) async {
      try {
        return await request();
      } on http.ClientException catch (e) {
        throw NetworkException(e.message);
      } on ApiException {
        rethrow;
      } catch (e) {
        // A stray SocketException (or similar IO error) that escaped the
        // http package — still a connectivity problem.
        if (e is Exception) throw NetworkException('$e');
        rethrow; // programming errors (Error subtypes) must not be masked
      }
    }

    Future<dynamic> _send(Future<http.Response> Function() request) async {
      var resp = await _guard(request);
      if (resp.statusCode == 401) {
        if (!await _refresh()) {
          throw const AuthException('Session expired', statusCode: 401);
        }
        resp = await _guard(request);
        if (resp.statusCode == 401) {
          throw const AuthException('Session expired', statusCode: 401);
        }
      }
      return _decode(resp);
    }

    dynamic _decode(http.Response resp) {
      final ok = resp.statusCode >= 200 && resp.statusCode < 300;
      dynamic body;
      if (resp.body.isNotEmpty) {
        try {
          body = jsonDecode(resp.body);
        } on FormatException {
          if (ok) return null; // 204-style success with a stray body
          throw ServerException('Server error (${resp.statusCode})',
              statusCode: resp.statusCode);
        }
      }
      if (ok) return body;
      if (resp.statusCode == 401) {
        throw const AuthException('Session expired', statusCode: 401);
      }
      if (resp.statusCode >= 500) {
        throw ServerException('Server error (${resp.statusCode})',
            statusCode: resp.statusCode);
      }
      if (body is Map) {
        final detail = body['detail'];
        if (detail != null) {
          throw ApiRequestException(detail.toString(),
              statusCode: resp.statusCode);
        }
        // DRF validation shape: {"field": ["msg", ...], ...}
        final fieldErrors = <String, List<String>>{};
        body.forEach((key, value) {
          fieldErrors['$key'] =
              value is List ? value.map((v) => '$v').toList() : ['$value'];
        });
        if (fieldErrors.isNotEmpty) {
          final first = fieldErrors.entries.first;
          final message = first.key == 'non_field_errors'
              ? first.value.first
              : '${first.key}: ${first.value.first}';
          throw ValidationException(message,
              fieldErrors: fieldErrors, statusCode: resp.statusCode);
        }
      }
      throw ApiRequestException('Request failed (${resp.statusCode})',
          statusCode: resp.statusCode);
    }

    Future<bool> _refresh() async {
      if (tokens.refreshToken == null) return false;
      // _guard maps a network failure during refresh to NetworkException,
      // which propagates: a transient outage must NOT kill the session.
      final resp = await _guard(() => _client.post(
            _uri('/auth/token/refresh/'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh': tokens.refreshToken}),
          ));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body);
        await tokens.save(
          access: data['access'],
          refresh: tokens.refreshToken!,
        );
        return true;
      }
      await tokens.clear();
      return false;
    }
  }
  ```

- [ ] **Step 6: Run the test to verify it passes**

  ```
  flutter test test/core/api_client_test.dart
  ```

  Expected: `00:0X +7: All tests passed!`

- [ ] **Step 7: Verify the rest of the app still analyzes**

  ```
  flutter analyze
  ```

  Expected: `No issues found!`

- [ ] **Step 8: Commit**

  ```
  git add mobile/lib/core/api_exception.dart mobile/lib/core/api_client.dart mobile/test/helpers/test_stubs.dart mobile/test/core/api_client_test.dart
  git commit -m "core: typed ApiException hierarchy + hardened response decoding"
  ```

---

### Task 11: ApiClient reliability — timeouts, single-flight refresh, rotated refresh persist, upload retry path

**Files:**
- Modify: `lib/core/api_client.dart` (constructor, `_guard`, new `delete`, `uploadFiles` rewrite, `_refresh` → single-flight `_refresh` + `_doRefresh`)
- Test: `test/core/api_client_reliability_test.dart`

**Interfaces:**
- Consumes: Task 10's `ApiClient(TokenStore, {http.Client? client})`, `ApiException` subtypes, `FakeTokenStore`.
- Produces:
  ```dart
  ApiClient(TokenStore tokens, {http.Client? client, Duration timeout = const Duration(seconds: 15)})
  Future<dynamic> delete(String path)
  // every request (get/post/patch/delete/refresh/upload) runs under .timeout(timeout)
  // concurrent 401s share ONE refresh; rotated data['refresh'] is persisted
  // uploadFiles goes through the same _send 401-refresh-retry path
  ```

**Steps:**

- [ ] **Step 1: Write the failing tests** — `test/core/api_client_reliability_test.dart`:

  ```dart
  import 'dart:convert';

  import 'package:cross_file/cross_file.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/core/api_client.dart';
  import 'package:http/http.dart' as http;
  import 'package:http/testing.dart';

  import '../helpers/test_stubs.dart';

  void main() {
    test('request exceeding the deadline throws ApiTimeoutException', () async {
      final client = MockClient((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return http.Response(jsonEncode({'ok': true}), 200);
      });
      final api = ApiClient(FakeTokenStore()..accessToken = 't',
          client: client, timeout: const Duration(milliseconds: 50));
      await expectLater(
          api.get('/jobs/'), throwsA(isA<ApiTimeoutException>()));
    });

    test('two parallel 401s trigger exactly ONE refresh', () async {
      var refreshCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/token/refresh/') {
          refreshCalls++;
          // Hold the refresh open long enough for both 401s to pile up on it.
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return http.Response(
              jsonEncode({'access': 'new', 'refresh': 'r2'}), 200);
        }
        if (request.headers['Authorization'] == 'Bearer old') {
          return http.Response(jsonEncode({'detail': 'expired'}), 401);
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });
      final tokens = FakeTokenStore()
        ..accessToken = 'old'
        ..refreshToken = 'r1';
      final api = ApiClient(tokens, client: client);

      final results = await Future.wait([api.get('/a/'), api.get('/b/')]);

      expect(results, everyElement(equals({'ok': true})));
      expect(refreshCalls, 1);
      expect(tokens.accessToken, 'new');
    });

    test('rotated refresh token from the refresh response is persisted',
        () async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/token/refresh/') {
          return http.Response(
              jsonEncode({'access': 'new', 'refresh': 'rotated'}), 200);
        }
        if (request.headers['Authorization'] == 'Bearer old') {
          return http.Response(jsonEncode({'detail': 'expired'}), 401);
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });
      final tokens = FakeTokenStore()
        ..accessToken = 'old'
        ..refreshToken = 'r1';
      final api = ApiClient(tokens, client: client);

      await api.get('/me/');

      expect(tokens.refreshToken, 'rotated');
    });

    test('refresh response without a rotated token keeps the old refresh',
        () async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/token/refresh/') {
          return http.Response(jsonEncode({'access': 'new'}), 200);
        }
        if (request.headers['Authorization'] == 'Bearer old') {
          return http.Response(jsonEncode({'detail': 'expired'}), 401);
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });
      final tokens = FakeTokenStore()
        ..accessToken = 'old'
        ..refreshToken = 'r1';
      await ApiClient(tokens, client: client).get('/me/');
      expect(tokens.refreshToken, 'r1');
    });

    test('uploadFiles retries after a 401 + refresh', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/token/refresh/') {
          return http.Response(jsonEncode({'access': 'new'}), 200);
        }
        if (request.headers['Authorization'] == 'Bearer old') {
          return http.Response(jsonEncode({'detail': 'expired'}), 401);
        }
        return http.Response(jsonEncode({'uploaded': true}), 201);
      });
      final tokens = FakeTokenStore()
        ..accessToken = 'old'
        ..refreshToken = 'r1';
      final api = ApiClient(tokens, client: client);

      final file = XFile.fromData(
        Uint8List.fromList([1, 2, 3]),
        name: 'proof.jpg',
        mimeType: 'image/jpeg',
      );
      final result =
          await api.uploadFiles('/job-days/1/upload-proof/', [file]);

      expect(result, {'uploaded': true});
      expect(tokens.accessToken, 'new');
    });
  }
  ```

  Add the needed import at the top of the file for `Uint8List`:

  ```dart
  import 'dart:typed_data';
  ```

  (Place it right after `import 'dart:convert';`.)

- [ ] **Step 2: Run tests to verify they fail**

  ```
  flutter test test/core/api_client_reliability_test.dart
  ```

  Expected failures:
  - timeout test: `Error: No named parameter with the name 'timeout'.` → `Compilation failed`. (Fix compile first by doing Step 3a below, then the behavioral failures are: parallel-401 test `Expected: <1> Actual: <2>`; rotated-token test `Expected: 'rotated' Actual: 'r1'`; upload test throws `AuthException` because `uploadFiles` bypasses the refresh path.)

- [ ] **Step 3: Implement — edit `lib/core/api_client.dart`**

  3a. Constructor + timeout field. Replace:

  ```dart
    ApiClient(this.tokens, {http.Client? client})
        : _client = client ?? http.Client();

    final TokenStore tokens;
    final http.Client _client;
  ```

  with:

  ```dart
    ApiClient(
      this.tokens, {
      http.Client? client,
      this.timeout = const Duration(seconds: 15),
    }) : _client = client ?? http.Client();

    final TokenStore tokens;
    final http.Client _client;

    /// Per-request deadline. Injectable so tests can use a tiny value.
    final Duration timeout;
  ```

  3b. Add `delete` right after the `patch` method:

  ```dart
    Future<dynamic> delete(String path) => _send(
          () => _client.delete(_uri(path), headers: _headers()),
        );
  ```

  3c. Timeout in `_guard`. Replace:

  ```dart
      try {
        return await request();
      } on http.ClientException catch (e) {
  ```

  with:

  ```dart
      try {
        return await request().timeout(timeout);
      } on TimeoutException {
        throw const ApiTimeoutException('Request timed out');
      } on http.ClientException catch (e) {
  ```

  3d. Rewrite `uploadFiles` so it is rebuilt per attempt and flows through `_send` (replace the whole method from Task 10):

  ```dart
    /// Multipart upload (proof photos). Works on web AND native because XFile
    /// abstracts away the dart:io File and we only use readAsBytes().
    ///
    /// The request is rebuilt inside [_send]'s retry closure because a
    /// MultipartRequest cannot be sent twice — this gives uploads the same
    /// 401-refresh-retry behaviour as every other call.
    Future<dynamic> uploadFiles(
      String path,
      List<XFile> files, {
      String field = 'images',
      Map<String, String>? fields,
    }) async {
      // Read the payload once, up front.
      final parts = <({List<int> bytes, String name, MediaType type})>[];
      for (final f in files) {
        final bytes = await f.readAsBytes();
        final mime = f.mimeType ?? 'application/octet-stream';
        final split = mime.split('/');
        parts.add((
          bytes: bytes,
          name: f.name,
          type: split.length == 2
              ? MediaType(split[0], split[1])
              : MediaType('application', 'octet-stream'),
        ));
      }

      Future<http.Response> sendOnce() async {
        final request = http.MultipartRequest('POST', _uri(path))
          ..headers.addAll(_headers(json: false)); // fresh token on retry
        fields?.forEach((k, v) => request.fields[k] = v);
        for (final p in parts) {
          request.files.add(http.MultipartFile.fromBytes(
            field,
            p.bytes,
            filename: p.name,
            contentType: p.type,
          ));
        }
        final streamed = await _client.send(request);
        return http.Response.fromStream(streamed);
      }

      return _send(sendOnce);
    }
  ```

  3e. Single-flight refresh with rotated-token persistence. Replace the whole `_refresh` method from Task 10 with:

  ```dart
    Completer<bool>? _refreshCompleter;

    /// Single-flight: concurrent 401s share one in-flight refresh request.
    Future<bool> _refresh() {
      final inFlight = _refreshCompleter;
      if (inFlight != null) return inFlight.future;
      final completer = Completer<bool>();
      _refreshCompleter = completer;
      () async {
        try {
          completer.complete(await _doRefresh());
        } catch (e, st) {
          completer.completeError(e, st);
        } finally {
          _refreshCompleter = null;
        }
      }();
      return completer.future;
    }

    Future<bool> _doRefresh() async {
      final refresh = tokens.refreshToken;
      if (refresh == null) return false;
      // _guard maps a network failure / timeout during refresh to a typed
      // exception which propagates: a transient outage must NOT kill the
      // session.
      final resp = await _guard(() => _client.post(
            _uri('/auth/token/refresh/'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh': refresh}),
          ));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body);
        await tokens.save(
          access: data['access'] as String,
          // SimpleJWT with ROTATE_REFRESH_TOKENS returns a new refresh token;
          // persist it, otherwise keep the current one.
          refresh: (data['refresh'] ?? refresh) as String,
        );
        return true;
      }
      await tokens.clear();
      return false;
    }
  ```

- [ ] **Step 4: Run tests to verify they pass**

  ```
  flutter test test/core/api_client_reliability_test.dart test/core/api_client_test.dart
  ```

  Expected: `All tests passed!` (12 tests total). Also run `flutter analyze` → `No issues found!`

- [ ] **Step 5: Commit**

  ```
  git add mobile/lib/core/api_client.dart mobile/test/core/api_client_reliability_test.dart
  git commit -m "core: 15s request timeouts, single-flight token refresh, upload 401 retry"
  ```

---

### Task 12: Auth invalidation seam — `ApiClient.authFailures` + centralized logout teardown

**Files:**
- Modify: `lib/core/api_client.dart` (add `authFailures` broadcast stream, fire on dead session)
- Modify: `lib/providers/auth_provider.dart` (subscribe to `authFailures`; `beforeLogout` hook; `logout()` choreography; bootstrap no longer nukes tokens on transient errors)
- Modify: `lib/main.dart` (create providers eagerly, wire `beforeLogout`)
- Modify: `lib/screens/profile_screen.dart` (lines 125–134: logout button now only calls `auth.logout()`)
- Test: `test/providers/auth_provider_test.dart`

**Interfaces:**
- Consumes: Task 11 `ApiClient` (`_doRefresh`), `NotificationsProvider.stopPolling()/disconnectRealtime()` (existing, `lib/providers/notifications_provider.dart:37-41,110-113`).
- Produces:
  ```dart
  // ApiClient
  Stream<void> get authFailures; // broadcast; fires when refresh fails => session dead

  // AuthProvider
  Future<void> Function()? beforeLogout; // teardown hook wired in main.dart
  Future<void> logout(); // awaits beforeLogout (push/realtime/polling teardown) THEN clears tokens
  ```

**Steps:**

- [ ] **Step 1: Write the failing tests** — `test/providers/auth_provider_test.dart`:

  ```dart
  import 'dart:convert';

  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/core/api_client.dart';
  import 'package:terrajobs/models/user.dart';
  import 'package:terrajobs/providers/auth_provider.dart';
  import 'package:http/http.dart' as http;
  import 'package:http/testing.dart';

  import '../helpers/test_stubs.dart';

  class _RecordingTokenStore extends FakeTokenStore {
    _RecordingTokenStore(this.log);
    final List<String> log;

    @override
    Future<void> clear() async {
      log.add('tokens.clear');
      await super.clear();
    }
  }

  AppUser _user() =>
      AppUser(id: 1, phone: '+998900000000', role: 'worker', firstName: 'T');

  void main() {
    test('a dead session (failed refresh) logs the user out via authFailures',
        () async {
      final tokens = FakeTokenStore()
        ..accessToken = 'dead'
        ..refreshToken = 'dead-r';
      final api = ApiClient(tokens, client: MockClient((request) async {
        // Every call, including the refresh, is rejected.
        return http.Response(jsonEncode({'detail': 'nope'}), 401);
      }));
      final auth = AuthProvider(api, tokens)..user = _user();
      var notified = false;
      auth.addListener(() => notified = true);

      await expectLater(api.get('/me/'), throwsA(isA<AuthException>()));
      // Let the broadcast stream deliver.
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(auth.user, isNull);
      expect(notified, isTrue);
    });

    test('logout runs teardown BEFORE clearing tokens', () async {
      final order = <String>[];
      final tokens = _RecordingTokenStore(order)
        ..accessToken = 'a'
        ..refreshToken = 'r';
      final api = ApiClient(tokens,
          client: MockClient((_) async => http.Response('{}', 200)));
      final auth = AuthProvider(api, tokens)
        ..user = _user()
        ..beforeLogout = () async => order.add('teardown');

      await auth.logout();

      expect(order, ['teardown', 'tokens.clear']);
      expect(auth.user, isNull);
      expect(tokens.accessToken, isNull);
    });

    test('a teardown failure never blocks logout', () async {
      final tokens = FakeTokenStore()
        ..accessToken = 'a'
        ..refreshToken = 'r';
      final api = ApiClient(tokens,
          client: MockClient((_) async => http.Response('{}', 200)));
      final auth = AuthProvider(api, tokens)
        ..user = _user()
        ..beforeLogout = () async => throw Exception('push server down');

      await auth.logout();

      expect(auth.user, isNull);
      expect(tokens.accessToken, isNull);
    });
  }
  ```

- [ ] **Step 2: Run tests to verify they fail**

  ```
  flutter test test/providers/auth_provider_test.dart
  ```

  Expected: `Error: The getter 'beforeLogout' isn't defined for the class 'AuthProvider'.` → `Compilation failed`. (After stubbing the field alone, test 1 would fail with `Expected: null Actual: <Instance of 'AppUser'>` because nothing listens to authFailures yet.)

- [ ] **Step 3: Add the stream to `lib/core/api_client.dart`**

  3a. Immediately after the `timeout` field declaration, add:

  ```dart
    final _authFailures = StreamController<void>.broadcast();

    /// Fires when the refresh token is rejected — the session is dead and the
    /// app must drop to the login screen. AuthProvider listens here.
    Stream<void> get authFailures => _authFailures.stream;
  ```

  3b. In `_doRefresh`, replace the failure tail:

  ```dart
      await tokens.clear();
      return false;
  ```

  with:

  ```dart
      await tokens.clear();
      _authFailures.add(null);
      return false;
  ```

- [ ] **Step 4: Rewrite `lib/providers/auth_provider.dart`** (complete file):

  ```dart
  import 'dart:async';

  import 'package:flutter/foundation.dart';

  import '../core/api_client.dart';
  import '../core/token_store.dart';
  import '../models/user.dart';

  class AuthProvider extends ChangeNotifier {
    AuthProvider(this.api, this.tokens) {
      _authFailSub = api.authFailures.listen((_) => _onSessionDead());
    }

    final ApiClient api;
    final TokenStore tokens;
    late final StreamSubscription<void> _authFailSub;

    AppUser? user;
    bool loading = true;

    /// Teardown hook run before tokens are cleared on logout / dead session:
    /// unregister push, disconnect realtime, stop polling. Wired in main.dart
    /// (AuthProvider cannot depend on NotificationsProvider directly).
    Future<void> Function()? beforeLogout;

    bool get isAuthenticated => user != null;

    /// Called on app start: load saved tokens and fetch the current user.
    Future<void> bootstrap() async {
      await tokens.load();
      if (tokens.hasToken) {
        try {
          final data = await api.get('/me/');
          user = AppUser.fromJson(data);
        } on AuthException {
          // Session is genuinely dead — ApiClient already cleared the tokens.
        } catch (_) {
          // Transient network/server problem on cold start: keep the tokens
          // so the next launch can try again; show the login screen for now.
        }
      }
      loading = false;
      notifyListeners();
    }

    Future<void> login(String phone, String password) async {
      final data = await api.post('/auth/login/',
          body: {'phone': phone, 'password': password});
      await tokens.save(access: data['access'], refresh: data['refresh']);
      user = AppUser.fromJson(data['user']);
      notifyListeners();
    }

    Future<void> register({
      required String phone,
      required String password,
      required String role,
      String firstName = '',
    }) async {
      final data = await api.post('/auth/register/', body: {
        'phone': phone,
        'password': password,
        'role': role,
        'first_name': firstName,
      });
      await tokens.save(access: data['access'], refresh: data['refresh']);
      user = AppUser.fromJson(data['user']);
      notifyListeners();
    }

    Future<void> refreshUser() async {
      final data = await api.get('/me/');
      user = AppUser.fromJson(data);
      notifyListeners();
    }

    /// Worker: update daily rate / profile.
    Future<void> updateWorkerProfile(Map<String, dynamic> body) async {
      await api.patch('/me/worker-profile/', body: body);
      await refreshUser();
    }

    /// Worker: run myID verification (stub on the backend for now).
    Future<void> verifyMyId() async {
      await api.post('/me/verify-myid/', body: {'code': 'dev'});
      await refreshUser();
    }

    /// Full logout choreography: teardown (push unregister, realtime
    /// disconnect, polling stop) FIRST, then clear tokens, then notify.
    Future<void> logout() async {
      await _teardown();
      await tokens.clear();
      user = null;
      notifyListeners();
    }

    /// The refresh token was rejected server-side. ApiClient has already
    /// cleared the tokens; mirror that in UI state and stop background work.
    Future<void> _onSessionDead() async {
      if (user == null) return;
      await _teardown();
      user = null;
      loading = false;
      notifyListeners();
    }

    Future<void> _teardown() async {
      try {
        await beforeLogout?.call();
      } catch (e) {
        if (kDebugMode) debugPrint('[Auth] logout teardown failed: $e');
      }
    }

    @override
    void dispose() {
      _authFailSub.cancel();
      super.dispose();
    }
  }
  ```

- [ ] **Step 5: Wire the hook in `lib/main.dart`** — replace the current `main()` (lines 17–34):

  ```dart
  void main() {
    final tokens = TokenStore();
    final api = ApiClient(tokens);

    runApp(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider(api, tokens)..bootstrap()),
          ChangeNotifierProvider(create: (_) => JobsProvider(api)),
          ChangeNotifierProvider(create: (_) => WalletProvider(api)),
          ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
        child: const TerraJobsApp(),
      ),
    );
  }
  ```

  with:

  ```dart
  void main() {
    final tokens = TokenStore();
    final api = ApiClient(tokens);
    // App-lifetime singletons created eagerly so they can be cross-wired.
    final notifications = NotificationsProvider(api);
    final auth = AuthProvider(api, tokens)
      ..beforeLogout = () async {
        // Push unregister + realtime disconnect must run BEFORE the tokens
        // are cleared, while the API calls can still authenticate.
        notifications.stopPolling();
        notifications.disconnectRealtime();
      }
      ..bootstrap();

    runApp(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider(create: (_) => JobsProvider(api)),
          ChangeNotifierProvider(create: (_) => WalletProvider(api)),
          ChangeNotifierProvider<NotificationsProvider>.value(
              value: notifications),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
        child: const TerraJobsApp(),
      ),
    );
  }
  ```

- [ ] **Step 6: Simplify the logout button in `lib/screens/profile_screen.dart`** — replace (lines 125–134):

  ```dart
          OutlinedButton.icon(
            onPressed: () {
              final notifications = context.read<NotificationsProvider>();
              notifications.disconnectRealtime();
              notifications.stopPolling();
              auth.logout();
            },
            icon: const Icon(Icons.logout),
            label: Text(L10n.t(context, 'log_out')),
          ),
  ```

  with:

  ```dart
          OutlinedButton.icon(
            onPressed: auth.logout,
            icon: const Icon(Icons.logout),
            label: Text(L10n.t(context, 'log_out')),
          ),
  ```

  and delete the now-unused import at line 7:

  ```dart
  import '../providers/notifications_provider.dart';
  ```

- [ ] **Step 7: Run tests + analyzer**

  ```
  flutter test test/providers/auth_provider_test.dart test/core/
  flutter analyze
  ```

  Expected: `All tests passed!` and `No issues found!`

- [ ] **Step 8: Commit**

  ```
  git add mobile/lib/core/api_client.dart mobile/lib/providers/auth_provider.dart mobile/lib/main.dart mobile/lib/screens/profile_screen.dart mobile/test/providers/auth_provider_test.dart
  git commit -m "core: authFailures stream + centralized logout teardown in AuthProvider"
  ```

---

### Task 13: `ReconnectingSocket` base class

**Files:**
- Create: `lib/core/reconnecting_socket.dart`
- Create: `test/helpers/fake_socket.dart`
- Modify: `pubspec.yaml` (add `fake_async` to dev_dependencies — it is already in pubspec.lock as a transitive dep of flutter_test, v1.3.3; declaring it silences `depend_on_referenced_packages`)
- Test: `test/core/reconnecting_socket_test.dart`

**Interfaces:**
- Consumes: `package:web_socket_channel/web_socket_channel.dart` 3.0.3 (`abstract interface class WebSocketChannel` with `stream`, `sink`, `ready`, `closeCode`; static `WebSocketChannel.connect(Uri, {Iterable<String>? protocols})`).
- Produces (locked contract, plus two documented extras):
  ```dart
  enum SocketState { disconnected, connecting, connected }
  typedef UriBuilder = Future<Uri?> Function();
  typedef WebSocketConnector = WebSocketChannel Function(Uri uri);
  class ReconnectingSocket {
    ReconnectingSocket({required UriBuilder buildUri, WebSocketConnector? connector,
        Duration heartbeatInterval = const Duration(seconds: 25),
        Duration pongTimeout = const Duration(seconds: 10)});
    Stream<Map<String, dynamic>> get frames;
    Stream<SocketState> get state;
    SocketState get currentState;
    void Function()? onReconnected;
    int? lastCloseCode;          // EXTRA: close code of the last drop (4401 detection, Task 14)
    void connect();
    Future<void> disconnect();
    bool send(Map<String, dynamic> frame);
    void dispose();              // EXTRA: closes internal stream controllers
    static Duration backoffDelay(int attempt, double unitRandom); // pure, @visibleForTesting
  }
  // test/helpers/fake_socket.dart
  class FakeWebSocketChannel implements WebSocketChannel {
    StreamController<dynamic> incoming; List<String> sent; Completer<void> readyCompleter;
    void serverSends(Map<String, dynamic> frame); void serverCloses(int code);
  }
  class FakeConnector { List<FakeWebSocketChannel> channels; List<Uri> uris; WebSocketChannel call(Uri uri); }
  ```

**Steps:**

- [ ] **Step 1: Declare fake_async** — in `pubspec.yaml`, replace:

  ```yaml
  dev_dependencies:
    flutter_lints: ^4.0.0
    flutter_test:
      sdk: flutter
  ```

  with:

  ```yaml
  dev_dependencies:
    fake_async: ^1.3.1     # deterministic timer control in socket tests
    flutter_lints: ^4.0.0
    flutter_test:
      sdk: flutter
  ```

  Then run `flutter pub get` (resolves to the already-locked 1.3.3; pubspec.lock's dependency line for fake_async flips from `transitive` to `direct dev`).

- [ ] **Step 2: Create `test/helpers/fake_socket.dart`** (complete file):

  ```dart
  import 'dart:async';
  import 'dart:convert';

  import 'package:web_socket_channel/web_socket_channel.dart';

  /// Minimal in-memory WebSocketChannel: a StreamController plays the server
  /// side and a list records everything the client sends.
  class FakeWebSocketChannel implements WebSocketChannel {
    final incoming = StreamController<dynamic>();
    final sent = <String>[];
    final readyCompleter = Completer<void>();
    bool closedByClient = false;

    @override
    int? closeCode;

    @override
    String? closeReason;

    @override
    String? get protocol => null;

    @override
    Future<void> get ready => readyCompleter.future;

    @override
    Stream<dynamic> get stream => incoming.stream;

    @override
    late final WebSocketSink sink = _FakeWebSocketSink(this);

    /// Simulate the server pushing a JSON frame.
    void serverSends(Map<String, dynamic> frame) =>
        incoming.add(jsonEncode(frame));

    /// Simulate the server closing the connection with [code].
    void serverCloses(int code) {
      closeCode = code;
      incoming.close();
    }

    // StreamChannel plumbing (cast/changeSink/pipe/transform/...) is never
    // used by ReconnectingSocket.
    @override
    dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  }

  class _FakeWebSocketSink implements WebSocketSink {
    _FakeWebSocketSink(this._channel);
    final FakeWebSocketChannel _channel;

    @override
    void add(dynamic data) => _channel.sent.add(data as String);

    @override
    void addError(Object error, [StackTrace? stackTrace]) {}

    @override
    Future<dynamic> addStream(Stream<dynamic> stream) => stream.forEach(add);

    @override
    Future<dynamic> close([int? closeCode, String? closeReason]) async {
      _channel.closedByClient = true;
      if (!_channel.incoming.isClosed) {
        await _channel.incoming.close();
      }
    }

    @override
    Future<dynamic> get done => _channel.incoming.done;
  }

  /// Injectable [WebSocketConnector] that hands out fresh fakes and records
  /// every URI it was asked to connect to.
  class FakeConnector {
    final channels = <FakeWebSocketChannel>[];
    final uris = <Uri>[];

    WebSocketChannel call(Uri uri) {
      uris.add(uri);
      final channel = FakeWebSocketChannel();
      channels.add(channel);
      return channel;
    }
  }
  ```

- [ ] **Step 3: Write the failing tests** — `test/core/reconnecting_socket_test.dart`:

  ```dart
  import 'dart:convert';

  import 'package:fake_async/fake_async.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/core/reconnecting_socket.dart';

  import '../helpers/fake_socket.dart';

  void main() {
    final wsUri = Uri.parse('ws://test/ws/user/?token=t');

    test('connects, forwards frames, pings on interval, pong keeps it alive',
        () {
      fakeAsync((async) {
        final connector = FakeConnector();
        final socket = ReconnectingSocket(
          buildUri: () async => wsUri,
          connector: connector.call,
        );
        final frames = <Map<String, dynamic>>[];
        socket.frames.listen(frames.add);
        final states = <SocketState>[];
        socket.state.listen(states.add);

        expect(socket.send({'type': 'ping'}), isFalse); // not connected yet

        socket.connect();
        async.flushMicrotasks();
        expect(connector.uris, [wsUri]);
        expect(socket.currentState, SocketState.connecting);

        connector.channels.single.readyCompleter.complete();
        async.flushMicrotasks();
        expect(socket.currentState, SocketState.connected);

        connector.channels.single.serverSends({'type': 'connected'});
        async.flushMicrotasks();
        expect(frames, [
          {'type': 'connected'}
        ]);

        // Heartbeat fires at 25s.
        async.elapse(const Duration(seconds: 25));
        expect(connector.channels.single.sent,
            [jsonEncode({'type': 'ping'})]);

        // Server answers within the 10s pong window: stays connected.
        connector.channels.single.serverSends({'type': 'pong'});
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 11));
        expect(socket.currentState, SocketState.connected);

        expect(states, [SocketState.connecting, SocketState.connected]);
        socket.disconnect();
        async.flushMicrotasks();
        expect(socket.currentState, SocketState.disconnected);
      });
    });

    test('send returns true only while connected', () {
      fakeAsync((async) {
        final connector = FakeConnector();
        final socket = ReconnectingSocket(
          buildUri: () async => wsUri,
          connector: connector.call,
        );
        socket.connect();
        async.flushMicrotasks();
        connector.channels.single.readyCompleter.complete();
        async.flushMicrotasks();

        expect(socket.send({'type': 'ping'}), isTrue);
        expect(connector.channels.single.sent,
            [jsonEncode({'type': 'ping'})]);

        socket.disconnect();
        async.flushMicrotasks();
        expect(socket.send({'type': 'ping'}), isFalse);
      });
    });

    test('missing pong tears down and reconnects; onReconnected fires', () {
      fakeAsync((async) {
        final connector = FakeConnector();
        var reconnects = 0;
        final socket = ReconnectingSocket(
          buildUri: () async => wsUri,
          connector: connector.call,
        )..onReconnected = () => reconnects++;

        socket.connect();
        async.flushMicrotasks();
        connector.channels[0].readyCompleter.complete();
        async.flushMicrotasks();
        expect(socket.currentState, SocketState.connected);
        expect(reconnects, 0); // first connect is not a REconnect

        // Ping at t=25s, then 10s of silence -> watchdog kills the socket.
        async.elapse(const Duration(seconds: 25));
        async.elapse(const Duration(seconds: 10));
        expect(socket.currentState, SocketState.disconnected);

        // Attempt 0 backoff is at most 1s.
        async.elapse(const Duration(seconds: 1));
        async.flushMicrotasks();
        expect(connector.channels, hasLength(2));
        connector.channels[1].readyCompleter.complete();
        async.flushMicrotasks();
        expect(socket.currentState, SocketState.connected);
        expect(reconnects, 1);

        socket.disconnect();
      });
    });

    test('server close records the close code and reconnects', () {
      fakeAsync((async) {
        final connector = FakeConnector();
        final socket = ReconnectingSocket(
          buildUri: () async => wsUri,
          connector: connector.call,
        );
        socket.connect();
        async.flushMicrotasks();
        connector.channels[0].readyCompleter.complete();
        async.flushMicrotasks();

        connector.channels[0].serverCloses(4401);
        async.flushMicrotasks();
        expect(socket.lastCloseCode, 4401);
        expect(socket.currentState, SocketState.disconnected);

        async.elapse(const Duration(seconds: 1)); // attempt-0 retry
        async.flushMicrotasks();
        expect(connector.channels, hasLength(2));

        socket.disconnect();
      });
    });

    test('buildUri returning null leaves the socket disconnected', () {
      fakeAsync((async) {
        final connector = FakeConnector();
        final socket = ReconnectingSocket(
          buildUri: () async => null,
          connector: connector.call,
        );
        socket.connect();
        async.flushMicrotasks();
        expect(socket.currentState, SocketState.disconnected);
        async.elapse(const Duration(minutes: 2));
        expect(connector.channels, isEmpty); // no retry storm without a token
        expect(socket.send({'type': 'ping'}), isFalse);
      });
    });

    test('backoff schedule: exponential, capped at 30s, jitter within bounds',
        () {
      // unitRandom = 1.0 gives the cap for each attempt: 1,2,4,8,16,30,30...
      expect(ReconnectingSocket.backoffDelay(0, 1),
          const Duration(seconds: 1));
      expect(ReconnectingSocket.backoffDelay(1, 1),
          const Duration(seconds: 2));
      expect(ReconnectingSocket.backoffDelay(2, 1),
          const Duration(seconds: 4));
      expect(ReconnectingSocket.backoffDelay(3, 1),
          const Duration(seconds: 8));
      expect(ReconnectingSocket.backoffDelay(4, 1),
          const Duration(seconds: 16));
      expect(ReconnectingSocket.backoffDelay(5, 1),
          const Duration(seconds: 30));
      expect(ReconnectingSocket.backoffDelay(50, 1),
          const Duration(seconds: 30));
      // unitRandom = 0.0 gives the 250ms jitter floor.
      expect(ReconnectingSocket.backoffDelay(0, 0),
          const Duration(milliseconds: 250));
      // Full jitter always lands inside [250ms, cap].
      for (var attempt = 0; attempt < 8; attempt++) {
        for (final r in [0.0, 0.25, 0.5, 0.75, 1.0]) {
          final d = ReconnectingSocket.backoffDelay(attempt, r);
          expect(d, greaterThanOrEqualTo(const Duration(milliseconds: 250)));
          expect(d, lessThanOrEqualTo(const Duration(seconds: 30)));
        }
      }
    });
  }
  ```

- [ ] **Step 4: Run tests to verify they fail**

  ```
  flutter test test/core/reconnecting_socket_test.dart
  ```

  Expected: `Error: Error when reading '.../lib/core/reconnecting_socket.dart': No such file or directory` → `Compilation failed`.

- [ ] **Step 5: Create `lib/core/reconnecting_socket.dart`** (complete file):

  ```dart
  import 'dart:async';
  import 'dart:convert';
  import 'dart:math';

  import 'package:flutter/foundation.dart';
  import 'package:web_socket_channel/status.dart' as ws_status;
  import 'package:web_socket_channel/web_socket_channel.dart';

  enum SocketState { disconnected, connecting, connected }

  /// Builds the URI to connect to. Returning null means "don't connect"
  /// (typically: no auth token available).
  typedef UriBuilder = Future<Uri?> Function();

  /// Injectable channel factory so tests can substitute a fake transport.
  typedef WebSocketConnector = WebSocketChannel Function(Uri uri);

  /// A self-healing websocket:
  ///  * capped exponential backoff (1,2,4,8,16,30s) with full jitter,
  ///  * heartbeat ping every [heartbeatInterval] with a pong watchdog —
  ///    [pongTimeout] of silence after a ping forces a reconnect,
  ///  * [onReconnected] resync hook after every successful RE-connect,
  ///  * [state] stream for connection-status UI.
  class ReconnectingSocket {
    ReconnectingSocket({
      required this.buildUri,
      WebSocketConnector? connector,
      this.heartbeatInterval = const Duration(seconds: 25),
      this.pongTimeout = const Duration(seconds: 10),
    }) : _connector = connector ?? WebSocketChannel.connect;

    final UriBuilder buildUri;
    final WebSocketConnector _connector;
    final Duration heartbeatInterval;
    final Duration pongTimeout;

    /// Called after every successful reconnect (not the first connect):
    /// resync whatever may have been missed while the socket was down.
    void Function()? onReconnected;

    /// Close code of the most recent connection drop (e.g. 4401 = the server
    /// rejected our token). Consulted by buildUri implementations to decide
    /// whether to refresh credentials before the next attempt.
    int? lastCloseCode;

    final _frames = StreamController<Map<String, dynamic>>.broadcast();
    final _stateController = StreamController<SocketState>.broadcast();
    final _random = Random();

    WebSocketChannel? _channel;
    StreamSubscription<dynamic>? _sub;
    Timer? _reconnectTimer;
    Timer? _heartbeat;
    Timer? _pongWatchdog;
    int _attempt = 0;
    int _generation = 0; // bumped by disconnect() to abandon in-flight opens
    bool _wantConnected = false;
    bool _hadConnected = false;
    SocketState _state = SocketState.disconnected;

    /// Decoded JSON frames from the server. Survives reconnects.
    Stream<Map<String, dynamic>> get frames => _frames.stream;

    /// Connection-state changes (for a "connecting…" pill in the UI).
    Stream<SocketState> get state => _stateController.stream;

    SocketState get currentState => _state;

    /// Open the connection (idempotent). Call after login / on resume.
    void connect() {
      _wantConnected = true;
      if (_channel != null || _state == SocketState.connecting) return;
      if (_reconnectTimer?.isActive ?? false) return;
      _open();
    }

    /// Tear the connection down and stop reconnecting (logout / app pause).
    Future<void> disconnect() async {
      _wantConnected = false;
      _generation++;
      _reconnectTimer?.cancel();
      _attempt = 0;
      _teardownChannel();
      _setState(SocketState.disconnected);
    }

    /// Send a JSON frame. Returns false (and drops the frame) when the
    /// socket isn't connected — callers decide whether to queue or ignore.
    bool send(Map<String, dynamic> frame) {
      final channel = _channel;
      if (_state != SocketState.connected || channel == null) return false;
      try {
        channel.sink.add(jsonEncode(frame));
        return true;
      } catch (_) {
        return false;
      }
    }

    void dispose() {
      disconnect();
      _frames.close();
      _stateController.close();
    }

    /// Full-jitter exponential backoff: attempt n waits a uniformly random
    /// duration in [250ms, min(2^n, 30)s]. Pure so tests can pin the bounds.
    @visibleForTesting
    static Duration backoffDelay(int attempt, double unitRandom) {
      final capSeconds = (1 << attempt.clamp(0, 5)).clamp(1, 30);
      const floorMs = 250;
      final capMs = capSeconds * 1000;
      return Duration(
          milliseconds: floorMs + (unitRandom * (capMs - floorMs)).round());
    }

    Future<void> _open() async {
      if (!_wantConnected || _channel != null) return;
      final gen = _generation;
      _setState(SocketState.connecting);

      Uri? uri;
      try {
        uri = await buildUri();
      } catch (_) {
        uri = null;
      }
      if (gen != _generation || !_wantConnected) return;
      if (uri == null) {
        // No token: stay quiet. connect() will be called again after login.
        _setState(SocketState.disconnected);
        return;
      }

      final WebSocketChannel channel;
      try {
        channel = _connector(uri);
      } catch (_) {
        _scheduleReconnect();
        return;
      }
      _channel = channel;

      try {
        await channel.ready;
      } catch (_) {
        if (gen == _generation) _scheduleReconnect();
        return;
      }
      if (gen != _generation || !_wantConnected) return;

      _attempt = 0;
      _sub = channel.stream.listen(
        _onData,
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
      final isReconnect = _hadConnected;
      _hadConnected = true;
      _setState(SocketState.connected);
      _startHeartbeat();
      if (isReconnect) onReconnected?.call();
    }

    void _onData(dynamic raw) {
      _pongWatchdog?.cancel(); // any traffic proves the link is alive
      try {
        final decoded = jsonDecode(raw as String);
        if (decoded is Map<String, dynamic>) _frames.add(decoded);
      } catch (e) {
        if (kDebugMode) debugPrint('[Socket] bad frame: $e');
      }
    }

    void _startHeartbeat() {
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(heartbeatInterval, (_) {
        if (!send({'type': 'ping'})) return;
        _pongWatchdog?.cancel();
        _pongWatchdog = Timer(pongTimeout, () {
          // Silence since our ping: the connection is dead but the OS
          // hasn't noticed. Force the issue.
          _scheduleReconnect();
        });
      });
    }

    void _scheduleReconnect() {
      lastCloseCode = _channel?.closeCode;
      _teardownChannel();
      if (!_wantConnected) {
        _setState(SocketState.disconnected);
        return;
      }
      if (_reconnectTimer?.isActive ?? false) return;
      _setState(SocketState.disconnected);
      final delay = backoffDelay(_attempt, _random.nextDouble());
      _attempt++;
      _reconnectTimer = Timer(delay, _open);
    }

    void _teardownChannel() {
      _heartbeat?.cancel();
      _pongWatchdog?.cancel();
      _sub?.cancel();
      _sub = null;
      try {
        _channel?.sink.close(ws_status.normalClosure);
      } catch (_) {}
      _channel = null;
    }

    void _setState(SocketState s) {
      if (_state == s) return;
      _state = s;
      _stateController.add(s);
    }
  }
  ```

- [ ] **Step 6: Run tests to verify they pass**

  ```
  flutter test test/core/reconnecting_socket_test.dart
  ```

  Expected: `00:0X +6: All tests passed!` Also `flutter analyze` → `No issues found!`

- [ ] **Step 7: Commit**

  ```
  git add mobile/pubspec.yaml mobile/pubspec.lock mobile/lib/core/reconnecting_socket.dart mobile/test/helpers/fake_socket.dart mobile/test/core/reconnecting_socket_test.dart
  git commit -m "core: ReconnectingSocket base with heartbeat watchdog and jittered backoff"
  ```

---

### Task 14: Refactor `RealtimeService` onto `ReconnectingSocket` + reconnect resync

**Files:**
- Modify: `lib/core/api_client.dart` (expose `refreshTokens()`)
- Modify: `lib/core/realtime.dart` (RealtimeService body replaced; `RealtimeEvent` untouched)
- Modify: `lib/providers/notifications_provider.dart` (constructor injection + `onReconnected` wiring + `loadList(reset:)`)
- Test: `test/core/realtime_service_test.dart`

**Interfaces:**
- Consumes: Task 13 `ReconnectingSocket` (incl. `lastCloseCode`), Task 11 `ApiClient`, `FakeConnector`.
- Produces:
  ```dart
  // ApiClient
  Future<bool> refreshTokens(); // public wrapper over the single-flight _refresh

  // RealtimeService — constructor now takes the ApiClient (call sites updated in this task);
  // public surface used by NotificationsProvider is preserved:
  RealtimeService(ApiClient api, {WebSocketConnector? connector})
  Stream<RealtimeEvent> get events;
  Stream<SocketState> get state;   // NEW: for the "ulanmoqda…" pill (Phase B)
  bool get isConnected;
  void Function()? onReconnected;  // NEW
  void connect(); void disconnect(); void dispose();

  // NotificationsProvider
  NotificationsProvider(ApiClient api, {RealtimeService? realtime, PushService? push})
  Future<void> loadList({bool reset = false})
  ```

**Steps:**

- [ ] **Step 1: Write the failing tests** — `test/core/realtime_service_test.dart`:

  ```dart
  import 'dart:convert';

  import 'package:fake_async/fake_async.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/core/api_client.dart';
  import 'package:terrajobs/core/realtime.dart';
  import 'package:terrajobs/providers/notifications_provider.dart';
  import 'package:http/http.dart' as http;
  import 'package:http/testing.dart';

  import '../helpers/fake_socket.dart';
  import '../helpers/test_stubs.dart';

  void main() {
    test('reconnect resyncs unread count and the notification list', () {
      fakeAsync((async) {
        final calls = <String>[];
        final client = MockClient((request) async {
          calls.add(request.url.path);
          if (request.url.path == '/api/notifications/unread-count/') {
            return http.Response(jsonEncode({'unread': 3}), 200);
          }
          return http.Response(jsonEncode([]), 200);
        });
        final tokens = FakeTokenStore()
          ..accessToken = 'tok'
          ..refreshToken = 'r';
        final api = ApiClient(tokens, client: client);
        final connector = FakeConnector();
        final realtime = RealtimeService(api, connector: connector.call);
        final provider = NotificationsProvider(api, realtime: realtime);

        realtime.connect();
        async.flushMicrotasks();
        connector.channels[0].readyCompleter.complete();
        async.flushMicrotasks();
        expect(realtime.isConnected, isTrue);
        expect(calls, isEmpty); // first connect: no resync needed

        // Connection drops...
        connector.channels[0].serverCloses(1006);
        async.elapse(const Duration(seconds: 31));
        async.flushMicrotasks();
        expect(connector.channels, hasLength(2));

        // ...and comes back: the provider resyncs missed state.
        connector.channels[1].readyCompleter.complete();
        async.flushMicrotasks();
        expect(calls, contains('/api/notifications/unread-count/'));
        expect(calls, contains('/api/notifications/'));
        expect(provider.unread, 3);

        provider.dispose();
      });
    });

    test('4401 close refreshes the token exactly once before reconnecting',
        () {
      fakeAsync((async) {
        var refreshCalls = 0;
        final client = MockClient((request) async {
          if (request.url.path == '/api/auth/token/refresh/') {
            refreshCalls++;
            return http.Response(
                jsonEncode({'access': 'new', 'refresh': 'r2'}), 200);
          }
          if (request.url.path == '/api/notifications/unread-count/') {
            return http.Response(jsonEncode({'unread': 0}), 200);
          }
          return http.Response(jsonEncode([]), 200);
        });
        final tokens = FakeTokenStore()
          ..accessToken = 'old'
          ..refreshToken = 'r1';
        final api = ApiClient(tokens, client: client);
        final connector = FakeConnector();
        final realtime = RealtimeService(api, connector: connector.call);

        realtime.connect();
        async.flushMicrotasks();
        expect(connector.uris[0].queryParameters['token'], 'old');
        connector.channels[0].readyCompleter.complete();
        async.flushMicrotasks();

        // The server rejects the now-expired token mid-session.
        connector.channels[0].serverCloses(4401);
        async.elapse(const Duration(seconds: 31));
        async.flushMicrotasks();

        expect(refreshCalls, 1);
        expect(connector.uris, hasLength(2));
        expect(connector.uris[1].queryParameters['token'], 'new');
        expect(tokens.refreshToken, 'r2'); // rotation persisted

        realtime.dispose();
      });
    });
  }
  ```

- [ ] **Step 2: Run tests to verify they fail**

  ```
  flutter test test/core/realtime_service_test.dart
  ```

  Expected: `Compilation failed` — `Error: Too many positional arguments` / `No named parameter with the name 'connector'` on `RealtimeService(api, connector: ...)` and `No named parameter with the name 'realtime'` on `NotificationsProvider`.

- [ ] **Step 3: Expose `refreshTokens()` on ApiClient** — in `lib/core/api_client.dart`, directly above the `Completer<bool>? _refreshCompleter;` line, add:

  ```dart
    /// Proactively refresh the JWT pair (e.g. before a websocket reconnect
    /// after the server closed with 4401). Single-flight with the implicit
    /// 401-retry refresh. Returns false when the session is dead.
    Future<bool> refreshTokens() => _refresh();
  ```

- [ ] **Step 4: Rewrite the service half of `lib/core/realtime.dart`.** Keep the file header comment and the entire `RealtimeEvent` class (lines 11–53) exactly as they are. Replace the imports block (lines 1–9):

  ```dart
  import 'dart:async';
  import 'dart:convert';

  import 'package:flutter/foundation.dart';
  import 'package:web_socket_channel/web_socket_channel.dart';
  import 'package:web_socket_channel/status.dart' as ws_status;

  import 'config.dart';
  import 'token_store.dart';
  ```

  with:

  ```dart
  import 'api_client.dart';
  import 'config.dart';
  import 'reconnecting_socket.dart';

  export 'reconnecting_socket.dart' show SocketState, WebSocketConnector;
  ```

  and replace everything from `class RealtimeService {` (line 58) to the end of the file with:

  ```dart
  /// Maintains a single authenticated websocket to `/ws/user/` on top of
  /// [ReconnectingSocket] and exposes a broadcast stream of [RealtimeEvent]s.
  ///
  /// If the previous connection was closed with 4401 (token rejected), the
  /// next attempt refreshes the JWT first via [ApiClient.refreshTokens].
  class RealtimeService {
    RealtimeService(this.api, {WebSocketConnector? connector}) {
      _socket = ReconnectingSocket(buildUri: _buildUri, connector: connector);
      _socket.onReconnected = () => onReconnected?.call();
    }

    final ApiClient api;
    late final ReconnectingSocket _socket;

    /// Fired after a dropped connection is re-established — listeners should
    /// resync state they may have missed (unread count, lists).
    void Function()? onReconnected;

    /// Listen here for live events. Survives reconnects.
    Stream<RealtimeEvent> get events =>
        _socket.frames.map((frame) => RealtimeEvent.fromJson(frame));

    /// Connection state, for status UI.
    Stream<SocketState> get state => _socket.state;

    bool get isConnected => _socket.currentState == SocketState.connected;

    /// Open the connection (idempotent). Call after login.
    void connect() => _socket.connect();

    /// Tear the connection down (e.g. on logout). Stops reconnect attempts.
    void disconnect() {
      _socket.disconnect();
    }

    Future<Uri?> _buildUri() async {
      if (_socket.lastCloseCode == 4401) {
        // The server rejected the last token: mint a fresh one first.
        _socket.lastCloseCode = null;
        try {
          await api.refreshTokens();
        } catch (_) {
          // Network hiccup during refresh — try with the old token; a second
          // 4401 will bring us back here.
        }
      }
      final token = api.tokens.accessToken;
      if (token == null) return null;
      return Uri.parse('${AppConfig.wsBase}/ws/user/?token=$token');
    }

    void dispose() {
      _socket.dispose();
    }
  }
  ```

- [ ] **Step 5: Update `lib/providers/notifications_provider.dart`.**

  5a. Replace the constructor (lines 12–16):

  ```dart
    NotificationsProvider(this.api)
        : _realtime = RealtimeService(api.tokens),
          _push = PushService(api) {
      _realtimeSub = _realtime.events.listen(_onRealtimeEvent);
    }
  ```

  with:

  ```dart
    NotificationsProvider(this.api, {RealtimeService? realtime, PushService? push})
        : _realtime = realtime ?? RealtimeService(api),
          _push = push ?? PushService(api) {
      _realtimeSub = _realtime.events.listen(_onRealtimeEvent);
      // After any reconnect, pull whatever we missed while offline.
      _realtime.onReconnected = () {
        refreshUnread();
        loadList(reset: true);
      };
    }
  ```

  5b. Replace `loadList` (lines 125–138):

  ```dart
    Future<void> loadList() async {
      loading = true;
      notifyListeners();
      try {
  ```

  with:

  ```dart
    Future<void> loadList({bool reset = false}) async {
      loading = true;
      if (reset) items = [];
      notifyListeners();
      try {
  ```

  (the `try` body and `finally` stay unchanged).

- [ ] **Step 6: Run tests + analyzer**

  ```
  flutter test test/core/realtime_service_test.dart test/core/ test/providers/
  flutter analyze
  ```

  Expected: `All tests passed!` and `No issues found!` (home_screen.dart's `import '../core/realtime.dart';` for `RealtimeEvent` still resolves — the class was not moved).

- [ ] **Step 7: Commit**

  ```
  git add mobile/lib/core/api_client.dart mobile/lib/core/realtime.dart mobile/lib/providers/notifications_provider.dart mobile/test/core/realtime_service_test.dart
  git commit -m "core: RealtimeService on ReconnectingSocket with 4401 token refresh + reconnect resync"
  ```

---

### Task 15: App lifecycle manager + auth-driven realtime bootstrap

**Files:**
- Create: `lib/core/lifecycle.dart`
- Modify: `lib/main.dart` (`TerraJobsApp` becomes stateful; owns `AppLifecycleManager`; auth-state listener starts/stops realtime+polling)
- Modify: `lib/providers/notifications_provider.dart` (add `pauseRealtime()` and `isPolling`)
- Modify: `lib/screens/home_screen.dart` (delete the `build`-time bootstrap at lines 25, 32–42; tabs reload on the `resumed` stream)
- Test: `test/core/lifecycle_test.dart`

**Interfaces:**
- Consumes: Task 12 `AuthProvider.isAuthenticated`/listener, Task 14 `NotificationsProvider(api, {realtime, push})`, `RealtimeService`, `FakeConnector`, `mockSecureStorage()`.
- Produces:
  ```dart
  // lib/core/lifecycle.dart
  class AppLifecycleManager with WidgetsBindingObserver {
    AppLifecycleManager({required void Function() onPause, required void Function() onResume});
    Stream<void> get resumed; // app-wide "came back to foreground" event
    void start(); void dispose();
  }
  // NotificationsProvider
  void pauseRealtime(); // socket-only disconnect: does NOT drop the FCM token
  bool get isPolling;
  ```
  `AppLifecycleManager` is exposed to the widget tree via `Provider<AppLifecycleManager>.value` wrapped around `MaterialApp` in `TerraJobsApp.build` — screens reach it with `context.read<AppLifecycleManager>()`.

**Steps:**

- [ ] **Step 1: Write the failing tests** — `test/core/lifecycle_test.dart`:

  ```dart
  import 'dart:convert';

  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/core/api_client.dart';
  import 'package:terrajobs/core/lifecycle.dart';
  import 'package:terrajobs/core/realtime.dart';
  import 'package:terrajobs/main.dart';
  import 'package:terrajobs/providers/auth_provider.dart';
  import 'package:terrajobs/providers/jobs_provider.dart';
  import 'package:terrajobs/providers/locale_provider.dart';
  import 'package:terrajobs/providers/notifications_provider.dart';
  import 'package:terrajobs/providers/theme_provider.dart';
  import 'package:terrajobs/providers/wallet_provider.dart';
  import 'package:http/http.dart' as http;
  import 'package:http/testing.dart';
  import 'package:provider/provider.dart';

  import '../helpers/fake_socket.dart';
  import '../helpers/test_stubs.dart';

  MockClient _backend() => MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/auth/login/') {
          return http.Response(
              jsonEncode({
                'access': 't',
                'refresh': 'r',
                'user': {
                  'id': 1,
                  'phone': '+998900000000',
                  'role': 'worker',
                  'first_name': 'T',
                },
              }),
              200);
        }
        if (path == '/api/notifications/unread-count/') {
          return http.Response(jsonEncode({'unread': 0}), 200);
        }
        if (path == '/api/wallet/') {
          return http.Response(
              jsonEncode({
                'available': '0',
                'reserved': '0',
                'total': '0',
                'meets_minimum': false,
              }),
              200);
        }
        // jobs feed, notifications list, ledger, categories...
        return http.Response(jsonEncode([]), 200);
      });

  void main() {
    testWidgets('AppLifecycleManager dispatches pause/resume + resumed stream',
        (tester) async {
      var pauses = 0;
      var resumes = 0;
      var resumedEvents = 0;
      final manager = AppLifecycleManager(
        onPause: () => pauses++,
        onResume: () => resumes++,
      )..start();
      manager.resumed.listen((_) => resumedEvents++);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(pauses, 1);
      expect(resumes, 0);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(resumes, 1);
      expect(resumedEvents, 1);

      manager.dispose();
    });

    testWidgets('realtime starts on login, pauses in background, resumes',
        (tester) async {
      mockSecureStorage();
      final tokens = FakeTokenStore();
      final api = ApiClient(tokens, client: _backend());
      final connector = FakeConnector();
      final notifications = NotificationsProvider(api,
          realtime: RealtimeService(api, connector: connector.call));
      final auth = AuthProvider(api, tokens)..loading = false;

      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider(create: (_) => JobsProvider(api)),
          ChangeNotifierProvider(create: (_) => WalletProvider(api)),
          ChangeNotifierProvider<NotificationsProvider>.value(
              value: notifications),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
        child: const TerraJobsApp(),
      ));
      await tester.pump();
      expect(notifications.isPolling, isFalse); // logged out: nothing runs

      await auth.login('+998900000000', 'pw');
      await tester.pump(); // rebuild into HomeScreen
      await tester.pump(); // post-frame tab loads
      expect(notifications.isPolling, isTrue);
      expect(connector.channels, isNotEmpty); // socket bootstrap happened

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(notifications.isPolling, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(notifications.isPolling, isTrue);

      // Leave the app "paused" so no periodic timers outlive the test.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
    });
  }
  ```

- [ ] **Step 2: Run tests to verify they fail**

  ```
  flutter test test/core/lifecycle_test.dart
  ```

  Expected: `Error: Error when reading '.../lib/core/lifecycle.dart': No such file or directory` → `Compilation failed`.

- [ ] **Step 3: Create `lib/core/lifecycle.dart`** (complete file):

  ```dart
  import 'dart:async';

  import 'package:flutter/widgets.dart';

  /// Observes app foreground/background transitions.
  ///
  /// * [onPause] — stop background work (polling, sockets).
  /// * [onResume] — restart it and refresh stale state.
  /// * [resumed] — app-wide broadcast that screens listen to for reloading
  ///   their data after the app returns to the foreground.
  class AppLifecycleManager with WidgetsBindingObserver {
    AppLifecycleManager({required this.onPause, required this.onResume});

    final void Function() onPause;
    final void Function() onResume;

    final _resumed = StreamController<void>.broadcast();

    Stream<void> get resumed => _resumed.stream;

    void start() => WidgetsBinding.instance.addObserver(this);

    void dispose() {
      WidgetsBinding.instance.removeObserver(this);
      _resumed.close();
    }

    @override
    void didChangeAppLifecycleState(AppLifecycleState state) {
      if (state == AppLifecycleState.paused) onPause();
      if (state == AppLifecycleState.resumed) {
        onResume();
        _resumed.add(null);
      }
    }
  }
  ```

- [ ] **Step 4: Add the pause seam to `lib/providers/notifications_provider.dart`** — right after the `disconnectRealtime` method (currently lines 37–41), add:

  ```dart
    /// Background pause: drop the socket but KEEP the push registration —
    /// system push is exactly what should keep working while backgrounded.
    void pauseRealtime() {
      _realtime.disconnect();
    }

    /// Whether the unread-count fallback poller is running (test seam).
    bool get isPolling => _poll != null;
  ```

- [ ] **Step 5: Make `TerraJobsApp` stateful and wire everything — `lib/main.dart`.**

  5a. Add imports after `import 'core/app_keys.dart';`:

  ```dart
  import 'core/lifecycle.dart';
  ```

  5b. Replace the class declaration and build-method opening. (This is the post-Task-3 shape of the class — Task 3 already deleted `_theme()` and switched `MaterialApp` to `AppTheme.light()/dark()`; if you see `_theme(` in `main.dart`, Task 3 has not landed yet — stop and run it first.)

  ```dart
  class TerraJobsApp extends StatelessWidget {
    const TerraJobsApp({super.key});

    @override
    Widget build(BuildContext context) {
  ```

  with:

  ```dart
  class TerraJobsApp extends StatefulWidget {
    const TerraJobsApp({super.key});

    @override
    State<TerraJobsApp> createState() => _TerraJobsAppState();
  }

  class _TerraJobsAppState extends State<TerraJobsApp> {
    late final AppLifecycleManager _lifecycle;
    late final AuthProvider _auth;
    late final NotificationsProvider _notifications;
    bool _realtimeStarted = false;

    @override
    void initState() {
      super.initState();
      _auth = context.read<AuthProvider>();
      _notifications = context.read<NotificationsProvider>();
      _lifecycle = AppLifecycleManager(onPause: _onPause, onResume: _onResume)
        ..start();
      _auth.addListener(_syncRealtimeToAuth);
      _syncRealtimeToAuth();
    }

    /// Realtime + polling follow the auth state (this replaces the old
    /// bootstrap inside HomeScreen.build).
    void _syncRealtimeToAuth() {
      final authed = _auth.isAuthenticated;
      if (authed && !_realtimeStarted) {
        _realtimeStarted = true;
        _notifications.connectRealtime();
        _notifications.startPolling();
      } else if (!authed && _realtimeStarted) {
        _realtimeStarted = false;
        _notifications.stopPolling();
        _notifications.pauseRealtime(); // full teardown ran in beforeLogout
      }
    }

    void _onPause() {
      if (!_realtimeStarted) return;
      _notifications.stopPolling();
      _notifications.pauseRealtime();
    }

    void _onResume() {
      if (!_realtimeStarted) return;
      _notifications.connectRealtime();
      _notifications.startPolling(); // startPolling() refreshes unread now
    }

    @override
    void dispose() {
      _auth.removeListener(_syncRealtimeToAuth);
      _lifecycle.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
  ```

  5c. Wrap the `MaterialApp` with the provider. Inside `build` (the opening was already emitted by 5b's replacement), replace:

  ```dart
      final themeMode = context.watch<ThemeProvider>().mode;
      return MaterialApp(
  ```

  with:

  ```dart
      final themeMode = context.watch<ThemeProvider>().mode;
      return Provider<AppLifecycleManager>.value(
        value: _lifecycle,
        child: MaterialApp(
  ```

  and at the end of `build`, replace the closing:

  ```dart
        },
      );
    }
  }
  ```

  with:

  ```dart
          },
        ),
      );
    }
  }
  ```

  (i.e. the `MaterialApp(...)` argument list closes with `),` inside the new `Provider.value(... child: ...)`.)

- [ ] **Step 6: Move the bootstrap out of `lib/screens/home_screen.dart` and add resume reloads.**

  6a. Add the import after `import '../core/realtime.dart';`:

  ```dart
  import '../core/lifecycle.dart';
  ```

  6b. Delete the bootstrap. Replace (lines 23–42):

  ```dart
  class _HomeScreenState extends State<HomeScreen> {
    int _index = 0;
    bool _pollingStarted = false;

    @override
    Widget build(BuildContext context) {
      final user = context.watch<AuthProvider>().user!;
      final isWorker = user.isWorker;

      if (!_pollingStarted) {
        _pollingStarted = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            final notifications = context.read<NotificationsProvider>();
            // Live websocket for instant updates + pop-ups; polling is a fallback.
            notifications.connectRealtime();
            notifications.startPolling();
          }
        });
      }
  ```

  with:

  ```dart
  class _HomeScreenState extends State<HomeScreen> {
    int _index = 0;

    @override
    Widget build(BuildContext context) {
      final user = context.watch<AuthProvider>().user!;
      final isWorker = user.isWorker;
  ```

  6c. `_FeedTabState`: reload on resume. Replace (lines 100–121):

  ```dart
  class _FeedTabState extends State<_FeedTab> {
    StreamSubscription<RealtimeEvent>? _rtSub;

    @override
    void initState() {
      super.initState();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<JobsProvider>().loadFeed();
        // Live-refresh the open-jobs feed whenever something changes server-side.
        _rtSub = context.read<NotificationsProvider>().events.listen((e) {
          if (mounted && e.isNotification) {
            context.read<JobsProvider>().loadFeed();
          }
        });
      });
    }

    @override
    void dispose() {
      _rtSub?.cancel();
      super.dispose();
    }
  ```

  with:

  ```dart
  class _FeedTabState extends State<_FeedTab> {
    StreamSubscription<RealtimeEvent>? _rtSub;
    StreamSubscription<void>? _resumeSub;

    @override
    void initState() {
      super.initState();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<JobsProvider>().loadFeed();
        // Live-refresh the open-jobs feed whenever something changes server-side.
        _rtSub = context.read<NotificationsProvider>().events.listen((e) {
          if (mounted && e.isNotification) {
            context.read<JobsProvider>().loadFeed();
          }
        });
        // Data may have gone stale while the app was backgrounded.
        _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
          if (mounted) context.read<JobsProvider>().loadFeed();
        });
      });
    }

    @override
    void dispose() {
      _rtSub?.cancel();
      _resumeSub?.cancel();
      super.dispose();
    }
  ```

  6d. `_MyJobsTabState`: same treatment. Replace (lines 158–179):

  ```dart
  class _MyJobsTabState extends State<_MyJobsTab> {
    StreamSubscription<RealtimeEvent>? _rtSub;

    @override
    void initState() {
      super.initState();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<JobsProvider>().loadMyJobs(widget.role);
        _rtSub = context.read<NotificationsProvider>().events.listen((e) {
          if (mounted && e.isNotification) {
            context.read<JobsProvider>().loadMyJobs(widget.role);
          }
        });
      });
    }

    @override
    void dispose() {
      _rtSub?.cancel();
      super.dispose();
    }
  ```

  with:

  ```dart
  class _MyJobsTabState extends State<_MyJobsTab> {
    StreamSubscription<RealtimeEvent>? _rtSub;
    StreamSubscription<void>? _resumeSub;

    @override
    void initState() {
      super.initState();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<JobsProvider>().loadMyJobs(widget.role);
        _rtSub = context.read<NotificationsProvider>().events.listen((e) {
          if (mounted && e.isNotification) {
            context.read<JobsProvider>().loadMyJobs(widget.role);
          }
        });
        _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
          if (mounted) context.read<JobsProvider>().loadMyJobs(widget.role);
        });
      });
    }

    @override
    void dispose() {
      _rtSub?.cancel();
      _resumeSub?.cancel();
      super.dispose();
    }
  ```

- [ ] **Step 7: Run tests + analyzer**

  ```
  flutter test test/core/lifecycle_test.dart
  flutter analyze
  ```

  Expected: `00:0X +2: All tests passed!` and `No issues found!`

- [ ] **Step 8: Commit**

  ```
  git add mobile/lib/core/lifecycle.dart mobile/lib/main.dart mobile/lib/providers/notifications_provider.dart mobile/lib/screens/home_screen.dart mobile/test/core/lifecycle_test.dart
  git commit -m "core: app lifecycle manager; realtime bootstrap driven by auth state"
  ```

---

### Task 16: Provider state contract — per-list loading/error, `copyWith`, `toString`

**Files:**
- Modify: `lib/providers/jobs_provider.dart` (per-list state + try/finally)
- Modify: `lib/providers/wallet_provider.dart` (loading/error + try/finally)
- Modify: `lib/models/notification.dart` (`copyWith`, `toString`)
- Modify: `lib/providers/notifications_provider.dart` (`markRead`/`markAllRead` via `copyWith`)
- Modify: `lib/models/job.dart`, `lib/models/wallet.dart`, `lib/models/user.dart` (`toString`)
- Modify: `lib/screens/home_screen.dart` (`_MyJobsTab` shows a spinner while `myJobsLoading` — kills the false "Nothing here yet")
- Test: `test/providers/provider_state_test.dart`

**Interfaces:**
- Consumes: Task 10 exceptions (`ServerException`, exported by `api_client.dart`), `FakeTokenStore`.
- Produces:
  ```dart
  // JobsProvider
  bool get feedLoading; bool get myJobsLoading;
  String? get feedError; String? get myJobsError;
  bool get loading; // legacy alias == feedLoading (home_screen.dart:133 keeps compiling)
  // WalletProvider
  bool get loading; String? get error; // wallet stays null until first successful load
  // AppNotification
  AppNotification copyWith({DateTime? readAt});
  ```

**Steps:**

- [ ] **Step 1: Write the failing tests** — `test/providers/provider_state_test.dart`:

  ```dart
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/core/api_client.dart';
  import 'package:terrajobs/models/notification.dart';
  import 'package:terrajobs/providers/jobs_provider.dart';
  import 'package:terrajobs/providers/wallet_provider.dart';

  import '../helpers/test_stubs.dart';

  /// ApiClient stub whose every GET fails — exercises the error paths.
  class _ThrowingApi extends ApiClient {
    _ThrowingApi() : super(FakeTokenStore());

    @override
    Future<dynamic> get(String path, {Map<String, dynamic>? query}) async =>
        throw const ServerException('boom', statusCode: 500);
  }

  void main() {
    group('JobsProvider per-list state', () {
      test('loadFeed failure: spinner off, error recorded, no throw', () async {
        final jobs = JobsProvider(_ThrowingApi());
        await jobs.loadFeed(); // must complete normally
        expect(jobs.feedLoading, isFalse);
        expect(jobs.feedError, 'boom');
        expect(jobs.feed, isEmpty);
      });

      test('loadMyJobs failure: spinner off, error recorded, no throw',
          () async {
        final jobs = JobsProvider(_ThrowingApi());
        await jobs.loadMyJobs('hirer');
        expect(jobs.myJobsLoading, isFalse);
        expect(jobs.myJobsError, 'boom');
        expect(jobs.myJobs, isEmpty);
      });

      test('loadCategories failure is swallowed (categories are cosmetic)',
          () async {
        final jobs = JobsProvider(_ThrowingApi());
        await jobs.loadCategories();
        expect(jobs.categories, isEmpty);
      });

      test('errors clear on the next attempt', () async {
        final jobs = JobsProvider(_ThrowingApi());
        await jobs.loadFeed();
        expect(jobs.feedError, 'boom');
        // A second call resets the error before fetching.
        final future = jobs.loadFeed();
        expect(jobs.feedError, isNull);
        expect(jobs.feedLoading, isTrue);
        await future;
      });
    });

    group('WalletProvider state', () {
      test('load failure: wallet stays null (no fake zero), error set',
          () async {
        final wp = WalletProvider(_ThrowingApi());
        await wp.load();
        expect(wp.loading, isFalse);
        expect(wp.error, 'boom');
        expect(wp.wallet, isNull);
      });
    });

    group('AppNotification.copyWith', () {
      test('preserves every field and sets readAt', () {
        final created = DateTime(2026, 7, 1, 12);
        final n = AppNotification(
          id: 7,
          title: 'Offer',
          body: 'You got an offer',
          data: const {'type': 'offer', 'job_id': 3},
          createdAt: created,
        );
        final readAt = DateTime(2026, 7, 2, 9);
        final read = n.copyWith(readAt: readAt);
        expect(read.id, 7);
        expect(read.title, 'Offer');
        expect(read.body, 'You got an offer');
        expect(read.data, {'type': 'offer', 'job_id': 3});
        expect(read.createdAt, created);
        expect(read.readAt, readAt);
        expect(read.isRead, isTrue);
        expect(n.readAt, isNull, reason: 'copyWith must not mutate');
      });
    });
  }
  ```

- [ ] **Step 2: Run tests to verify they fail**

  ```
  flutter test test/providers/provider_state_test.dart
  ```

  Expected: `Compilation failed` — `Error: The getter 'feedLoading' isn't defined for the class 'JobsProvider'`, `The getter 'error' isn't defined for the class 'WalletProvider'`, `The method 'copyWith' isn't defined for the class 'AppNotification'`.

- [ ] **Step 3: Implement `JobsProvider` state — `lib/providers/jobs_provider.dart`.** Replace (lines 12–39):

  ```dart
    List<Job> feed = [];
    List<Job> myJobs = [];
    List<Category> categories = [];
    bool loading = false;

    Future<void> loadCategories() async {
      final data = await api.get('/categories/');
      categories = (data as List).map((c) => Category.fromJson(c)).toList();
      notifyListeners();
    }

    Future<void> loadFeed({int? category, String? city}) async {
      loading = true;
      notifyListeners();
      final data = await api.get('/jobs/', query: {
        if (category != null) 'category': category,
        if (city != null && city.isNotEmpty) 'city': city,
      });
      feed = _parseList(data);
      loading = false;
      notifyListeners();
    }

    Future<void> loadMyJobs(String role) async {
      final data = await api.get('/jobs/', query: {'mine': role});
      myJobs = _parseList(data);
      notifyListeners();
    }
  ```

  with:

  ```dart
    List<Job> feed = [];
    List<Job> myJobs = [];
    List<Category> categories = [];

    bool _feedLoading = false;
    bool _myJobsLoading = false;
    String? _feedError;
    String? _myJobsError;

    bool get feedLoading => _feedLoading;
    bool get myJobsLoading => _myJobsLoading;
    String? get feedError => _feedError;
    String? get myJobsError => _myJobsError;

    /// Legacy alias for the feed spinner (kept until screens migrate).
    bool get loading => _feedLoading;

    Future<void> loadCategories() async {
      try {
        final data = await api.get('/categories/');
        categories = (data as List).map((c) => Category.fromJson(c)).toList();
      } on ApiException {
        // Categories are decorative — keep whatever we already have.
      } finally {
        notifyListeners();
      }
    }

    Future<void> loadFeed({int? category, String? city}) async {
      _feedLoading = true;
      _feedError = null;
      notifyListeners();
      try {
        final data = await api.get('/jobs/', query: {
          if (category != null) 'category': category,
          if (city != null && city.isNotEmpty) 'city': city,
        });
        feed = _parseList(data);
      } on ApiException catch (e) {
        _feedError = e.message;
      } finally {
        _feedLoading = false;
        notifyListeners();
      }
    }

    Future<void> loadMyJobs(String role) async {
      _myJobsLoading = true;
      _myJobsError = null;
      notifyListeners();
      try {
        final data = await api.get('/jobs/', query: {'mine': role});
        myJobs = _parseList(data);
      } on ApiException catch (e) {
        _myJobsError = e.message;
      } finally {
        _myJobsLoading = false;
        notifyListeners();
      }
    }
  ```

- [ ] **Step 4: Implement `WalletProvider` state — `lib/providers/wallet_provider.dart`.** Replace (lines 10–24):

  ```dart
    Wallet? wallet;
    List<LedgerEntry> ledger = [];

    Future<void> load() async {
      final data = await api.get('/wallet/');
      wallet = Wallet.fromJson(data);
      notifyListeners();
    }

    Future<void> loadLedger() async {
      final data = await api.get('/wallet/ledger/');
      final results = data is Map ? (data['results'] ?? []) : data;
      ledger = (results as List).map((e) => LedgerEntry.fromJson(e)).toList();
      notifyListeners();
    }
  ```

  with:

  ```dart
    Wallet? wallet; // stays null until the first successful load — no fake zero
    List<LedgerEntry> ledger = [];

    bool _loading = false;
    String? _error;

    bool get loading => _loading;
    String? get error => _error;

    Future<void> load() async {
      _loading = true;
      _error = null;
      notifyListeners();
      try {
        final data = await api.get('/wallet/');
        wallet = Wallet.fromJson(data);
      } on ApiException catch (e) {
        _error = e.message;
      } finally {
        _loading = false;
        notifyListeners();
      }
    }

    Future<void> loadLedger() async {
      try {
        final data = await api.get('/wallet/ledger/');
        final results = data is Map ? (data['results'] ?? []) : data;
        ledger = (results as List).map((e) => LedgerEntry.fromJson(e)).toList();
      } on ApiException catch (e) {
        _error = e.message;
      } finally {
        notifyListeners();
      }
    }
  ```

- [ ] **Step 5: `AppNotification.copyWith` + `toString` — `lib/models/notification.dart`.** Insert after the `jobId` getter (line 21) and before the `factory`:

  ```dart
    AppNotification copyWith({DateTime? readAt}) => AppNotification(
          id: id,
          title: title,
          body: body,
          data: data,
          createdAt: createdAt,
          readAt: readAt ?? this.readAt,
        );

    @override
    String toString() => 'AppNotification(#$id "$title" read=$isRead)';
  ```

- [ ] **Step 6: Simplify `markRead`/`markAllRead` — `lib/providers/notifications_provider.dart`.** Replace both methods:

  ```dart
    Future<void> markRead(int id) async {
      await api.post('/notifications/$id/read/');
      items = items
          .map((n) => n.id == id
              ? AppNotification(
                  id: n.id,
                  title: n.title,
                  body: n.body,
                  data: n.data,
                  createdAt: n.createdAt,
                  readAt: n.readAt ?? DateTime.now(),
                )
              : n)
          .toList();
      if (unread > 0) unread -= 1;
      notifyListeners();
    }

    Future<void> markAllRead() async {
      await api.post('/notifications/read-all/');
      items = items
          .map((n) => n.isRead
              ? n
              : AppNotification(
                  id: n.id,
                  title: n.title,
                  body: n.body,
                  data: n.data,
                  createdAt: n.createdAt,
                  readAt: DateTime.now(),
                ))
          .toList();
      unread = 0;
      notifyListeners();
    }
  ```

  with:

  ```dart
    Future<void> markRead(int id) async {
      await api.post('/notifications/$id/read/');
      items = [
        for (final n in items)
          n.id == id && !n.isRead ? n.copyWith(readAt: DateTime.now()) : n,
      ];
      if (unread > 0) unread -= 1;
      notifyListeners();
    }

    Future<void> markAllRead() async {
      await api.post('/notifications/read-all/');
      items = [
        for (final n in items)
          n.isRead ? n : n.copyWith(readAt: DateTime.now()),
      ];
      unread = 0;
      notifyListeners();
    }
  ```

- [ ] **Step 7: `toString` on the remaining models.**

  In `lib/models/job.dart`, inside `class Job` after the `isCompleted` getter (line 71):

  ```dart
    @override
    String toString() => 'Job(#$id "$title" $status, $days d, $city)';
  ```

  In `lib/models/wallet.dart`, inside `class Wallet` after `meetsMinimum` (line 11):

  ```dart
    @override
    String toString() =>
        'Wallet(available=$available reserved=$reserved total=$total)';
  ```

  In `lib/models/user.dart`, inside `class AppUser` after the `isHirer` getter (line 107):

  ```dart
    @override
    String toString() => 'AppUser(#$id $role $phone)';
  ```

- [ ] **Step 8: Fix the `_MyJobsTab` false-empty — `lib/screens/home_screen.dart`.** In `_MyJobsTabState.build`, replace:

  ```dart
        body: RefreshIndicator(
          onRefresh: () => jobs.loadMyJobs(widget.role),
          child: jobs.myJobs.isEmpty
              ? const _Empty(text: 'Nothing here yet.')
              : ListView.builder(
  ```

  with:

  ```dart
        body: RefreshIndicator(
          onRefresh: () => jobs.loadMyJobs(widget.role),
          child: jobs.myJobsLoading && jobs.myJobs.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : jobs.myJobs.isEmpty
                  ? const _Empty(text: 'Nothing here yet.')
                  : ListView.builder(
  ```

  (indent the existing `ListView.builder(...)` block one level deeper to match; its closing `)` gains the same extra indentation.)

- [ ] **Step 9: Run the whole suite + analyzer**

  ```
  flutter test
  flutter analyze
  ```

  Expected: `All tests passed!` (all workstream tests: api_client, reliability, auth_provider, reconnecting_socket, realtime_service, lifecycle, provider_state, plus the pre-existing `test/widget_test.dart` sanity test) and `No issues found!`

- [ ] **Step 10: Commit**

  ```
  git add mobile/lib/providers/jobs_provider.dart mobile/lib/providers/wallet_provider.dart mobile/lib/providers/notifications_provider.dart mobile/lib/models/notification.dart mobile/lib/models/job.dart mobile/lib/models/wallet.dart mobile/lib/models/user.dart mobile/lib/screens/home_screen.dart mobile/test/providers/provider_state_test.dart
  git commit -m "providers: per-list loading/error state, AppNotification.copyWith, model toString"
  ```
# Workstream 3 — Backend Critical Security Fixes (Tasks 17–21)

Part of the TerraJobs overhaul plan (spec: `docs/superpowers/specs/2026-07-03-terrajobs-overhaul-design.md`, §11 "Business-logic fixes", Phase A "critical security fixes").

**Environment:** Django 5.1.15 + DRF 3.17.1 + SimpleJWT, SQLite dev DB, venv at `backend/.venv`. All backend commands run from `/Users/machouse/Desktop/Projects/terrajobs/backend`. All test commands use `.venv/bin/python manage.py test <dotted.path> -v 2`.

**Task ordering / dependencies:**
- Task 17 → Task 18 touch the same files (`wallet/payments.py`, `wallet/views.py`, `wallet/tests.py`); do them in order.
- Task 19 is independent of 17/18 but appends to `wallet/tests.py`, so keep the order anyway.
- Task 20 must land before Task 21 (Task 21's full-file rewrite of `jobs/views.py` includes Task 20's changes).
- Task 21 depends on Task 18 (imports `AmountMismatch`, `InvalidTopUpState` from `wallet/exceptions.py`).

**Locked backend contract implemented here:**
- `config/settings.py`: `CLICK_SECRET_KEY`, `PAYME_MERCHANT_KEY` (env-driven, empty defaults) → `PAYMENT_CALLBACKS_ENABLED = bool(CLICK_SECRET_KEY or PAYME_MERCHANT_KEY)`.
- `wallet/exceptions.py`: `class AmountMismatch(WalletError)`, `class InvalidTopUpState(WalletError)`.
- `wallet/payments.py`: `confirm_topup(topup, provider_amount: Decimal, transaction_id: str) -> TopUp` — idempotency ledger reference `f"topup-{topup.pk}"` (NOT the transaction id); `provider_amount == topup.amount` else `AmountMismatch`; only PENDING→PAID; PAID replay with same transaction id returns the topup unchanged; FAILED/CANCELLED/PAID-with-different-txn raise `InvalidTopUpState`. Plus `verify_click_signature(payload: dict) -> bool` and `verify_payme_signature(auth_header: str) -> bool`.
- `wallet/views.py` `topup_callback`: 503 when not `settings.PAYMENT_CALLBACKS_ENABLED`; 403 on signature failure.
- `config/exception_handler.py`: `custom_exception_handler(exc, context)` registered in `REST_FRAMEWORK['EXCEPTION_HANDLER']`; maps `wallet.exceptions.*` and `jobs.exceptions.JobError` → 400/402/409 JSON `{'detail': str(exc)}`.
- `jobs/views.py` `JobViewSet`: `http_method_names = ['get', 'post', 'head', 'options']`; `perform_create` routes through `jobs.services.post_job` (hirer counter increments).

---

### Task 17: Payment callback gating + provider signature seam

**Files:**
- Modify: `backend/config/settings.py` (after `PAYMENT_RETURN_BASE`, line 203)
- Modify: `backend/wallet/payments.py` (imports at top; new functions after `_build_payment_url`)
- Modify: `backend/wallet/views.py` (imports lines 1–15; `topup_callback` lines 50–65)
- Test: `backend/wallet/tests.py` (new file — the wallet app currently has no `tests.py`)

**Interfaces:**
- Consumes (existing code):
  - `wallet.payments.confirm_topup(*, provider_transaction_id: str, topup_id=None, amount=None) -> TopUp` (current signature; replaced in Task 18)
  - `wallet.models.TopUp` (`Status`, `Provider` TextChoices), `wallet.models.Wallet`
  - URL name `wallet-topup-callback` with kwarg `provider` (`backend/wallet/urls.py` line 14)
  - `accounts.signals.create_profile_for_user` — creating a `Role.WORKER` user auto-creates its `Wallet`
- Produces (later tasks rely on):
  - Settings: `CLICK_SECRET_KEY: str`, `PAYME_MERCHANT_KEY: str`, `PAYMENT_CALLBACKS_ENABLED: bool`
  - `wallet.payments.verify_click_signature(payload: dict) -> bool`
  - `wallet.payments.verify_payme_signature(auth_header: str) -> bool`
  - Test helpers in `wallet/tests.py`: `CLICK_SECRET`, `PAYME_KEY`, `click_payload(topup, *, click_trans_id="777", amount=None, secret=CLICK_SECRET, sign=True) -> dict`, `payme_auth(key=PAYME_KEY) -> str`, decorator `callbacks_enabled` (Task 21's tests import these)

**Protocol note (documented in code, not blocking):** Click callbacks are verified with the SHOP-API `sign_string` (md5 chain). Payme is verified via HTTP Basic auth with the merchant key. The full Payme JSON-RPC merchant protocol (CheckPerformTransaction / CreateTransaction / PerformTransaction) is Phase F "payments seam completion" work, gated on real merchant keys (spec §15). This task closes the security hole: nothing unsigned can credit a wallet, and the whole endpoint is dead (503) until keys exist in env.

- [ ] **Step 1: Write the failing tests** — create `backend/wallet/tests.py`:

```python
"""Wallet API and payments tests: callback gating, signature verification,
and the top-up state machine / idempotency (extended by later tasks)."""
import base64
import hashlib
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.test import override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Role
from wallet.models import TopUp, Wallet

User = get_user_model()
D = Decimal

CLICK_SECRET = "test-click-secret"
PAYME_KEY = "test-payme-key"

# PAYMENT_CALLBACKS_ENABLED is derived from the keys at settings-import time,
# so tests must override the derived flag explicitly as well.
callbacks_enabled = override_settings(
    CLICK_SECRET_KEY=CLICK_SECRET,
    PAYME_MERCHANT_KEY=PAYME_KEY,
    PAYMENT_CALLBACKS_ENABLED=True,
)


def click_payload(topup, *, click_trans_id="777", amount=None,
                  secret=CLICK_SECRET, sign=True):
    """Build a Click SHOP-API callback payload with a valid (or bad) signature.

    sign_string = md5(click_trans_id + service_id + SECRET_KEY +
                      merchant_trans_id + amount + action + sign_time)
    """
    data = {
        "click_trans_id": str(click_trans_id),
        "service_id": "12345",
        "merchant_trans_id": str(topup.pk),
        "amount": str(amount if amount is not None else topup.amount),
        "action": "1",
        "sign_time": "2026-07-03 12:00:00",
    }
    raw = (data["click_trans_id"] + data["service_id"] + secret
           + data["merchant_trans_id"] + data["amount"] + data["action"]
           + data["sign_time"])
    data["sign_string"] = (
        hashlib.md5(raw.encode()).hexdigest() if sign else "0" * 32
    )
    return data


def payme_auth(key=PAYME_KEY):
    """Payme authenticates with HTTP Basic auth: login 'Paycom', password key."""
    token = base64.b64encode(f"Paycom:{key}".encode()).decode()
    return f"Basic {token}"


class TopUpCallbackTests(APITestCase):
    def setUp(self):
        # Creating a WORKER user auto-creates the Wallet via accounts.signals.
        self.worker = User.objects.create_user(
            username="cbworker", phone="+998900000010", role=Role.WORKER,
            password="x",
        )
        self.wallet = Wallet.objects.get(user=self.worker)
        self.topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("50000"),
            provider=TopUp.Provider.CLICK,
        )
        self.click_url = reverse(
            "wallet-topup-callback", kwargs={"provider": "click"})
        self.payme_url = reverse(
            "wallet-topup-callback", kwargs={"provider": "payme"})

    @override_settings(PAYMENT_CALLBACKS_ENABLED=False)
    def test_unconfigured_callback_returns_503(self):
        resp = self.client.post(
            self.click_url, click_payload(self.topup), format="json")
        self.assertEqual(resp.status_code, 503)
        self.assertEqual(
            resp.json()["detail"], "Payment callbacks are not configured.")
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    @callbacks_enabled
    def test_click_bad_signature_returns_403(self):
        resp = self.client.post(
            self.click_url, click_payload(self.topup, sign=False),
            format="json")
        self.assertEqual(resp.status_code, 403)
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    @callbacks_enabled
    def test_click_good_signature_credits_wallet(self):
        resp = self.client.post(
            self.click_url, click_payload(self.topup), format="json")
        self.assertEqual(resp.status_code, 200)
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PAID)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("50000.00"))

    @callbacks_enabled
    def test_payme_bad_auth_returns_403(self):
        payme_topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("40000"),
            provider=TopUp.Provider.PAYME,
        )
        resp = self.client.post(
            self.payme_url,
            {"transaction_id": "pm-1", "topup_id": payme_topup.pk,
             "amount": "40000"},
            format="json",
            HTTP_AUTHORIZATION=payme_auth("wrong-key"),
        )
        self.assertEqual(resp.status_code, 403)
        payme_topup.refresh_from_db()
        self.assertEqual(payme_topup.status, TopUp.Status.PENDING)

    @callbacks_enabled
    def test_payme_good_auth_credits_wallet(self):
        payme_topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("40000"),
            provider=TopUp.Provider.PAYME,
        )
        resp = self.client.post(
            self.payme_url,
            {"transaction_id": "pm-1", "topup_id": payme_topup.pk,
             "amount": "40000"},
            format="json",
            HTTP_AUTHORIZATION=payme_auth(),
        )
        self.assertEqual(resp.status_code, 200)
        payme_topup.refresh_from_db()
        self.assertEqual(payme_topup.status, TopUp.Status.PAID)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("40000.00"))

    @callbacks_enabled
    def test_unknown_provider_returns_400(self):
        resp = self.client.post(
            "/api/wallet/topup/callback/paypal/", {}, format="json")
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(resp.json()["detail"], "Unknown provider.")
```

- [ ] **Step 2: Run tests to verify they fail**

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py test wallet -v 2
```

Expected: `FAILED (failures=5)` out of 6 tests. Representative failures: `test_unconfigured_callback_returns_503` → `AssertionError: 400 != 503` (old view has no gating and answers 400 "missing transaction id" to Click-shaped payloads); `test_click_bad_signature_returns_403` → `AssertionError: 400 != 403`; `test_payme_bad_auth_returns_403` → `AssertionError: 200 != 403` (the old view credits anything). `test_payme_good_auth_credits_wallet` passes already (it pins existing crediting behavior).

- [ ] **Step 3a: Add the settings** — in `backend/config/settings.py`, directly below the existing block (line 202–203):

```python
# Base URL used to build payment return links (Click/Payme). Override in env.
PAYMENT_RETURN_BASE = env("PAYMENT_RETURN_BASE", "http://127.0.0.1:8000")
```

append:

```python
# --- Payment provider callbacks (Click / Payme) --------------------------
# Signing keys from each provider's merchant cabinet. Both default to empty;
# while BOTH are empty the top-up callback endpoint is disabled entirely and
# answers 503, so payments cannot go live by accident (spec §11, §15).
CLICK_SECRET_KEY = env("CLICK_SECRET_KEY", "")
PAYME_MERCHANT_KEY = env("PAYME_MERCHANT_KEY", "")
PAYMENT_CALLBACKS_ENABLED = bool(CLICK_SECRET_KEY or PAYME_MERCHANT_KEY)
```

- [ ] **Step 3b: Add the verification seam** — in `backend/wallet/payments.py`, replace the import block (lines 17–23):

```python
from decimal import Decimal

from django.conf import settings
from django.utils import timezone

from . import services
from .models import TopUp
```

with:

```python
import base64
import binascii
import hashlib
import hmac
from decimal import Decimal

from django.conf import settings
from django.utils import timezone

from . import services
from .models import TopUp
```

Then add the two functions immediately after `_build_payment_url` (after line 45, before `confirm_topup`):

```python
def verify_click_signature(payload: dict) -> bool:
    """Verify a Click SHOP-API callback `sign_string`.

    Per the Click SHOP-API spec the signature is:

        md5(click_trans_id + service_id + SECRET_KEY + merchant_trans_id
            [+ merchant_prepare_id] + amount + action + sign_time)

    `merchant_prepare_id` participates only in the *complete* (action=1)
    request after a prepare step issued one; it is included whenever the
    provider sent it. Returns False for missing/malformed fields or an unset
    key — the caller answers 403.
    """
    secret = settings.CLICK_SECRET_KEY
    if not secret:
        return False
    try:
        parts = [
            str(payload["click_trans_id"]),
            str(payload["service_id"]),
            secret,
            str(payload["merchant_trans_id"]),
        ]
        prepare_id = payload.get("merchant_prepare_id")
        if prepare_id not in (None, ""):
            parts.append(str(prepare_id))
        parts += [
            str(payload["amount"]),
            str(payload["action"]),
            str(payload["sign_time"]),
        ]
        provided = str(payload["sign_string"])
    except (KeyError, TypeError):
        return False
    expected = hashlib.md5("".join(parts).encode()).hexdigest()
    return hmac.compare_digest(expected, provided.lower())


def verify_payme_signature(auth_header: str) -> bool:
    """Verify a Payme merchant-API request.

    Payme authenticates every merchant-API call with HTTP Basic auth where
    the password is the merchant key (login is conventionally "Paycom").
    Returns False on any missing/malformed header or an unset key — the
    caller answers 403.
    """
    key = settings.PAYME_MERCHANT_KEY
    if not key or not auth_header:
        return False
    scheme, _, encoded = auth_header.partition(" ")
    if scheme.lower() != "basic" or not encoded.strip():
        return False
    try:
        decoded = base64.b64decode(encoded.strip()).decode("utf-8")
    except (binascii.Error, ValueError, UnicodeDecodeError):
        return False
    _login, _, password = decoded.partition(":")
    return hmac.compare_digest(password, key)
```

- [ ] **Step 3c: Gate the callback view** — in `backend/wallet/views.py`, replace the import block (lines 1–15):

```python
from rest_framework import generics, status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsWorker

from . import payments
from .models import LedgerEntry, Wallet
from .serializers import (
    LedgerEntrySerializer,
    TopUpCreateSerializer,
    WalletSerializer,
)
```

with:

```python
from django.conf import settings
from rest_framework import generics, status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsWorker

from . import payments
from .models import LedgerEntry, TopUp, Wallet
from .serializers import (
    LedgerEntrySerializer,
    TopUpCreateSerializer,
    WalletSerializer,
)
```

and replace the whole `topup_callback` function (lines 50–65):

```python
@api_view(["POST"])
@permission_classes([AllowAny])
def topup_callback(request, provider):
    """Provider payment callback. MUST verify the provider signature before
    trusting it — see payments.py TODOs. This view wires the seam.
    """
    # TODO(phase 2): verify request authenticity per provider before crediting.
    txn_id = request.data.get("transaction_id") or request.data.get("id")
    topup_id = request.data.get("topup_id")
    if not txn_id:
        return Response({"detail": "missing transaction id"},
                        status=status.HTTP_400_BAD_REQUEST)
    topup = payments.confirm_topup(
        provider_transaction_id=str(txn_id), topup_id=topup_id,
    )
    return Response({"status": topup.status, "wallet_credited": True})
```

with:

```python
@api_view(["POST"])
@permission_classes([AllowAny])
def topup_callback(request, provider):
    """Provider payment callback.

    Hard-disabled (503) until provider signing keys are configured via env;
    when enabled, the provider signature is verified before anything in the
    payload is trusted.
    """
    if not settings.PAYMENT_CALLBACKS_ENABLED:
        return Response({"detail": "Payment callbacks are not configured."},
                        status=status.HTTP_503_SERVICE_UNAVAILABLE)

    if provider == TopUp.Provider.CLICK:
        if not payments.verify_click_signature(request.data):
            return Response({"detail": "Invalid signature."},
                            status=status.HTTP_403_FORBIDDEN)
        txn_id = request.data.get("click_trans_id")
        topup_id = request.data.get("merchant_trans_id")
    elif provider == TopUp.Provider.PAYME:
        auth_header = request.headers.get("Authorization", "")
        if not payments.verify_payme_signature(auth_header):
            return Response({"detail": "Invalid signature."},
                            status=status.HTTP_403_FORBIDDEN)
        txn_id = request.data.get("transaction_id") or request.data.get("id")
        topup_id = request.data.get("topup_id")
    else:
        return Response({"detail": "Unknown provider."},
                        status=status.HTTP_400_BAD_REQUEST)

    if not txn_id or not topup_id:
        return Response({"detail": "missing transaction id"},
                        status=status.HTTP_400_BAD_REQUEST)
    topup = payments.confirm_topup(
        provider_transaction_id=str(txn_id), topup_id=topup_id,
    )
    return Response({"status": topup.status, "wallet_credited": True})
```

- [ ] **Step 4: Run tests to verify they pass**

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py test wallet -v 2
```

Expected: `Ran 6 tests` … `OK`. Then run the neighbouring suites to catch regressions:

```
.venv/bin/python manage.py test jobs -v 2
```

Expected: `Ran 5 tests` … `OK`.

- [ ] **Step 5: Commit**

```
cd /Users/machouse/Desktop/Projects/terrajobs
git add backend/config/settings.py backend/wallet/payments.py backend/wallet/views.py backend/wallet/tests.py
git commit -m "wallet: gate top-up callback behind provider keys + signature verification"
```

---

### Task 18: `confirm_topup` hardening — state machine, amount validation, pk-keyed idempotency

**Files:**
- Modify: `backend/wallet/exceptions.py` (append two classes)
- Modify: `backend/wallet/models.py` (`TopUp` gains a `Meta` with a conditional `UniqueConstraint`, after line 121 `paid_at`)
- Create: `backend/wallet/migrations/0002_topup_provider_txn_unique.py`
- Modify: `backend/wallet/payments.py` (replace `confirm_topup`, lines 48–70 of the original file; module docstring lines 8–10)
- Modify: `backend/wallet/views.py` (tail of `topup_callback` from Task 17)
- Test: `backend/wallet/tests.py` (extend)

**Interfaces:**
- Consumes:
  - `wallet.services.top_up(wallet, amount, *, reference=None, note="", created_by=None)` (existing)
  - `verify_click_signature` / `verify_payme_signature` and test helpers from Task 17
- Produces:
  - `wallet.exceptions.AmountMismatch(WalletError)`, `wallet.exceptions.InvalidTopUpState(WalletError)` (Task 21 imports these)
  - `wallet.payments.confirm_topup(topup, provider_amount: Decimal, transaction_id: str) -> TopUp` (new signature; the OLD keyword-only signature is deleted)
  - DB constraint `topup_unique_provider_txn` on `TopUp(provider, provider_transaction_id)` where `provider_transaction_id != ''`

- [ ] **Step 1: Write the failing tests** — in `backend/wallet/tests.py`, replace the import block:

```python
from django.contrib.auth import get_user_model
from django.test import override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Role
from wallet.models import TopUp, Wallet
```

with:

```python
from django.contrib.auth import get_user_model
from django.db import IntegrityError, transaction
from django.test import TestCase, override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Role
from wallet import payments
from wallet.exceptions import AmountMismatch, InvalidTopUpState
from wallet.models import LedgerEntry, TopUp, Wallet
```

Then append this class at the end of the file:

```python
class ConfirmTopUpStateMachineTests(TestCase):
    """Service-level tests for the hardened confirm_topup (Task 18).

    View-level 4xx mapping of these exceptions is Task 21's DRF handler.
    """

    def setUp(self):
        self.worker = User.objects.create_user(
            username="smworker", phone="+998900000020", role=Role.WORKER,
            password="x",
        )
        self.wallet = Wallet.objects.get(user=self.worker)
        self.topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("50000"),
            provider=TopUp.Provider.CLICK,
        )

    def _confirm(self, transaction_id="txn-1", amount=None):
        return payments.confirm_topup(
            self.topup,
            provider_amount=amount if amount is not None else D("50000"),
            transaction_id=transaction_id,
        )

    def test_confirm_marks_paid_and_credits_with_pk_reference(self):
        topup = self._confirm()
        self.assertEqual(topup.status, TopUp.Status.PAID)
        self.assertEqual(topup.provider_transaction_id, "txn-1")
        self.assertIsNotNone(topup.paid_at)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("50000.00"))
        # Idempotency is keyed on the TopUp pk, NOT the provider txn id.
        self.assertEqual(
            LedgerEntry.objects.filter(
                reference=f"topup-{self.topup.pk}").count(),
            1,
        )

    def test_replay_same_transaction_is_noop(self):
        self._confirm("txn-1")
        topup = self._confirm("txn-1")  # provider retried: replay-safe
        self.assertEqual(topup.status, TopUp.Status.PAID)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("50000.00"))
        self.assertEqual(
            LedgerEntry.objects.filter(
                reference=f"topup-{self.topup.pk}").count(),
            1,
        )

    def test_replay_with_different_transaction_rejected(self):
        self._confirm("txn-1")
        with self.assertRaises(InvalidTopUpState):
            self._confirm("txn-2")
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("50000.00"))  # once only

    def test_amount_mismatch_rejected(self):
        with self.assertRaises(AmountMismatch):
            self._confirm(amount=D("999999"))
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    def test_failed_topup_cannot_be_resurrected(self):
        self.topup.status = TopUp.Status.FAILED
        self.topup.save(update_fields=["status"])
        with self.assertRaises(InvalidTopUpState):
            self._confirm()
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    def test_cancelled_topup_cannot_be_resurrected(self):
        self.topup.status = TopUp.Status.CANCELLED
        self.topup.save(update_fields=["status"])
        with self.assertRaises(InvalidTopUpState):
            self._confirm()
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    def test_duplicate_provider_transaction_id_blocked_by_constraint(self):
        self._confirm("dup-1")
        other = TopUp.objects.create(
            wallet=self.wallet, amount=D("10000"),
            provider=TopUp.Provider.CLICK,
        )
        other.provider_transaction_id = "dup-1"
        with self.assertRaises(IntegrityError):
            with transaction.atomic():
                other.save(update_fields=["provider_transaction_id"])
```

- [ ] **Step 2: Run tests to verify they fail**

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py test wallet -v 2
```

Expected: immediate collection error — `ImportError: cannot import name 'AmountMismatch' from 'wallet.exceptions'`.

- [ ] **Step 3a: Add the exceptions** — append to `backend/wallet/exceptions.py` (after `DuplicateOperation`, line 19):

```python
class AmountMismatch(WalletError):
    """Raised when a provider callback's amount doesn't match the TopUp."""


class InvalidTopUpState(WalletError):
    """Raised when a callback attempts an illegal TopUp state transition
    (e.g. resurrecting a FAILED/CANCELLED top-up, or re-paying a PAID one
    with a different provider transaction)."""
```

- [ ] **Step 3b: Add the model constraint** — in `backend/wallet/models.py`, inside `TopUp`, insert a `Meta` between `paid_at` (line 121) and `__str__` (line 123):

```python
    provider_transaction_id = models.CharField(max_length=128, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    paid_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        constraints = [
            # A provider transaction may confirm at most one top-up. Blank
            # ids (top-ups still awaiting the provider) are exempt.
            models.UniqueConstraint(
                fields=["provider", "provider_transaction_id"],
                condition=~models.Q(provider_transaction_id=""),
                name="topup_unique_provider_txn",
            ),
        ]

    def __str__(self) -> str:
        return f"TopUp {self.amount} via {self.provider} [{self.status}]"
```

- [ ] **Step 3c: Write the migration** — create `backend/wallet/migrations/0002_topup_provider_txn_unique.py`:

```python
# Conditional uniqueness for provider transaction ids (overhaul Task 18):
# one provider transaction can confirm at most one top-up; blank ids
# (still-pending top-ups) are exempt from the constraint.
from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("wallet", "0001_initial"),
    ]

    operations = [
        migrations.AddConstraint(
            model_name="topup",
            constraint=models.UniqueConstraint(
                condition=models.Q(("provider_transaction_id", ""), _negated=True),
                fields=("provider", "provider_transaction_id"),
                name="topup_unique_provider_txn",
            ),
        ),
    ]
```

Verify the migration matches the model state:

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py makemigrations wallet --check --dry-run
```

Expected: `No changes detected in app 'wallet'` (exit code 0). Then apply to the dev DB:

```
.venv/bin/python manage.py migrate wallet
```

Expected: `Applying wallet.0002_topup_provider_txn_unique... OK`.

- [ ] **Step 3d: Rewrite `confirm_topup`** — in `backend/wallet/payments.py`, first replace the import line (Task 17 state):

```python
from . import services
from .models import TopUp
```

with:

```python
from . import services
from .exceptions import AmountMismatch, InvalidTopUpState
from .models import TopUp
```

add `transaction` to the Django imports — replace:

```python
from django.conf import settings
from django.utils import timezone
```

with:

```python
from django.conf import settings
from django.db import transaction
from django.utils import timezone
```

then replace the entire old function (lines 48–70 of the pre-task file):

```python
def confirm_topup(*, provider_transaction_id: str, topup_id=None,
                  amount=None) -> TopUp:
    """Mark a top-up paid and credit the wallet (idempotent).

    Call this from the provider's verified callback. Crediting uses
    `provider_transaction_id` as the ledger reference, so the wallet is credited
    exactly once even if the provider retries the callback.
    """
    topup = TopUp.objects.get(pk=topup_id) if topup_id else \
        TopUp.objects.get(provider_transaction_id=provider_transaction_id)

    if topup.status != TopUp.Status.PAID:
        topup.status = TopUp.Status.PAID
        topup.provider_transaction_id = provider_transaction_id
        topup.paid_at = timezone.now()
        topup.save(update_fields=["status", "provider_transaction_id", "paid_at"])

    services.top_up(
        topup.wallet, topup.amount,
        reference=f"topup-{provider_transaction_id}",
        note=f"{topup.provider} top-up",
    )
    return topup
```

with:

```python
@transaction.atomic
def confirm_topup(topup: TopUp, provider_amount: Decimal,
                  transaction_id: str) -> TopUp:
    """Mark a top-up paid and credit the wallet (idempotent, state-checked).

    Call this from the provider's *verified* callback (see topup_callback).

    - The ledger idempotency reference is ``topup-{pk}`` so a provider
      retrying with a NEW transaction id can never double-credit.
    - ``provider_amount`` must equal ``topup.amount`` exactly, else
      AmountMismatch.
    - State machine: only PENDING may become PAID. Replaying the same
      transaction against an already-PAID top-up returns it unchanged;
      a different transaction on a PAID top-up, or any attempt against a
      FAILED/CANCELLED top-up, raises InvalidTopUpState.
    """
    topup = TopUp.objects.select_for_update().get(pk=topup.pk)

    if Decimal(str(provider_amount)) != topup.amount:
        raise AmountMismatch(
            f"Callback amount {provider_amount} does not match "
            f"top-up amount {topup.amount}"
        )

    if topup.status == TopUp.Status.PAID:
        if topup.provider_transaction_id == str(transaction_id):
            return topup  # provider retried the same confirmation: no-op
        raise InvalidTopUpState(
            f"TopUp {topup.pk} is already paid by a different transaction"
        )
    if topup.status != TopUp.Status.PENDING:
        raise InvalidTopUpState(f"Cannot pay a {topup.status} top-up")

    topup.status = TopUp.Status.PAID
    topup.provider_transaction_id = str(transaction_id)
    topup.paid_at = timezone.now()
    topup.save(update_fields=["status", "provider_transaction_id", "paid_at"])

    services.top_up(
        topup.wallet, topup.amount,
        reference=f"topup-{topup.pk}",
        note=f"{topup.provider} top-up",
    )
    return topup
```

Also fix the now-stale module docstring: replace lines 7–10 of `wallet/payments.py`:

```python
  2. The provider calls our callback when the user pays. We verify the callback,
     mark the TopUp PAID, and credit the wallet via wallet.services.top_up using
     the provider transaction id as the idempotency `reference` (so duplicate
     callbacks never double-credit).
```

with:

```python
  2. The provider calls our callback when the user pays. We verify the callback
     signature, validate the amount, mark the TopUp PAID, and credit the wallet
     via wallet.services.top_up using ``topup-{pk}`` as the idempotency
     `reference` (so duplicate callbacks — even with new transaction ids —
     never double-credit).
```

And the stale `TopUp` model comment — in `backend/wallet/models.py`, replace lines 95–98:

```python
    The actual provider integration is Phase 2. This model tracks the lifecycle
    so the wallet is only credited once the provider confirms payment, using
    `provider_transaction_id` as the idempotency reference into the ledger.
    """
```

with:

```python
    This model tracks the lifecycle so the wallet is only credited once the
    provider confirms payment; the ledger idempotency reference is keyed on
    the TopUp pk (see wallet.payments.confirm_topup).
    """
```

- [ ] **Step 3e: Update the callback view tail** — in `backend/wallet/views.py`, add the Decimal import at the very top of the file:

```python
from django.conf import settings
```

becomes:

```python
from decimal import Decimal

from django.conf import settings
```

In `topup_callback`, extract the amount per provider — replace (Task 17 state):

```python
        txn_id = request.data.get("click_trans_id")
        topup_id = request.data.get("merchant_trans_id")
```

with:

```python
        txn_id = request.data.get("click_trans_id")
        topup_id = request.data.get("merchant_trans_id")
        amount = request.data.get("amount")
```

and:

```python
        txn_id = request.data.get("transaction_id") or request.data.get("id")
        topup_id = request.data.get("topup_id")
```

with:

```python
        txn_id = request.data.get("transaction_id") or request.data.get("id")
        topup_id = request.data.get("topup_id")
        amount = request.data.get("amount")
```

then replace the tail:

```python
    if not txn_id or not topup_id:
        return Response({"detail": "missing transaction id"},
                        status=status.HTTP_400_BAD_REQUEST)
    topup = payments.confirm_topup(
        provider_transaction_id=str(txn_id), topup_id=topup_id,
    )
    return Response({"status": topup.status, "wallet_credited": True})
```

with:

```python
    if not txn_id or not topup_id or amount in (None, ""):
        return Response(
            {"detail": "Missing transaction id, top-up id or amount."},
            status=status.HTTP_400_BAD_REQUEST)
    try:
        provider_amount = Decimal(str(amount))
    except ArithmeticError:
        return Response({"detail": "Invalid amount."},
                        status=status.HTTP_400_BAD_REQUEST)
    try:
        topup = TopUp.objects.get(pk=int(topup_id), provider=provider)
    except (TopUp.DoesNotExist, TypeError, ValueError):
        return Response({"detail": "Top-up not found."},
                        status=status.HTTP_404_NOT_FOUND)
    topup = payments.confirm_topup(
        topup, provider_amount=provider_amount, transaction_id=str(txn_id),
    )
    return Response({"status": topup.status, "wallet_credited": True})
```

(`AmountMismatch` / `InvalidTopUpState` raised from here become 400/409 once Task 21's exception handler is registered; until then only the service-level tests exercise them.)

- [ ] **Step 4: Run tests to verify they pass**

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py test wallet -v 2
```

Expected: `Ran 13 tests` … `OK` (6 callback tests from Task 17 still green — the view now credits via the new signature — plus 7 new state-machine tests). Regression check:

```
.venv/bin/python manage.py test jobs -v 2
```

Expected: `Ran 5 tests` … `OK`.

- [ ] **Step 5: Commit**

```
cd /Users/machouse/Desktop/Projects/terrajobs
git add backend/wallet/exceptions.py backend/wallet/models.py backend/wallet/migrations/0002_topup_provider_txn_unique.py backend/wallet/payments.py backend/wallet/views.py backend/wallet/tests.py
git commit -m "wallet: harden confirm_topup - state machine, amount check, pk-keyed idempotency, unique provider txn"
```

---

### Task 19: Close the `_apply` idempotency race in the wallet service layer

**Files:**
- Modify: `backend/wallet/services.py` (`_apply`, lines 41–82; new helper above it)
- Test: `backend/wallet/tests.py` (extend)

**Interfaces:**
- Consumes: `wallet.services.top_up` / `reserve_commission` (existing public API, unchanged); `wallet.models.LedgerEntry.reference` unique column (the final arbiter).
- Produces:
  - `wallet.services._existing_entry(reference, op_type, amount) -> LedgerEntry | None` (module-private helper; raises `DuplicateOperation` on param mismatch)
  - Hardened `wallet.services._apply(...)` — public signature unchanged: `_apply(wallet_id, op_type, amount, *, job=None, reference=None, note="", created_by=None) -> LedgerEntry`

**Why:** today `_apply` checks the reference once, *before* taking the wallet lock. Two concurrent requests with the same reference can both miss that check; the second then dies with a raw `IntegrityError` (500) — or worse would double-write if the unique index didn't exist. Fix: re-check under the lock, and treat an `IntegrityError` on insert as "lost the race → return the winner's entry", rolling back the balance write via a savepoint.

- [ ] **Step 1: Write the failing tests** — in `backend/wallet/tests.py`, replace the import block (Task 18 state):

```python
import base64
import hashlib
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.db import IntegrityError, transaction
from django.test import TestCase, override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Role
from wallet import payments
from wallet.exceptions import AmountMismatch, InvalidTopUpState
from wallet.models import LedgerEntry, TopUp, Wallet
```

with:

```python
import base64
import hashlib
import threading
from decimal import Decimal
from unittest import mock

from django.contrib.auth import get_user_model
from django.db import IntegrityError, connection, transaction
from django.test import TestCase, TransactionTestCase, override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Role
from wallet import payments, services as wallet_services
from wallet.exceptions import AmountMismatch, InvalidTopUpState
from wallet.models import LedgerEntry, TopUp, Wallet
```

Then append the two classes at the end of the file:

```python
class ApplyIdempotencyTests(TestCase):
    """Duplicate-reference behaviour of the core _apply mutation (Task 19)."""

    def setUp(self):
        self.worker = User.objects.create_user(
            username="idemworker", phone="+998900000021", role=Role.WORKER,
            password="x",
        )
        self.wallet = Wallet.objects.get(user=self.worker)

    def test_sequential_duplicate_reference_returns_same_entry(self):
        entry1 = wallet_services.top_up(
            self.wallet, D("30000"), reference="seq-1")
        entry2 = wallet_services.top_up(
            self.wallet, D("30000"), reference="seq-1")
        self.assertEqual(entry1.pk, entry2.pk)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("30000.00"))

    def test_lost_insert_race_returns_winning_entry(self):
        """Deterministic simulation of the race: both pre-insert reference
        checks miss, the unique index rejects the insert, and _apply must
        recover by returning the winner's entry with balances untouched."""
        winner = wallet_services.top_up(
            self.wallet, D("30000"), reference="race-1")
        with mock.patch(
            "wallet.services._existing_entry",
            side_effect=[None, None, winner],
        ):
            entry = wallet_services.top_up(
                self.wallet, D("30000"), reference="race-1")
        self.assertEqual(entry.pk, winner.pk)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("30000.00"))  # not doubled
        self.assertEqual(
            LedgerEntry.objects.filter(reference="race-1").count(), 1)


class ApplyConcurrencyTests(TransactionTestCase):
    """Two real threads race the same idempotency reference: exactly one
    ledger entry may be written and both callers must receive it."""

    def setUp(self):
        self.worker = User.objects.create_user(
            username="raceworker", phone="+998900000022", role=Role.WORKER,
            password="x",
        )
        self.wallet = Wallet.objects.get(user=self.worker)
        wallet_services.top_up(self.wallet, D("50000"), reference="race-seed")

    def test_threads_same_reference_debit_once(self):
        barrier = threading.Barrier(2)
        results, errors = [], []

        def run():
            try:
                barrier.wait(timeout=5)
                entry = wallet_services.reserve_commission(
                    self.wallet, D("10000"), job=None,
                    reference="race-reserve-1",
                )
                results.append(entry.pk)
            except Exception as exc:  # report, don't hang the test
                errors.append(exc)
            finally:
                connection.close()  # each thread owns its DB connection

        threads = [threading.Thread(target=run) for _ in range(2)]
        for t in threads:
            t.start()
        for t in threads:
            t.join(timeout=10)

        self.assertEqual(errors, [])
        self.assertEqual(len(results), 2)
        self.assertEqual(results[0], results[1])
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.reserved, D("10000.00"))
        self.assertEqual(self.wallet.available, D("40000.00"))
        self.assertEqual(
            LedgerEntry.objects.filter(reference="race-reserve-1").count(), 1)
```

(Note: on SQLite the two threads serialize on the single-writer lock, so the second thread usually hits the re-check-under-lock path rather than the `IntegrityError` path; the mocked test above covers the `IntegrityError` branch deterministically on every run. `reserve_commission(..., job=None, ...)` is valid — its note uses `getattr(job, 'pk', '?')`.)

- [ ] **Step 2: Run tests to verify they fail**

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py test wallet.tests.ApplyIdempotencyTests wallet.tests.ApplyConcurrencyTests -v 2
```

Expected: `test_sequential_duplicate_reference_returns_same_entry` passes (that behaviour exists today and must be kept); `test_lost_insert_race_returns_winning_entry` ERRORs with `AttributeError: <module 'wallet.services' ...> does not have the attribute '_existing_entry'`. The threaded test may pass or error depending on interleaving. Overall: `FAILED (errors=1)` (at least).

- [ ] **Step 3: Implement the fix** — in `backend/wallet/services.py`:

Replace the import line (line 15):

```python
from django.db import transaction
```

with:

```python
from django.db import IntegrityError, transaction
```

Then replace everything from the `# --- core mutation ---` banner through the end of `_apply` (lines 40–82):

```python
# --- core mutation ------------------------------------------------------
def _apply(wallet_id, op_type, amount, *, job=None, reference=None,
           note="", created_by=None) -> LedgerEntry:
    """Lock, validate, persist. Returns the created (or existing) LedgerEntry."""
    with transaction.atomic():
        # Idempotency: if this reference was already processed, return it.
        if reference:
            existing = LedgerEntry.objects.filter(reference=reference).first()
            if existing:
                if (existing.entry_type != op_type
                        or existing.amount != Decimal(str(amount))):
                    raise DuplicateOperation(
                        f"reference {reference!r} reused with different params"
                    )
                return existing

        wallet = Wallet.objects.select_for_update().get(pk=wallet_id)
        current = ledger_math.Balances(wallet.available, wallet.reserved)

        try:
            new = ledger_math.apply_operation(current, op_type, amount)
        except ledger_math.LedgerMathError as exc:
            # Translate the most common case to a clearer domain error.
            msg = str(exc)
            if "available" in msg or "reserved" in msg:
                raise InsufficientFunds(msg) from exc
            raise InvalidAmount(msg) from exc

        wallet.available = new.available
        wallet.reserved = new.reserved
        wallet.save(update_fields=["available", "reserved", "updated_at"])

        return LedgerEntry.objects.create(
            wallet=wallet,
            entry_type=op_type,
            amount=Decimal(str(amount)),
            available_after=new.available,
            reserved_after=new.reserved,
            job=job,
            reference=reference or None,
            note=note,
            created_by=created_by,
        )
```

with:

```python
# --- core mutation ------------------------------------------------------
def _existing_entry(reference, op_type, amount):
    """Return the already-recorded entry for `reference`, or None.

    Raises DuplicateOperation when the reference exists with different
    parameters (a programming error, not a benign retry).
    """
    existing = LedgerEntry.objects.filter(reference=reference).first()
    if existing is None:
        return None
    if (existing.entry_type != op_type
            or existing.amount != Decimal(str(amount))):
        raise DuplicateOperation(
            f"reference {reference!r} reused with different params"
        )
    return existing


def _apply(wallet_id, op_type, amount, *, job=None, reference=None,
           note="", created_by=None) -> LedgerEntry:
    """Lock, validate, persist. Returns the created (or existing) LedgerEntry."""
    with transaction.atomic():
        # Idempotency fast path: skip the wallet lock for obvious retries.
        # NOT sufficient alone — a concurrent request can commit the same
        # reference after this check, so it is re-checked under the wallet
        # lock below, and the unique index on LedgerEntry.reference is the
        # final arbiter (IntegrityError handling at the insert).
        if reference:
            existing = _existing_entry(reference, op_type, amount)
            if existing:
                return existing

        wallet = Wallet.objects.select_for_update().get(pk=wallet_id)

        # Re-check now that we hold the wallet lock: a concurrent
        # transaction may have committed this reference between the
        # unlocked check above and acquiring the lock.
        if reference:
            existing = _existing_entry(reference, op_type, amount)
            if existing:
                return existing

        current = ledger_math.Balances(wallet.available, wallet.reserved)

        try:
            new = ledger_math.apply_operation(current, op_type, amount)
        except ledger_math.LedgerMathError as exc:
            # Translate the most common case to a clearer domain error.
            msg = str(exc)
            if "available" in msg or "reserved" in msg:
                raise InsufficientFunds(msg) from exc
            raise InvalidAmount(msg) from exc

        wallet.available = new.available
        wallet.reserved = new.reserved

        try:
            # Savepoint: on a unique-reference collision the balance write
            # must roll back with the failed insert, and the connection must
            # stay usable for the recovery query below.
            with transaction.atomic():
                wallet.save(
                    update_fields=["available", "reserved", "updated_at"])
                return LedgerEntry.objects.create(
                    wallet=wallet,
                    entry_type=op_type,
                    amount=Decimal(str(amount)),
                    available_after=new.available,
                    reserved_after=new.reserved,
                    job=job,
                    reference=reference or None,
                    note=note,
                    created_by=created_by,
                )
        except IntegrityError:
            # Lost the race on the unique `reference` index: return the
            # entry the winning transaction created.
            if reference:
                existing = _existing_entry(reference, op_type, amount)
                if existing:
                    return existing
            raise
```

- [ ] **Step 4: Run tests to verify they pass**

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py test wallet -v 2
```

Expected: `Ran 16 tests` … `OK`. Full money-flow regression:

```
.venv/bin/python manage.py test jobs -v 2
```

Expected: `Ran 5 tests` … `OK` (includes `test_idempotent_reserve_does_not_double_charge`).

- [ ] **Step 5: Commit**

```
cd /Users/machouse/Desktop/Projects/terrajobs
git add backend/wallet/services.py backend/wallet/tests.py
git commit -m "wallet: close _apply idempotency race (re-check under lock + IntegrityError recovery)"
```

---

### Task 20: JobViewSet lockdown — kill generic PATCH/PUT/DELETE, route creation through `post_job`

**Files:**
- Modify: `backend/jobs/views.py` (class attributes lines 22–23; `perform_create` lines 53–56)
- Test: `backend/jobs/test_api.py` (new file; discovered automatically by `manage.py test jobs`)

**Interfaces:**
- Consumes:
  - `jobs.services.post_job(*, hirer, category, title, description="", city="", district="", address="", days=1, scheduled_start_date=None, latitude=None, longitude=None) -> Job` (existing, increments `hirer.jobs_posted`)
  - `JobCreateSerializer` — `validated_data` keys are exactly `category` (via `category_id` source mapping), `title`, `description`, `city`, `district`, `address`, `latitude`, `longitude`, `days`, `scheduled_start_date`, matching `post_job`'s keyword parameters
  - Router URL names `job-list`, `job-detail` (`backend/jobs/urls.py` line 12)
- Produces:
  - `JobViewSet.http_method_names = ["get", "post", "head", "options"]` — every generic write verb answers 405 for all users, including the owner (lifecycle `@action` POSTs are unaffected: actions bind to POST which stays allowed)
  - `JobViewSet.perform_create(serializer)` that assigns `serializer.instance = services.post_job(hirer=..., **serializer.validated_data)`

**Why:** `viewsets.ModelViewSet` currently exposes PATCH/PUT/DELETE on jobs. `JobDetailSerializer` does not mark `title`, `days`, `address` etc. read-only, so an owner (or any authenticated user passing object-level checks) can silently rewrite a live job or delete it, bypassing the money flow. Creation also bypasses `services.post_job`, so `hirer.jobs_posted` is never incremented on API creates.

- [ ] **Step 1: Write the failing tests** — create `backend/jobs/test_api.py`:

```python
"""API-level tests for the jobs endpoints: generic write verbs are disabled
and creation goes through the service layer (overhaul Task 20)."""
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role
from jobs import services as job_services
from jobs.models import Job, JobStatus

User = get_user_model()
D = Decimal


class JobViewSetLockdownTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="apihirer", phone="+998900000040", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="apiworker", phone="+998900000041", role=Role.WORKER,
            password="x",
        )
        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=1,
        )
        self.detail_url = reverse("job-detail", args=[self.job.pk])
        self.list_url = reverse("job-list")

    def test_patch_returns_405_even_for_owner(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.patch(
            self.detail_url, {"title": "hacked"}, format="json")
        self.assertEqual(resp.status_code, 405)
        self.job.refresh_from_db()
        self.assertEqual(self.job.title, "Clean flat")

    def test_put_returns_405_even_for_owner(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.put(
            self.detail_url, {"title": "hacked", "days": 9}, format="json")
        self.assertEqual(resp.status_code, 405)

    def test_delete_returns_405_even_for_owner(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.delete(self.detail_url)
        self.assertEqual(resp.status_code, 405)
        self.assertTrue(Job.objects.filter(pk=self.job.pk).exists())

    def test_patch_returns_405_for_non_owner_too(self):
        self.client.force_authenticate(self.worker_user)
        resp = self.client.patch(
            self.detail_url, {"title": "hacked"}, format="json")
        self.assertEqual(resp.status_code, 405)

    def test_post_creates_job_via_service_and_increments_counter(self):
        self.client.force_authenticate(self.hirer_user)
        before = HirerProfile.objects.get(pk=self.hirer.pk).jobs_posted
        resp = self.client.post(self.list_url, {
            "title": "Move boxes",
            "category_id": self.category.pk,
            "city": "Tashkent",
            "days": 2,
        }, format="json")
        self.assertEqual(resp.status_code, 201)
        job = Job.objects.get(pk=resp.json()["id"])
        self.assertEqual(job.status, JobStatus.POSTED)
        self.assertEqual(job.hirer, self.hirer)
        self.assertEqual(job.days, 2)
        self.hirer.refresh_from_db()
        self.assertEqual(self.hirer.jobs_posted, before + 1)

    def test_worker_cannot_post(self):
        self.client.force_authenticate(self.worker_user)
        resp = self.client.post(self.list_url, {
            "title": "Nope", "category_id": self.category.pk, "days": 1,
        }, format="json")
        self.assertEqual(resp.status_code, 403)
```

- [ ] **Step 2: Run tests to verify they fail**

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py test jobs.test_api -v 2
```

Expected: `FAILED (failures=5)`. Representative: `test_patch_returns_405_even_for_owner` → `AssertionError: 200 != 405` (the PATCH currently succeeds and rewrites the title); `test_delete_returns_405_even_for_owner` → `AssertionError: 204 != 405`; `test_post_creates_job_via_service_and_increments_counter` → `AssertionError: 1 != 2` (counter never incremented by the API path). `test_worker_cannot_post` passes already (the `create` override gates it).

- [ ] **Step 3: Implement** — in `backend/jobs/views.py`, replace the class head (lines 22–23):

```python
class JobViewSet(viewsets.ModelViewSet):
    permission_classes = [IsAuthenticated]
```

with:

```python
class JobViewSet(viewsets.ModelViewSet):
    permission_classes = [IsAuthenticated]
    # Jobs change state only through the explicit lifecycle actions below
    # (apply/offer/accept/start/cancel/...). Generic PATCH/PUT/DELETE would
    # bypass the money flow, so they are disabled outright — 405 for
    # everyone, including the owner. The @action endpoints all use POST,
    # which stays allowed.
    http_method_names = ["get", "post", "head", "options"]
```

and replace `perform_create` (lines 53–56):

```python
    def perform_create(self, serializer):
        if not self.request.user.is_hirer:
            raise JobError("Only hirers can post jobs.")
        serializer.save(hirer=self.request.user.hirer_profile)
```

with:

```python
    def perform_create(self, serializer):
        # Route through the service layer so business side effects (the
        # hirer's jobs_posted counter) actually run. The non-hirer case is
        # already rejected with 403 in create() below.
        serializer.instance = services.post_job(
            hirer=self.request.user.hirer_profile,
            **serializer.validated_data,
        )
```

(Leave the `create` override and everything else untouched; `from .exceptions import JobError` is still used by the action methods until Task 21.)

- [ ] **Step 4: Run tests to verify they pass**

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py test jobs -v 2
```

Expected: `Ran 11 tests` … `OK` (6 new API tests + the 5 existing `jobs.tests` flow tests).

- [ ] **Step 5: Commit**

```
cd /Users/machouse/Desktop/Projects/terrajobs
git add backend/jobs/views.py backend/jobs/test_api.py
git commit -m "jobs: disable generic PATCH/PUT/DELETE on JobViewSet; create via services.post_job"
```

---

### Task 21: Project-wide DRF exception handler for domain errors

**Files:**
- Create: `backend/config/exception_handler.py`
- Modify: `backend/config/settings.py` (`REST_FRAMEWORK` dict, lines 168–178)
- Modify: `backend/jobs/views.py` (full-file rewrite below: removes every now-redundant `try/except JobError` and the `JobError` import; behavior identical because the handler produces the same 400 `{'detail': str(exc)}`)
- Test: `backend/tests/test_api_errors.py` (new file in the existing `backend/tests/` package)

**Interfaces:**
- Consumes:
  - `wallet.exceptions`: `InsufficientFunds`, `InvalidAmount`, `DuplicateOperation` (pre-existing), `AmountMismatch`, `InvalidTopUpState` (Task 18)
  - `jobs.exceptions.JobError`
  - Task 17 test helpers: `from wallet.tests import CLICK_SECRET, click_payload` and the state machine from Task 18
  - Task 20's locked-down `jobs/views.py` as the base for the rewrite
- Produces:
  - `config.exception_handler.custom_exception_handler(exc, context) -> Response | None` mapping: `InsufficientFunds→402`, `InvalidAmount→400`, `AmountMismatch→400`, `DuplicateOperation→409`, `InvalidTopUpState→409`, `JobError→400`; everything else falls through to `rest_framework.views.exception_handler`
  - `REST_FRAMEWORK["EXCEPTION_HANDLER"] = "config.exception_handler.custom_exception_handler"`

**Behavior note:** the worker-applies-with-insufficient-balance path raises `JobError` (services pre-check via `can_accept_job`), so it returns **400** with a detail — same JSON shape as before this task, and proven to not be a 500. A genuine `InsufficientFunds` escaping to the API (e.g. capture against a tampered/short reserve on day confirmation) now returns **402** instead of crashing; both are tested below.

- [ ] **Step 1: Write the failing tests** — create `backend/tests/test_api_errors.py`:

```python
"""Project-wide DRF exception handler tests (overhaul Task 21): domain
errors must surface as meaningful 4xx JSON, never 500."""
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.test import SimpleTestCase, override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from config.exception_handler import custom_exception_handler
from jobs import services as job_services
from jobs.exceptions import JobError
from wallet import services as wallet_services
from wallet.exceptions import (
    AmountMismatch,
    DuplicateOperation,
    InsufficientFunds,
    InvalidAmount,
    InvalidTopUpState,
)
from wallet.models import TopUp, Wallet
from wallet.tests import CLICK_SECRET, click_payload

User = get_user_model()
D = Decimal

callbacks_enabled = override_settings(
    CLICK_SECRET_KEY=CLICK_SECRET,
    PAYMENT_CALLBACKS_ENABLED=True,
)


class HandlerMappingTests(SimpleTestCase):
    """The mapping itself, exercised directly as a function."""

    def _status_for(self, exc):
        return custom_exception_handler(exc, context={}).status_code

    def test_domain_exceptions_map_to_4xx(self):
        self.assertEqual(self._status_for(InsufficientFunds("x")), 402)
        self.assertEqual(self._status_for(InvalidAmount("x")), 400)
        self.assertEqual(self._status_for(AmountMismatch("x")), 400)
        self.assertEqual(self._status_for(DuplicateOperation("x")), 409)
        self.assertEqual(self._status_for(InvalidTopUpState("x")), 409)
        self.assertEqual(self._status_for(JobError("x")), 400)

    def test_detail_is_the_exception_text(self):
        resp = custom_exception_handler(JobError("boom"), context={})
        self.assertEqual(resp.data, {"detail": "boom"})

    def test_other_exceptions_fall_through_to_drf_default(self):
        from rest_framework.exceptions import NotFound
        resp = custom_exception_handler(NotFound(), context={})
        self.assertEqual(resp.status_code, 404)


class DomainErrorApiTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="errhirer", phone="+998900000050", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="errworker", phone="+998900000051", role=Role.WORKER,
            password="x",
        )
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.worker.daily_rate = D("150000")
        self.worker.save(update_fields=["daily_rate"])
        self.wallet = Wallet.objects.get(user=self.worker_user)

    def _post_job(self, days=1):
        return job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=days,
        )

    def test_apply_with_empty_wallet_returns_400_with_detail(self):
        job = self._post_job()
        self.client.force_authenticate(self.worker_user)
        resp = self.client.post(reverse("job-apply", args=[job.pk]))
        self.assertEqual(resp.status_code, 400)
        self.assertIn("Cannot apply", resp.json()["detail"])

    def test_insufficient_funds_on_day_confirm_returns_402(self):
        wallet_services.top_up(self.wallet, D("60000"), reference="err-seed")
        job = self._post_job(days=1)
        job = job_services.attach_worker(job=job, worker_profile=self.worker)
        day = job.work_days.get(day_index=1)
        job_services.mark_proof_uploaded(job_day=day)
        # Tamper the reserve so the capture genuinely lacks funds — before
        # this task the API crashed with a 500 here.
        Wallet.objects.filter(pk=self.wallet.pk).update(reserved=D("0"))
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.post(reverse("job-day-confirm", args=[day.pk]))
        self.assertEqual(resp.status_code, 402)
        self.assertIn("Cannot capture", resp.json()["detail"])

    @callbacks_enabled
    def test_callback_amount_mismatch_returns_400(self):
        topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("50000"),
            provider=TopUp.Provider.CLICK,
        )
        url = reverse("wallet-topup-callback", kwargs={"provider": "click"})
        resp = self.client.post(
            url, click_payload(topup, amount="10"), format="json")
        self.assertEqual(resp.status_code, 400)
        self.assertIn("does not match", resp.json()["detail"])
        topup.refresh_from_db()
        self.assertEqual(topup.status, TopUp.Status.PENDING)

    @callbacks_enabled
    def test_callback_replay_with_different_txn_returns_409(self):
        topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("50000"),
            provider=TopUp.Provider.CLICK,
        )
        url = reverse("wallet-topup-callback", kwargs={"provider": "click"})
        first = self.client.post(
            url, click_payload(topup, click_trans_id="801"), format="json")
        self.assertEqual(first.status_code, 200)
        replay = self.client.post(
            url, click_payload(topup, click_trans_id="802"), format="json")
        self.assertEqual(replay.status_code, 409)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("50000.00"))  # once only
```

- [ ] **Step 2: Run tests to verify they fail**

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py test tests.test_api_errors -v 2
```

Expected: immediate collection error — `ModuleNotFoundError: No module named 'config.exception_handler'`.

- [ ] **Step 3a: Create the handler** — create `backend/config/exception_handler.py`:

```python
"""Project-wide DRF exception handler.

Domain exceptions raised by the wallet and jobs service layers are mapped to
meaningful 4xx responses with the same ``{"detail": ...}`` shape DRF uses,
instead of crashing the request with a 500. Anything unrecognized falls
through to DRF's default handler (which handles APIException subclasses and
returns None for true server errors).

Registered in settings.REST_FRAMEWORK["EXCEPTION_HANDLER"].
"""
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import exception_handler as drf_exception_handler

from jobs.exceptions import JobError
from wallet.exceptions import (
    AmountMismatch,
    DuplicateOperation,
    InsufficientFunds,
    InvalidAmount,
    InvalidTopUpState,
)

_STATUS_BY_EXCEPTION = (
    (InsufficientFunds, status.HTTP_402_PAYMENT_REQUIRED),
    (InvalidAmount, status.HTTP_400_BAD_REQUEST),
    (AmountMismatch, status.HTTP_400_BAD_REQUEST),
    (DuplicateOperation, status.HTTP_409_CONFLICT),
    (InvalidTopUpState, status.HTTP_409_CONFLICT),
    (JobError, status.HTTP_400_BAD_REQUEST),
)


def custom_exception_handler(exc, context):
    for exc_class, http_status in _STATUS_BY_EXCEPTION:
        if isinstance(exc, exc_class):
            return Response({"detail": str(exc)}, status=http_status)
    return drf_exception_handler(exc, context)
```

- [ ] **Step 3b: Register it** — in `backend/config/settings.py`, replace the `REST_FRAMEWORK` dict (lines 168–178):

```python
REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": (
        "rest_framework_simplejwt.authentication.JWTAuthentication",
        "rest_framework.authentication.SessionAuthentication",
    ),
    "DEFAULT_PERMISSION_CLASSES": (
        "rest_framework.permissions.IsAuthenticated",
    ),
    "DEFAULT_PAGINATION_CLASS": "rest_framework.pagination.PageNumberPagination",
    "PAGE_SIZE": 20,
}
```

with:

```python
REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": (
        "rest_framework_simplejwt.authentication.JWTAuthentication",
        "rest_framework.authentication.SessionAuthentication",
    ),
    "DEFAULT_PERMISSION_CLASSES": (
        "rest_framework.permissions.IsAuthenticated",
    ),
    "DEFAULT_PAGINATION_CLASS": "rest_framework.pagination.PageNumberPagination",
    "PAGE_SIZE": 20,
    # Wallet/jobs domain exceptions -> meaningful 4xx instead of 500.
    "EXCEPTION_HANDLER": "config.exception_handler.custom_exception_handler",
}
```

- [ ] **Step 3c: Remove the now-redundant per-view try/except blocks** — replace the entire contents of `backend/jobs/views.py` (Task 20 state) with:

```python
from rest_framework import status, viewsets
from rest_framework.decorators import action
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsHirer, IsWorker

from . import services
from .models import Job, JobApplication, JobDay, JobPhoto, JobStatus
from .serializers import (
    JobApplicationSerializer,
    JobCreateSerializer,
    JobDaySerializer,
    JobDetailSerializer,
    JobListSerializer,
    JobPhotoSerializer,
)


class JobViewSet(viewsets.ModelViewSet):
    permission_classes = [IsAuthenticated]
    # Jobs change state only through the explicit lifecycle actions below
    # (apply/offer/accept/start/cancel/...). Generic PATCH/PUT/DELETE would
    # bypass the money flow, so they are disabled outright — 405 for
    # everyone, including the owner. The @action endpoints all use POST,
    # which stays allowed.
    http_method_names = ["get", "post", "head", "options"]

    # JobError (and the wallet domain errors) raised by the service layer are
    # translated to 4xx JSON by config.exception_handler — no per-action
    # try/except needed here.

    def get_serializer_class(self):
        if self.action == "create":
            return JobCreateSerializer
        if self.action == "list":
            return JobListSerializer
        return JobDetailSerializer

    def get_queryset(self):
        qs = Job.objects.select_related(
            "category", "hirer__user", "worker__user"
        ).prefetch_related("work_days", "applications")
        params = self.request.query_params

        mine = params.get("mine")
        if mine == "hirer":
            return qs.filter(hirer__user=self.request.user)
        if mine == "worker":
            return qs.filter(worker__user=self.request.user)

        # Default feed: open postings, newest first, with optional filters.
        if self.action == "list":
            qs = qs.filter(status=JobStatus.POSTED)
            if params.get("category"):
                qs = qs.filter(category_id=params["category"])
            if params.get("city"):
                qs = qs.filter(city__iexact=params["city"])
        return qs

    def perform_create(self, serializer):
        # Route through the service layer so business side effects (the
        # hirer's jobs_posted counter) actually run. The non-hirer case is
        # already rejected with 403 in create() below.
        serializer.instance = services.post_job(
            hirer=self.request.user.hirer_profile,
            **serializer.validated_data,
        )

    def create(self, request, *args, **kwargs):
        if not request.user.is_hirer:
            return Response({"detail": "Only hirers can post jobs."},
                            status=status.HTTP_403_FORBIDDEN)
        return super().create(request, *args, **kwargs)

    # --- worker actions ---------------------------------------------
    @action(detail=True, methods=["post"], permission_classes=[IsWorker])
    def apply(self, request, pk=None):
        job = self.get_object()
        application = services.apply_to_job(
            job=job, worker_profile=request.user.worker_profile,
            message=request.data.get("message", ""),
        )
        return Response(JobApplicationSerializer(application).data,
                        status=status.HTTP_201_CREATED)

    # --- hirer actions ----------------------------------------------
    @action(detail=True, methods=["get"], permission_classes=[IsHirer])
    def applications(self, request, pk=None):
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        qs = job.applications.select_related("worker__user")
        return Response(JobApplicationSerializer(qs, many=True).data)

    @action(detail=True, methods=["post"], permission_classes=[IsHirer])
    def attach(self, request, pk=None):
        """Hirer directly attaches a worker (legacy / admin path).

        Normal flow now goes through `offer` + worker `accept`; this skips
        the worker confirmation and is kept for backward compatibility.
        """
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        worker_id = request.data.get("worker_id")
        from accounts.models import WorkerProfile
        try:
            worker = WorkerProfile.objects.get(pk=worker_id)
        except WorkerProfile.DoesNotExist:
            return Response({"detail": "Worker not found."},
                            status=status.HTTP_404_NOT_FOUND)
        job = services.attach_worker(
            job=job, worker_profile=worker,
            scheduled_start_date=request.data.get("scheduled_start_date"),
        )
        return Response(JobDetailSerializer(job, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsHirer], url_path="offer")
    def offer(self, request, pk=None):
        """Hirer offers the job to a specific worker who applied."""
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        worker_id = request.data.get("worker_id")
        from accounts.models import WorkerProfile
        try:
            worker = WorkerProfile.objects.get(pk=worker_id)
        except WorkerProfile.DoesNotExist:
            return Response({"detail": "Worker not found."},
                            status=status.HTTP_404_NOT_FOUND)
        application = services.offer_to_worker(job=job, worker_profile=worker)
        return Response(JobApplicationSerializer(application).data)

    @action(detail=True, methods=["post"], permission_classes=[IsHirer],
            url_path="rescind-offer")
    def rescind_offer(self, request, pk=None):
        """Hirer takes back an open offer before the worker has responded."""
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        worker_id = request.data.get("worker_id")
        from accounts.models import WorkerProfile
        try:
            worker = WorkerProfile.objects.get(pk=worker_id)
        except WorkerProfile.DoesNotExist:
            return Response({"detail": "Worker not found."},
                            status=status.HTTP_404_NOT_FOUND)
        application = services.decline_offer(
            job=job, worker_profile=worker, by_hirer=True,
        )
        return Response(JobApplicationSerializer(application).data)

    @action(detail=True, methods=["post"], permission_classes=[IsWorker],
            url_path="accept-offer")
    def accept_offer(self, request, pk=None):
        """Worker accepts a hirer's open offer."""
        job = self.get_object()
        job = services.accept_offer(
            job=job, worker_profile=request.user.worker_profile,
            scheduled_start_date=request.data.get("scheduled_start_date"),
        )
        return Response(JobDetailSerializer(job, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsWorker],
            url_path="decline-offer")
    def decline_offer(self, request, pk=None):
        """Worker declines a hirer's open offer; job stays open for others."""
        job = self.get_object()
        application = services.decline_offer(
            job=job, worker_profile=request.user.worker_profile,
        )
        return Response(JobApplicationSerializer(application).data)

    @action(detail=True, methods=["post"])
    def start(self, request, pk=None):
        job = self.get_object()
        if request.user.id not in (
            job.hirer.user_id,
            job.worker.user_id if job.worker_id else None,
        ):
            return Response(status=status.HTTP_403_FORBIDDEN)
        job = services.start_job(job=job)
        return Response(JobDetailSerializer(job, context={"request": request}).data)

    @action(detail=True, methods=["post"])
    def cancel(self, request, pk=None):
        job = self.get_object()
        allowed = {job.hirer.user_id}
        if job.worker_id:
            allowed.add(job.worker.user_id)
        if request.user.id not in allowed:
            return Response(status=status.HTTP_403_FORBIDDEN)
        job = services.cancel_job(
            job=job, by_user=request.user,
            reason=request.data.get("reason", ""),
        )
        return Response(JobDetailSerializer(job, context={"request": request}).data)


def _get_day(pk):
    return JobDay.objects.select_related(
        "job__hirer__user", "job__worker__user"
    ).get(pk=pk)


class UploadProofView(APIView):
    """Worker uploads proof photo(s) for one day of a job."""

    permission_classes = [IsWorker]

    def post(self, request, pk=None):
        try:
            day = _get_day(pk)
        except JobDay.DoesNotExist:
            return Response(status=status.HTTP_404_NOT_FOUND)
        if not day.job.worker_id or day.job.worker.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)

        images = request.FILES.getlist("images")
        for f in images:
            JobPhoto.objects.create(
                job_day=day, image=f, uploaded_by=request.user,
                caption=request.data.get("caption", ""),
            )
        day = services.mark_proof_uploaded(
            job_day=day, with_proof=bool(images),
        )
        return Response(JobDaySerializer(day).data)


class MarkDayDoneView(APIView):
    """Worker marks one day done *without* a photo (proof is optional)."""

    permission_classes = [IsWorker]

    def post(self, request, pk=None):
        try:
            day = _get_day(pk)
        except JobDay.DoesNotExist:
            return Response(status=status.HTTP_404_NOT_FOUND)
        if not day.job.worker_id or day.job.worker.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        day = services.mark_proof_uploaded(job_day=day, with_proof=False)
        return Response(JobDaySerializer(day).data)


class ConfirmDayView(APIView):
    """Hirer confirms one day's work -> commission captured."""

    permission_classes = [IsHirer]

    def post(self, request, pk=None):
        try:
            day = _get_day(pk)
        except JobDay.DoesNotExist:
            return Response(status=status.HTTP_404_NOT_FOUND)
        if day.job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        day = services.confirm_day(job_day=day)
        return Response(JobDaySerializer(day).data)
```

(Diff vs the Task 20 state: the `from .exceptions import JobError` import is gone; every `try: ... except JobError as exc: return Response({"detail": str(exc)}, 400)` wrapper is unwrapped — the registered handler produces the identical 400 body; the `WorkerProfile.DoesNotExist → 404` handling in `attach`/`offer`/`rescind_offer` is kept, restructured so only the profile lookup sits in the `try`. `JobDay.DoesNotExist → 404` handling in the three day views is kept. Nothing else changed.)

- [ ] **Step 4: Run tests to verify they pass**

```
cd /Users/machouse/Desktop/Projects/terrajobs/backend
.venv/bin/python manage.py test tests.test_api_errors -v 2
```

Expected: `Ran 7 tests` … `OK`. Then the full backend suite to prove behavior stayed identical everywhere:

```
.venv/bin/python manage.py test -v 2
```

Expected: all discovered tests pass — `OK` (includes `jobs.tests` 5, `jobs.test_api` 6, `wallet.tests` 16, `tests.test_api_errors` 7, `tests.test_ledger_math` 18, plus any pre-existing suites in other apps).

- [ ] **Step 5: Commit**

```
cd /Users/machouse/Desktop/Projects/terrajobs
git add backend/config/exception_handler.py backend/config/settings.py backend/jobs/views.py backend/tests/test_api_errors.py
git commit -m "api: map wallet/jobs domain exceptions to 4xx via DRF exception handler"
```
# Workstream 4 — Platform Runability (iOS + Android) and Docs

Tasks 22–25. Spec reference: `docs/superpowers/specs/2026-07-03-terrajobs-overhaul-design.md` §12 (Platform work), §14 Phase A row ("iPhone runability"), §15 (deferred items — free Apple ID, no paid Developer account).

These are configuration and documentation tasks. TDD does not apply to plist/gradle/manifest edits, so Tasks 22, 23 and the doc half of 24 replace the write-test/run-test cycle with an explicit **VERIFICATION** step (build command and/or grep assertion) that must pass before commit. Task 24's `config.dart` change is real Dart code and gets a unit test.

Environment facts used below: Flutter 3.44.0 stable (Dart 3.12), AGP 9.0.1, Kotlin 2.3.20, Gradle 9.1, Java 17. All `flutter` commands run from `/Users/machouse/Desktop/Projects/terrajobs/mobile`. All git commands run from the repo root `/Users/machouse/Desktop/Projects/terrajobs`.

A fact worth knowing before touching iOS files: `mobile/.metadata` lists `ios/Runner.xcodeproj/project.pbxproj` under `unmanaged_files`, so the Flutter migrate tooling will never overwrite our bundle-id change. It does **not** protect anything else — which is exactly why `flutter create .` (currently recommended by GETTING_STARTED.md and README.md) is dangerous: it regenerates every non-unmanaged platform file, silently reverting the Info.plist, manifest, and gradle edits made in Tasks 22–23. Task 24 removes that instruction from both docs.

---

### Task 22: iOS runability — bundle id, Info.plist permissions, dev ATS exception

**Files:**
- Modify: `mobile/ios/Runner.xcodeproj/project.pbxproj` (6 `PRODUCT_BUNDLE_IDENTIFIER` occurrences: lines 385, 401, 418, 433, 564, 586 — Runner Debug/Release/Profile + RunnerTests Debug/Release/Profile)
- Modify: `mobile/ios/Runner/Info.plist` (insert 4 keys between `LSRequiresIPhoneOS` at lines 27–28 and `UIApplicationSceneManifest` at line 29)
- Create: `docs/RELEASE_CHECKLIST.md`
- Test: none (config edit — VERIFICATION step instead: `flutter build ios --debug --no-codesign` + grep/plutil assertions)

**Interfaces:**
- Consumes: existing `mobile/ios/Runner/Info.plist` structure (keys are kept in alphabetical order — `CADisable… < CFBundle… < LSRequiresIPhoneOS < NS… < UI…`); existing `project.pbxproj` build settings.
- Produces: bundle id `uz.terrajobs.app` (tests target: `uz.terrajobs.app.RunnerTests`) — referenced by `docs/IPHONE_TESTING.md` (Task 24) and by the Phase C APNs work later; `docs/RELEASE_CHECKLIST.md` — later tasks (Android release signing, payments go-live) append lines to this file.

Why: the spec (§12 iOS) requires the app to run on the owner's physical iPhone with a free Apple ID. Free-provisioning signing refuses the placeholder `com.example.*` id in practice (and it must change before any store submission anyway); the camera/photo permission strings prevent a guaranteed crash on proof upload; the ATS exception permits plain `http://<Mac-LAN-IP>:8000` during development.

- [ ] **Step 1: Change the bundle identifier in ALL six build configurations with sed**

  From `/Users/machouse/Desktop/Projects/terrajobs/mobile`:

  ```bash
  sed -i '' 's/uz.terrajobs.app/uz.terrajobs.app/g' ios/Runner.xcodeproj/project.pbxproj
  ```

  This rewrites Runner (Debug/Release/Profile) to `uz.terrajobs.app` and RunnerTests (Debug/Release/Profile) to `uz.terrajobs.app.RunnerTests` in one pass — the RunnerTests occurrences are `uz.terrajobs.app.RunnerTests`, so the global substitution produces the correct suffixed id.

- [ ] **Step 2: VERIFY the sed — grep assertions**

  ```bash
  grep -c 'PRODUCT_BUNDLE_IDENTIFIER' ios/Runner.xcodeproj/project.pbxproj
  grep -c 'uz.terrajobs.app' ios/Runner.xcodeproj/project.pbxproj
  grep -c 'uz.terrajobs.app' ios/Runner.xcodeproj/project.pbxproj || echo "OK: no old id left"
  ```

  Expected output, in order:
  ```
  6
  6
  0
  OK: no old id left
  ```
  (grep exits non-zero when the count is 0, hence the `|| echo`.)

- [ ] **Step 3: Add usage-description keys and the dev ATS exception to Info.plist**

  Edit `mobile/ios/Runner/Info.plist`. The file's keys are alphabetically ordered; the four new keys slot between `LSRequiresIPhoneOS` and `UIApplicationSceneManifest`, themselves in alphabetical order (`NSAppTransportSecurity < NSCameraUsageDescription < NSLocalNetworkUsageDescription < NSPhotoLibraryUsageDescription`). Note: user-facing strings stay Uzbek (spec: default language Uzbek); iOS shows these verbatim in permission dialogs — they are OS-level strings, not app components, so the "no hard-coded strings in components" rule does not apply here.

  Replace this exact hunk:

  ```xml
  	<key>LSRequiresIPhoneOS</key>
  	<true/>
  	<key>UIApplicationSceneManifest</key>
  ```

  with:

  ```xml
  	<key>LSRequiresIPhoneOS</key>
  	<true/>
  	<!-- ============================================================== -->
  	<!-- DEV-ONLY ATS EXCEPTION.                                        -->
  	<!-- NSAllowsArbitraryLoads=true lets the app talk to the local     -->
  	<!-- Django server over plain http://<Mac-LAN-IP>:8000 during        -->
  	<!-- development. It disables App Transport Security globally.      -->
  	<!-- REMOVE THIS WHOLE NSAppTransportSecurity DICT BEFORE APP STORE -->
  	<!-- SUBMISSION — tracked in docs/RELEASE_CHECKLIST.md.              -->
  	<!-- (Xcode's plist editor may strip XML comments if it rewrites    -->
  	<!-- this file — the checklist doc is the durable reminder.)         -->
  	<!-- ============================================================== -->
  	<key>NSAppTransportSecurity</key>
  	<dict>
  		<key>NSAllowsArbitraryLoads</key>
  		<true/>
  	</dict>
  	<key>NSCameraUsageDescription</key>
  	<string>Ish natijasini tasdiqlash uchun rasm olishga ruxsat kerak</string>
  	<key>NSLocalNetworkUsageDescription</key>
  	<string>Dastur ishlab chiqish rejimida lokal tarmoqdagi serverga ulanish uchun ruxsat kerak</string>
  	<key>NSPhotoLibraryUsageDescription</key>
  	<string>Ish natijasi rasmini galereyadan tanlash uchun ruxsat kerak</string>
  	<key>UIApplicationSceneManifest</key>
  ```

  (Everything after `<key>UIApplicationSceneManifest</key>` — the `<dict>` that follows it at line 30 of the current file — is untouched.)

- [ ] **Step 4: Create `docs/RELEASE_CHECKLIST.md`** (repo root `docs/` directory already exists — it contains `superpowers/`)

  Full file content:

  ```markdown
  # Release Checklist — TerraJobs

  Items that MUST be done before any store submission. Each was deliberately
  configured for local development and is unsafe or non-compliant in production.

  ## iOS (before App Store submission)

  - [ ] **Remove the ATS exception.** Delete the entire `NSAppTransportSecurity`
        dict (`NSAllowsArbitraryLoads = true`) from `mobile/ios/Runner/Info.plist`.
        It exists only so debug builds can reach the local Django server over
        plain `http://<Mac-LAN-IP>:8000`. Production talks HTTPS only.
  - [ ] Replace free-Apple-ID personal-team signing with a paid Apple Developer
        Program team (required for TestFlight/App Store and for APNs push).

  ## Android (before Play Store submission)

  - [ ] Replace the debug signing config in
        `mobile/android/app/build.gradle.kts` (`release` build type currently
        signs with the debug keystore) with a real upload keystore.

  ## Both platforms

  - [ ] Build releases with an explicit production API base:
        `flutter build … --dart-define=API_BASE=https://api.terrajobs.uz`
        (release builds throw `StateError` at first network use if `API_BASE`
        is missing — see `mobile/lib/core/config.dart`).
  ```

- [ ] **Step 5: VERIFY — plist lints, keys present, iOS debug build succeeds**

  ```bash
  plutil -lint ios/Runner/Info.plist
  /usr/libexec/PlistBuddy -c "Print :NSCameraUsageDescription" ios/Runner/Info.plist
  /usr/libexec/PlistBuddy -c "Print :NSAppTransportSecurity:NSAllowsArbitraryLoads" ios/Runner/Info.plist
  ```

  Expected output:
  ```
  ios/Runner/Info.plist: OK
  Ish natijasini tasdiqlash uchun rasm olishga ruxsat kerak
  true
  ```

  Then the build (from `/Users/machouse/Desktop/Projects/terrajobs/mobile`):

  ```bash
  flutter build ios --debug --no-codesign
  ```

  Expected final line:
  ```
  ✓ Built build/ios/iphoneos/Runner.app
  ```

  Note: on a Mac that has never built for iOS with this Xcode, the first run may trigger a **one-time multi-GB iOS platform download** inside Xcode (`xcodebuild -downloadPlatform iOS` equivalent) — let it finish; subsequent builds are fast. If prompted, run `sudo xcodebuild -license accept` first.

- [ ] **Step 6: Commit**

  ```bash
  git add mobile/ios/Runner.xcodeproj/project.pbxproj mobile/ios/Runner/Info.plist docs/RELEASE_CHECKLIST.md
  git commit -m "ios: bundle id uz.terrajobs.app, permission strings, dev ATS exception

  - PRODUCT_BUNDLE_IDENTIFIER uz.terrajobs.app -> uz.terrajobs.app in all
    six build configurations (Runner + RunnerTests x Debug/Release/Profile)
  - Info.plist: NSCameraUsageDescription / NSPhotoLibraryUsageDescription
    (fixes guaranteed crash on proof upload), NSLocalNetworkUsageDescription,
    dev-only NSAllowsArbitraryLoads (removal tracked in docs/RELEASE_CHECKLIST.md)

  Co-Authored-By: Claude Fable 5 <noreply@anthropic.com>"
  ```

---

### Task 23: Android runability — permissions, debug cleartext config, applicationId, minSdk

**Files:**
- Modify: `mobile/android/app/src/main/AndroidManifest.xml` (add two `<uses-permission>` elements before `<application>` at line 2)
- Create: `mobile/android/app/src/debug/res/xml/network_security_config.xml`
- Modify: `mobile/android/app/src/debug/AndroidManifest.xml` (add `<application>` overlay; file currently only declares `INTERNET`)
- Modify: `mobile/android/app/build.gradle.kts` (line 19 `applicationId`, line 22 `minSdk`)
- Test: none (config edit — VERIFICATION step: `flutter build apk --debug` + grep assertions)

**Interfaces:**
- Consumes: existing manifests and `build.gradle.kts` exactly as in the repo (namespace `uz.terrajobs.app` on line 8 **stays** — `MainActivity.kt` lives at `android/app/src/main/kotlin/com/example/terrajobs/MainActivity.kt` and the manifest's `.MainActivity` resolves against the namespace, so no Kotlin file moves).
- Produces: `applicationId "uz.terrajobs.app"` (must match the Firebase `google-services.json` created in Phase C — create the Firebase Android app with this id); `POST_NOTIFICATIONS` install-time declaration (Phase C's runtime-permission flow depends on it); `@xml/network_security_config` (debug source set only) that LAN-testing docs (Task 24) tell the user to extend with their Mac's IP.

Why: the spec (§12 Android) — release builds currently have **no network access at all** (main manifest lacks `INTERNET`; only the debug overlay declares it). `POST_NOTIFICATIONS` is required on Android 13+ for Phase C push. Cleartext HTTP to `10.0.2.2`/LAN hosts must be allowed in **debug only** (Android 9+ blocks cleartext by default). `minSdk = 24` is pinned explicitly per spec (also the floor for `android:networkSecurityConfig`, added in API 24).

- [ ] **Step 1: Add permissions to the main manifest**

  In `mobile/android/app/src/main/AndroidManifest.xml`, replace this exact hunk (lines 1–2):

  ```xml
  <manifest xmlns:android="http://schemas.android.com/apk/res/android">
      <application
  ```

  with:

  ```xml
  <manifest xmlns:android="http://schemas.android.com/apk/res/android">
      <!-- Network access for the API + websockets (release builds have no
           permissions at all without this — debug only inherits INTERNET from
           the debug overlay manifest). -->
      <uses-permission android:name="android.permission.INTERNET"/>
      <!-- Android 13+ notification permission; requested at runtime in Phase C. -->
      <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
      <application
  ```

  The rest of the file (the `<application>` attributes, `<activity>`, `flutterEmbedding` meta-data, `<queries>`) is untouched.

- [ ] **Step 2: Create the debug-only network security config**

  Create directory + file `mobile/android/app/src/debug/res/xml/network_security_config.xml` (the `debug/res` directory does not exist yet — creating the file creates it). Full file content:

  ```xml
  <?xml version="1.0" encoding="utf-8"?>
  <!-- DEBUG BUILDS ONLY (lives in the debug source set; never merged into
       release). Allows plain-HTTP traffic to the local Django dev server.
       base-config permits cleartext to ANY host in debug, so a physical
       phone can reach http://<your-Mac-LAN-IP>:8000 without editing this
       file; the domain-config below documents the standard emulator host. -->
  <network-security-config>
      <base-config cleartextTrafficPermitted="true" />
      <domain-config cleartextTrafficPermitted="true">
          <!-- Android emulator's alias for the host machine: -->
          <domain includeSubdomains="false">10.0.2.2</domain>
          <!-- Optionally pin your Mac's LAN IP here (tighter than base-config),
               e.g. <domain includeSubdomains="false">192.168.1.42</domain> -->
      </domain-config>
  </network-security-config>
  ```

- [ ] **Step 3: Wire the config in the debug manifest overlay**

  Replace the **entire** content of `mobile/android/app/src/debug/AndroidManifest.xml` (currently 8 lines: the flutter-tool INTERNET comment + permission) with:

  ```xml
  <manifest xmlns:android="http://schemas.android.com/apk/res/android">
      <!-- The INTERNET permission is required for development. Specifically,
           the Flutter tool needs it to communicate with the running application
           to allow setting breakpoints, to provide hot reload, etc.
      -->
      <uses-permission android:name="android.permission.INTERNET"/>
      <!-- DEBUG-ONLY overlay: allow cleartext HTTP to the local Django server
           (emulator 10.0.2.2 / Mac LAN IP). The manifest merger adds these
           attributes to the main manifest's <application> for debug builds
           only; release builds keep Android's default cleartext block. -->
      <application
          android:usesCleartextTraffic="true"
          android:networkSecurityConfig="@xml/network_security_config" />
  </manifest>
  ```

  (No `tools:` namespace needed: the main manifest's `<application>` doesn't set either attribute, so the merger adds them without conflict. When `networkSecurityConfig` is present it takes precedence over `usesCleartextTraffic` on API 24+; keeping both is belt-and-braces and harmless.)

- [ ] **Step 4: applicationId and explicit minSdk in build.gradle.kts**

  In `mobile/android/app/build.gradle.kts`, replace this exact hunk (lines 17–26):

  ```kotlin
      defaultConfig {
          // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
          applicationId = "uz.terrajobs.app"
          // You can update the following values to match your application needs.
          // For more information, see: https://flutter.dev/to/review-gradle-config.
          minSdk = flutter.minSdkVersion
          targetSdk = flutter.targetSdkVersion
          versionCode = flutter.versionCode
          versionName = flutter.versionName
      }
  ```

  with:

  ```kotlin
      defaultConfig {
          applicationId = "uz.terrajobs.app"
          // Explicit floor (Android 7.0): required for networkSecurityConfig
          // and pinned so a Flutter default bump can't change it silently.
          minSdk = 24
          targetSdk = flutter.targetSdkVersion
          versionCode = flutter.versionCode
          versionName = flutter.versionName
      }
  ```

  `namespace = "uz.terrajobs.app"` on line 8 is deliberately **not** changed (it's the Kotlin package/R-class namespace, invisible to users and to the store; changing it would force moving `MainActivity.kt`).

- [ ] **Step 5: VERIFY — grep assertions for every edit**

  From `/Users/machouse/Desktop/Projects/terrajobs/mobile`:

  ```bash
  grep -c 'android.permission.INTERNET' android/app/src/main/AndroidManifest.xml
  grep -c 'android.permission.POST_NOTIFICATIONS' android/app/src/main/AndroidManifest.xml
  grep -c 'applicationId = "uz.terrajobs.app"' android/app/build.gradle.kts
  grep -c 'minSdk = 24' android/app/build.gradle.kts
  grep -c 'namespace = "uz.terrajobs.app"' android/app/build.gradle.kts
  grep -c 'android:networkSecurityConfig="@xml/network_security_config"' android/app/src/debug/AndroidManifest.xml
  grep -c 'cleartextTrafficPermitted="true"' android/app/src/debug/res/xml/network_security_config.xml
  ```

  Expected output (one line per command):
  ```
  1
  1
  1
  1
  1
  1
  2
  ```

- [ ] **Step 6: VERIFY — debug APK builds**

  ```bash
  flutter build apk --debug
  ```

  Expected final line:
  ```
  ✓ Built build/app/outputs/flutter-apk/app-debug.apk
  ```

  (First run after a gradle change re-resolves dependencies; a couple of minutes is normal.)

- [ ] **Step 7: Commit**

  ```bash
  git add mobile/android/app/src/main/AndroidManifest.xml mobile/android/app/src/debug/AndroidManifest.xml mobile/android/app/src/debug/res/xml/network_security_config.xml mobile/android/app/build.gradle.kts
  git commit -m "android: INTERNET+POST_NOTIFICATIONS, debug cleartext config, uz.terrajobs.app id, minSdk 24

  - main manifest gains INTERNET (release builds previously had no network
    access at all) and POST_NOTIFICATIONS (Android 13+, runtime flow in Phase C)
  - debug-only network_security_config allowing cleartext to 10.0.2.2 / LAN,
    wired via debug manifest overlay; release keeps the default cleartext block
  - applicationId -> uz.terrajobs.app; explicit minSdk = 24; namespace unchanged

  Co-Authored-By: Claude Fable 5 <noreply@anthropic.com>"
  ```

---

### Task 24: Config fail-fast in release + LAN/iPhone testing docs

**Files:**
- Create: `mobile/test/core/config_test.dart`
- Modify: `mobile/lib/core/config.dart` (full rewrite shown; file is 32 lines)
- Modify: `GETTING_STARTED.md` (section 1 runserver line ~line 20; section 2 "Run the mobile app" lines 26–40; Troubleshooting first bullet lines 165–167)
- Modify: `README.md` (mobile quickstart lines 61–67 — remove `flutter create .`)
- Create: `docs/IPHONE_TESTING.md`
- Test: `mobile/test/core/config_test.dart`

**Interfaces:**
- Consumes: existing `AppConfig` (`lib/core/config.dart`) — static getters `apiBase`, `apiUrl`, `wsBase`, const `currency`, private `_explicit` from `String.fromEnvironment('API_BASE')`. All call sites use `AppConfig.apiBase`/`apiUrl`/`wsBase`; no signature changes.
- Produces: `AppConfig.apiBase` — unchanged signature (`static String get apiBase`), new contract: **throws `StateError('API_BASE is required for release builds')` at first access in release mode when no `--dart-define=API_BASE` was provided**; debug/profile behavior unchanged. `docs/IPHONE_TESTING.md` — referenced by GETTING_STARTED.md and by Task 25's manual smoke list.

Why: spec §12 — "Release builds fail fast if `API_BASE` isn't provided (no silent localhost)"; §12 iOS docs bullets — LAN run instructions, remove destructive `flutter create .`, signing walkthrough.

Note on TDD honesty: the debug-passthrough test below **passes against the current code too** — it's a regression guard proving the release-mode change doesn't alter debug behavior. The release branch itself cannot be executed in `flutter test` (`kReleaseMode` is a compile-time constant, `false` under test), so it is covered by a code comment + `flutter analyze` + the release-build step in `docs/RELEASE_CHECKLIST.md`. We still write the test first.

- [ ] **Step 1: Write the test**

  Create `mobile/test/core/config_test.dart` (the `test/core/` directory does not exist yet):

  ```dart
  import 'package:flutter/foundation.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/core/config.dart';

  void main() {
    // NOTE: these tests run in debug mode (kReleaseMode == false), so they
    // pin the DEBUG passthrough behavior. The release-mode fail-fast branch
    // (StateError when API_BASE is absent) cannot execute under `flutter test`
    // because kReleaseMode is a compile-time constant; it is verified by
    // `flutter analyze` (the branch must compile) and exercised by any
    // `flutter build apk --release` without --dart-define=API_BASE, which
    // throws at first network call.
    group('AppConfig debug defaults (no API_BASE dart-define)', () {
      tearDown(() {
        debugDefaultTargetPlatformOverride = null;
      });

      test('android targets the emulator host alias 10.0.2.2', () {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        expect(AppConfig.apiBase, 'http://10.0.2.2:8000');
      });

      test('iOS targets localhost', () {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        expect(AppConfig.apiBase, 'http://127.0.0.1:8000');
      });

      test('apiUrl appends /api and wsBase swaps the scheme', () {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        expect(AppConfig.apiUrl, 'http://10.0.2.2:8000/api');
        expect(AppConfig.wsBase, 'ws://10.0.2.2:8000');
      });
    });

    test('explicit API_BASE dart-define wins on every platform', () {
      // In this test binary no API_BASE was defined, so the getter must fall
      // through to platform defaults rather than returning an empty string.
      expect(AppConfig.apiBase, isNotEmpty);
      expect(AppConfig.apiBase, startsWith('http://'));
    });
  }
  ```

- [ ] **Step 2: Run the test — passes against current code (regression baseline)**

  From `/Users/machouse/Desktop/Projects/terrajobs/mobile`:

  ```bash
  flutter test test/core/config_test.dart
  ```

  Expected final line:
  ```
  All tests passed!
  ```

  (If this baseline fails, stop — the current config behavior differs from what the suite pins, and the discrepancy must be understood first.)

- [ ] **Step 3: Rewrite `lib/core/config.dart` with the release fail-fast**

  Full new content of `mobile/lib/core/config.dart`:

  ```dart
  import 'package:flutter/foundation.dart'
      show kIsWeb, kReleaseMode, defaultTargetPlatform, TargetPlatform;

  /// App-wide configuration.
  class AppConfig {
    /// Optional explicit override via `--dart-define=API_BASE=https://api.terrajobs.uz`.
    static const String _explicit =
        String.fromEnvironment('API_BASE', defaultValue: '');

    /// Backend base URL, chosen at runtime based on the host platform.
    ///
    /// - Web (Chrome): 127.0.0.1
    /// - macOS / Linux / Windows desktop: 127.0.0.1
    /// - iOS Simulator: 127.0.0.1
    /// - Android Emulator: 10.0.2.2  (its alias for the host machine)
    /// - Physical device: pass `--dart-define=API_BASE=http://<your-LAN-IP>:8000`
    ///
    /// RELEASE builds refuse to fall back to a localhost developer URL:
    /// building without `--dart-define=API_BASE=...` throws [StateError] at
    /// the first access. (This branch is compile-time dead in debug/profile
    /// and under `flutter test`, where kReleaseMode is false — see
    /// test/core/config_test.dart for the debug-passthrough coverage.)
    static String get apiBase {
      if (_explicit.isNotEmpty) return _explicit;
      if (kReleaseMode) {
        throw StateError('API_BASE is required for release builds');
      }
      if (kIsWeb) return 'http://127.0.0.1:8000';
      if (defaultTargetPlatform == TargetPlatform.android) {
        return 'http://10.0.2.2:8000';
      }
      return 'http://127.0.0.1:8000';
    }

    static String get apiUrl => '$apiBase/api';

    /// Websocket base (ws:// or wss://).
    static String get wsBase => apiBase.replaceFirst('http', 'ws');

    static const String currency = 'UZS';
  }
  ```

- [ ] **Step 4: Run test + analyze to verify the change is behavior-preserving in debug and compiles clean**

  ```bash
  flutter test test/core/config_test.dart
  flutter analyze
  ```

  Expected:
  ```
  All tests passed!
  ```
  and
  ```
  No issues found! (ran in Xs)
  ```

- [ ] **Step 5: Rewrite the run-the-app docs in GETTING_STARTED.md**

  Three edits to `/Users/machouse/Desktop/Projects/terrajobs/GETTING_STARTED.md`.

  **(a)** In section 1, replace:

  ```markdown
  python manage.py createsuperuser     # so you can log into /admin/
  python manage.py runserver
  ```

  ```markdown
  The API is now at `http://127.0.0.1:8000/`. The Django admin (inspect wallets,
  ledger entries, and the job lifecycle) is at `http://127.0.0.1:8000/admin/`.
  ```

  with:

  ```markdown
  python manage.py createsuperuser     # so you can log into /admin/
  python manage.py runserver 0.0.0.0:8000
  ```

  ```markdown
  Binding to `0.0.0.0` makes the API reachable both at `http://127.0.0.1:8000/`
  (this machine, emulators) and at `http://<your-Mac-LAN-IP>:8000/` (physical
  phones on the same Wi-Fi). The Django admin (inspect wallets, ledger entries,
  and the job lifecycle) is at `http://127.0.0.1:8000/admin/`.
  ```

  **(b)** Replace the whole of section 2 (lines 26–40), i.e. this exact block:

  ```markdown
  ## 2. Run the mobile app

  With the backend running, in a second terminal:

  ```bash
  cd mobile
  flutter create .                     # one-time: scaffolds android/ ios/ around lib/
  flutter pub get

  # Android emulator (reaches your machine at 10.0.2.2 automatically):
  flutter run

  # iOS simulator or a custom host:
  flutter run --dart-define=API_BASE=http://localhost:8000
  ```
  ```

  with:

  ```markdown
  ## 2. Run the mobile app

  With the backend running, in a second terminal:

  ```bash
  cd mobile
  flutter pub get

  # Android emulator (reaches your machine at 10.0.2.2 automatically):
  flutter run

  # iOS simulator (localhost works directly):
  flutter run
  ```

  > **Do NOT run `flutter create .`** — it regenerates the `android/` and `ios/`
  > platform files and silently reverts this project's manifest/plist/gradle
  > customizations (only `lib/main.dart` and the Xcode project file are
  > protected via `.metadata` `unmanaged_files`). The platform folders are
  > already committed; `flutter pub get` is all the setup needed.

  ### Physical iPhone / Android phone (same Wi-Fi as your Mac)

  1. Find your Mac's LAN IP:

     ```bash
     ipconfig getifaddr en0        # Wi-Fi; try en1 if this prints nothing
     ```

  2. Make sure the backend was started with `runserver 0.0.0.0:8000` (section 1).

  3. Run on the device, pointing the app at your Mac:

     ```bash
     flutter devices               # note your phone's device id
     flutter run -d <device-id> --dart-define=API_BASE=http://<LAN-IP>:8000
     ```

  For iPhone specifically — free-Apple-ID code signing, enabling Developer
  Mode, trusting the developer certificate — follow
  [docs/IPHONE_TESTING.md](docs/IPHONE_TESTING.md) once before the first run.
  ```

  **(c)** In the Troubleshooting section, replace:

  ```markdown
  - **App can't reach the backend.** On the Android emulator the host is
    `10.0.2.2`, not `localhost`. On iOS simulator `localhost` works. Override with
    `--dart-define=API_BASE=...` for a physical device (use your machine's LAN IP).
  ```

  with:

  ```markdown
  - **App can't reach the backend.** On the Android emulator the host is
    `10.0.2.2`, not `localhost`. On iOS simulator `localhost` works. For a
    physical device, start the backend on `0.0.0.0:8000` and pass
    `--dart-define=API_BASE=http://<your-Mac-LAN-IP>:8000` (see section 2;
    iPhone-specific issues: `docs/IPHONE_TESTING.md`).
  ```

- [ ] **Step 6: Remove `flutter create .` from README.md**

  In `/Users/machouse/Desktop/Projects/terrajobs/README.md`, replace:

  ```markdown
  Mobile (with the backend running):
  ```bash
  cd mobile
  flutter create .      # scaffold native android/ ios/ around lib/
  flutter pub get
  flutter run
  ```
  ```

  with:

  ```markdown
  Mobile (with the backend running):
  ```bash
  cd mobile
  flutter pub get
  flutter run
  ```
  (Do not run `flutter create .` — it would regenerate and revert the committed
  platform config. Physical-device setup: see
  [GETTING_STARTED.md](GETTING_STARTED.md) and [docs/IPHONE_TESTING.md](docs/IPHONE_TESTING.md).)
  ```

- [ ] **Step 7: Create `docs/IPHONE_TESTING.md`**

  Full file content:

  ```markdown
  # Testing TerraJobs on a Physical iPhone (free Apple ID)

  You do NOT need a paid Apple Developer account to install debug builds on
  your own iPhone. A free Apple ID gives "personal team" signing with two
  limitations: the install expires after **7 days** (just run again to
  re-sign), and push notifications (APNs) are unavailable (in-app realtime
  over websockets still works).

  Prerequisites: Xcode installed and opened once (accept the license), iPhone
  and Mac on the **same Wi-Fi**, backend running on `0.0.0.0:8000`
  (see GETTING_STARTED.md section 1).

  ## 1. One-time: add your Apple ID to Xcode

  1. Open Xcode → **Settings…** (⌘,) → **Accounts** tab.
  2. Click **+** (bottom-left) → **Apple Account** → sign in with your Apple ID.
  3. Your account appears with a team named **"<Your Name> (Personal Team)"**.

  ## 2. One-time: select the team for the Runner target

  1. Open the iOS workspace:

     ```bash
     open mobile/ios/Runner.xcworkspace
     ```

  2. In the left sidebar select the **Runner** project → **Runner** TARGET →
     **Signing & Capabilities** tab.
  3. Check **"Automatically manage signing"**.
  4. **Team:** pick your **Personal Team**.
  5. Bundle Identifier should read `uz.terrajobs.app`. If Xcode reports the
     identifier is unavailable (someone else's free team claimed it), append a
     suffix like `uz.terrajobs.app.<yourname>` — dev-only, harmless.
  6. Xcode creates the provisioning profile automatically. A yellow "profile
     will expire in 7 days" note is expected with a free account.

  ## 3. One-time: enable Developer Mode on the iPhone (iOS 16+)

  1. Plug the iPhone into the Mac with a cable; tap **Trust** on the phone
     when asked, and enter the passcode.
  2. On the iPhone: **Settings → Privacy & Security → Developer Mode** → ON.
     (The toggle only appears after the phone has been connected to Xcode
     once — do step 1 first, or run `flutter run` once and let it fail.)
  3. The iPhone restarts; confirm **Turn On** after the restart.

  ## 4. Run the app on the phone

  ```bash
  cd mobile
  flutter devices                      # find the iPhone's device id
  ipconfig getifaddr en0               # your Mac's LAN IP (try en1 if empty)
  flutter run -d <device-id> --dart-define=API_BASE=http://<LAN-IP>:8000
  ```

  First launch only: the app icon appears but iOS blocks it as an untrusted
  developer. On the iPhone go to **Settings → General → VPN & Device
  Management** → tap your Apple ID under *Developer App* → **Trust**. Launch
  again.

  When the app first talks to the backend, iOS shows a **"TerraJobs would like
  to find and connect to devices on your local network"** prompt — tap
  **Allow** (this is the `NSLocalNetworkUsageDescription` permission; denying
  it blocks the LAN API connection).

  ## 5. The 7-day re-sign cadence

  Free-provisioning profiles expire after 7 days; the app then refuses to
  launch ("app is no longer available"). Nothing is lost — reconnect the
  phone and `flutter run` (or press ▶ in Xcode) to re-sign and reinstall.
  A paid Apple Developer membership ($99/yr) removes the limit and unlocks
  APNs push — tracked in docs/RELEASE_CHECKLIST.md.

  ## 6. Optional: wireless debugging

  With the phone connected by cable once: in Xcode open **Window → Devices
  and Simulators**, select the iPhone, check **"Connect via network"**.
  Afterwards `flutter run -d <device-id>` works over Wi-Fi (slower installs;
  keep a cable handy for the first setup and big transfers).

  ## Troubleshooting

  | Symptom | Fix |
  |---|---|
  | "Untrusted Developer" alert on launch | Settings → General → VPN & Device Management → your Apple ID → **Trust** |
  | `flutter run` fails: "requires a development team" | Xcode → Runner target → Signing & Capabilities → select your Personal Team (section 2) |
  | "Developer Mode disabled" when launching | Settings → Privacy & Security → Developer Mode → ON, restart (section 3) |
  | App launches but every request fails / spinner forever | Backend not on `0.0.0.0:8000`, wrong `API_BASE` LAN IP, or phone on a different Wi-Fi. Test from the phone's Safari: `http://<LAN-IP>:8000/api/` should answer. |
  | Requests blocked, Xcode console mentions App Transport Security | The dev ATS exception (`NSAllowsArbitraryLoads`) is missing from `mobile/ios/Runner/Info.plist` — it ships in this repo; if you regenerated the iOS folder, restore it (and never run `flutter create .`). |
  | Local-network permission never prompted / was denied | Settings → Privacy & Security → Local Network → enable **TerraJobs** |
  | Worked last week, now "app is no longer available" | 7-day free-provisioning expiry — reconnect and `flutter run` to re-sign (section 5) |
  | Xcode wants a multi-GB download on first build | One-time iOS platform download — let it finish |
  ```

- [ ] **Step 8: VERIFY — grep assertions on the docs**

  From `/Users/machouse/Desktop/Projects/terrajobs`. The old instruction lines were exactly `flutter create .` followed by a `#`-comment; the warning prose added in Steps 5–6 never has that shape, so this pattern distinguishes runnable instruction from warning text:

  ```bash
  grep -n 'flutter create \. ' GETTING_STARTED.md README.md || echo "OK: no runnable flutter-create line"
  grep -c 'runserver 0.0.0.0:8000' GETTING_STARTED.md
  grep -c 'ipconfig getifaddr en0' GETTING_STARTED.md
  grep -c 'IPHONE_TESTING.md' GETTING_STARTED.md
  test -f docs/IPHONE_TESTING.md && echo "IPHONE_TESTING exists"
  ```

  Expected output, in order:

  ```
  OK: no runnable flutter-create line
  1
  1
  2
  IPHONE_TESTING exists
  ```

  Also eyeball that in both docs the remaining `flutter create` mentions live only in "Do NOT run" prose, never inside a fenced ```bash block.

- [ ] **Step 9: Commit**

  ```bash
  git add mobile/lib/core/config.dart mobile/test/core/config_test.dart GETTING_STARTED.md README.md docs/IPHONE_TESTING.md
  git commit -m "config: fail fast in release without API_BASE; LAN + iPhone testing docs

  - AppConfig.apiBase throws StateError in release builds when no
    --dart-define=API_BASE was provided (no silent localhost); debug
    passthrough pinned by test/core/config_test.dart
  - GETTING_STARTED/README: backend on 0.0.0.0:8000, LAN-IP run instructions,
    destructive 'flutter create .' instruction removed (would revert the
    committed platform config; .metadata only protects main.dart + pbxproj)
  - docs/IPHONE_TESTING.md: free-Apple-ID signing walkthrough, Developer
    Mode, trust dialog, 7-day re-sign, wireless debugging, troubleshooting

  Co-Authored-By: Claude Fable 5 <noreply@anthropic.com>"
  ```

---

### Task 25: Phase gate — full verification pass (no code)

**Files:**
- Create: none
- Modify: none (commit stragglers only if the checks below surface uncommitted files)
- Test: entire mobile + backend suites, both platform builds

**Interfaces:**
- Consumes: everything Tasks 22–24 produced (`uz.terrajobs.app` ids, manifests, `AppConfig` fail-fast, docs), plus all earlier workstreams' tests.
- Produces: a verified Phase A exit state (spec §14: "Each phase ends with tests green + a manual device check before the next begins"). No new interfaces.

Every step is a gate: if the expected output does not appear, STOP, fix (per `superpowers:systematic-debugging`), and re-run the gate before proceeding. Do not reorder — static checks first, suites, builds, then manual smoke.

- [ ] **Step 1: Flutter static analysis**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter analyze
  ```

  Expected final line: `No issues found! (ran in Xs)`

- [ ] **Step 2: Flutter test suite**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test
  ```

  Expected final line: `All tests passed!`
  (Must include `test/core/config_test.dart` from Task 24 plus every widget/unit test added by earlier workstreams.)

- [ ] **Step 3: Backend test suite**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/backend && .venv/bin/python manage.py test -v 1
  ```

  Expected tail:
  ```
  ----------------------------------------------------------------------
  Ran NNN tests in X.XXXs

  OK
  ```
  (Any `FAILED (failures=…, errors=…)` fails the gate.)

- [ ] **Step 4: Android debug build**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter build apk --debug
  ```

  Expected final line: `✓ Built build/app/outputs/flutter-apk/app-debug.apk`

- [ ] **Step 5: iOS debug build (no codesign)**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter build ios --debug --no-codesign
  ```

  Expected final line: `✓ Built build/ios/iphoneos/Runner.app`
  (If this Mac never built iOS before, the one-time multi-GB iOS platform download runs first — see Task 22 Step 5 note.)

- [ ] **Step 6: Manual smoke — Android emulator**

  Start the backend (`cd /Users/machouse/Desktop/Projects/terrajobs/backend && .venv/bin/python manage.py runserver 0.0.0.0:8000`), boot an Android emulator, then `cd mobile && flutter run`. Verify each item:

  - [ ] App cold-starts to the login screen with no red error screen and no exception spam in the `flutter run` console.
  - [ ] Log in as the demo worker from GETTING_STARTED.md (`+998901112233` / `demo12345`) — login succeeds (proves `INTERNET` permission + `10.0.2.2` cleartext path end-to-end).
  - [ ] The job feed loads and shows the seeded job *"Deep clean 3-room apartment"* (run `python manage.py seed_demo` first if the DB is fresh).
  - [ ] Toggle theme (Settings): **both light and dark modes render** — no black-on-black or white-on-white text anywhere on Login, Feed, Wallet, Profile.
  - [ ] Wallet screen shows the demo worker's balance (200,000 UZS on a fresh seed).

- [ ] **Step 7: Manual smoke — physical iPhone (optional, requires the owner's phone)**

  Follow `docs/IPHONE_TESTING.md` end-to-end: personal-team signing, Developer Mode, `flutter run -d <device-id> --dart-define=API_BASE=http://<LAN-IP>:8000`. Verify: trust dialog handled, local-network prompt allowed, login as demo hirer (`+998907778899` / `demo12345`) works over the LAN, camera permission dialog shows the Uzbek `NSCameraUsageDescription` string when uploading a proof photo. If no iPhone is available now, mark this item deferred in the phase notes — it does not block the gate, per the spec's owner-device constraint.

- [ ] **Step 8: Commit stragglers + git log sanity**

  ```bash
  cd /Users/machouse/Desktop/Projects/terrajobs
  git status --short
  ```

  Expected: empty output. If any files from Tasks 22–24 are listed, add them to the commit of the task they belong to conceptually (fixup commit named after that task, e.g. `git add <paths> && git commit -m "ios: follow-up — <what was missed>"` with the Co-Authored-By trailer).

  Then verify one commit per task landed:

  ```bash
  git log --oneline -4
  ```

  Expected: the three commits from Tasks 22, 23, 24 (newest first: `config: fail fast…`, `android: INTERNET+POST_NOTIFICATIONS…`, `ios: bundle id uz.terrajobs.app…`) above the pre-existing history. No commit mixes files from two tasks (`git show --stat <sha>` on each to confirm the file lists match the task boundaries).
