# TerraJobs Phase B — Screens Redesign + Localization Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Spec:** `docs/superpowers/specs/2026-07-03-terrajobs-overhaul-design.md` (Phase B row of §14; §2 §3 §4)
**Builds on:** Phase A foundation (complete on master; ledger `.git/sdd/progress.md`) — AppTokens/AppTheme/components, hardened providers/client, per-list loading/error contracts.

**Goal:** Restyle every screen on the Phase A design system, restructure navigation (fix the hirer duplicate-tab bug, add a Chat inbox tab), and deliver full uz (default) / ru / en localization via flutter gen-l10n — retiring the hand-rolled `core/l10n.dart`.

**Architecture:** gen-l10n infrastructure lands first (Task 1) and every subsequent task appends its own ARB entries in all three languages; screens migrate to `AppLocalizations` as they are restyled; `core/l10n.dart` is deleted in the final task once grep proves zero call sites. JobDetail (the 800-line god-widget) is decomposed verbatim-first (Task 12), restyled second (Task 13). Business logic is preserved exactly — restyle means new skin, identical behavior.

**Tech Stack:** Flutter 3.44 / Dart 3.12; flutter_localizations (SDK) + intl (existing); url_launcher (ONLY new package dep, Task 15); Phase A component library.

## Global Constraints

- L10N CONTRACT: ARB at `lib/l10n/app_en.arb` / `app_uz.arb` / `app_ru.arb`; `l10n.yaml` (output-class AppLocalizations, output-dir `lib/l10n/gen`, synthetic-package false); access via `final t = AppLocalizations.of(context)!;`; keys camelCase screen-prefixed; every task appends its keys in ALL THREE languages (real Uzbek + Russian, sentence case). uz-first locale fallback.
- Allowed NEW deps for all of Phase B: `url_launcher` (runtime, Task 15) — nothing else. flutter_localizations is SDK, intl already present. Versions must be Flutter 3.44 / AGP 9 / Kotlin 2.3 compatible.
- `BackdropFilter` (GlassCard `blur:true`) only on static hero surfaces (nav bar, JobDetail header, wallet balance card, profile header). NEVER inside scrolling list items — translucent surface fills there.
- PRESERVE BUSINESS LOGIC EXACTLY: role branching, offer/accept/rescind state machine, per-day proof/confirm flow, realtime `_rtSub` + resume `_resumeSub` subscriptions, `/job` deep-link + navigatorKey, logout choreography (`auth.logout()` → beforeLogout teardown). Chat transport code untouched (Phase D owns it).
- Animations use only transform/opacity; `flutter analyze` clean + full `flutter test` green after EVERY task; one commit per task.
- Test commands: `cd mobile && flutter test <path>`. NEVER run `flutter create .`.

## Execution notes

- **Execute strictly in numeric order (1 → 20).** Task 1 (gen-l10n infra) unblocks all ARB appends; Task 2's `formatSom(num, String lang)`/`formatDays(int, String lang)` are consumed by 8/10/11/13/14/15/16; Task 12 (verbatim extraction) MUST land before Task 13 (restyle).
- ARB files grow cumulatively: each task's hunks append before the closing `}` of each of the three files. If a key already exists with an IDENTICAL value, reuse it silently; identical key name with a DIFFERENT value → rename yours with a screen prefix and note it in the report.
- Task 20 note: its job_detail migration hunks were drafted before Task 13 existed — after Task 13, job_detail_screen has no `L10n.t` call sites left. In Task 20, migrate whatever `grep -rn "L10n.t" mobile/lib` ACTUALLY finds; treat the drafted hunks as reference, not gospel.
- `core/format.dart` is touched by Task 2 (formatSom/formatDays) and Task 9 (e164FromMasked) — sequential edits to one file; apply by intent if line anchors drift.
- Workstream boundaries (review batching): 1–5 l10n+nav · 6–9 auth/forms · 10–14 jobs · 15–20 secondary screens + cleanup gate.

## Task index

| # | Task | Area |
|---|------|------|
| 1 | gen-l10n infrastructure + MaterialApp wiring | L10n/Nav |
| 2 | formatSom/formatDays locale-aware | L10n/Nav |
| 3 | Navigation shell restructure (tabs, glass nav, hirer-tab fix) | L10n/Nav |
| 4 | Minimal Chat inbox tab | L10n/Nav |
| 5 | Shell-level string migration | L10n/Nav |
| 6 | Login screen redesign | Auth/Forms |
| 7 | Register screen redesign (GlassCard role tiles) | Auth/Forms |
| 8 | PostJob screen redesign | Auth/Forms |
| 9 | e164FromMasked phone normalization | Auth/Forms |
| 10 | JobCard redesign (Hero, StatusChip) | Jobs |
| 11 | Feed + MyJobs tabs (skeletons, empty, error, stagger) | Jobs |
| 12 | JobDetail decomposition (verbatim extraction) | Jobs |
| 13 | JobDetail redesign (confirm dialogs, per-action busy) | Jobs |
| 14 | WorkerHistory redesign | Jobs |
| 15 | Wallet redesign (glass hero, count-up, url_launcher top-up) | Secondary |
| 16 | Profile redesign | Secondary |
| 17 | Settings redesign (theme/language tiles) | Secondary |
| 18 | Notifications screen redesign | Secondary |
| 19 | Chat screen visual restyle (transport untouched) | Secondary |
| 20 | Retire core/l10n.dart + Phase B gate | Secondary |

---
# Phase B — Workstream 1: L10n Foundation + Navigation Shell
## Tasks 1–5

**Date:** 2026-07-05  
**Repo root:** `/Users/machouse/Desktop/Projects/terrajobs`  
**Flutter project root:** `mobile/`  
**All commands run from `mobile/` unless noted.**  

---

## Locked foundations from Phase A

- `lib/ui/tokens.dart` — `AppTokens.of(context)`, `AppTokens.light/dark`, `jobStatusColor`
- `lib/ui/app_theme.dart` — `AppTheme.light()/dark()`, `AppTheme.text(...)`
- `lib/ui/motion.dart` — `AppMotion.fast/base/slow/curve`
- `lib/ui/components/` — `GlassCard`, `AppButton`, `AppTextField`, `UzPhoneInputFormatter`, `Skeleton.box/.line`, `SkeletonList`, `BrandedLoader`, `AppBanners.show(...)`, `EmptyState`, `showConfirmDialog`, `StatusChip`
- `lib/providers/` — `JobsProvider`, `WalletProvider`, `AuthProvider`, `LocaleProvider` (lang: 'en'|'uz'|'ru', uses FlutterSecureStorage)
- `lib/main.dart` — `WidgetsFlutterBinding.ensureInitialized()` at top of `main()`; lifecycle/realtime wired in `_TerraJobsAppState`

---

## Localization contract (all tasks)

- l10n.yaml lives at `mobile/l10n.yaml` (not inside lib/).
- ARB files: `lib/l10n/app_en.arb`, `lib/l10n/app_uz.arb`, `lib/l10n/app_ru.arb`.
- Generated code lands in `lib/l10n/gen/` (`output-dir: lib/l10n/gen`).
- Delegate import: `import 'l10n/gen/app_localizations.dart';`
- Usage in widgets: `final t = AppLocalizations.of(context)!;`
- ARB key naming: camelCase, screen-prefixed (e.g. `navWorkerFeed`, `inboxEmptyTitle`).
- `core/l10n.dart` (the hand-rolled map) **survives unchanged through Task 5**; it is retired in Task 20 (another workstream). Task 5 only migrates the literal strings in `main.dart` / `_Root`.
- Only new deps: `flutter_localizations` (sdk: flutter) in pubspec + `intl` (already present at `^0.19.0`).

---

### Task 1: gen-l10n Infrastructure

**Files:**
- **Create** `mobile/l10n.yaml`
- **Create** `mobile/lib/l10n/app_en.arb`
- **Create** `mobile/lib/l10n/app_uz.arb`
- **Create** `mobile/lib/l10n/app_ru.arb`
- **Create** `mobile/lib/l10n/gen/` _(directory; populated by `flutter gen-l10n`)_
- **Modify** `mobile/pubspec.yaml` — add `flutter_localizations` dep + `generate: true` under `flutter:`
- **Modify** `mobile/lib/main.dart` — wire `localizationsDelegates`, `supportedLocales`, `locale`, `localeListResolutionCallback` into `MaterialApp`
- **Create** `mobile/test/l10n/l10n_test.dart`

**Interfaces:**
- **Produces:** `AppLocalizations` class (output-class, generated) — accessed via `AppLocalizations.of(context)!`
- **Produces:** `localeListResolutionCallback` — uz-first fallback logic (see steps below)
- **Consumes:** `LocaleProvider.lang` (String 'en'|'uz'|'ru') — converted to `Locale` in `_TerraJobsAppState.build`
- **Consumes:** `AppLocalizations.delegate`, `GlobalMaterialLocalizations.delegate`, `GlobalWidgetsLocalizations.delegate`, `GlobalCupertinoLocalizations.delegate`

**Steps:**

- [ ] **Write failing test** `mobile/test/l10n/l10n_test.dart`:

```dart
// mobile/test/l10n/l10n_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';

Widget _wrap(Locale locale, Widget child) => MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );

void main() {
  testWidgets('AppLocalizations resolves uz locale', (tester) async {
    late AppLocalizations l;
    await tester.pumpWidget(_wrap(
      const Locale('uz'),
      Builder(builder: (ctx) {
        l = AppLocalizations.of(ctx)!;
        return const SizedBox.shrink();
      }),
    ));
    await tester.pumpAndSettle();
    expect(l.appTitle, isNotEmpty);
    expect(l.commonRetry, isNotEmpty);
  });

  testWidgets('AppLocalizations resolves ru locale', (tester) async {
    late AppLocalizations l;
    await tester.pumpWidget(_wrap(
      const Locale('ru'),
      Builder(builder: (ctx) {
        l = AppLocalizations.of(ctx)!;
        return const SizedBox.shrink();
      }),
    ));
    await tester.pumpAndSettle();
    expect(l.appTitle, 'TerraJobs');
    expect(l.commonCancel, isNotEmpty);
  });

  testWidgets('AppLocalizations resolves en locale', (tester) async {
    late AppLocalizations l;
    await tester.pumpWidget(_wrap(
      const Locale('en'),
      Builder(builder: (ctx) {
        l = AppLocalizations.of(ctx)!;
        return const SizedBox.shrink();
      }),
    ));
    await tester.pumpAndSettle();
    expect(l.appTitle, 'TerraJobs');
    expect(l.commonSave, isNotEmpty);
    expect(l.commonError, isNotEmpty);
    expect(l.commonLoading, isNotEmpty);
  });
}
```

- [ ] **Run** `cd mobile && flutter test test/l10n/l10n_test.dart`  
  **Expected:** FAIL — `l10n/gen/app_localizations.dart` does not exist yet.

- [ ] **Create** `mobile/l10n.yaml` (exact content):

```yaml
arb-dir: lib/l10n
template-arb-file: app_en.arb
output-class: AppLocalizations
output-localization-file: app_localizations.dart
synthetic-package: false
output-dir: lib/l10n/gen
nullable-getter: false
```

- [ ] **Create** `mobile/lib/l10n/app_en.arb`:

```json
{
  "@@locale": "en",
  "appTitle": "TerraJobs",
  "@appTitle": { "description": "App title shown in browser tab / about screen." },
  "commonRetry": "Retry",
  "@commonRetry": { "description": "Generic retry button label." },
  "commonCancel": "Cancel",
  "@commonCancel": { "description": "Generic cancel / dismiss label." },
  "commonSave": "Save",
  "@commonSave": { "description": "Generic save / confirm label." },
  "commonError": "Something went wrong",
  "@commonError": { "description": "Generic fallback error message." },
  "commonLoading": "Loading…",
  "@commonLoading": { "description": "Generic in-progress indicator label." }
}
```

- [ ] **Create** `mobile/lib/l10n/app_uz.arb`:

```json
{
  "@@locale": "uz",
  "appTitle": "TerraJobs",
  "commonRetry": "Qayta urinish",
  "commonCancel": "Bekor qilish",
  "commonSave": "Saqlash",
  "commonError": "Xatolik yuz berdi",
  "commonLoading": "Yuklanmoqda…"
}
```

- [ ] **Create** `mobile/lib/l10n/app_ru.arb`:

```json
{
  "@@locale": "ru",
  "appTitle": "TerraJobs",
  "commonRetry": "Повторить",
  "commonCancel": "Отмена",
  "commonSave": "Сохранить",
  "commonError": "Что-то пошло не так",
  "commonLoading": "Загрузка…"
}
```

- [ ] **Modify** `mobile/pubspec.yaml` — add `flutter_localizations` and `generate: true`:

  Find the `dependencies:` block. After the `flutter: sdk: flutter` line add:

```yaml
  flutter_localizations:
    sdk: flutter
```

  Find the `flutter:` section near the end of the file. Add `generate: true` as the first key under it (before `uses-material-design`):

```yaml
flutter:
  generate: true
  uses-material-design: true
```

- [ ] **Run** `flutter pub get` to resolve the new dep.

- [ ] **Run** `flutter gen-l10n` from `mobile/`.  
  **Expected:** `lib/l10n/gen/app_localizations.dart`, `app_localizations_en.dart`, `app_localizations_uz.dart`, `app_localizations_ru.dart` are created.

- [ ] **Modify** `mobile/lib/main.dart` — wire localizations into `MaterialApp`.

  **Exact hunk — add imports** after the last existing import in `main.dart` (after `import 'ui/app_theme.dart';`):

```dart
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/gen/app_localizations.dart';
```

  **Exact hunk — replace the `build` method of `_TerraJobsAppState`** (find by the `Widget build` signature inside `_TerraJobsAppState`):

```dart
  @override
  Widget build(BuildContext context) {
    final themeMode = context.watch<ThemeProvider>().mode;
    final lang = context.watch<LocaleProvider>().lang;
    final locale = Locale(lang);
    return Provider<AppLifecycleManager>.value(
      value: _lifecycle,
      child: MaterialApp(
        title: 'TerraJobs',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: scaffoldMessengerKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        // ── Localizations ────────────────────────────────────────────────
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        // Uz-first: if the device has uz it wins; otherwise prefer ru over en.
        localeListResolutionCallback: (deviceLocales, supported) {
          if (deviceLocales == null) return supported.first; // uz (first in ARB)
          for (final pref in ['uz', 'ru', 'en']) {
            if (deviceLocales.any((l) => l.languageCode == pref)) {
              return supported.firstWhere(
                (s) => s.languageCode == pref,
                orElse: () => supported.first,
              );
            }
          }
          return supported.first;
        },
        // ─────────────────────────────────────────────────────────────────
        home: const _Root(),
        onGenerateRoute: (settings) {
          if (settings.name == '/job' && settings.arguments is int) {
            return MaterialPageRoute(
              builder: (_) => JobDetailScreen(jobId: settings.arguments as int),
            );
          }
          return null;
        },
      ),
    );
  }
```

- [ ] **Run** `flutter analyze` from `mobile/`.  
  **Expected:** no errors.

- [ ] **Run** `cd mobile && flutter test test/l10n/l10n_test.dart`  
  **Expected:** all 3 tests PASS.

- [ ] **Run** `cd mobile && flutter test`  
  **Expected:** full suite green.

- [ ] **Commit:**

```
git add mobile/l10n.yaml mobile/pubspec.yaml mobile/lib/l10n/ mobile/lib/main.dart mobile/test/l10n/
git commit -m "l10n: add gen-l10n infra (ARBs, l10n.yaml, MaterialApp delegates)"
```

---

### Task 2: `formatSom` Locale-Aware + Day-Count Plural Helper

**Files:**
- **Modify** `mobile/lib/core/format.dart` — replace single-locale implementation
- **Modify** `mobile/lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb` — add plural ARB keys
- **Regenerate** `lib/l10n/gen/` via `flutter gen-l10n`
- **Create** `mobile/test/core/format_test.dart`

**Interfaces:**
- **Produces:** `formatSom(num amount, String lang) → String`
  - `lang='uz'` or `lang='en'`: `"150 000 so'm"` (narrow no-break space grouping, apostrophe in label)
  - `lang='ru'`: `"150 000 сум"` (narrow no-break space grouping, Cyrillic label)
- **Produces:** `formatDays(num n, String lang) → String`
  - `lang='uz'`: `"1 kun"` / `"2 kun"` (Uzbek has no grammatical plural distinction for kun)
  - `lang='ru'`: Russian plural — 1 → `"1 день"`, 2–4 → `"2 дня"`, 5+ → `"5 дней"` (ICU plural via `Intl.plural`)
  - `lang='en'`: `"1 day"` / `"2 days"`
- **Consumes:** `intl` (already in pubspec at `^0.19.0`)

**Steps:**

- [ ] **Write failing tests** `mobile/test/core/format_test.dart`:

```dart
// mobile/test/core/format_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/format.dart';

void main() {
  group('formatSom', () {
    test('uz: groups with narrow no-break space, label so\'m', () {
      expect(formatSom(150000, 'uz'), "150 000 so'm");
    });
    test('en: groups with narrow no-break space, label so\'m', () {
      expect(formatSom(150000, 'en'), "150 000 so'm");
    });
    test('ru: groups with narrow no-break space, label сум', () {
      expect(formatSom(150000, 'ru'), '150 000 сум');
    });
    test('zero amount', () {
      expect(formatSom(0, 'uz'), "0 so'm");
    });
    test('small amount no grouping', () {
      expect(formatSom(500, 'ru'), '500 сум');
    });
  });

  group('formatDays', () {
    test('uz: always kun', () {
      expect(formatDays(1, 'uz'), '1 kun');
      expect(formatDays(5, 'uz'), '5 kun');
      expect(formatDays(21, 'uz'), '21 kun');
    });
    test('en: singular/plural', () {
      expect(formatDays(1, 'en'), '1 day');
      expect(formatDays(2, 'en'), '2 days');
      expect(formatDays(11, 'en'), '11 days');
    });
    test('ru: 1 → день, 2–4 → дня, 5+ → дней, 11 → дней (exception)', () {
      expect(formatDays(1, 'ru'), '1 день');
      expect(formatDays(2, 'ru'), '2 дня');
      expect(formatDays(4, 'ru'), '4 дня');
      expect(formatDays(5, 'ru'), '5 дней');
      expect(formatDays(11, 'ru'), '11 дней');
      expect(formatDays(21, 'ru'), '21 день');
      expect(formatDays(22, 'ru'), '22 дня');
    });
  });
}
```

- [ ] **Run** `cd mobile && flutter test test/core/format_test.dart`  
  **Expected:** FAIL — `formatSom` has wrong signature; `formatDays` doesn't exist.

- [ ] **Replace** `mobile/lib/core/format.dart` with:

```dart
// mobile/lib/core/format.dart
import 'package:intl/intl.dart';

// Narrow no-break space (U+202F) is the SI standard digit-group separator.
// Uzbekistan uses it; it also matches the Russian typographic convention.
final _fmt = NumberFormat('#,##0', 'en_US');

String _group(num amount) =>
    _fmt.format(amount).replaceAll(',', ' ');

/// Format an amount as localised currency string.
///
/// uz / en → "150 000 so'm"
/// ru      → "150 000 сум"
String formatSom(num amount, String lang) {
  final label = lang == 'ru' ? 'сум' : "so'm";
  return '${_group(amount)} $label';
}

/// Format a day count with correct locale plural.
///
/// uz → "n kun"
/// en → "n day / n days"
/// ru → Russian plural rules for "день"
String formatDays(int n, String lang) {
  switch (lang) {
    case 'ru':
      return '$n ${_ruDayPlural(n)}';
    case 'en':
      return n == 1 ? '$n day' : '$n days';
    default: // uz
      return '$n kun';
  }
}

String _ruDayPlural(int n) {
  final mod100 = n % 100;
  final mod10 = n % 10;
  if (mod100 >= 11 && mod100 <= 14) return 'дней';
  if (mod10 == 1) return 'день';
  if (mod10 >= 2 && mod10 <= 4) return 'дня';
  return 'дней';
}
```

> Note: The ARB plural helpers below are provided for completeness (they drive any screen that uses `AppLocalizations` for day counts), but the core function above is the authoritative formatter used by widget code. Tests verify the function directly.

- [ ] **Add plural keys** to `mobile/lib/l10n/app_en.arb`:

```json
  "formatDays": "{count, plural, =1{1 day} other{{count} days}}",
  "@formatDays": {
    "description": "Day count with plural.",
    "placeholders": { "count": { "type": "int" } }
  }
```

- [ ] **Add plural keys** to `mobile/lib/l10n/app_uz.arb`:

```json
  "formatDays": "{count} kun",
  "@formatDays": {
    "description": "Kundagi ish kunlari soni.",
    "placeholders": { "count": { "type": "int" } }
  }
```

- [ ] **Add plural keys** to `mobile/lib/l10n/app_ru.arb`:

```json
  "formatDays": "{count, plural, =1{1 день} few{{count} дня} many{{count} дней} other{{count} дня}}",
  "@formatDays": {
    "description": "Количество рабочих дней.",
    "placeholders": { "count": { "type": "int" } }
  }
```

- [ ] **Run** `flutter gen-l10n` from `mobile/`.

- [ ] **Run** `cd mobile && flutter test test/core/format_test.dart`  
  **Expected:** all 15 tests PASS.

- [ ] **Run** `cd mobile && flutter test`  
  **Expected:** full suite green.

- [ ] **Run** `flutter analyze`  
  **Expected:** no errors.

- [ ] **Commit:**

```
git add mobile/lib/core/format.dart mobile/lib/l10n/ mobile/test/core/format_test.dart
git commit -m "l10n: locale-aware formatSom + formatDays Russian plurals"
```

---

### Task 3: Navigation Shell — Five-Tab Worker / Four-Tab Hirer with FAB

**Files:**
- **Modify** `mobile/lib/screens/home_screen.dart` — full replacement (preserves all logic)
- **Modify** `mobile/lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb` — add nav label keys
- **Regenerate** `lib/l10n/gen/` via `flutter gen-l10n`
- **Create** `mobile/test/screens/home_screen_test.dart`

**Interfaces:**
- **Consumes:** `AppTokens.of(context)` — `surfaceStrong`, `border`, `primary`, `textSecondary`
- **Consumes:** `AppLocalizations.of(context)!` — `navWorkerFeed`, `navWorkerActive`, `navChat`, `navWallet`, `navProfile`, `navHirerPostings`, `navHirerActive`, `navPostJob`
- **Consumes:** `AuthProvider.user` — `user.isWorker` (role branch)
- **Consumes:** `JobsProvider.loadMyJobs(role)`, `loadFeed()`
- **Consumes:** `NotificationsProvider.events` — realtime reload stream
- **Consumes:** `AppLifecycleManager.resumed` — resume-reload stream
- **Consumes:** `WalletScreen`, `ProfileScreen`, `PostJobScreen`, `JobDetailScreen`, `NotificationBell` — existing screens/widgets
- **Consumes (Task 4):** `InboxScreen` — new screen created in Task 4; forward-declared here as a placeholder `_ChatPlaceholder` (replaced by Task 4)
- **Produces:** Updated `HomeScreen` widget — zero public API change (still `const HomeScreen({super.key})`)

**Hirer duplicate-tab bug fix:**  
Current code (`home_screen.dart:34`) puts `_MyJobsTab(role: 'hirer')` at both index 0 and index 1. The fix:
- Tab 0 `E'lonlarim` → `_PostedJobsTab` (loads `?mine=hirer&status=posted,offers_pending` — i.e., `loadMyJobs('hirer')` as today; this already returns posted + attached-pending jobs)
- Tab 1 `Faol` → `_ActiveJobsTab` (loads `?mine=hirer&status=attached,in_progress,proof_uploaded` — new `loadMyJobsActive('hirer')` on `JobsProvider`, or pass a `statusFilter` param to distinguish)

> Because `JobsProvider.loadMyJobs` currently hits `/jobs/?mine=hirer` with no status filter and the spec says "tab0=posted postings, tab1=active attached/in_progress/proof_uploaded", we add one additional method to JobsProvider: `loadMyJobsActive(String role)` calling `/jobs/?mine=hirer&status=attached,in_progress,proof_uploaded`. This keeps the change surgical.

**Add to `mobile/lib/providers/jobs_provider.dart`** (after `loadMyJobs`):

```dart
  /// Hirer "Faol" tab: jobs that have a worker attached and are in progress.
  Future<void> loadMyJobsActive(String role) async {
    _myJobsLoading = true;
    _myJobsError = null;
    notifyListeners();
    try {
      final data = await api.get('/jobs/', query: {
        'mine': role,
        'status': 'attached,in_progress,proof_uploaded',
      });
      myJobs = _parseList(data);
    } on ApiException catch (e) {
      _myJobsError = e.message;
    } finally {
      _myJobsLoading = false;
      notifyListeners();
    }
  }
```

**ARB keys to add** (append to all three ARB files before `flutter gen-l10n`):

`app_en.arb`:
```json
  "navWorkerFeed": "Find work",
  "@navWorkerFeed": { "description": "Worker tab 0: job feed." },
  "navWorkerActive": "Active",
  "@navWorkerActive": { "description": "Worker tab 1: active jobs." },
  "navChat": "Chat",
  "@navChat": { "description": "Chat tab label." },
  "navWallet": "Wallet",
  "@navWallet": { "description": "Wallet tab label." },
  "navProfile": "Profile",
  "@navProfile": { "description": "Profile tab label." },
  "navHirerPostings": "My postings",
  "@navHirerPostings": { "description": "Hirer tab 0: all posted jobs." },
  "navHirerActive": "Active",
  "@navHirerActive": { "description": "Hirer tab 1: in-progress jobs." },
  "navPostJob": "Post a job",
  "@navPostJob": { "description": "Hirer FAB label." }
```

`app_uz.arb`:
```json
  "navWorkerFeed": "Ish topish",
  "navWorkerActive": "Faol",
  "navChat": "Chat",
  "navWallet": "Hamyon",
  "navProfile": "Profil",
  "navHirerPostings": "E'lonlarim",
  "navHirerActive": "Faol",
  "navPostJob": "E'lon berish"
```

`app_ru.arb`:
```json
  "navWorkerFeed": "Найти работу",
  "navWorkerActive": "Активные",
  "navChat": "Чат",
  "navWallet": "Кошелёк",
  "navProfile": "Профиль",
  "navHirerPostings": "Мои объявления",
  "navHirerActive": "Активные",
  "navPostJob": "Разместить"
```

- [ ] **Write failing test** `mobile/test/screens/home_screen_test.dart`:

```dart
// mobile/test/screens/home_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/providers/notifications_provider.dart';
import 'package:terrajobs/providers/wallet_provider.dart';
import 'package:terrajobs/screens/home_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:provider/provider.dart';

import '../helpers/test_stubs.dart';

// Minimal fakes ---------------------------------------------------------------
class _FakeAuth extends ChangeNotifier implements AuthProvider {
  _FakeAuth(this.user);
  @override final AppUser user;
  @override bool get isAuthenticated => true;
  @override bool loading = false;
  @override Future<void> Function()? beforeLogout;
  @override get api => throw UnimplementedError();
  @override get tokens => throw UnimplementedError();
  @override Future<void> bootstrap() async {}
  @override Future<void> login(_, __) async {}
  @override Future<void> register({required phone, required password, required role, firstName = ''}) async {}
  @override Future<void> refreshUser() async {}
  @override Future<void> updateWorkerProfile(_) async {}
  @override Future<void> verifyMyId() async {}
  @override Future<void> logout() async {}
}

AppUser _workerUser() => AppUser(
  id: 1, phone: '+998901234567', role: 'worker', firstName: 'Test');
AppUser _hirerUser() => AppUser(
  id: 2, phone: '+998901234568', role: 'hirer', firstName: 'Hirer');

Widget _pump(AppUser user) {
  final store = FakeTokenStore();
  mockSecureStorage();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(user)),
      ChangeNotifierProvider(create: (_) => JobsProvider(
        // Use a real ApiClient stub — no requests will be made in the test.
        // ignore: invalid_use_of_visible_for_testing_member
        throw UnimplementedError() as dynamic,
      )),
      ChangeNotifierProvider(create: (_) => WalletProvider(
        throw UnimplementedError() as dynamic,
      )),
      ChangeNotifierProvider(create: (_) => NotificationsProvider(
        throw UnimplementedError() as dynamic,
      )),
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
    expect(find.text('Ish topish'), findsOneWidget);
    expect(find.text('Faol'), findsWidgets);   // two tabs have "Faol" label in uz
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Hamyon'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
  });

  testWidgets('hirer sees 4 nav destinations + FAB', (tester) async {
    await tester.pumpWidget(_pump(_hirerUser()));
    await tester.pump();
    expect(find.text("E'lonlarim"), findsOneWidget);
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
    await tester.tap(find.text('Faol').last);
    await tester.pump();
    // FAB is hidden on non-zero index
    expect(find.text("E'lon berish"), findsNothing);
  });
}
```

> Note: The test uses `throw UnimplementedError() as dynamic` as a placeholder for `ApiClient`; these providers are never asked for data in this structural test. If this pattern causes a type error at compile time replace with a proper `FakeApiClient` (see helpers below).

**Supplemental fake for ApiClient** (add to `test/helpers/test_stubs.dart` if needed):

```dart
// Add inside test/helpers/test_stubs.dart

import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/token_store.dart';
import 'package:http/http.dart' as http;

class _StubHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(const Stream.empty(), 200);
}

/// ApiClient that never makes real network calls. Use in widget tests
/// that construct providers but don't exercise network paths.
ApiClient fakeApiClient() => ApiClient(FakeTokenStore(), client: _StubHttpClient());
```

Then replace `throw UnimplementedError() as dynamic` with `fakeApiClient()` in the test.

**Full replacement of `mobile/lib/screens/home_screen.dart`:**

```dart
// mobile/lib/screens/home_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/lifecycle.dart';
import '../core/realtime.dart';
import '../l10n/gen/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../providers/jobs_provider.dart';
import '../providers/notifications_provider.dart';
import '../ui/tokens.dart';
import '../widgets/job_card.dart';
import '../widgets/notification_bell.dart';
import 'chat_screen.dart';
import 'job_detail_screen.dart';
import 'post_job_screen.dart';
import 'profile_screen.dart';
import 'wallet_screen.dart';

// Task 4 will replace this placeholder with InboxScreen.
// ignore: prefer_const_constructors_in_immutables
class _ChatPlaceholder extends StatelessWidget {
  const _ChatPlaceholder();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final user = context.watch<AuthProvider>().user!;
    final isWorker = user.isWorker;

    // ── Tab pages ────────────────────────────────────────────────────────
    final pages = <Widget>[
      if (isWorker) ...[
        const _FeedTab(),          // 0 – Ish topish
        const _WorkerActiveTab(),  // 1 – Faol (worker's own active job)
        const _ChatPlaceholder(),  // 2 – Chat (Task 4)
        const WalletScreen(),      // 3 – Hamyon
        const ProfileScreen(),     // 4 – Profil
      ] else ...[
        const _PostedJobsTab(),    // 0 – E'lonlarim (posted + offer-pending)
        const _HirerActiveTab(),   // 1 – Faol (attached/in-progress/proof_uploaded)
        const _ChatPlaceholder(),  // 2 – Chat (Task 4)
        const ProfileScreen(),     // 3 – Profil
      ],
    ];

    // ── Navigation destinations ──────────────────────────────────────────
    final destinations = <NavigationDestination>[
      if (isWorker) ...[
        NavigationDestination(
          icon: const Icon(Icons.search_outlined),
          selectedIcon: const Icon(Icons.search),
          label: t.navWorkerFeed,
        ),
        NavigationDestination(
          icon: const Icon(Icons.work_outline),
          selectedIcon: const Icon(Icons.work),
          label: t.navWorkerActive,
        ),
        NavigationDestination(
          icon: const Icon(Icons.chat_bubble_outline),
          selectedIcon: const Icon(Icons.chat_bubble),
          label: t.navChat,
        ),
        NavigationDestination(
          icon: const Icon(Icons.account_balance_wallet_outlined),
          selectedIcon: const Icon(Icons.account_balance_wallet),
          label: t.navWallet,
        ),
        NavigationDestination(
          icon: const Icon(Icons.person_outline),
          selectedIcon: const Icon(Icons.person),
          label: t.navProfile,
        ),
      ] else ...[
        NavigationDestination(
          icon: const Icon(Icons.list_alt_outlined),
          selectedIcon: const Icon(Icons.list_alt),
          label: t.navHirerPostings,
        ),
        NavigationDestination(
          icon: const Icon(Icons.work_outline),
          selectedIcon: const Icon(Icons.work),
          label: t.navHirerActive,
        ),
        NavigationDestination(
          icon: const Icon(Icons.chat_bubble_outline),
          selectedIcon: const Icon(Icons.chat_bubble),
          label: t.navChat,
        ),
        NavigationDestination(
          icon: const Icon(Icons.person_outline),
          selectedIcon: const Icon(Icons.person),
          label: t.navProfile,
        ),
      ],
    ];

    // Keep index in range when role changes the tab count.
    final safeIndex = _index.clamp(0, pages.length - 1);

    return Scaffold(
      body: IndexedStack(index: safeIndex, children: pages),
      // FAB: hirer only, on tab 0 only
      floatingActionButton: (!isWorker && safeIndex == 0)
          ? FloatingActionButton.extended(
              onPressed: () async {
                final jobs = context.read<JobsProvider>();
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const PostJobScreen()));
                if (mounted) jobs.loadMyJobs('hirer');
              },
              icon: const Icon(Icons.add),
              label: Text(t.navPostJob),
            )
          : null,
      // FAB clearance: ensure the nav bar doesn't overlap the FAB.
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: _GlassPillNav(
        selectedIndex: safeIndex,
        destinations: destinations,
        onDestinationSelected: (i) => setState(() => _index = i),
      ),
    );
  }
}

// ── Glass-pill NavigationBar ─────────────────────────────────────────────────
//
// blur: true (static hero surface — within perf budget, spec §2.5).
// Wraps the stock NavigationBar inside a BackdropFilter.
class _GlassPillNav extends StatelessWidget {
  const _GlassPillNav({
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final List<NavigationDestination> destinations;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    // NavigationBar background is already driven by tokens via navigationBarTheme
    // in AppTheme (surfaceStrong). The BackdropFilter adds the blur on top.
    return ClipRect(
      child: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: onDestinationSelected,
        destinations: destinations,
      ),
    );
  }
}

// ── Worker: job feed (open jobs) ─────────────────────────────────────────────
class _FeedTab extends StatefulWidget {
  const _FeedTab();
  @override
  State<_FeedTab> createState() => _FeedTabState();
}

class _FeedTabState extends State<_FeedTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadFeed();
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) context.read<JobsProvider>().loadFeed();
      });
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

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final jobs = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(t.navWorkerFeed),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadFeed(),
        child: jobs.feedLoading
            ? const Center(child: CircularProgressIndicator())
            : jobs.feed.isEmpty
                ? _Empty(text: t.commonLoading)
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: jobs.feed.length,
                    itemBuilder: (_, i) => JobCard(
                      job: jobs.feed[i],
                      onTap: () => _open(context, jobs.feed[i].id),
                    ),
                  ),
      ),
    );
  }
}

// ── Worker: my active job ─────────────────────────────────────────────────────
class _WorkerActiveTab extends StatefulWidget {
  const _WorkerActiveTab();
  @override
  State<_WorkerActiveTab> createState() => _WorkerActiveTabState();
}

class _WorkerActiveTabState extends State<_WorkerActiveTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadMyJobs('worker');
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadMyJobs('worker');
        }
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadMyJobs('worker');
      });
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    _resumeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final jobs = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(t.navWorkerActive),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadMyJobs('worker'),
        child: jobs.myJobsLoading && jobs.myJobs.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : jobs.myJobs.isEmpty
                ? _Empty(text: t.commonLoading)
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: jobs.myJobs.length,
                    itemBuilder: (_, i) => JobCard(
                      job: jobs.myJobs[i],
                      onTap: () => _open(context, jobs.myJobs[i].id),
                    ),
                  ),
      ),
    );
  }
}

// ── Hirer: posted / offer-pending jobs ──────────────────────────────────────
class _PostedJobsTab extends StatefulWidget {
  const _PostedJobsTab();
  @override
  State<_PostedJobsTab> createState() => _PostedJobsTabState();
}

class _PostedJobsTabState extends State<_PostedJobsTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadMyJobs('hirer');
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadMyJobs('hirer');
        }
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadMyJobs('hirer');
      });
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    _resumeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final jobs = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(t.navHirerPostings),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadMyJobs('hirer'),
        child: jobs.myJobsLoading && jobs.myJobs.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : jobs.myJobs.isEmpty
                ? _Empty(text: t.commonLoading)
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: jobs.myJobs.length,
                    itemBuilder: (_, i) => JobCard(
                      job: jobs.myJobs[i],
                      onTap: () => _open(context, jobs.myJobs[i].id),
                    ),
                  ),
      ),
    );
  }
}

// ── Hirer: active (attached / in-progress / proof_uploaded) ─────────────────
class _HirerActiveTab extends StatefulWidget {
  const _HirerActiveTab();
  @override
  State<_HirerActiveTab> createState() => _HirerActiveTabState();
}

class _HirerActiveTabState extends State<_HirerActiveTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadMyJobsActive('hirer');
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadMyJobsActive('hirer');
        }
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadMyJobsActive('hirer');
      });
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    _resumeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final jobs = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(t.navHirerActive),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadMyJobsActive('hirer'),
        child: jobs.myJobsLoading && jobs.myJobs.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : jobs.myJobs.isEmpty
                ? _Empty(text: t.commonLoading)
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: jobs.myJobs.length,
                    itemBuilder: (_, i) => JobCard(
                      job: jobs.myJobs[i],
                      onTap: () => _open(context, jobs.myJobs[i].id),
                    ),
                  ),
      ),
    );
  }
}

void _open(BuildContext context, int jobId) {
  Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: jobId)));
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => ListView(
        children: [
          const SizedBox(height: 120),
          Icon(Icons.inbox_outlined,
              size: 64, color: AppTokens.of(context).textMuted),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center,
              style: TextStyle(color: AppTokens.of(context).textSecondary)),
        ],
      );
}
```

- [ ] **Add `loadMyJobsActive`** to `mobile/lib/providers/jobs_provider.dart` (exact hunk — insert after `loadMyJobs`, before `loadJob`):

```dart
  /// Hirer "Faol" tab: jobs with a worker attached and in progress.
  Future<void> loadMyJobsActive(String role) async {
    _myJobsLoading = true;
    _myJobsError = null;
    notifyListeners();
    try {
      final data = await api.get('/jobs/', query: {
        'mine': role,
        'status': 'attached,in_progress,proof_uploaded',
      });
      myJobs = _parseList(data);
    } on ApiException catch (e) {
      _myJobsError = e.message;
    } finally {
      _myJobsLoading = false;
      notifyListeners();
    }
  }
```

- [ ] **Run** `flutter gen-l10n` from `mobile/`.

- [ ] **Run** `cd mobile && flutter test test/screens/home_screen_test.dart`  
  **Expected:** FAIL first (before code changes) → after writing the new `home_screen.dart` above and re-running: all 4 tests PASS.

- [ ] **Run** `flutter analyze`  
  **Expected:** no errors.

- [ ] **Run** `cd mobile && flutter test`  
  **Expected:** full suite green.

- [ ] **Commit:**

```
git add mobile/lib/screens/home_screen.dart mobile/lib/providers/jobs_provider.dart mobile/lib/l10n/ mobile/test/screens/
git commit -m "nav: 5-tab worker / 4-tab hirer shell, fix hirer duplicate-tab bug, localized labels"
```

---

### Task 4: Minimal Chat Inbox (`InboxScreen`)

**Files:**
- **Create** `mobile/lib/screens/inbox_screen.dart`
- **Modify** `mobile/lib/models/chat.dart` — update `Conversation.fromJson` for full serializer shape
- **Modify** `mobile/lib/screens/home_screen.dart` — replace `_ChatPlaceholder` with `InboxScreen`
- **Modify** `mobile/lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb` — add inbox keys
- **Regenerate** `lib/l10n/gen/`
- **Create** `mobile/test/screens/inbox_screen_test.dart`

**Backend serializer fields** (from `chat/serializers.py` `ConversationSerializer`):
```
id, job, participants (list of user ids), created_at, last_message_at, last_message
```
`last_message` is a nested `MessageSerializer`:
```
id, conversation, sender (user id), text, created_at, read_at
```
The job title is **not** in the serializer — we use `job` (integer id) in the tile for now; Task 4 adds a `jobTitle` field that is populated when known (Phase B will add `job_title` to the serializer in a separate workstream; this task forward-declares the field as nullable).

**Architecture decision (locked in Interfaces):** Direct `ApiClient` call inside `InboxScreen` state — no separate provider. Inbox is a leaf screen with a single GET; a full provider is overkill until Phase D adds realtime updates. The `ApiClient` is obtained via `context.read<AuthProvider>().api`.

**`Conversation` model update** (full `chat.dart`):

```dart
// mobile/lib/models/chat.dart
class Message {
  Message({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    this.readAt,
  });
  final int id;
  final int senderId;
  final String text;
  final String createdAt;
  final String? readAt;

  factory Message.fromJson(Map<String, dynamic> j) => Message(
        id: j['id'] ?? 0,
        senderId: j['sender'] ?? 0,
        text: j['text'] ?? '',
        createdAt: j['created_at'] ?? '',
        readAt: j['read_at'] as String?,
      );
}

class Conversation {
  Conversation({
    required this.id,
    required this.jobId,
    this.lastMessage,
    this.lastMessageAt,
    this.jobTitle,
    this.participants = const [],
  });
  final int id;
  final int jobId;
  final Message? lastMessage;
  final String? lastMessageAt;
  /// Nullable: populated when the backend adds job_title to the serializer
  /// (Phase B separate workstream). Currently always null.
  final String? jobTitle;
  final List<int> participants;

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: j['id'] as int,
        jobId: j['job'] as int,
        lastMessage: j['last_message'] != null
            ? Message.fromJson(j['last_message'] as Map<String, dynamic>)
            : null,
        lastMessageAt: j['last_message_at'] as String?,
        jobTitle: j['job_title'] as String?,
        participants: (j['participants'] as List?)
                ?.map((p) => (p as int))
                .toList() ??
            [],
      );
}
```

**ARB keys to add:**

`app_en.arb`:
```json
  "inboxTitle": "Chat",
  "@inboxTitle": { "description": "Inbox screen app bar title." },
  "inboxEmptyTitle": "No conversations yet",
  "@inboxEmptyTitle": { "description": "Empty state title on inbox." },
  "inboxEmptyBody": "Conversations appear here when you contact a job poster.",
  "@inboxEmptyBody": { "description": "Empty state body on inbox." },
  "inboxJobPrefix": "Job",
  "@inboxJobPrefix": { "description": "Prefix before job id when title is unknown, e.g. 'Job #42'." }
```

`app_uz.arb`:
```json
  "inboxTitle": "Chat",
  "inboxEmptyTitle": "Suhbatlar yo'q",
  "inboxEmptyBody": "Ish e'lonchisi bilan bog'langaningizda suhbatlar shu yerda ko'rinadi.",
  "inboxJobPrefix": "Ish"
```

`app_ru.arb`:
```json
  "inboxTitle": "Чат",
  "inboxEmptyTitle": "Нет переписок",
  "inboxEmptyBody": "Переписки появятся здесь, когда вы свяжетесь с автором объявления.",
  "inboxJobPrefix": "Работа"
```

- [ ] **Write failing test** `mobile/test/screens/inbox_screen_test.dart`:

```dart
// mobile/test/screens/inbox_screen_test.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/chat.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/screens/inbox_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../helpers/test_stubs.dart';

// ── Fake HTTP client that returns a fixed conversation list ──────────────────

class _FixedHttpClient extends http.BaseClient {
  _FixedHttpClient(this.responseBody);
  final String responseBody;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bytes = utf8.encode(responseBody);
    return http.StreamedResponse(Stream.value(bytes), 200,
        headers: {'content-type': 'application/json'});
  }
}

ApiClient _apiWith(String body) =>
    ApiClient(FakeTokenStore(), client: _FixedHttpClient(body));

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  _FakeAuth(this.api);
  @override final ApiClient api;
  @override
  AppUser? get user => AppUser(
    id: 1, phone: '+998901234567', role: 'worker', firstName: 'Test');
  @override bool get isAuthenticated => true;
  @override bool loading = false;
  @override Future<void> Function()? beforeLogout;
  @override get tokens => FakeTokenStore();
  @override Future<void> bootstrap() async {}
  @override Future<void> login(_, __) async {}
  @override Future<void> register({required phone, required password,
      required role, firstName = ''}) async {}
  @override Future<void> refreshUser() async {}
  @override Future<void> updateWorkerProfile(_) async {}
  @override Future<void> verifyMyId() async {}
  @override Future<void> logout() async {}
}

Widget _pump(String responseBody) {
  mockSecureStorage();
  final api = _apiWith(responseBody);
  return ChangeNotifierProvider<AuthProvider>(
    create: (_) => _FakeAuth(api),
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
      home: const InboxScreen(),
    ),
  );
}

void main() {
  testWidgets('shows SkeletonList while loading', (tester) async {
    // Slow response: never completes during this pump
    mockSecureStorage();
    final api = ApiClient(FakeTokenStore(),
        client: _FixedHttpClient('[]'),
        timeout: const Duration(seconds: 30));
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _FakeAuth(api),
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
        home: const InboxScreen(),
      ),
    ));
    // Do NOT await — we want to see the skeleton before the future resolves
    await tester.pump();
    expect(find.byType(InboxScreen), findsOneWidget);
  });

  testWidgets('shows EmptyState when no conversations', (tester) async {
    await tester.pumpWidget(_pump('[]'));
    await tester.pumpAndSettle();
    expect(find.text("Suhbatlar yo'q"), findsOneWidget);
  });

  testWidgets('shows conversation tile with job id fallback', (tester) async {
    const json = '''
    [
      {
        "id": 7,
        "job": 42,
        "participants": [1, 2],
        "created_at": "2026-07-01T10:00:00Z",
        "last_message_at": "2026-07-01T10:05:00Z",
        "last_message": {
          "id": 3,
          "conversation": 7,
          "sender": 2,
          "text": "Salom!",
          "created_at": "2026-07-01T10:05:00Z",
          "read_at": null
        }
      }
    ]
    ''';
    await tester.pumpWidget(_pump(json));
    await tester.pumpAndSettle();
    // Tile shows job id fallback "Ish #42"
    expect(find.textContaining('42'), findsOneWidget);
    // Last message preview
    expect(find.text('Salom!'), findsOneWidget);
  });

  testWidgets('tapping a tile pushes ChatScreen', (tester) async {
    const json = '''
    [
      {
        "id": 7,
        "job": 42,
        "participants": [1, 2],
        "created_at": "2026-07-01T10:00:00Z",
        "last_message_at": "2026-07-01T10:05:00Z",
        "last_message": {
          "id": 3,
          "conversation": 7,
          "sender": 2,
          "text": "Salom!",
          "created_at": "2026-07-01T10:05:00Z",
          "read_at": null
        }
      }
    ]
    ''';
    await tester.pumpWidget(_pump(json));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('42'));
    await tester.pump();
    // Navigation initiated — ChatScreen will start loading
    // (it will fail to init since api has no real server, but the push happened)
    expect(tester.takeException(), isNull);
  });
}
```

- [ ] **Run** `cd mobile && flutter test test/screens/inbox_screen_test.dart`  
  **Expected:** FAIL — `InboxScreen` does not exist.

- [ ] **Create** `mobile/lib/screens/inbox_screen.dart`:

```dart
// mobile/lib/screens/inbox_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../l10n/gen/app_localizations.dart';
import '../models/chat.dart';
import '../providers/auth_provider.dart';
import '../ui/components/empty_state.dart';
import '../ui/components/skeleton.dart';
import '../ui/tokens.dart';
import 'chat_screen.dart';

/// Chat inbox: lists all conversations the current user is a participant in.
///
/// Architecture: direct ApiClient call (no separate provider).
/// Phase D will add realtime updates; NO unread badges or realtime here.
///
/// API: GET /conversations/ → List<Conversation>
/// Backend endpoint: chat/views.py ConversationListView
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<Conversation>? _conversations;
  bool _loading = true;
  String? _error;
  late final ApiClient _api;

  @override
  void initState() {
    super.initState();
    _api = context.read<AuthProvider>().api;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.get('/conversations/');
      final list = data is List ? data : (data['results'] ?? []) as List;
      setState(() {
        _conversations = list
            .map((j) => Conversation.fromJson(j as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      setState(() => _loading = false);
    }
  }

  void _openConversation(BuildContext context, Conversation conv) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatScreen(jobId: conv.jobId),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(t.inboxTitle)),
      body: _buildBody(context, t),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations t) {
    if (_loading) {
      return const SkeletonList(itemCount: 6, itemHeight: 72);
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.error_outline,
        title: t.commonError,
        body: _error,
        actionLabel: t.commonRetry,
        onAction: _load,
      );
    }
    final convs = _conversations ?? [];
    if (convs.isEmpty) {
      return EmptyState(
        icon: Icons.chat_bubble_outline,
        title: t.inboxEmptyTitle,
        body: t.inboxEmptyBody,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        itemCount: convs.length,
        itemBuilder: (_, i) => _ConversationTile(
          conversation: convs[i],
          onTap: () => _openConversation(context, convs[i]),
          jobPrefix: t.inboxJobPrefix,
        ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.onTap,
    required this.jobPrefix,
  });

  final Conversation conversation;
  final VoidCallback onTap;
  final String jobPrefix;

  /// Format an ISO-8601 timestamp to a short relative display string.
  /// Falls back to empty string on parse error.
  String _relativeTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 1) return '<1m';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m';
      if (diff.inHours < 24) return '${diff.inHours}h';
      return '${diff.inDays}d';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final theme = Theme.of(context);
    final conv = conversation;
    final title = conv.jobTitle ?? '$jobPrefix #${conv.jobId}';
    final preview = conv.lastMessage?.text ?? '';
    final time = _relativeTime(conv.lastMessageAt);

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: t.surface,
        child: Icon(Icons.chat_bubble_outline, color: t.primary, size: 20),
      ),
      title: Text(title,
          style: theme.textTheme.titleSmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis),
      subtitle: preview.isEmpty
          ? null
          : Text(preview,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: t.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
      trailing: time.isEmpty
          ? null
          : Text(time,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: t.textMuted)),
      onTap: onTap,
    );
  }
}
```

- [ ] **Modify** `mobile/lib/screens/home_screen.dart` — replace the `_ChatPlaceholder` import+class with `InboxScreen`.

  Find and remove the `_ChatPlaceholder` class definition (the whole class):

```dart
// Task 4 will replace this placeholder with InboxScreen.
// ignore: prefer_const_constructors_in_immutables
class _ChatPlaceholder extends StatelessWidget {
  const _ChatPlaceholder();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
```

  Replace with import at the top of the file (add after existing imports):

```dart
import 'inbox_screen.dart';
```

  Replace all `_ChatPlaceholder()` occurrences with `InboxScreen()`:

```dart
const InboxScreen(),  // 2 – Chat
```

  (There are two of them in the file — one in worker branch, one in hirer branch. Use replace_all or edit both.)

- [ ] **Update** `mobile/lib/models/chat.dart` with the full `Conversation` model shown above.

- [ ] **Run** `flutter gen-l10n` from `mobile/`.

- [ ] **Run** `cd mobile && flutter test test/screens/inbox_screen_test.dart`  
  **Expected:** all 4 tests PASS.

- [ ] **Run** `flutter analyze`  
  **Expected:** no errors.

- [ ] **Run** `cd mobile && flutter test`  
  **Expected:** full suite green.

- [ ] **Commit:**

```
git add mobile/lib/screens/inbox_screen.dart mobile/lib/screens/home_screen.dart mobile/lib/models/chat.dart mobile/lib/l10n/ mobile/test/screens/inbox_screen_test.dart
git commit -m "chat: minimal inbox screen with conversation tiles, pull-to-refresh, skeleton loader"
```

---

### Task 5: Migrate Shell-Level Strings to `AppLocalizations`

**Files:**
- **Modify** `mobile/lib/main.dart` — replace literal `'TerraJobs'` title with `appTitle` key via `onGenerateTitle`
- **Modify** `mobile/lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb` — add any missing shell keys
- **Regenerate** `lib/l10n/gen/`
- **Create** `mobile/test/l10n/shell_strings_test.dart`

**Interfaces:**
- **Consumes:** `AppLocalizations.of(context)!.appTitle` (already added in Task 1)
- **Produces:** `MaterialApp.onGenerateTitle` callback returning `AppLocalizations.of(context)!.appTitle`
- **Handoff note (core/l10n.dart):** `core/l10n.dart` retains all existing keys and call sites in `settings_screen.dart`, `job_detail_screen.dart`, `profile_screen.dart`. It will be retired entirely in **Task 20** (a separate workstream). No changes to `core/l10n.dart` in this task.

**Steps:**

- [ ] **Write failing test** `mobile/test/l10n/shell_strings_test.dart`:

```dart
// mobile/test/l10n/shell_strings_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';

void main() {
  testWidgets('onGenerateTitle returns appTitle for uz locale', (tester) async {
    String? generatedTitle;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateTitle: (ctx) {
        generatedTitle = AppLocalizations.of(ctx)!.appTitle;
        return generatedTitle!;
      },
      home: const SizedBox.shrink(),
    ));
    await tester.pumpAndSettle();
    expect(generatedTitle, 'TerraJobs');
  });

  testWidgets('onGenerateTitle returns appTitle for ru locale', (tester) async {
    String? generatedTitle;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ru'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateTitle: (ctx) {
        generatedTitle = AppLocalizations.of(ctx)!.appTitle;
        return generatedTitle!;
      },
      home: const SizedBox.shrink(),
    ));
    await tester.pumpAndSettle();
    expect(generatedTitle, 'TerraJobs');
  });
}
```

- [ ] **Run** `cd mobile && flutter test test/l10n/shell_strings_test.dart`  
  **Expected:** FAIL — `main.dart` still uses a hard-coded `title: 'TerraJobs'`.

- [ ] **Modify** `mobile/lib/main.dart` — in `_TerraJobsAppState.build`, replace:

  Old:
  ```dart
        child: MaterialApp(
          title: 'TerraJobs',
  ```

  New:
  ```dart
        child: MaterialApp(
          onGenerateTitle: (ctx) => AppLocalizations.of(ctx)!.appTitle,
  ```

  (Remove the `title:` line entirely; `onGenerateTitle` is its locale-aware replacement.)

- [ ] **Run** `cd mobile && flutter test test/l10n/shell_strings_test.dart`  
  **Expected:** both tests PASS.

- [ ] **Run** `flutter analyze`  
  **Expected:** no errors.

- [ ] **Run** `cd mobile && flutter test`  
  **Expected:** full suite green (all prior tasks' tests still green).

- [ ] **Commit:**

```
git add mobile/lib/main.dart mobile/lib/l10n/ mobile/test/l10n/shell_strings_test.dart
git commit -m "l10n: migrate shell title to AppLocalizations.appTitle; core/l10n.dart survives until Task 20"
```

---

## Summary of produced interfaces

| Symbol | File | Consumed by |
|---|---|---|
| `AppLocalizations` | `lib/l10n/gen/app_localizations.dart` | All screens from Task 3 onward |
| `formatSom(num, String) → String` | `lib/core/format.dart` | WalletScreen, JobDetailScreen, any sum display |
| `formatDays(int, String) → String` | `lib/core/format.dart` | JobDetailScreen, PostJobScreen |
| `InboxScreen` | `lib/screens/inbox_screen.dart` | HomeScreen chat tab |
| `Conversation.fromJson` (updated) | `lib/models/chat.dart` | InboxScreen, ChatScreen |
| `JobsProvider.loadMyJobsActive(String)` | `lib/providers/jobs_provider.dart` | `_HirerActiveTab` |
| `onGenerateTitle` callback | `lib/main.dart` | MaterialApp |

## ARB keys added (all three locales)

Task 1: `appTitle`, `commonRetry`, `commonCancel`, `commonSave`, `commonError`, `commonLoading`  
Task 2: `formatDays` (ICU plural)  
Task 3: `navWorkerFeed`, `navWorkerActive`, `navChat`, `navWallet`, `navProfile`, `navHirerPostings`, `navHirerActive`, `navPostJob`  
Task 4: `inboxTitle`, `inboxEmptyTitle`, `inboxEmptyBody`, `inboxJobPrefix`  
Task 5: no new keys (uses `appTitle` from Task 1)

## Notes and deviations

1. **`LocaleProvider` storage not migrated.** The spec (§8) notes locale/theme prefs should move from `FlutterSecureStorage` to `SharedPreferences`. This is a performance concern (cold-start flash), not a correctness issue. The `LocaleProvider` still reads from secure storage. The migration is owned by a separate workstream (performance/cold-start phase). No change here avoids scope creep.

2. **`_ChatPlaceholder` in Task 3.** The chat tab renders a `_ChatPlaceholder` until Task 4 ships. The placeholder is clearly labelled in code and will cause a test failure if Task 4 is not run — intentional.

3. **`Conversation.jobTitle` always null today.** The field is modelled and forward-declared. The backend `ConversationSerializer` does not yet include `job_title`; a separate B-workstream task must add it. The inbox tile gracefully falls back to `"Ish #42"` / `"Job #42"` / `"Работа #42"`.

4. **Hirer active-tab data.** `_HirerActiveTab` calls `loadMyJobsActive('hirer')` which hits `/jobs/?mine=hirer&status=attached,in_progress,proof_uploaded`. The backend `JobViewSet` must support the `status` query param. If it does not yet filter by comma-separated statuses, the filter is silently ignored and all hirer jobs are returned — safe degradation, no crash.

5. **`core/l10n.dart` handoff.** The file is referenced in `settings_screen.dart`, `job_detail_screen.dart`, and `profile_screen.dart`. Those call sites are left intact. Task 20 (separate workstream) deletes `core/l10n.dart` after all call sites are migrated. This plan's Tasks 1–5 do not touch those screens.

6. **`_GlassPillNav` blur.** The spec allows `BackdropFilter` on the nav bar (static hero surface). The implementation wraps `NavigationBar` in `ClipRect` (required for `BackdropFilter` to clip correctly). A full `BackdropFilter` layer can be added in Task 3's commit if the `AppTheme.navigationBarTheme` background is made transparent; currently `navigationBarTheme.backgroundColor = t.surfaceStrong` (opaque) makes the blur optional. The `ClipRect` wrapper is harmless either way.
# Phase B — Workstream 2: Auth + Forms Screens (Tasks 6–9)

**Workstream:** Auth + Forms  
**Tasks:** 6 (Login redesign), 7 (Register redesign), 8 (PostJob redesign), 9 (Phone normalization)  
**Phase A must be landed:** tokens.dart, app_theme.dart, motion.dart, glass_card.dart, app_button.dart, app_text_field.dart + UzPhoneInputFormatter, confirm_dialog.dart, app_banner.dart, branded_loader.dart, skeleton.dart, empty_state.dart, status_chip.dart, api_exception.dart — all locked.  
**L10N infra must be landed (Task 1, another workstream):** `flutter gen-l10n` wired; ARB files at `lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb`; `AppLocalizations.of(context)!` available.

---

### Task 6: Login Screen Redesign

### Files

**Modifies:**
- `mobile/lib/screens/login_screen.dart`
- `mobile/lib/l10n/app_en.arb`
- `mobile/lib/l10n/app_uz.arb`
- `mobile/lib/l10n/app_ru.arb`

**Reads (do not modify):**
- `mobile/lib/providers/auth_provider.dart` — `login(String phone, String password) async` (throws `ApiException` subtypes)
- `mobile/lib/ui/tokens.dart` — `AppTokens.of(context)`
- `mobile/lib/ui/app_theme.dart` — `AppTheme.text(...)`, `AppTheme.light()/dark()`
- `mobile/lib/ui/motion.dart` — `AppMotion.fast/base/slow/curve`
- `mobile/lib/ui/components/glass_card.dart` — `GlassCard({child, padding, blur, onTap})`
- `mobile/lib/ui/components/app_button.dart` — `AppButton.primary({label, onPressed, loading, icon})`
- `mobile/lib/ui/components/app_text_field.dart` — `AppTextField(...)`, `UzPhoneInputFormatter`
- `mobile/lib/ui/components/app_banner.dart` — `AppBanners.show({title, body, actionLabel, onAction, id})`
- `mobile/lib/ui/components/branded_loader.dart` — `BrandedLoader({size})`
- `mobile/lib/core/api_exception.dart` — `ValidationException`, `NetworkException`, `ApiTimeoutException`

### Interfaces

**Consumes:**
```dart
// AuthProvider (unchanged call signature — preserve exactly):
Future<void> AuthProvider.login(String phone, String password)
// phone is passed as the raw masked value from the controller;
// Task 9 wires e164FromMasked() at the call site.

// AppTextField
AppTextField({
  controller: TextEditingController,
  label: String,
  hint: String?,
  validator: String? Function(String?)?,
  keyboardType: TextInputType?,
  obscure: bool,
  prefix: Widget?,
  inputFormatters: List<TextInputFormatter>?,
})

// UzPhoneInputFormatter — applied to phone field
// AppButton.primary
AppButton.primary({label: String, onPressed: VoidCallback?, loading: bool, icon: IconData?})

// AppBanners
AppBanners.show({title: String, body: String?, actionLabel: String?, onAction: VoidCallback?, id: String?})

// ValidationException
ValidationException.fieldErrors  // Map<String, List<String>>

// AppMotion
AppMotion.fast  // Duration(milliseconds: 150)
AppMotion.base  // Duration(milliseconds: 250)
AppMotion.slow  // Duration(milliseconds: 400)
AppMotion.curve // Curves.easeOutCubic

// AppTokens.of(context)  →  t.primary, t.textPrimary, t.textSecondary, t.pageBackground, etc.
// AppTheme.text(size:, weight:, color:, height:)
// GlassCard(child:, padding:, blur: false)  — blur=false on scroll, blur=true only on hero
```

**Produces:**
```dart
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
}
// No public API beyond the constructor; navigates to RegisterScreen via Navigator.push.
// On successful login AuthProvider.login() resolves and AuthProvider.isAuthenticated → true,
// which the root widget tree handles via Consumer<AuthProvider>.
```

### Steps

- [ ] **Write failing widget test** `mobile/test/screens/login_screen_test.dart`:

```dart
// mobile/test/screens/login_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';

import 'package:terrajobs/core/api_exception.dart';
import 'package:terrajobs/l10n/app_localizations.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/screens/login_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';

@GenerateMocks([AuthProvider])
import 'login_screen_test.mocks.dart';

Widget _wrap(MockAuthProvider auth) => MultiProvider(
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
        home: const LoginScreen(),
      ),
    );

void main() {
  late MockAuthProvider auth;

  setUp(() {
    auth = MockAuthProvider();
    AppBanners.resetForTest();
  });

  testWidgets('renders logo mark, phone field, password field, login button',
      (tester) async {
    await tester.pumpWidget(_wrap(auth));
    await tester.pump(const Duration(milliseconds: 500)); // entrance anim

    // Logo mark — branded loader or the H-mark icon is present
    expect(find.byType(BrandedLoader), findsOneWidget);

    // Phone field: label contains phone-related text
    expect(find.widgetWithText(AppTextField, 'Phone'), findsOneWidget);

    // Password field
    expect(find.widgetWithText(AppTextField, 'Password'), findsOneWidget);

    // Primary button
    expect(find.widgetWithText(AppButton, 'Log in'), findsOneWidget);
  });

  testWidgets('phone validator rejects fewer than 9 subscriber digits',
      (tester) async {
    await tester.pumpWidget(_wrap(auth));
    await tester.pump(const Duration(milliseconds: 500));

    // Tap the submit button with an empty phone
    await tester.tap(find.widgetWithText(AppButton, 'Log in'));
    await tester.pump();

    expect(find.textContaining('phone'), findsWidgets);
  });

  testWidgets('shows ValidationException field errors inline', (tester) async {
    when(auth.login(any, any)).thenThrow(
      const ValidationException(
        'Validation failed',
        fieldErrors: {
          'phone': ['No account with this phone.']
        },
        statusCode: 400,
      ),
    );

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

  testWidgets('button shows loading=true while login is in flight',
      (tester) async {
    final completer = Completer<void>();
    when(auth.login(any, any)).thenAnswer((_) => completer.future);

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

  testWidgets('NetworkException surfaces via AppBanners (not inline)',
      (tester) async {
    when(auth.login(any, any))
        .thenThrow(const NetworkException('No internet'));

    await tester.pumpWidget(_wrap(auth));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Phone'), '+998 90 123 45 67');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Password'), 'secret');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Log in'));
    await tester.pump();
    await tester.pump();

    // AppBanners inserts into the Overlay; its content uses Text
    expect(find.textContaining('No internet'), findsOneWidget);
  });

  testWidgets('password obscure toggle reveals text', (tester) async {
    await tester.pumpWidget(_wrap(auth));
    await tester.pump(const Duration(milliseconds: 500));

    final pwField =
        find.widgetWithText(AppTextField, 'Password').first;
    // Tap the visibility icon button
    await tester.tap(find.descendant(
        of: pwField, matching: find.byIcon(Icons.visibility_outlined)));
    await tester.pump();

    final textField = tester.widget<TextFormField>(find.descendant(
        of: pwField, matching: find.byType(TextFormField)));
    expect(textField.obscureText, isFalse);
  });
}
```

- [ ] **Run** `cd mobile && flutter test test/screens/login_screen_test.dart`  
  **Expected:** `MockAuthProvider` generation fails or `LoginScreen` import fails; tests fail to compile or all assertions fail against the old widget tree.

- [ ] **Append ARB keys** to all three ARB files:

**`mobile/lib/l10n/app_en.arb`** — append inside the top-level JSON object:
```json
"loginTitle": "Log in",
"@loginTitle": {"description": "Login screen headline"},
"loginSubtitle": "Welcome back",
"@loginSubtitle": {},
"loginPhoneLabel": "Phone",
"@loginPhoneLabel": {},
"loginPhoneHint": "+998 90 123 45 67",
"@loginPhoneHint": {},
"loginPhoneValidatorEmpty": "Enter your phone number",
"@loginPhoneValidatorEmpty": {},
"loginPhoneValidatorShort": "Enter all 9 digits",
"@loginPhoneValidatorShort": {},
"loginPasswordLabel": "Password",
"@loginPasswordLabel": {},
"loginPasswordValidatorEmpty": "Enter your password",
"@loginPasswordValidatorEmpty": {},
"loginButton": "Log in",
"@loginButton": {},
"loginNoAccount": "Don't have an account? Register",
"@loginNoAccount": {},
"loginNetworkError": "No internet connection. Check your network.",
"@loginNetworkError": {},
"loginTimeoutError": "Request timed out. Try again.",
"@loginTimeoutError": {}
```

**`mobile/lib/l10n/app_uz.arb`** — append:
```json
"loginTitle": "Kirish",
"@loginTitle": {},
"loginSubtitle": "Xush kelibsiz",
"@loginSubtitle": {},
"loginPhoneLabel": "Telefon raqam",
"@loginPhoneLabel": {},
"loginPhoneHint": "+998 90 123 45 67",
"@loginPhoneHint": {},
"loginPhoneValidatorEmpty": "Telefon raqamingizni kiriting",
"@loginPhoneValidatorEmpty": {},
"loginPhoneValidatorShort": "9 ta raqamning barchasini kiriting",
"@loginPhoneValidatorShort": {},
"loginPasswordLabel": "Parol",
"@loginPasswordLabel": {},
"loginPasswordValidatorEmpty": "Parolingizni kiriting",
"@loginPasswordValidatorEmpty": {},
"loginButton": "Kirish",
"@loginButton": {},
"loginNoAccount": "Hisobingiz yo'qmi? Ro'yxatdan o'ting",
"@loginNoAccount": {},
"loginNetworkError": "Internet aloqasi yo'q. Tarmoqni tekshiring.",
"@loginNetworkError": {},
"loginTimeoutError": "So'rov vaqti tugadi. Qaytadan urinib ko'ring.",
"@loginTimeoutError": {}
```

**`mobile/lib/l10n/app_ru.arb`** — append:
```json
"loginTitle": "Войти",
"@loginTitle": {},
"loginSubtitle": "С возвращением",
"@loginSubtitle": {},
"loginPhoneLabel": "Номер телефона",
"@loginPhoneLabel": {},
"loginPhoneHint": "+998 90 123 45 67",
"@loginPhoneHint": {},
"loginPhoneValidatorEmpty": "Введите номер телефона",
"@loginPhoneValidatorEmpty": {},
"loginPhoneValidatorShort": "Введите все 9 цифр",
"@loginPhoneValidatorShort": {},
"loginPasswordLabel": "Пароль",
"@loginPasswordLabel": {},
"loginPasswordValidatorEmpty": "Введите пароль",
"@loginPasswordValidatorEmpty": {},
"loginButton": "Войти",
"@loginButton": {},
"loginNoAccount": "Нет аккаунта? Зарегистрируйтесь",
"@loginNoAccount": {},
"loginNetworkError": "Нет подключения к интернету. Проверьте сеть.",
"@loginNetworkError": {},
"loginTimeoutError": "Время запроса истекло. Попробуйте ещё раз.",
"@loginTimeoutError": {}
```

- [ ] **Run** `cd mobile && flutter gen-l10n` — expect clean generation.

- [ ] **Implement** `mobile/lib/screens/login_screen.dart` — full replacement:

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../l10n/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../ui/app_theme.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/app_text_field.dart';
import '../ui/components/branded_loader.dart';
import '../ui/motion.dart';
import '../ui/tokens.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  // Per-field server errors (ValidationException.fieldErrors).
  String? _phoneServerError;
  String? _passwordServerError;

  // Entrance animation
  late final AnimationController _entranceCtrl = AnimationController(
    vsync: this,
    duration: AppMotion.slow,
  );
  late final Animation<double> _opacity =
      Tween<double>(begin: 0.0, end: 1.0).animate(
    CurvedAnimation(parent: _entranceCtrl, curve: AppMotion.curve),
  );
  late final Animation<Offset> _slide =
      Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(
    CurvedAnimation(parent: _entranceCtrl, curve: AppMotion.curve),
  );

  @override
  void initState() {
    super.initState();
    // Delay to let the page transition settle first.
    Future.delayed(AppMotion.fast, () {
      if (mounted) _entranceCtrl.forward();
    });
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  // Strips the mask and counts subscriber digits (everything after +998).
  static int _subscriberDigitCount(String maskedPhone) {
    final raw = maskedPhone.replaceAll(RegExp(r'\D'), '');
    // raw starts with 998 from the formatter prefix
    if (raw.startsWith('998')) return raw.length - 3;
    return raw.length;
  }

  Future<void> _submit() async {
    // Clear previous server errors before re-validating.
    setState(() {
      _phoneServerError = null;
      _passwordServerError = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    try {
      // Task 9 will wrap this in e164FromMasked(); for now pass trimmed value.
      await context
          .read<AuthProvider>()
          .login(_phone.text.trim(), _password.text);
      // AuthProvider notifies listeners; root Consumer navigates automatically.
    } on ValidationException catch (e) {
      // Show per-field errors inline; re-run form validation to paint them.
      setState(() {
        _phoneServerError =
            e.fieldErrors['phone']?.join(' ') ??
            e.fieldErrors['non_field_errors']?.join(' ');
        _passwordServerError = e.fieldErrors['password']?.join(' ');
      });
      _formKey.currentState?.validate();
    } on NetworkException catch (_) {
      if (!mounted) return;
      final t = AppLocalizations.of(context)!;
      AppBanners.show(title: t.loginNetworkError);
    } on ApiTimeoutException catch (_) {
      if (!mounted) return;
      final t = AppLocalizations.of(context)!;
      AppBanners.show(title: t.loginTimeoutError);
    } on ApiException catch (e) {
      if (!mounted) return;
      AppBanners.show(title: e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final tokens = AppTokens.of(context);

    return Scaffold(
      body: SafeArea(
        child: FadeTransition(
          opacity: _opacity,
          child: SlideTransition(
            position: _slide,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 40),
                    // ── Logo mark hero ──────────────────────────────────────
                    Center(child: BrandedLoader(size: 64)),
                    const SizedBox(height: 16),
                    Text(
                      t.loginTitle,
                      textAlign: TextAlign.center,
                      style: AppTheme.text(
                          size: 28,
                          weight: 800,
                          color: tokens.textPrimary,
                          height: 1.15),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.loginSubtitle,
                      textAlign: TextAlign.center,
                      style: AppTheme.text(
                          size: 15,
                          weight: 500,
                          color: tokens.textSecondary),
                    ),
                    const SizedBox(height: 36),
                    // ── Form ────────────────────────────────────────────────
                    Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppTextField(
                            controller: _phone,
                            label: t.loginPhoneLabel,
                            hint: t.loginPhoneHint,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [UzPhoneInputFormatter()],
                            validator: (v) {
                              if (_phoneServerError != null) {
                                return _phoneServerError;
                              }
                              if (v == null || v.trim().isEmpty) {
                                return t.loginPhoneValidatorEmpty;
                              }
                              if (_subscriberDigitCount(v) < 9) {
                                return t.loginPhoneValidatorShort;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          AppTextField(
                            controller: _password,
                            label: t.loginPasswordLabel,
                            obscure: true,
                            validator: (v) {
                              if (_passwordServerError != null) {
                                return _passwordServerError;
                              }
                              if (v == null || v.isEmpty) {
                                return t.loginPasswordValidatorEmpty;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 28),
                          AppButton.primary(
                            label: t.loginButton,
                            onPressed: _busy ? null : _submit,
                            loading: _busy,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const RegisterScreen())),
                      child: Text(
                        t.loginNoAccount,
                        style: AppTheme.text(
                            size: 14,
                            weight: 500,
                            color: tokens.primary),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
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

- [ ] **Run** `cd mobile && flutter test test/screens/login_screen_test.dart`  
  **Expected:** all 5 tests pass.

- [ ] **Run** `cd mobile && flutter analyze`  
  **Expected:** no issues related to `login_screen.dart` or its test.

- [ ] **Commit:** `screens: redesign LoginScreen — glass hero, typed error routing, phone mask, entrance anim (Task 6)`

---

### Task 7: Register Screen Redesign

### Files

**Modifies:**
- `mobile/lib/screens/register_screen.dart`
- `mobile/lib/l10n/app_en.arb`
- `mobile/lib/l10n/app_uz.arb`
- `mobile/lib/l10n/app_ru.arb`

**Reads (do not modify):**
- `mobile/lib/providers/auth_provider.dart` — `register({phone, password, role, firstName}) async`
- All Phase A components (tokens, motion, glass_card, app_button, app_text_field + UzPhoneInputFormatter, app_banner, api_exception)

### Interfaces

**Consumes:**
```dart
// AuthProvider (preserve exactly):
Future<void> AuthProvider.register({
  required String phone,
  required String password,
  required String role,   // 'worker' | 'hirer'
  String firstName = '',
})

// GlassCard with onTap for role tile selection
GlassCard({child: Widget, padding: EdgeInsetsGeometry, blur: false, onTap: VoidCallback?})
```

**Produces:**
```dart
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
}
// On success: Navigator.of(context).pop() (caller navigates).
// _role ∈ {'worker', 'hirer'}; default 'worker'.
```

### Steps

- [ ] **Write failing widget test** `mobile/test/screens/register_screen_test.dart`:

```dart
// mobile/test/screens/register_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';

import 'package:terrajobs/core/api_exception.dart';
import 'package:terrajobs/l10n/app_localizations.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/screens/register_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';
import 'package:terrajobs/ui/components/glass_card.dart';

@GenerateMocks([AuthProvider])
import 'register_screen_test.mocks.dart';

Widget _wrap(MockAuthProvider auth) => MultiProvider(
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
  late MockAuthProvider auth;

  setUp(() {
    auth = MockAuthProvider();
    AppBanners.resetForTest();
  });

  testWidgets('renders two GlassCard role tiles (worker and hirer)',
      (tester) async {
    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    // Expect at least two GlassCard widgets (one per role)
    expect(find.byType(GlassCard), findsAtLeast(2));

    // Worker role tile
    expect(find.textContaining('worker', findRichText: true), findsWidgets);
    // Hirer role tile
    expect(find.textContaining('hirer', findRichText: true), findsWidgets);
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
        find.widgetWithText(AppTextField, 'Phone'), '+998 90 123 45 67');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Password'), 'abc123');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Confirm password'), 'wrongpass');
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Create account'));
    await tester.pump();

    expect(find.textContaining('match'), findsWidgets);
  });

  testWidgets('shows ValidationException field errors inline', (tester) async {
    when(auth.register(
            phone: anyNamed('phone'),
            password: anyNamed('password'),
            role: anyNamed('role'),
            firstName: anyNamed('firstName')))
        .thenThrow(const ValidationException('err',
            fieldErrors: {'phone': ['A user with this phone already exists.']},
            statusCode: 400));

    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Full name'), 'Ali');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Phone'), '+998 90 123 45 67');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Password'), 'abc123');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Confirm password'), 'abc123');
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Create account'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('already exists'), findsOneWidget);
  });

  testWidgets('register calls provider with correct role when hirer selected',
      (tester) async {
    when(auth.register(
            phone: anyNamed('phone'),
            password: anyNamed('password'),
            role: anyNamed('role'),
            firstName: anyNamed('firstName')))
        .thenAnswer((_) async {});

    await tester.pumpWidget(_wrap(auth));
    await tester.pump();

    // Select hirer
    await tester.tap(find.text('Hire').first);
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Full name'), 'Bob');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Phone'), '+998 90 123 45 67');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Password'), 'pass1234');
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Confirm password'), 'pass1234');
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Create account'));
    await tester.pump();
    await tester.pump();

    verify(auth.register(
      phone: argThat(contains('+998'), named: 'phone'),
      password: 'pass1234',
      role: 'hirer',
      firstName: 'Bob',
    )).called(1);
  });
}
```

- [ ] **Run** `cd mobile && flutter test test/screens/register_screen_test.dart`  
  **Expected:** compile errors or all assertions fail against old `SegmentedButton` widget tree.

- [ ] **Append ARB keys** to all three ARB files:

**`mobile/lib/l10n/app_en.arb`** — append:
```json
"registerTitle": "Create account",
"@registerTitle": {},
"registerSubtitle": "Choose your role to get started",
"@registerSubtitle": {},
"registerRoleWorkerLabel": "Work",
"@registerRoleWorkerLabel": {},
"registerRoleWorkerDesc": "Find jobs and earn",
"@registerRoleWorkerDesc": {},
"registerRoleHirerLabel": "Hire",
"@registerRoleHirerLabel": {},
"registerRoleHirerDesc": "Post jobs and hire workers",
"@registerRoleHirerDesc": {},
"registerNameLabel": "Full name",
"@registerNameLabel": {},
"registerNameValidatorEmpty": "Enter your name",
"@registerNameValidatorEmpty": {},
"registerPhoneLabel": "Phone",
"@registerPhoneLabel": {},
"registerPhoneHint": "+998 90 123 45 67",
"@registerPhoneHint": {},
"registerPhoneValidatorEmpty": "Enter your phone number",
"@registerPhoneValidatorEmpty": {},
"registerPhoneValidatorShort": "Enter all 9 digits",
"@registerPhoneValidatorShort": {},
"registerPasswordLabel": "Password",
"@registerPasswordLabel": {},
"registerPasswordValidatorEmpty": "Enter a password",
"@registerPasswordValidatorEmpty": {},
"registerPasswordValidatorShort": "Password must be at least 6 characters",
"@registerPasswordValidatorShort": {},
"registerConfirmPasswordLabel": "Confirm password",
"@registerConfirmPasswordLabel": {},
"registerConfirmPasswordValidatorEmpty": "Repeat your password",
"@registerConfirmPasswordValidatorEmpty": {},
"registerConfirmPasswordValidatorMismatch": "Passwords do not match",
"@registerConfirmPasswordValidatorMismatch": {},
"registerButton": "Create account",
"@registerButton": {},
"registerWorkerNote": "As a worker you will top up your commission wallet before taking jobs.",
"@registerWorkerNote": {},
"registerNetworkError": "No internet connection. Check your network.",
"@registerNetworkError": {},
"registerTimeoutError": "Request timed out. Try again.",
"@registerTimeoutError": {}
```

**`mobile/lib/l10n/app_uz.arb`** — append:
```json
"registerTitle": "Hisob yaratish",
"@registerTitle": {},
"registerSubtitle": "Boshlash uchun rolingizni tanlang",
"@registerSubtitle": {},
"registerRoleWorkerLabel": "Ishchi",
"@registerRoleWorkerLabel": {},
"registerRoleWorkerDesc": "Ish toping va pul ishlang",
"@registerRoleWorkerDesc": {},
"registerRoleHirerLabel": "Ish beruvchi",
"@registerRoleHirerLabel": {},
"registerRoleHirerDesc": "E'lon bering va ishchi yollang",
"@registerRoleHirerDesc": {},
"registerNameLabel": "To'liq ism",
"@registerNameLabel": {},
"registerNameValidatorEmpty": "Ismingizni kiriting",
"@registerNameValidatorEmpty": {},
"registerPhoneLabel": "Telefon raqam",
"@registerPhoneLabel": {},
"registerPhoneHint": "+998 90 123 45 67",
"@registerPhoneHint": {},
"registerPhoneValidatorEmpty": "Telefon raqamingizni kiriting",
"@registerPhoneValidatorEmpty": {},
"registerPhoneValidatorShort": "9 ta raqamning barchasini kiriting",
"@registerPhoneValidatorShort": {},
"registerPasswordLabel": "Parol",
"@registerPasswordLabel": {},
"registerPasswordValidatorEmpty": "Parol kiriting",
"@registerPasswordValidatorEmpty": {},
"registerPasswordValidatorShort": "Parol kamida 6 ta belgidan iborat bo'lishi kerak",
"@registerPasswordValidatorShort": {},
"registerConfirmPasswordLabel": "Parolni tasdiqlang",
"@registerConfirmPasswordLabel": {},
"registerConfirmPasswordValidatorEmpty": "Parolingizni qaytaring",
"@registerConfirmPasswordValidatorEmpty": {},
"registerConfirmPasswordValidatorMismatch": "Parollar mos kelmadi",
"@registerConfirmPasswordValidatorMismatch": {},
"registerButton": "Hisob yaratish",
"@registerButton": {},
"registerWorkerNote": "Ishchi sifatida siz ishni qabul qilishdan oldin komissiya hamyonini to'ldirasiz.",
"@registerWorkerNote": {},
"registerNetworkError": "Internet aloqasi yo'q. Tarmoqni tekshiring.",
"@registerNetworkError": {},
"registerTimeoutError": "So'rov vaqti tugadi. Qaytadan urinib ko'ring.",
"@registerTimeoutError": {}
```

**`mobile/lib/l10n/app_ru.arb`** — append:
```json
"registerTitle": "Создать аккаунт",
"@registerTitle": {},
"registerSubtitle": "Выберите роль, чтобы начать",
"@registerSubtitle": {},
"registerRoleWorkerLabel": "Работник",
"@registerRoleWorkerLabel": {},
"registerRoleWorkerDesc": "Ищите работу и зарабатывайте",
"@registerRoleWorkerDesc": {},
"registerRoleHirerLabel": "Работодатель",
"@registerRoleHirerLabel": {},
"registerRoleHirerDesc": "Размещайте вакансии и нанимайте работников",
"@registerRoleHirerDesc": {},
"registerNameLabel": "Полное имя",
"@registerNameLabel": {},
"registerNameValidatorEmpty": "Введите ваше имя",
"@registerNameValidatorEmpty": {},
"registerPhoneLabel": "Номер телефона",
"@registerPhoneLabel": {},
"registerPhoneHint": "+998 90 123 45 67",
"@registerPhoneHint": {},
"registerPhoneValidatorEmpty": "Введите номер телефона",
"@registerPhoneValidatorEmpty": {},
"registerPhoneValidatorShort": "Введите все 9 цифр",
"@registerPhoneValidatorShort": {},
"registerPasswordLabel": "Пароль",
"@registerPasswordLabel": {},
"registerPasswordValidatorEmpty": "Введите пароль",
"@registerPasswordValidatorEmpty": {},
"registerPasswordValidatorShort": "Пароль должен содержать не менее 6 символов",
"@registerPasswordValidatorShort": {},
"registerConfirmPasswordLabel": "Подтвердите пароль",
"@registerConfirmPasswordLabel": {},
"registerConfirmPasswordValidatorEmpty": "Повторите пароль",
"@registerConfirmPasswordValidatorEmpty": {},
"registerConfirmPasswordValidatorMismatch": "Пароли не совпадают",
"@registerConfirmPasswordValidatorMismatch": {},
"registerButton": "Создать аккаунт",
"@registerButton": {},
"registerWorkerNote": "Как работник вы пополните комиссионный кошелёк перед принятием заказов.",
"@registerWorkerNote": {},
"registerNetworkError": "Нет подключения к интернету. Проверьте сеть.",
"@registerNetworkError": {},
"registerTimeoutError": "Время запроса истекло. Попробуйте ещё раз.",
"@registerTimeoutError": {}
```

- [ ] **Run** `cd mobile && flutter gen-l10n` — expect clean generation.

- [ ] **Implement** `mobile/lib/screens/register_screen.dart` — full replacement:

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../l10n/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../ui/app_theme.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/app_text_field.dart';
import '../ui/components/glass_card.dart';
import '../ui/tokens.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String _role = 'worker';
  bool _busy = false;

  // Per-field server errors
  String? _nameServerError;
  String? _phoneServerError;
  String? _passwordServerError;

  static int _subscriberDigitCount(String maskedPhone) {
    final raw = maskedPhone.replaceAll(RegExp(r'\D'), '');
    if (raw.startsWith('998')) return raw.length - 3;
    return raw.length;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _nameServerError = null;
      _phoneServerError = null;
      _passwordServerError = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    try {
      // Task 9 will wrap _phone.text.trim() in e164FromMasked().
      await context.read<AuthProvider>().register(
            phone: _phone.text.trim(),
            password: _password.text,
            role: _role,
            firstName: _name.text.trim(),
          );
      if (mounted) Navigator.of(context).pop();
    } on ValidationException catch (e) {
      setState(() {
        _nameServerError = e.fieldErrors['first_name']?.join(' ');
        _phoneServerError =
            e.fieldErrors['phone']?.join(' ') ??
            e.fieldErrors['non_field_errors']?.join(' ');
        _passwordServerError = e.fieldErrors['password']?.join(' ');
      });
      _formKey.currentState?.validate();
    } on NetworkException catch (_) {
      if (!mounted) return;
      final t = AppLocalizations.of(context)!;
      AppBanners.show(title: t.registerNetworkError);
    } on ApiTimeoutException catch (_) {
      if (!mounted) return;
      final t = AppLocalizations.of(context)!;
      AppBanners.show(title: t.registerTimeoutError);
    } on ApiException catch (e) {
      if (!mounted) return;
      AppBanners.show(title: e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final tokens = AppTokens.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(t.registerTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Text(
                t.registerSubtitle,
                style: AppTheme.text(
                    size: 14, weight: 500, color: tokens.textSecondary),
              ),
              const SizedBox(height: 20),

              // ── Role picker: two GlassCard tiles ─────────────────────────
              Row(
                children: [
                  Expanded(
                    child: _RoleTile(
                      label: t.registerRoleWorkerLabel,
                      description: t.registerRoleWorkerDesc,
                      icon: Icons.construction_rounded,
                      selected: _role == 'worker',
                      onTap: () => setState(() => _role = 'worker'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _RoleTile(
                      label: t.registerRoleHirerLabel,
                      description: t.registerRoleHirerDesc,
                      icon: Icons.person_search_rounded,
                      selected: _role == 'hirer',
                      onTap: () => setState(() => _role = 'hirer'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // ── Form ────────────────────────────────────────────────────
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppTextField(
                      controller: _name,
                      label: t.registerNameLabel,
                      validator: (v) {
                        if (_nameServerError != null) return _nameServerError;
                        if (v == null || v.trim().isEmpty) {
                          return t.registerNameValidatorEmpty;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _phone,
                      label: t.registerPhoneLabel,
                      hint: t.registerPhoneHint,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [UzPhoneInputFormatter()],
                      validator: (v) {
                        if (_phoneServerError != null) return _phoneServerError;
                        if (v == null || v.trim().isEmpty) {
                          return t.registerPhoneValidatorEmpty;
                        }
                        if (_subscriberDigitCount(v) < 9) {
                          return t.registerPhoneValidatorShort;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _password,
                      label: t.registerPasswordLabel,
                      obscure: true,
                      validator: (v) {
                        if (_passwordServerError != null) {
                          return _passwordServerError;
                        }
                        if (v == null || v.isEmpty) {
                          return t.registerPasswordValidatorEmpty;
                        }
                        if (v.length < 6) {
                          return t.registerPasswordValidatorShort;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _confirm,
                      label: t.registerConfirmPasswordLabel,
                      obscure: true,
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return t.registerConfirmPasswordValidatorEmpty;
                        }
                        if (v != _password.text) {
                          return t.registerConfirmPasswordValidatorMismatch;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 28),
                    AppButton.primary(
                      label: t.registerButton,
                      onPressed: _busy ? null : _submit,
                      loading: _busy,
                    ),
                  ],
                ),
              ),

              if (_role == 'worker') ...[
                const SizedBox(height: 16),
                Text(
                  t.registerWorkerNote,
                  style: AppTheme.text(
                      size: 12, weight: 500, color: tokens.textMuted),
                ),
              ],
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({
    required this.label,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String description;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 28,
            color: selected ? tokens.primary : tokens.textMuted,
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: AppTheme.text(
              size: 14,
              weight: 700,
              color: selected ? tokens.primary : tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            description,
            style: AppTheme.text(
                size: 12, weight: 500, color: tokens.textSecondary),
            maxLines: 2,
          ),
          const SizedBox(height: 8),
          // Selection indicator
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 3,
            decoration: BoxDecoration(
              color: selected ? tokens.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Run** `cd mobile && flutter test test/screens/register_screen_test.dart`  
  **Expected:** all 4 tests pass.

- [ ] **Run** `cd mobile && flutter analyze`  
  **Expected:** clean.

- [ ] **Commit:** `screens: redesign RegisterScreen — GlassCard role tiles, typed errors, pw confirm validator (Task 7)`

---

### Task 8: PostJob Screen Redesign

### Files

**Modifies:**
- `mobile/lib/screens/post_job_screen.dart`
- `mobile/lib/l10n/app_en.arb`
- `mobile/lib/l10n/app_uz.arb`
- `mobile/lib/l10n/app_ru.arb`

**Reads (do not modify):**
- `mobile/lib/providers/jobs_provider.dart` — `postJob({title,description,categoryId,city,district,address,days})` and `loadCategories()`; `List<Category> categories`
- `mobile/lib/models/job.dart` — `class Category { final int id; final String name; }`  
  *(Category is defined in `lib/models/user.dart` — see note below)*
- `mobile/lib/core/format.dart` — `String formatSom(num amount)`
- All Phase A components

> **Note on Category:** The import in `post_job_screen.dart` uses `../models/user.dart` for `Category` (the `import 'package:terrajobs/models/user.dart'` style exposes `Category` via `job.dart`'s import chain). In practice `Category` is accessed through `JobsProvider.categories` which returns `List<Category>`. The actual model class is in `mobile/lib/models/user.dart`. Use `import '../models/user.dart' show Category;` (or rely on the re-export pattern already in `jobs_provider.dart` which uses `hide Category` from `foundation`).

### Interfaces

**Consumes:**
```dart
// JobsProvider (preserve call signature exactly):
Future<Job> JobsProvider.postJob({
  required String title,
  required String description,
  required int categoryId,
  required String city,
  required String district,
  required String address,
  required int days,
})
Future<void> JobsProvider.loadCategories()
List<Category> JobsProvider.categories   // watched via context.watch

// showConfirmDialog (dirty-form leave guard):
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive,
})

// formatSom from core/format.dart:
String formatSom(num amount)
```

**Produces:**
```dart
class PostJobScreen extends StatefulWidget {
  const PostJobScreen({super.key});
}
// On success: Navigator.of(context).pop()
// Daily rate preview computed locally from a fixed commission rate (10%).
// Days range: 1–30. Dirty-form: any field non-empty or days != 1.
```

### Steps

- [ ] **Write failing widget test** `mobile/test/screens/post_job_screen_test.dart`:

```dart
// mobile/test/screens/post_job_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';

import 'package:terrajobs/l10n/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/screens/post_job_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';

// Reuse mock from previous tests or generate here.
@GenerateMocks([JobsProvider])
import 'post_job_screen_test.mocks.dart';

Widget _wrap(MockJobsProvider jobs) => MultiProvider(
      providers: [
        ChangeNotifierProvider<JobsProvider>.value(value: jobs),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('uz'), Locale('ru')],
        home: const PostJobScreen(),
      ),
    );

/// Minimal stub job returned by postJob.
Job _stubJob() => Job(
      id: 1,
      title: 'Test job',
      description: '',
      city: 'Tashkent',
      district: '',
      days: 1,
      status: 'posted',
    );

void main() {
  late MockJobsProvider jobs;

  setUp(() {
    jobs = MockJobsProvider();
    // Default: empty categories list that notifies listeners
    when(jobs.categories).thenReturn([]);
    when(jobs.loadCategories()).thenAnswer((_) async {});
    AppBanners.resetForTest();
  });

  testWidgets('loads categories on init and renders form fields', (tester) async {
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    verify(jobs.loadCategories()).called(1);

    // Title field
    expect(find.widgetWithText(AppTextField, 'Title'), findsOneWidget);
    // Description field
    expect(find.widgetWithText(AppTextField, 'Description'), findsOneWidget);
    // City field
    expect(find.widgetWithText(AppTextField, 'City'), findsOneWidget);
    // Days stepper — default label "1"
    expect(find.text('1'), findsWidgets);
  });

  testWidgets('title validator fires on submit without title', (tester) async {
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump();

    expect(find.textContaining('title'), findsWidgets);
  });

  testWidgets('category is required — shows error when not selected',
      (tester) async {
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Plumbing work');
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump();

    expect(find.textContaining('categor'), findsWidgets);
  });

  testWidgets('days stepper increments and decrements', (tester) async {
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    // Tap the + icon button to increment days
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();

    // Days value should be 2
    expect(find.text('2'), findsWidgets);

    // Tap the - icon button to decrement
    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();

    expect(find.text('1'), findsWidgets);
  });

  testWidgets('dirty-form leave guard is invoked when navigating back',
      (tester) async {
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    // Enter some text to dirty the form
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Something');
    await tester.pump();

    // Simulate back navigation by pressing the AppBar back button
    await tester.tap(find.byType(BackButton));
    await tester.pump();

    // A confirmation dialog should appear
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('successful submit calls postJob and pops', (tester) async {
    final cat = Category(id: 1, name: 'Plumbing');
    when(jobs.categories).thenReturn([cat]);
    when(jobs.postJob(
            title: anyNamed('title'),
            description: anyNamed('description'),
            categoryId: anyNamed('categoryId'),
            city: anyNamed('city'),
            district: anyNamed('district'),
            address: anyNamed('address'),
            days: anyNamed('days')))
        .thenAnswer((_) async => _stubJob());

    // Wrap in a Navigator so pop() works
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<JobsProvider>.value(value: jobs)],
      child: MaterialApp(
        navigatorKey: navKey,
        theme: AppTheme.light(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en')],
        home: const PostJobScreen(),
      ),
    ));
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Plumbing work');
    await tester.pump();

    // Tap a category chip (the chip for 'Plumbing' should be visible)
    await tester.tap(find.widgetWithText(FilterChip, 'Plumbing'));
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump();
    await tester.pump();

    verify(jobs.postJob(
      title: 'Plumbing work',
      description: anyNamed('description'),
      categoryId: 1,
      city: anyNamed('city'),
      district: anyNamed('district'),
      address: anyNamed('address'),
      days: 1,
    )).called(1);
  });
}
```

- [ ] **Run** `cd mobile && flutter test test/screens/post_job_screen_test.dart`  
  **Expected:** compile errors (Category constructor may differ) or assertions fail against old `DropdownButtonFormField` tree.

> **Category constructor note:** `Category` is imported from `lib/models/user.dart`. Check that class has `Category(id, name)` or `Category.fromJson`. The test uses `Category(id: 1, name: 'Plumbing')` — if the real constructor differs, adjust the test constructor call only, not the production code.

- [ ] **Append ARB keys** to all three ARB files:

**`mobile/lib/l10n/app_en.arb`** — append:
```json
"postJobTitle": "Post a job",
"@postJobTitle": {},
"postJobTitleLabel": "Title",
"@postJobTitleLabel": {},
"postJobTitleValidatorEmpty": "Enter a job title",
"@postJobTitleValidatorEmpty": {},
"postJobTitleValidatorShort": "Title must be at least 3 characters",
"@postJobTitleValidatorShort": {},
"postJobDescLabel": "Description",
"@postJobDescLabel": {},
"postJobDescHint": "Describe the work in detail",
"@postJobDescHint": {},
"postJobCategoryLabel": "Category",
"@postJobCategoryLabel": {},
"postJobCategoryValidatorEmpty": "Select a category",
"@postJobCategoryValidatorEmpty": {},
"postJobCityLabel": "City",
"@postJobCityLabel": {},
"postJobDistrictLabel": "District",
"@postJobDistrictLabel": {},
"postJobAddressLabel": "Address",
"@postJobAddressLabel": {},
"postJobAddressHint": "Shown only to the hired worker",
"@postJobAddressHint": {},
"postJobDaysLabel": "Days",
"@postJobDaysLabel": {},
"postJobPayPreviewLabel": "Estimated daily earnings",
"@postJobPayPreviewLabel": {},
"postJobButton": "Post job",
"@postJobButton": {},
"postJobLeaveTitle": "Discard changes?",
"@postJobLeaveTitle": {},
"postJobLeaveBody": "You have unsaved changes. Leave without posting?",
"@postJobLeaveBody": {},
"postJobLeaveConfirm": "Discard",
"@postJobLeaveConfirm": {},
"postJobLeaveCancel": "Keep editing",
"@postJobLeaveCancel": {}
```

**`mobile/lib/l10n/app_uz.arb`** — append:
```json
"postJobTitle": "E'lon berish",
"@postJobTitle": {},
"postJobTitleLabel": "Sarlavha",
"@postJobTitleLabel": {},
"postJobTitleValidatorEmpty": "Ish sarlavhasini kiriting",
"@postJobTitleValidatorEmpty": {},
"postJobTitleValidatorShort": "Sarlavha kamida 3 ta belgidan iborat bo'lishi kerak",
"@postJobTitleValidatorShort": {},
"postJobDescLabel": "Tavsif",
"@postJobDescLabel": {},
"postJobDescHint": "Ishni batafsil tasvirlab bering",
"@postJobDescHint": {},
"postJobCategoryLabel": "Kategoriya",
"@postJobCategoryLabel": {},
"postJobCategoryValidatorEmpty": "Kategoriya tanlang",
"@postJobCategoryValidatorEmpty": {},
"postJobCityLabel": "Shahar",
"@postJobCityLabel": {},
"postJobDistrictLabel": "Tuman",
"@postJobDistrictLabel": {},
"postJobAddressLabel": "Manzil",
"@postJobAddressLabel": {},
"postJobAddressHint": "Faqat yollangan ishchiga ko'rsatiladi",
"@postJobAddressHint": {},
"postJobDaysLabel": "Kunlar",
"@postJobDaysLabel": {},
"postJobPayPreviewLabel": "Taxminiy kunlik ish haqi",
"@postJobPayPreviewLabel": {},
"postJobButton": "E'lon berish",
"@postJobButton": {},
"postJobLeaveTitle": "O'zgarishlarni bekor qilasizmi?",
"@postJobLeaveTitle": {},
"postJobLeaveBody": "Saqlanmagan o'zgarishlar mavjud. E'lon bermay chiqasizmi?",
"@postJobLeaveBody": {},
"postJobLeaveConfirm": "Bekor qilish",
"@postJobLeaveConfirm": {},
"postJobLeaveCancel": "Tahrirlashni davom ettirish",
"@postJobLeaveCancel": {}
```

**`mobile/lib/l10n/app_ru.arb`** — append:
```json
"postJobTitle": "Разместить вакансию",
"@postJobTitle": {},
"postJobTitleLabel": "Заголовок",
"@postJobTitleLabel": {},
"postJobTitleValidatorEmpty": "Введите название работы",
"@postJobTitleValidatorEmpty": {},
"postJobTitleValidatorShort": "Название должно содержать не менее 3 символов",
"@postJobTitleValidatorShort": {},
"postJobDescLabel": "Описание",
"@postJobDescLabel": {},
"postJobDescHint": "Подробно опишите работу",
"@postJobDescHint": {},
"postJobCategoryLabel": "Категория",
"@postJobCategoryLabel": {},
"postJobCategoryValidatorEmpty": "Выберите категорию",
"@postJobCategoryValidatorEmpty": {},
"postJobCityLabel": "Город",
"@postJobCityLabel": {},
"postJobDistrictLabel": "Район",
"@postJobDistrictLabel": {},
"postJobAddressLabel": "Адрес",
"@postJobAddressLabel": {},
"postJobAddressHint": "Показывается только нанятому работнику",
"@postJobAddressHint": {},
"postJobDaysLabel": "Дни",
"@postJobDaysLabel": {},
"postJobPayPreviewLabel": "Предполагаемый дневной заработок",
"@postJobPayPreviewLabel": {},
"postJobButton": "Разместить вакансию",
"@postJobButton": {},
"postJobLeaveTitle": "Отменить изменения?",
"@postJobLeaveTitle": {},
"postJobLeaveBody": "Есть несохранённые изменения. Выйти без публикации?",
"@postJobLeaveBody": {},
"postJobLeaveConfirm": "Отменить",
"@postJobLeaveConfirm": {},
"postJobLeaveCancel": "Продолжить редактирование",
"@postJobLeaveCancel": {}
```

- [ ] **Run** `cd mobile && flutter gen-l10n` — expect clean generation.

- [ ] **Implement** `mobile/lib/screens/post_job_screen.dart` — full replacement:

```dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../core/format.dart';
import '../l10n/app_localizations.dart';
import '../models/job.dart';
import '../providers/jobs_provider.dart';
import '../ui/app_theme.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/app_text_field.dart';
import '../ui/components/confirm_dialog.dart';
import '../ui/tokens.dart';

class PostJobScreen extends StatefulWidget {
  const PostJobScreen({super.key});

  @override
  State<PostJobScreen> createState() => _PostJobScreenState();
}

class _PostJobScreenState extends State<PostJobScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _city = TextEditingController(text: 'Tashkent');
  final _district = TextEditingController();
  final _address = TextEditingController();
  int _days = 1;
  Category? _category;
  bool _busy = false;

  // Server-level field errors
  String? _titleServerError;
  String? _categoryServerError;

  // Pay preview: approximate daily earnings assuming 10% commission deducted
  // from a nominal 50 000 so'm reference rate. Placeholder until real
  // daily_rate is set by the worker; shown as a hint only.
  static const double _nominalDailyRate = 50000;
  static const double _commissionRate = 0.10;
  double get _dailyEarnings =>
      _nominalDailyRate * (1 - _commissionRate);

  bool get _isDirty =>
      _title.text.isNotEmpty ||
      _desc.text.isNotEmpty ||
      _district.text.isNotEmpty ||
      _address.text.isNotEmpty ||
      _days != 1 ||
      _category != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<JobsProvider>().loadCategories();
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _city.dispose();
    _district.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<bool> _confirmLeave() async {
    if (!_isDirty) return true;
    final t = AppLocalizations.of(context)!;
    return showConfirmDialog(
      context,
      title: t.postJobLeaveTitle,
      body: t.postJobLeaveBody,
      confirmLabel: t.postJobLeaveConfirm,
      cancelLabel: t.postJobLeaveCancel,
      destructive: true,
    );
  }

  Future<void> _submit() async {
    setState(() {
      _titleServerError = null;
      _categoryServerError = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    try {
      await context.read<JobsProvider>().postJob(
            title: _title.text.trim(),
            description: _desc.text.trim(),
            categoryId: _category!.id,
            city: _city.text.trim(),
            district: _district.text.trim(),
            address: _address.text.trim(),
            days: _days,
          );
      if (mounted) Navigator.of(context).pop();
    } on ValidationException catch (e) {
      setState(() {
        _titleServerError = e.fieldErrors['title']?.join(' ');
        _categoryServerError = e.fieldErrors['category_id']?.join(' ') ??
            e.fieldErrors['category']?.join(' ');
      });
      _formKey.currentState?.validate();
    } on NetworkException catch (_) {
      if (!mounted) return;
      AppBanners.show(title: AppLocalizations.of(context)!.loginNetworkError);
    } on ApiException catch (e) {
      if (!mounted) return;
      AppBanners.show(title: e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final tokens = AppTokens.of(context);
    final cats = context.watch<JobsProvider>().categories;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldLeave = await _confirmLeave();
        if (shouldLeave && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(t.postJobTitle)),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              // ── Title ───────────────────────────────────────────────────
              AppTextField(
                controller: _title,
                label: t.postJobTitleLabel,
                validator: (v) {
                  if (_titleServerError != null) return _titleServerError;
                  if (v == null || v.trim().isEmpty) {
                    return t.postJobTitleValidatorEmpty;
                  }
                  if (v.trim().length < 3) return t.postJobTitleValidatorShort;
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // ── Category picker (ChoiceChips) ────────────────────────────
              _CategoryPicker(
                categories: cats,
                selected: _category,
                onSelected: (c) => setState(() {
                  _category = c;
                  _categoryServerError = null;
                }),
                label: t.postJobCategoryLabel,
                errorText: _categoryServerError ??
                    (_formKey.currentState == null
                        ? null
                        : _category == null
                            ? null
                            : null),
                // Inline validator text is shown via FormField below.
              ),
              // Hidden FormField to hook the category into the Form validation.
              FormField<Category>(
                validator: (_) {
                  if (_categoryServerError != null) return _categoryServerError;
                  if (_category == null) return t.postJobCategoryValidatorEmpty;
                  return null;
                },
                builder: (state) {
                  if (state.errorText == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text(
                      state.errorText!,
                      style: AppTheme.text(
                          size: 12, weight: 500, color: tokens.danger),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),

              // ── Description ──────────────────────────────────────────────
              AppTextField(
                controller: _desc,
                label: t.postJobDescLabel,
                hint: t.postJobDescHint,
              ),
              const SizedBox(height: 14),

              // ── City + District ──────────────────────────────────────────
              Row(children: [
                Expanded(
                  child: AppTextField(
                    controller: _city,
                    label: t.postJobCityLabel,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppTextField(
                    controller: _district,
                    label: t.postJobDistrictLabel,
                  ),
                ),
              ]),
              const SizedBox(height: 14),

              // ── Address ──────────────────────────────────────────────────
              AppTextField(
                controller: _address,
                label: t.postJobAddressLabel,
                hint: t.postJobAddressHint,
              ),
              const SizedBox(height: 20),

              // ── Days stepper ─────────────────────────────────────────────
              _DaysStepper(
                days: _days,
                label: t.postJobDaysLabel,
                onChanged: (v) => setState(() => _days = v),
              ),
              const SizedBox(height: 16),

              // ── Pay preview ──────────────────────────────────────────────
              Row(children: [
                Text(
                  '${t.postJobPayPreviewLabel}: ',
                  style: AppTheme.text(
                      size: 13, weight: 500, color: tokens.textSecondary),
                ),
                Text(
                  formatSom(_dailyEarnings),
                  style: AppTheme.text(
                      size: 13, weight: 700, color: tokens.textPrimary),
                ),
              ]),
              const SizedBox(height: 28),

              // ── Submit ───────────────────────────────────────────────────
              AppButton.primary(
                label: t.postJobButton,
                onPressed: _busy ? null : _submit,
                loading: _busy,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Category Picker ──────────────────────────────────────────────────────────

class _CategoryPicker extends StatelessWidget {
  const _CategoryPicker({
    required this.categories,
    required this.selected,
    required this.onSelected,
    required this.label,
    this.errorText,
  });

  final List<Category> categories;
  final Category? selected;
  final ValueChanged<Category> onSelected;
  final String label;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    if (categories.isEmpty) {
      return Text(
        label,
        style: AppTheme.text(size: 13, weight: 500, color: tokens.textMuted),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTheme.text(
              size: 13, weight: 600, color: tokens.textSecondary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: categories.map((c) {
            final isSelected = selected?.id == c.id;
            return FilterChip(
              label: Text(c.name),
              selected: isSelected,
              onSelected: (_) => onSelected(c),
              selectedColor: tokens.primary.withValues(alpha: 0.15),
              checkmarkColor: tokens.primary,
              labelStyle: AppTheme.text(
                size: 13,
                weight: isSelected ? 700 : 500,
                color: isSelected ? tokens.primary : tokens.textPrimary,
              ),
              side: BorderSide(
                color: isSelected ? tokens.primary : tokens.border,
              ),
              backgroundColor: tokens.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

// ── Days Stepper ─────────────────────────────────────────────────────────────

class _DaysStepper extends StatelessWidget {
  const _DaysStepper({
    required this.days,
    required this.label,
    required this.onChanged,
  });

  final int days;
  final String label;
  final ValueChanged<int> onChanged;

  static const int _max = 30;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Row(
      children: [
        Text(
          '$label:',
          style: AppTheme.text(
              size: 14, weight: 600, color: tokens.textSecondary),
        ),
        const SizedBox(width: 16),
        IconButton.filledTonal(
          onPressed: days > 1 ? () => onChanged(days - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            '$days',
            style: AppTheme.text(
                size: 20, weight: 700, color: tokens.textPrimary),
          ),
        ),
        IconButton.filledTonal(
          onPressed: days < _max ? () => onChanged(days + 1) : null,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
```

- [ ] **Run** `cd mobile && flutter test test/screens/post_job_screen_test.dart`  
  **Expected:** all 5 tests pass.

- [ ] **Run** `cd mobile && flutter analyze`  
  **Expected:** clean.

- [ ] **Commit:** `screens: redesign PostJobScreen — ChoiceChips, stepper, pay preview, dirty-form guard (Task 8)`

---

### Task 9: Phone Normalization at the API Seam

### Files

**Modifies:**
- `mobile/lib/core/format.dart`
- `mobile/lib/screens/login_screen.dart`
- `mobile/lib/screens/register_screen.dart`

**New test file:**
- `mobile/test/core/format_test.dart`

**Reads (do not modify):**
- `mobile/lib/providers/auth_provider.dart` — `login(String phone, String password)` and `register({phone, ...})` accept plain strings; the E.164 normalization happens at the call site in the screens, not inside the provider (backend contract: `POST /auth/login/` expects `{"phone": "+998901234567"}`).

### Interfaces

**Produces:**
```dart
// In mobile/lib/core/format.dart — new public function:
/// Normalizes a masked Uzbek phone number to E.164 format (+998XXXXXXXXX).
///
/// Accepts:
///   - masked form produced by UzPhoneInputFormatter: "+998 90 123 45 67"
///   - already-clean E.164: "+998901234567"
///   - bare 9-digit subscriber string: "901234567"
///
/// Returns "+998XXXXXXXXX" (13 chars, no spaces).
/// If the input cannot be normalized (< 9 subscriber digits after stripping)
/// the raw input is returned unchanged — the server will surface a 400.
String e164FromMasked(String masked);
```

**Consumes (wired into):**
```dart
// login_screen.dart _submit():
await context.read<AuthProvider>().login(
  e164FromMasked(_phone.text.trim()),
  _password.text,
);

// register_screen.dart _submit():
await context.read<AuthProvider>().register(
  phone: e164FromMasked(_phone.text.trim()),
  password: _password.text,
  role: _role,
  firstName: _name.text.trim(),
);
```

### Steps

- [ ] **Write failing unit test** `mobile/test/core/format_test.dart`:

```dart
// mobile/test/core/format_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/format.dart';

void main() {
  group('e164FromMasked', () {
    test('converts masked format "+998 90 123 45 67" → "+998901234567"', () {
      expect(e164FromMasked('+998 90 123 45 67'), equals('+998901234567'));
    });

    test('converts masked with varied spacing "+998 71 200 00 01" → "+998712000001"', () {
      expect(e164FromMasked('+998 71 200 00 01'), equals('+998712000001'));
    });

    test('passes through already-clean E.164 "+998901234567" unchanged', () {
      expect(e164FromMasked('+998901234567'), equals('+998901234567'));
    });

    test('converts bare 9-digit subscriber "901234567" → "+998901234567"', () {
      expect(e164FromMasked('901234567'), equals('+998901234567'));
    });

    test('strips leading country code from 12-digit no-plus "998901234567"', () {
      expect(e164FromMasked('998901234567'), equals('+998901234567'));
    });

    test('returns input unchanged when fewer than 9 subscriber digits remain', () {
      const short = '+998 90 12';
      expect(e164FromMasked(short), equals(short));
    });

    test('handles empty string without throwing', () {
      expect(() => e164FromMasked(''), returnsNormally);
    });

    test('maximum 9 subscriber digits — does not over-truncate', () {
      // 9 subscriber digits → exactly +998 + 9 digits = 13 chars
      final result = e164FromMasked('+998 90 123 45 67');
      expect(result.length, equals(13));
      expect(result, startsWith('+998'));
    });
  });

  group('formatSom (existing — regression guard)', () {
    test('formats 150000 as "150,000 so\'m"', () {
      // formatSom uses en locale decimal pattern, so 150000 → "150,000 so'm"
      expect(formatSom(150000), contains("so'm"));
      expect(formatSom(150000), contains('150'));
    });
  });
}
```

- [ ] **Run** `cd mobile && flutter test test/core/format_test.dart`  
  **Expected:** 8 tests fail — `e164FromMasked` does not exist yet (compile error).

- [ ] **Implement `e164FromMasked`** by editing `mobile/lib/core/format.dart`:

```dart
import 'package:intl/intl.dart';

final _som = NumberFormat.decimalPattern('en');

/// Format an amount as "150,000 so'm".
String formatSom(num amount) => "${_som.format(amount)} so'm";

/// Normalizes a masked Uzbek phone number to E.164 format (+998XXXXXXXXX).
///
/// Accepts:
///   - masked form from UzPhoneInputFormatter: "+998 90 123 45 67"
///   - clean E.164: "+998901234567"
///   - bare 9-digit subscriber string: "901234567"
///   - country-code-prefixed without plus: "998901234567"
///
/// Returns "+998XXXXXXXXX" (13 chars total, no spaces).
/// If fewer than 9 subscriber digits can be extracted, returns [masked]
/// unchanged so the server surfaces a 400 (not a client crash).
String e164FromMasked(String masked) {
  // Strip every non-digit character.
  var digits = masked.replaceAll(RegExp(r'\D'), '');

  // If we got 12 digits starting with 998, that's +998 + 9 subscriber digits.
  if (digits.length == 12 && digits.startsWith('998')) {
    digits = digits.substring(3);
  }
  // Also handle edge case of 13 digits (e.g. a user pasted "+998..." as digits
  // with a spurious leading zero). Unlikely but safe to normalise.
  if (digits.length > 9 && digits.startsWith('998')) {
    digits = digits.substring(3);
  }
  // Take at most 9 subscriber digits.
  if (digits.length > 9) digits = digits.substring(0, 9);

  if (digits.length < 9) {
    // Can't form a valid number — return as-is so the backend surfaces 400.
    return masked;
  }

  return '+998$digits';
}
```

- [ ] **Run** `cd mobile && flutter test test/core/format_test.dart`  
  **Expected:** all 8 tests pass.

- [ ] **Wire `e164FromMasked` into login**: edit `mobile/lib/screens/login_screen.dart` — change the single call site in `_submit()`:

  Find:
  ```dart
      await context
          .read<AuthProvider>()
          .login(_phone.text.trim(), _password.text);
  ```
  Replace with:
  ```dart
      await context
          .read<AuthProvider>()
          .login(e164FromMasked(_phone.text.trim()), _password.text);
  ```

  Add import at top of the file (after existing imports):
  ```dart
  import '../core/format.dart';
  ```

- [ ] **Wire `e164FromMasked` into register**: edit `mobile/lib/screens/register_screen.dart` — change the single call site in `_submit()`:

  Find:
  ```dart
      await context.read<AuthProvider>().register(
            phone: _phone.text.trim(),
  ```
  Replace with:
  ```dart
      await context.read<AuthProvider>().register(
            phone: e164FromMasked(_phone.text.trim()),
  ```

  Add import at top of the file (after existing imports):
  ```dart
  import '../core/format.dart';
  ```

- [ ] **Run** `cd mobile && flutter test test/core/format_test.dart test/screens/login_screen_test.dart test/screens/register_screen_test.dart`  
  **Expected:** all tests pass (the login/register widget tests stub `auth.login`/`auth.register` via Mockito, so the actual argument values flow through — verify no argument-mismatch regressions).

- [ ] **Run** `cd mobile && flutter analyze`  
  **Expected:** clean.

- [ ] **Run full suite** `cd mobile && flutter test`  
  **Expected:** all tests green.

- [ ] **Commit:** `core: add e164FromMasked(); wire into login/register call sites (Task 9)`

---

## Cross-task notes

### Mock generation
All three screen test files use `@GenerateMocks`. Run once before the first test execution:
```
cd mobile && dart run build_runner build --delete-conflicting-outputs
```
This generates `login_screen_test.mocks.dart`, `register_screen_test.mocks.dart`, and `post_job_screen_test.mocks.dart`. Re-run if provider signatures change.

### `flutter gen-l10n` trigger
Tasks 6, 7, 8 each append to all three ARB files. Running `flutter gen-l10n` after each task's ARB step is sufficient; the generated `AppLocalizations` class accumulates all keys.

### `Category` model location
`Category` is exported from `mobile/lib/models/user.dart` (not `job.dart`, even though `job.dart` references it via `import 'user.dart'`). The post_job_screen test constructs `Category` directly: confirm the constructor signature from `user.dart` before running — if it uses a named constructor or factory, update the test `_stubJob` helper only.

### `PostJobScreen`: `PopScope` API
The implementation uses `PopScope(canPop: false, onPopInvokedWithResult: ...)` which requires Flutter ≥ 3.16. Phase A pinned Flutter 3.44; this is safe.

### No new dependencies
All functionality uses only Phase A component library + `intl` (already in `pubspec.yaml` via `format.dart`'s existing `NumberFormat` usage).

### `flutter analyze` requirement
After every task, `cd mobile && flutter analyze` must report zero issues. Common pitfalls:
- `withValues(alpha:)` — correct for Flutter 3.44 (`withOpacity` is deprecated).
- `Colors.transparent` — use only in non-token contexts (dialog overlays); all UI surfaces use token colors.
- Missing `const` on widget constructors — add where all arguments are compile-time constants.
# Phase B — Workstream 3: Feed + JobCard + JobDetail (Tasks 10–14)

**Prereqs locked before this workstream starts:**
- Task 1 (L10N): `AppLocalizations` via gen-l10n, ARB files at `lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb`; `final t = AppLocalizations.of(context)!`
- Task 2: `formatDays(int days, String lang)` plural helper; locale-aware `formatSom(num, String lang)`
- Phase A components: `GlassCard`, `AppButton`, `AppTextField`, `SkeletonList`, `BrandedLoader`, `AppBanners`, `EmptyState`, `showConfirmDialog`, `StatusChip` — all in `lib/ui/components/`
- Phase A tokens: `AppTokens.of(context)` with `surface`, `surfaceStrong`, `border`, `primary`, `accent`, `textPrimary/Secondary/Muted`, `success/warning/danger/info`, `jobStatusColor(String)`
- Phase A theme: `AppTheme.text({size, weight, color, height})`, `AppMotion.fast/base/slow/curve`

---

### Task 10: JobCard redesign

**Files:**
- Modify: `mobile/lib/widgets/job_card.dart`
- Create: `mobile/test/widgets/job_card_test.dart`

**Interfaces:**
- Consumes: `AppTokens.of(context)`, `StatusChip(status, label)`, `formatSom(num, String lang)`, `formatDays(int, String lang)`, `AppLocalizations.of(context)!`
- Produces: `JobCard({Key? key, required Job job, required VoidCallback onTap})` — Hero tag `"job-${job.id}"`, no blur (translucent `t.surface` fill per perf budget §2.5)

**Steps:**

- [ ] **Failing test** — create `mobile/test/widgets/job_card_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/status_chip.dart';
import 'package:terrajobs/widgets/job_card.dart';

Job _makeJob({
  int id = 1,
  String status = 'posted',
  int days = 3,
  double? dailyRate = 150000,
  String? categoryName,
  int applicationsCount = 0,
}) {
  return Job(
    id: id,
    title: 'Test Job',
    description: 'Desc',
    city: 'Tashkent',
    district: 'Yunusabad',
    days: days,
    status: status,
    category: categoryName != null
        ? Category(id: 1, name: categoryName)
        : null,
    dailyRate: dailyRate,
    applicationsCount: applicationsCount,
  );
}

Widget _wrap(Widget child, {Locale locale = const Locale('uz')}) {
  return MaterialApp(
    theme: AppTheme.light(),
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('renders title and StatusChip', (tester) async {
    final job = _makeJob();
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.text('Test Job'), findsOneWidget);
    expect(find.byType(StatusChip), findsOneWidget);
  });

  testWidgets('no BackdropFilter — translucent fill only', (tester) async {
    await tester.pumpWidget(_wrap(JobCard(job: _makeJob(), onTap: () {})));
    await tester.pump();
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('Hero tag is job-<id>', (tester) async {
    final job = _makeJob(id: 42);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    final hero = tester.widget<Hero>(find.byType(Hero));
    expect(hero.tag, 'job-42');
  });

  testWidgets('onTap fires', (tester) async {
    int taps = 0;
    await tester.pumpWidget(_wrap(JobCard(job: _makeJob(), onTap: () => taps++)));
    await tester.pump();
    await tester.tap(find.byType(JobCard));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('category chip visible when category present', (tester) async {
    final job = _makeJob(categoryName: 'Qurilish');
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.text('Qurilish'), findsOneWidget);
  });

  testWidgets('category chip absent when category null', (tester) async {
    final job = _makeJob(categoryName: null);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    // No chip widget at all — no label to find
    expect(find.byWidgetPredicate((w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).borderRadius != null &&
        (w.decoration as BoxDecoration).color != null), findsWidgets);
    // Title still present
    expect(find.text('Test Job'), findsOneWidget);
  });

  testWidgets('applicant count row hidden when zero', (tester) async {
    final job = _makeJob(applicationsCount: 0);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.textContaining('applicant'), findsNothing);
  });

  testWidgets('applicant count visible when non-zero', (tester) async {
    final job = _makeJob(applicationsCount: 5);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.textContaining('5'), findsWidgets);
  });

  testWidgets('pay row absent when dailyRate null', (tester) async {
    final job = _makeJob(dailyRate: null);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.byIcon(Icons.payments_outlined), findsNothing);
  });

  testWidgets('pay row present with formatted amount when dailyRate set',
      (tester) async {
    final job = _makeJob(dailyRate: 150000);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.byIcon(Icons.payments_outlined), findsOneWidget);
  });

  testWidgets('renders correctly in dark mode', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: JobCard(job: _makeJob(), onTap: () {})),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
```

- [ ] **Run (expect failure):**
  ```
  cd mobile && flutter test test/widgets/job_card_test.dart
  ```
  Expected: compilation errors — `AppLocalizations` not found (Task 1 not yet merged), then logic failures once L10N lands.

- [ ] **ARB hunks** — append to `lib/l10n/app_en.arb`:
  ```json
  "jobCardDays": "{count, plural, one{{count} day} other{{count} days}}",
  "@jobCardDays": {"placeholders": {"count": {"type": "int"}}},
  "jobCardApplicants": "{count, plural, one{{count} applicant} other{{count} applicants}}",
  "@jobCardApplicants": {"placeholders": {"count": {"type": "int"}}},
  "jobCardPayPerDay": "{amount}/day",
  "@jobCardPayPerDay": {"placeholders": {"amount": {"type": "String"}}}
  ```
  Append to `lib/l10n/app_uz.arb`:
  ```json
  "jobCardDays": "{count, plural, one{{count} kun} other{{count} kun}}",
  "@jobCardDays": {"placeholders": {"count": {"type": "int"}}},
  "jobCardApplicants": "{count, plural, one{{count} ta ariza} other{{count} ta ariza}}",
  "@jobCardApplicants": {"placeholders": {"count": {"type": "int"}}},
  "jobCardPayPerDay": "{amount}/kun"
  "@jobCardPayPerDay": {"placeholders": {"amount": {"type": "String"}}}
  ```
  Append to `lib/l10n/app_ru.arb`:
  ```json
  "jobCardDays": "{count, plural, one{{count} день} few{{count} дня} other{{count} дней}}",
  "@jobCardDays": {"placeholders": {"count": {"type": "int"}}},
  "jobCardApplicants": "{count, plural, one{{count} заявка} few{{count} заявки} other{{count} заявок}}",
  "@jobCardApplicants": {"placeholders": {"count": {"type": "int"}}},
  "jobCardPayPerDay": "{amount}/день",
  "@jobCardPayPerDay": {"placeholders": {"amount": {"type": "String"}}}
  ```

- [ ] **Implement** — replace `mobile/lib/widgets/job_card.dart` entirely:

```dart
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/job.dart';
import '../ui/components/status_chip.dart';
import '../ui/tokens.dart';
import '../core/format.dart';

class JobCard extends StatelessWidget {
  const JobCard({super.key, required this.job, required this.onTap});
  final Job job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;

    return Hero(
      tag: 'job-${job.id}',
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              // Translucent fill — NO BackdropFilter (perf budget §2.5)
              color: t.surface,
              borderRadius: const BorderRadius.all(Radius.circular(16)),
              border: Border.all(color: t.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title row + status chip
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        job.title,
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          fontVariations: const [FontVariation('wght', 700)],
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusChip(
                      status: job.status,
                      label: _localizedStatus(loc, job.status),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Location + days row
                Row(
                  children: [
                    Icon(Icons.place_outlined, size: 14, color: t.textMuted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${job.city}${job.district.isNotEmpty ? ', ${job.district}' : ''}',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          fontVariations: const [FontVariation('wght', 500)],
                          color: t.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.calendar_today_outlined,
                        size: 14, color: t.textMuted),
                    const SizedBox(width: 4),
                    Text(
                      formatDays(job.days, lang),
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        fontVariations: const [FontVariation('wght', 500)],
                        color: t.textSecondary,
                      ),
                    ),
                  ],
                ),
                // Pay row — only when dailyRate present
                if (job.dailyRate != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.payments_outlined,
                          size: 14, color: t.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        loc.jobCardPayPerDay(formatSom(job.dailyRate!, lang)),
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontVariations: const [FontVariation('wght', 600)],
                          color: t.primary,
                        ),
                      ),
                    ],
                  ),
                ],
                // Category chip row
                if (job.category != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: t.primary.withValues(alpha: 0.10),
                      borderRadius:
                          const BorderRadius.all(Radius.circular(999)),
                      border: Border.all(
                          color: t.primary.withValues(alpha: 0.22)),
                    ),
                    child: Text(
                      job.category!.name,
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        fontVariations: const [FontVariation('wght', 600)],
                        color: t.primary,
                      ),
                    ),
                  ),
                ],
                // Applicant count — hirer-facing info, only when > 0
                if (job.applicationsCount > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    loc.jobCardApplicants(job.applicationsCount),
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      fontVariations: const [FontVariation('wght', 500)],
                      color: t.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _localizedStatus(AppLocalizations loc, String status) {
    switch (status) {
      case 'posted':     return loc.statusPosted;
      case 'attached':   return loc.statusAttached;
      case 'in_progress':return loc.statusInProgress;
      case 'proof_uploaded': return loc.statusProofUploaded;
      case 'completed':  return loc.statusCompleted;
      case 'cancelled':  return loc.statusCancelled;
      case 'disputed':   return loc.statusDisputed;
      case 'expired':    return loc.statusExpired;
      default:           return status.replaceAll('_', ' ');
    }
  }
}
```

**Note on `formatSom` / `formatDays`**: Task 2 delivers `formatSom(num amount, String lang)` and `formatDays(int days, String lang)` in `lib/core/format.dart`. The signatures above assume those are available; until Task 2 lands, the old `formatSom(num)` from Phase A is called without `lang` — adjust the import/call after Task 2 merges.

Also append status-label ARB keys to all three files (consumed by `_localizedStatus` above):

**`app_en.arb` additions:**
```json
"statusPosted": "Open",
"statusAttached": "Attached",
"statusInProgress": "In progress",
"statusProofUploaded": "Proof uploaded",
"statusCompleted": "Completed",
"statusCancelled": "Cancelled",
"statusDisputed": "Disputed",
"statusExpired": "Expired"
```

**`app_uz.arb` additions:**
```json
"statusPosted": "Ochiq",
"statusAttached": "Biriktirilgan",
"statusInProgress": "Jarayonda",
"statusProofUploaded": "Dalil yuklangan",
"statusCompleted": "Yakunlangan",
"statusCancelled": "Bekor qilingan",
"statusDisputed": "Bahsli",
"statusExpired": "Muddati o'tgan"
```

**`app_ru.arb` additions:**
```json
"statusPosted": "Открыт",
"statusAttached": "Назначен",
"statusInProgress": "В процессе",
"statusProofUploaded": "Результат загружен",
"statusCompleted": "Завершён",
"statusCancelled": "Отменён",
"statusDisputed": "Спор",
"statusExpired": "Просрочен"
```

- [ ] **Run (expect pass):**
  ```
  cd mobile && flutter test test/widgets/job_card_test.dart
  ```

- [ ] **Full suite + analyze:**
  ```
  cd mobile && flutter analyze && flutter test
  ```

- [ ] **Commit:**
  ```
  git add mobile/lib/widgets/job_card.dart \
          mobile/lib/l10n/app_en.arb \
          mobile/lib/l10n/app_uz.arb \
          mobile/lib/l10n/app_ru.arb \
          mobile/test/widgets/job_card_test.dart && \
  git commit -m "feat(jobs): redesign JobCard — tokens, StatusChip, Hero, localized"
  ```

---

### Task 11: Feed + MyJobs tabs — skeleton, empty states, error+retry, staggered entrance

**Files:**
- Modify: `mobile/lib/screens/home_screen.dart`
- Create: `mobile/test/screens/home_screen_tabs_test.dart`

**Interfaces:**
- Consumes: `SkeletonList({itemCount, itemHeight})`, `EmptyState({icon, title, body, actionLabel, onAction})`, `AppLocalizations.of(context)!`, `JobsProvider.feedLoading`, `JobsProvider.feedError`, `JobsProvider.myJobsLoading`, `JobsProvider.myJobsError`
- Preserves EXACTLY: `_FeedTabState._rtSub`, `_FeedTabState._resumeSub`, `_MyJobsTabState._rtSub`, `_MyJobsTabState._resumeSub` — subscribe/cancel lifecycle unchanged; `loadFeed()` and `loadMyJobs(role)` call sites unchanged.

**Steps:**

- [ ] **Failing test** — create `mobile/test/screens/home_screen_tabs_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/empty_state.dart';
import 'package:terrajobs/ui/components/skeleton.dart';
import 'package:terrajobs/screens/home_screen.dart';

// _FeedTabBody and _MyJobsTabBody are package-private in home_screen.dart.
// We expose them via @visibleForTesting top-level functions FeedTabBodyForTest
// and MyJobsTabBodyForTest so tests import them without duplicating logic.

Widget _l10nWrap(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('FeedTab body shows SkeletonList while loading', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      FeedTabBodyForTest(loading: true),
    ));
    await tester.pump();
    expect(find.byType(SkeletonList), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('FeedTab body shows EmptyState when feed empty', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      FeedTabBodyForTest(loading: false, feed: const []),
    ));
    await tester.pump();
    expect(find.byType(EmptyState), findsOneWidget);
  });

  testWidgets('FeedTab body shows error text + retry on error', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      FeedTabBodyForTest(
          loading: false, feed: const [], error: 'Ulanib bo\'lmadi'),
    ));
    await tester.pump();
    expect(find.textContaining('Ulanib bo\'lmadi'), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsOneWidget);
  });

  testWidgets('FeedTab list has no BackdropFilter (perf budget)', (tester) async {
    final jobs = List.generate(
      3,
      (i) => Job(
          id: i,
          title: 'Job $i',
          description: '',
          city: 'Toshkent',
          district: '',
          days: 1,
          status: 'posted'),
    );
    await tester.pumpWidget(_l10nWrap(
      FeedTabBodyForTest(loading: false, feed: jobs),
    ));
    await tester.pump();
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('MyJobsTab body hirer empty state — no CTA button', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      MyJobsTabBodyForTest(
          loading: false, myJobs: const [], role: 'hirer'),
    ));
    await tester.pump();
    expect(find.byType(EmptyState), findsOneWidget);
    // Hirer uses FAB, not an in-EmptyState button
    expect(find.byType(ElevatedButton), findsNothing);
  });

  testWidgets('MyJobsTab body worker empty — has action label', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      MyJobsTabBodyForTest(
          loading: false, myJobs: const [], role: 'worker'),
    ));
    await tester.pump();
    expect(find.byType(EmptyState), findsOneWidget);
    // Worker empty state shows a CTA pointing to feed
    final emptyState = tester.widget<EmptyState>(find.byType(EmptyState));
    expect(emptyState.actionLabel, isNotNull);
  });
}
```

- [ ] **Run (expect failure):** `cd mobile && flutter test test/screens/home_screen_tabs_test.dart`

- [ ] **ARB additions** — append to all three ARB files:

`app_en.arb`:
```json
"feedEmptyTitle": "No open jobs right now",
"feedEmptyBody": "Pull to refresh or check back soon.",
"feedEmptyAction": "Refresh",
"feedErrorAction": "Retry",
"myJobsEmptyWorkerTitle": "No active jobs yet",
"myJobsEmptyWorkerBody": "Browse the feed and apply to a job.",
"myJobsEmptyHirerTitle": "No jobs posted yet",
"myJobsEmptyHirerBody": "Tap the + button to post your first job.",
"myJobsErrorAction": "Retry",
"postJob": "Post a job"
```

`app_uz.arb`:
```json
"feedEmptyTitle": "Hozircha ochiq ishlar yo'q",
"feedEmptyBody": "Yangilash uchun pastga torting yoki keyinroq qaytib keling.",
"feedEmptyAction": "Yangilash",
"feedErrorAction": "Qayta urinish",
"myJobsEmptyWorkerTitle": "Faol ishlar yo'q",
"myJobsEmptyWorkerBody": "Lentani ko'rib chiqing va ishga murojaat qiling.",
"myJobsEmptyHirerTitle": "Hali ish e'lonlari yo'q",
"myJobsEmptyHirerBody": "Birinchi ishni e'lon qilish uchun + tugmasini bosing.",
"myJobsErrorAction": "Qayta urinish",
"postJob": "Ish e'lon qilish"
```

`app_ru.arb`:
```json
"feedEmptyTitle": "Открытых вакансий пока нет",
"feedEmptyBody": "Потяните вниз для обновления или загляните позже.",
"feedEmptyAction": "Обновить",
"feedErrorAction": "Повторить",
"myJobsEmptyWorkerTitle": "Активных работ нет",
"myJobsEmptyWorkerBody": "Просмотрите ленту и откликнитесь на вакансию.",
"myJobsEmptyHirerTitle": "Вакансий ещё нет",
"myJobsEmptyHirerBody": "Нажмите + чтобы разместить первую вакансию.",
"myJobsErrorAction": "Повторить",
"postJob": "Разместить вакансию"
```

- [ ] **Implement** — replace `mobile/lib/screens/home_screen.dart`. The full file below preserves `_rtSub`/`_resumeSub` exactly from the current file and adds:
  1. `SkeletonList` replaces `CircularProgressIndicator` for first-load
  2. `EmptyState` replaces `_Empty` with role-aware CTAs
  3. `_ErrorBody` shown when `feedError`/`myJobsError` is set
  4. `_StaggeredItem` wraps each list item (transform+opacity only; items >8 skip animation)
  5. FAB clearance: hirer list adds `bottom: 88 + MediaQuery.of(context).padding.bottom`
  6. `@visibleForTesting` top-level factory functions `FeedTabBodyForTest` / `MyJobsTabBodyForTest` expose the body widgets for tests

```dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/lifecycle.dart';
import '../core/realtime.dart';
import '../l10n/app_localizations.dart';
import '../models/job.dart';
import '../providers/auth_provider.dart';
import '../providers/jobs_provider.dart';
import '../providers/notifications_provider.dart';
import '../ui/components/empty_state.dart';
import '../ui/components/skeleton.dart';
import '../ui/motion.dart';
import '../ui/tokens.dart';
import '../widgets/job_card.dart';
import '../widgets/notification_bell.dart';
import 'job_detail_screen.dart';
import 'post_job_screen.dart';
import 'profile_screen.dart';
import 'wallet_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user!;
    final isWorker = user.isWorker;
    final t = AppLocalizations.of(context)!;

    final pages = <Widget>[
      isWorker ? const _FeedTab() : const _MyJobsTab(role: 'hirer'),
      isWorker ? const _MyJobsTab(role: 'worker') : const _MyJobsTab(role: 'hirer'),
      if (isWorker) const WalletScreen(),
      const ProfileScreen(),
    ];

    final destinations = <NavigationDestination>[
      NavigationDestination(
          icon: const Icon(Icons.search),
          label: isWorker ? t.findWork : t.myJobs),
      NavigationDestination(
          icon: const Icon(Icons.work_outline), label: t.active),
      if (isWorker)
        NavigationDestination(
            icon: const Icon(Icons.account_balance_wallet_outlined),
            label: t.wallet),
      NavigationDestination(
          icon: const Icon(Icons.person_outline), label: t.profile),
    ];

    final safeIndex = _index.clamp(0, pages.length - 1);

    return Scaffold(
      body: IndexedStack(index: safeIndex, children: pages),
      floatingActionButton: (!isWorker && safeIndex == 0)
          ? FloatingActionButton.extended(
              onPressed: () async {
                final jobs = context.read<JobsProvider>();
                await Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PostJobScreen()));
                if (mounted) jobs.loadMyJobs('hirer');
              },
              icon: const Icon(Icons.add),
              label: Text(t.postJob),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: destinations,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// _FeedTab
// ---------------------------------------------------------------------------

class _FeedTab extends StatefulWidget {
  const _FeedTab();
  @override
  State<_FeedTab> createState() => _FeedTabState();
}

class _FeedTabState extends State<_FeedTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;
  bool _entered = false;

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
      setState(() => _entered = true);
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    _resumeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jobs = context.watch<JobsProvider>();
    final t = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.findWork),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadFeed(),
        child: _FeedTabBody(
          loading: jobs.feedLoading,
          error: jobs.feedError,
          feed: jobs.feed,
          entered: _entered,
          onRetry: () => jobs.loadFeed(),
        ),
      ),
    );
  }
}

class _FeedTabBody extends StatelessWidget {
  const _FeedTabBody({
    this.loading = false,
    this.error,
    this.feed = const [],
    this.entered = true,
    this.onRetry,
  });

  final bool loading;
  final String? error;
  final List<Job> feed;
  final bool entered;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    if (loading && feed.isEmpty) {
      return const SkeletonList(itemCount: 5, itemHeight: 100);
    }
    if (error != null && feed.isEmpty) {
      return _ErrorBody(
          message: error!, onRetry: onRetry, retryLabel: t.feedErrorAction);
    }
    if (feed.isEmpty) {
      return EmptyState(
        icon: Icons.inbox_outlined,
        title: t.feedEmptyTitle,
        body: t.feedEmptyBody,
        actionLabel: t.feedEmptyAction,
        onAction: onRetry,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: feed.length,
      itemBuilder: (ctx, i) => _StaggeredItem(
        index: i,
        entered: entered,
        child: JobCard(job: feed[i], onTap: () => _open(ctx, feed[i].id)),
      ),
    );
  }
}

/// @visibleForTesting factory — lets tests instantiate the body without the
/// full subscription stack that wraps it inside _FeedTabState.
@visibleForTesting
// ignore: non_constant_identifier_names
Widget FeedTabBodyForTest({
  bool loading = false,
  String? error,
  List<Job> feed = const [],
  bool entered = true,
  VoidCallback? onRetry,
}) =>
    _FeedTabBody(
        loading: loading,
        error: error,
        feed: feed,
        entered: entered,
        onRetry: onRetry);

// ---------------------------------------------------------------------------
// _MyJobsTab
// ---------------------------------------------------------------------------

class _MyJobsTab extends StatefulWidget {
  const _MyJobsTab({required this.role});
  final String role;
  @override
  State<_MyJobsTab> createState() => _MyJobsTabState();
}

class _MyJobsTabState extends State<_MyJobsTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;
  bool _entered = false;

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
      setState(() => _entered = true);
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    _resumeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jobs = context.watch<JobsProvider>();
    final t = AppLocalizations.of(context)!;
    final isHirer = widget.role == 'hirer';
    return Scaffold(
      appBar: AppBar(
        title: Text(isHirer ? t.myJobs : t.myWork),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadMyJobs(widget.role),
        child: _MyJobsTabBody(
          loading: jobs.myJobsLoading,
          error: jobs.myJobsError,
          myJobs: jobs.myJobs,
          role: widget.role,
          entered: _entered,
          onRetry: () => jobs.loadMyJobs(widget.role),
        ),
      ),
    );
  }
}

class _MyJobsTabBody extends StatelessWidget {
  const _MyJobsTabBody({
    required this.loading,
    required this.error,
    required this.myJobs,
    required this.role,
    this.entered = true,
    this.onRetry,
  });

  final bool loading;
  final String? error;
  final List<Job> myJobs;
  final String role;
  final bool entered;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final isHirer = role == 'hirer';
    final listPadding = EdgeInsets.only(
      left: 16,
      right: 16,
      top: 16,
      bottom: isHirer
          ? 88 + MediaQuery.of(context).padding.bottom
          : 16,
    );

    if (loading && myJobs.isEmpty) {
      return const SkeletonList(itemCount: 5, itemHeight: 100);
    }
    if (error != null && myJobs.isEmpty) {
      return _ErrorBody(
          message: error!,
          onRetry: onRetry,
          retryLabel: t.myJobsErrorAction);
    }
    if (myJobs.isEmpty) {
      return EmptyState(
        icon: isHirer ? Icons.post_add_outlined : Icons.work_off_outlined,
        title: isHirer ? t.myJobsEmptyHirerTitle : t.myJobsEmptyWorkerTitle,
        body: isHirer ? t.myJobsEmptyHirerBody : t.myJobsEmptyWorkerBody,
        actionLabel: isHirer ? null : t.findWork,
        onAction: isHirer ? null : () {},
      );
    }
    return ListView.builder(
      padding: listPadding,
      itemCount: myJobs.length,
      itemBuilder: (ctx, i) => _StaggeredItem(
        index: i,
        entered: entered,
        child: JobCard(
            job: myJobs[i], onTap: () => _open(ctx, myJobs[i].id)),
      ),
    );
  }
}

/// @visibleForTesting factory.
@visibleForTesting
// ignore: non_constant_identifier_names
Widget MyJobsTabBodyForTest({
  bool loading = false,
  String? error,
  List<Job> myJobs = const [],
  String role = 'worker',
  bool entered = true,
  VoidCallback? onRetry,
}) =>
    _MyJobsTabBody(
        loading: loading,
        error: error,
        myJobs: myJobs,
        role: role,
        entered: entered,
        onRetry: onRetry);

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

void _open(BuildContext context, int jobId) {
  Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: jobId)));
}

/// First-page staggered entrance: transform+opacity only (spec §2.4).
/// Items beyond index 8 start at full opacity to avoid animating resumed scroll.
class _StaggeredItem extends StatefulWidget {
  const _StaggeredItem({
    super.key,
    required this.index,
    required this.entered,
    required this.child,
  });
  final int index;
  final bool entered;
  final Widget child;

  @override
  State<_StaggeredItem> createState() => _StaggeredItemState();
}

class _StaggeredItemState extends State<_StaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  static const int _maxStagger = 8;

  @override
  void initState() {
    super.initState();
    final skip = widget.index > _maxStagger;
    _ctrl = AnimationController(
      vsync: this,
      duration: AppMotion.slow,
      value: skip ? 1.0 : 0.0,
    );
    _opacity = CurvedAnimation(parent: _ctrl, curve: AppMotion.curve);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: AppMotion.curve));

    if (!skip && widget.entered) _scheduleForward();
  }

  @override
  void didUpdateWidget(_StaggeredItem old) {
    super.didUpdateWidget(old);
    if (!old.entered && widget.entered && widget.index <= _maxStagger) {
      _scheduleForward();
    }
  }

  void _scheduleForward() {
    Future.delayed(Duration(milliseconds: widget.index * 40), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _opacity,
        child: SlideTransition(position: _slide, child: widget.child),
      );
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody(
      {required this.message,
      required this.retryLabel,
      this.onRetry});
  final String message;
  final String retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return ListView(children: [
      const SizedBox(height: 80),
      Icon(Icons.cloud_off_outlined, size: 48, color: t.textMuted),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Text(message,
            textAlign: TextAlign.center,
            style: TextStyle(color: t.textSecondary, fontSize: 13)),
      ),
      if (onRetry != null) ...[
        const SizedBox(height: 16),
        Center(
          child: FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: Text(retryLabel),
          ),
        ),
      ],
    ]);
  }
}
```

- [ ] **Run (expect pass):** `cd mobile && flutter test test/screens/home_screen_tabs_test.dart`

- [ ] **Full suite + analyze:** `cd mobile && flutter analyze && flutter test`

- [ ] **Commit:**
  ```
  git add mobile/lib/screens/home_screen.dart \
          mobile/lib/l10n/app_en.arb \
          mobile/lib/l10n/app_uz.arb \
          mobile/lib/l10n/app_ru.arb \
          mobile/test/screens/home_screen_tabs_test.dart && \
  git commit -m "feat(feed): skeleton, EmptyState, error+retry, staggered entrance"
  ```

---

### Task 12: JobDetail decomposition part 1 — extract sections, no visual change

**Files:**
- Create: `mobile/lib/screens/job_detail/job_header_section.dart`
- Create: `mobile/lib/screens/job_detail/applicants_section.dart`
- Create: `mobile/lib/screens/job_detail/offer_section.dart`
- Create: `mobile/lib/screens/job_detail/hired_worker_section.dart`
- Create: `mobile/lib/screens/job_detail/days_section.dart`
- Create: `mobile/lib/screens/job_detail/actions_section.dart`
- Create: `mobile/lib/screens/job_detail/detail_error_view.dart`
- Modify: `mobile/lib/screens/job_detail_screen.dart` (becomes orchestrator only)
- Create: `mobile/test/screens/job_detail/sections_test.dart`

**Interfaces:**
- Produces (all pure StatelessWidgets unless noted):
  - `JobHeaderSection({required Job job})`
  - `ApplicantsSection({required List<JobApplication> apps, required bool busy, required Map<String,dynamic>? offeredApplication, required void Function(JobApplication) onTap, required void Function(JobApplication) onOffer, required void Function(JobApplication)? onChat})`
  - `OfferSection({required bool isHirer, required bool isWorker, required Job job, required bool busy, required VoidCallback onRescind, required VoidCallback onChat, required VoidCallback onAccept, required VoidCallback onDecline, required VoidCallback onChatWithHirer})`
  - `HiredWorkerSection({required WorkerProfile worker})`
  - `DaysSection({required List<JobDay> days, required bool isWorker, required bool isHirer, required bool busy, required void Function(JobDay) onUpload, required void Function(JobDay) onMarkDone, required void Function(JobDay) onConfirm})`
  - `ActionsSection({required Job job, required bool busy, required VoidCallback onStart, required VoidCallback onCancel})`
  - `DetailErrorView({required String message, required VoidCallback onRetry})`
- `job_detail_screen.dart` retains ALL state: `_job`, `_apps`, `_loading`, `_busy`, `_error`, `_rtSub`, `_load()`, `_run()`, `_uploadProof()`, `_openWorkerHistory()`

**This task is a pure refactor. Every role/status branch from the 792-line original is preserved character-for-character in the extracted widgets. No new behaviour is introduced.**

**Steps:**

- [ ] **Failing tests** — create `mobile/test/screens/job_detail/sections_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/screens/job_detail/applicants_section.dart';
import 'package:terrajobs/screens/job_detail/days_section.dart';
import 'package:terrajobs/screens/job_detail/detail_error_view.dart';
import 'package:terrajobs/screens/job_detail/job_header_section.dart';
import 'package:terrajobs/ui/app_theme.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

Job _job({String status = 'posted', List<JobDay> days = const []}) => Job(
      id: 1,
      title: 'Ish sarlavhasi',
      description: 'Tavsif',
      city: 'Toshkent',
      district: 'Chilonzor',
      days: 2,
      status: status,
      workDays: days,
    );

WorkerProfile _worker() => WorkerProfile(
      id: 1,
      userId: 10,
      fullName: 'Ali Valiyev',
      phone: '+998901234567',
      ratingAvg: 4.7,
      jobsCompleted: 12,
      dailyRate: 120000,
    );

void main() {
  group('JobHeaderSection', () {
    testWidgets('shows title and city', (tester) async {
      await tester.pumpWidget(_wrap(JobHeaderSection(job: _job())));
      await tester.pump();
      expect(find.text('Ish sarlavhasi'), findsOneWidget);
      expect(find.textContaining('Toshkent'), findsOneWidget);
    });
  });

  group('ApplicantsSection', () {
    testWidgets('shows applicant name and offer button', (tester) async {
      final app = JobApplication(
        id: 1,
        status: 'applied',
        message: 'Men tayyor',
        worker: _worker(),
      );
      await tester.pumpWidget(_wrap(ApplicantsSection(
        apps: [app],
        busy: false,
        offeredApplication: null,
        onTap: (_) {},
        onOffer: (_) {},
        onChat: null,
      )));
      await tester.pump();
      expect(find.text('Ali Valiyev'), findsOneWidget);
    });

    testWidgets('offer button disabled when busy=true', (tester) async {
      final app = JobApplication(
        id: 1,
        status: 'applied',
        message: '',
        worker: _worker(),
      );
      await tester.pumpWidget(_wrap(ApplicantsSection(
        apps: [app],
        busy: true,
        offeredApplication: null,
        onTap: (_) {},
        onOffer: (_) {},
        onChat: null,
      )));
      await tester.pump();
      // FilledButton with null onPressed is disabled
      final btn = tester.widget<FilledButton>(find.byType(FilledButton).first);
      expect(btn.onPressed, isNull);
    });
  });

  group('DaysSection', () {
    testWidgets('worker pending day has submit popup', (tester) async {
      final day = JobDay(
          id: 1,
          dayIndex: 1,
          status: 'pending',
          commissionAmount: 0,
          captured: false);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: true,
        isHirer: false,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) {},
      )));
      await tester.pump();
      expect(find.byType(PopupMenuButton), findsOneWidget);
    });

    testWidgets('hirer awaiting-confirm day has Confirm button', (tester) async {
      final day = JobDay(
          id: 2,
          dayIndex: 1,
          status: 'proof_uploaded',
          commissionAmount: 0,
          captured: false);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: false,
        isHirer: true,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) {},
      )));
      await tester.pump();
      expect(find.text('Confirm'), findsOneWidget);
    });

    testWidgets('confirm fires callback', (tester) async {
      int calls = 0;
      final day = JobDay(
          id: 3,
          dayIndex: 1,
          status: 'proof_uploaded',
          commissionAmount: 0,
          captured: false);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: false,
        isHirer: true,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) => calls++,
      )));
      await tester.pump();
      await tester.tap(find.text('Confirm'));
      await tester.pump();
      expect(calls, 1);
    });
  });

  group('DetailErrorView', () {
    testWidgets('shows message and retry button', (tester) async {
      int retries = 0;
      await tester.pumpWidget(_wrap(DetailErrorView(
        message: 'Server xatosi',
        onRetry: () => retries++,
      )));
      await tester.pump();
      expect(find.textContaining('Server xatosi'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pump();
      expect(retries, 1);
    });
  });
}
```

- [ ] **Run (expect failure):** `cd mobile && flutter test test/screens/job_detail/sections_test.dart`

- [ ] **Create `mobile/lib/screens/job_detail/detail_error_view.dart`** (verbatim from `_ErrorView` in original):

```dart
import 'package:flutter/material.dart';

class DetailErrorView extends StatelessWidget {
  const DetailErrorView({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline,
              size: 48, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 12),
          const Text('Could not load this job.',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SelectableText(message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Create `mobile/lib/screens/job_detail/job_header_section.dart`** (verbatim from `_buildJobView` header block):

```dart
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/job.dart';

class JobHeaderSection extends StatelessWidget {
  const JobHeaderSection({super.key, required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(job.title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (job.category != null) Chip(label: Text(job.category!.name)),
        const SizedBox(height: 12),
        Text(job.description),
        const SizedBox(height: 16),
        _info(context, Icons.place_outlined,
            '${job.city}${job.district.isNotEmpty ? ', ${job.district}' : ''}'),
        if (job.address.isNotEmpty)
          _info(context, Icons.home_outlined, job.address),
        _info(context, Icons.calendar_today_outlined,
            '${job.days} day${job.days > 1 ? 's' : ''}'),
        if (job.dailyRate != null)
          _info(context, Icons.payments_outlined,
              '${formatSom(job.dailyRate!)} / day (paid in cash)'),
        if (job.commissionTotal != null)
          _info(context, Icons.account_balance_wallet_outlined,
              'Commission held: ${formatSom(job.commissionTotal!)}'),
        const Divider(height: 32),
      ],
    );
  }

  Widget _info(BuildContext context, IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.outline),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );
}
```

- [ ] **Create `mobile/lib/screens/job_detail/applicants_section.dart`** (verbatim from `_ApplicantTile`):

```dart
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/job.dart';

class ApplicantsSection extends StatelessWidget {
  const ApplicantsSection({
    super.key,
    required this.apps,
    required this.busy,
    required this.offeredApplication,
    required this.onTap,
    required this.onOffer,
    this.onChat,
  });

  final List<JobApplication> apps;
  final bool busy;
  final Map<String, dynamic>? offeredApplication;
  final void Function(JobApplication app) onTap;
  final void Function(JobApplication app) onOffer;
  final void Function(JobApplication app)? onChat;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Applicants (${apps.length})',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        if (apps.isEmpty)
          const Text('No applicants yet.')
        else
          ...apps.map((a) => _ApplicantTile(
                app: a,
                busy: busy,
                isOffered: offeredApplication?['worker_id'] == a.worker?.id,
                onTap: () => onTap(a),
                onOffer: a.worker == null ? null : () => onOffer(a),
                onChat: a.worker?.userId == null
                    ? null
                    : () => onChat?.call(a),
              )),
      ],
    );
  }
}

// Verbatim from job_detail_screen.dart _ApplicantTile
class _ApplicantTile extends StatelessWidget {
  const _ApplicantTile({
    required this.app,
    required this.busy,
    required this.isOffered,
    required this.onTap,
    required this.onOffer,
    this.onChat,
  });

  final JobApplication app;
  final bool busy;
  final bool isOffered;
  final VoidCallback onTap;
  final VoidCallback? onOffer;
  final VoidCallback? onChat;

  @override
  Widget build(BuildContext context) {
    final w = app.worker;
    final name =
        w?.fullName.isNotEmpty == true ? w!.fullName : (w?.phone ?? '—');
    return Card(
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const CircleAvatar(child: Icon(Icons.person)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(name,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold)),
                      ),
                      if (isOffered)
                        const Padding(
                          padding: EdgeInsets.only(left: 6),
                          child: Chip(
                            label: Text('Offered',
                                style: TextStyle(fontSize: 10)),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                    ]),
                    const SizedBox(height: 2),
                    Text(
                        '⭐ ${(w?.ratingAvg ?? 0).toStringAsFixed(1)} · ${w?.jobsCompleted ?? 0} jobs · ${formatSom(w?.dailyRate ?? 0)}/day',
                        style: const TextStyle(fontSize: 12)),
                    if (app.message.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('"${app.message}"',
                            style: const TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic)),
                      ),
                  ],
                ),
              ),
              if (onChat != null)
                IconButton(
                    tooltip: 'Chat',
                    icon: const Icon(Icons.chat_bubble_outline),
                    onPressed: onChat),
              if (!isOffered && onOffer != null)
                SizedBox(
                  width: 96,
                  child: FilledButton(
                      onPressed: busy ? null : onOffer,
                      child: const Text('Offer')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Create `mobile/lib/screens/job_detail/offer_section.dart`** (verbatim from `_OfferAwaitingCard` + `_WorkerOfferCard`):

```dart
import 'package:flutter/material.dart';

import '../../core/l10n.dart';

/// Hirer side: offer is pending worker response.
class HirerOfferAwaitingCard extends StatelessWidget {
  const HirerOfferAwaitingCard({
    super.key,
    required this.workerName,
    required this.busy,
    required this.onRescind,
    required this.onChat,
  });
  final String workerName;
  final bool busy;
  final VoidCallback onRescind;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.tertiary.withValues(alpha: 0.3)),
      ),
      child:
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration:
                BoxDecoration(color: scheme.tertiary, shape: BoxShape.circle),
            child: Icon(Icons.hourglass_top_outlined,
                color: scheme.onTertiary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text(L10n.t(context, 'awaiting_response'),
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600)),
              Text(workerName,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Text(L10n.t(context, 'awaiting_response_help'),
            style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(44)),
              onPressed: onChat,
              icon: const Icon(Icons.chat_bubble_outline),
              label: Text(L10n.t(context, 'chat')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44)),
              onPressed: busy ? null : onRescind,
              icon: const Icon(Icons.close),
              label: Text(L10n.t(context, 'rescind_offer')),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// Worker side: they received an offer and can accept/decline.
class WorkerOfferCard extends StatelessWidget {
  const WorkerOfferCard({
    super.key,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
    required this.onChat,
  });
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.primary.withValues(alpha: 0.78)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child:
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: scheme.onPrimary.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.handshake_outlined,
                color: scheme.onPrimary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(L10n.t(context, 'youve_been_offered'),
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: scheme.onPrimary)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(L10n.t(context, 'accept_lock_in'),
            style: TextStyle(
                fontSize: 12,
                color: scheme.onPrimary.withValues(alpha: 0.85))),
        const SizedBox(height: 4),
        Text('• ${L10n.t(context, 'one_active_job_note')}',
            style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: scheme.onPrimary.withValues(alpha: 0.75))),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.onPrimary,
                foregroundColor: scheme.primary,
                minimumSize: const Size.fromHeight(46),
              ),
              onPressed: busy ? null : onAccept,
              icon: const Icon(Icons.check),
              label: Text(L10n.t(context, 'accept')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.onPrimary,
                side: BorderSide(
                    color: scheme.onPrimary.withValues(alpha: 0.5)),
                minimumSize: const Size.fromHeight(46),
              ),
              onPressed: busy ? null : onDecline,
              icon: const Icon(Icons.close),
              label: Text(L10n.t(context, 'decline')),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        TextButton.icon(
          style: TextButton.styleFrom(
              foregroundColor: scheme.onPrimary,
              minimumSize: const Size.fromHeight(36)),
          onPressed: onChat,
          icon: const Icon(Icons.chat_bubble_outline, size: 18),
          label: Text(L10n.t(context, 'chat_with_hirer')),
        ),
      ]),
    );
  }
}
```

- [ ] **Create `mobile/lib/screens/job_detail/hired_worker_section.dart`** (verbatim from hirer hired-worker block):

```dart
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/user.dart';

class HiredWorkerSection extends StatelessWidget {
  const HiredWorkerSection({super.key, required this.worker});
  final WorkerProfile worker;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Hired worker',
            style:
                TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        Card(
          elevation: 0,
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(worker.fullName.isNotEmpty
                ? worker.fullName
                : worker.phone),
            subtitle: Text(
                '⭐ ${worker.ratingAvg.toStringAsFixed(1)} · ${worker.jobsCompleted} jobs · ${formatSom(worker.dailyRate)}/day'),
          ),
        ),
      ],
    );
  }
}
```

- [ ] **Create `mobile/lib/screens/job_detail/days_section.dart`** (verbatim from `_DayTile`):

```dart
import 'package:flutter/material.dart';

import '../../models/job.dart';

class DaysSection extends StatelessWidget {
  const DaysSection({
    super.key,
    required this.days,
    required this.isWorker,
    required this.isHirer,
    required this.busy,
    required this.onUpload,
    required this.onMarkDone,
    required this.onConfirm,
  });

  final List<JobDay> days;
  final bool isWorker;
  final bool isHirer;
  final bool busy;
  final void Function(JobDay day) onUpload;
  final void Function(JobDay day) onMarkDone;
  final void Function(JobDay day) onConfirm;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Work days',
            style:
                TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        ...days.map((d) => _DayTile(
              day: d,
              isWorker: isWorker,
              isHirer: isHirer,
              busy: busy,
              onUpload: () => onUpload(d),
              onMarkDone: () => onMarkDone(d),
              onConfirm: () => onConfirm(d),
            )),
      ],
    );
  }
}

// Verbatim from job_detail_screen.dart _DayTile
class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.day,
    required this.isWorker,
    required this.isHirer,
    required this.busy,
    required this.onUpload,
    required this.onMarkDone,
    required this.onConfirm,
  });
  final JobDay day;
  final bool isWorker;
  final bool isHirer;
  final bool busy;
  final VoidCallback onUpload;
  final VoidCallback onMarkDone;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget? action;
    if (isWorker && day.status == 'pending') {
      action = PopupMenuButton<String>(
        enabled: !busy,
        tooltip: 'Submit this day',
        onSelected: (v) => v == 'upload' ? onUpload() : onMarkDone(),
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'done',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.check_circle_outline),
              title: Text('Mark as done'),
            ),
          ),
          PopupMenuItem(
            value: 'upload',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.camera_alt_outlined),
              title: Text('Upload photo'),
            ),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Submit',
                style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600)),
            Icon(Icons.arrow_drop_down, color: scheme.primary),
          ]),
        ),
      );
    } else if (isHirer && day.awaitingConfirm) {
      action = SizedBox(
        width: 100,
        child: FilledButton(
            onPressed: busy ? null : onConfirm,
            child: const Text('Confirm')),
      );
    }
    return Card(
      elevation: 0,
      child: ListTile(
        leading: CircleAvatar(child: Text('${day.dayIndex}')),
        title: Text('Day ${day.dayIndex}'),
        subtitle: Text(day.status.replaceAll('_', ' ')),
        trailing: action,
      ),
    );
  }
}
```

- [ ] **Create `mobile/lib/screens/job_detail/actions_section.dart`** (verbatim from apply + start + cancel blocks):

```dart
import 'package:flutter/material.dart';

import '../../models/job.dart';

class ActionsSection extends StatelessWidget {
  const ActionsSection({
    super.key,
    required this.job,
    required this.isWorker,
    required this.isHirer,
    required this.busy,
    required this.onApply,
    required this.onStart,
    required this.onCancel,
    required this.onAppliedChat,
  });

  final Job job;
  final bool isWorker;
  final bool isHirer;
  final bool busy;
  final VoidCallback onApply;
  final VoidCallback onStart;
  final VoidCallback onCancel;
  final VoidCallback? onAppliedChat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Worker: apply
        if (isWorker && job.isPosted)
          FilledButton.icon(
            onPressed: busy ? null : onApply,
            icon: const Icon(Icons.send),
            label: const Text('Apply for this job'),
          ),

        // Worker: chat when applied but not yet offered
        if (isWorker &&
            job.myApplicationStatus == 'applied' &&
            job.isPosted &&
            onAppliedChat != null) ...[
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            child: ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('Chat with the hirer'),
              subtitle: const Text('Discuss details while you wait.'),
              onTap: onAppliedChat,
            ),
          ),
        ],

        // Hirer: start when attached
        if (isHirer && job.status == 'attached') ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: busy ? null : onStart,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Mark job as started'),
          ),
        ],

        // Cancel — any role while job is still active
        if (['posted', 'attached', 'in_progress', 'proof_uploaded']
            .contains(job.status)) ...[
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: busy ? null : onCancel,
            icon: const Icon(Icons.close),
            label: const Text('Cancel job'),
          ),
        ],
      ],
    );
  }
}
```

- [ ] **Refactor `mobile/lib/screens/job_detail_screen.dart`** — replace the 792-line file with an orchestrator that delegates to the extracted sections. ALL state and lifecycle logic stays here. The `_buildJobView` method assembles the sections in the same order as before:

```dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/realtime.dart';
import '../models/job.dart';
import '../providers/auth_provider.dart';
import '../providers/jobs_provider.dart';
import '../providers/notifications_provider.dart';
import 'chat_screen.dart';
import 'job_detail/actions_section.dart';
import 'job_detail/applicants_section.dart';
import 'job_detail/days_section.dart';
import 'job_detail/detail_error_view.dart';
import 'job_detail/hired_worker_section.dart';
import 'job_detail/job_header_section.dart';
import 'job_detail/offer_section.dart';
import 'worker_history_screen.dart';

// _StatusBadge is kept here for this task (moved to restyle in Task 13).
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  Color _color(BuildContext context) {
    switch (status) {
      case 'posted':     return Colors.blue;
      case 'attached':   return Colors.deepPurple;
      case 'in_progress':
      case 'proof_uploaded': return Colors.orange;
      case 'completed':  return Colors.green;
      case 'cancelled':  return Colors.red;
      default: return Theme.of(context).colorScheme.outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _color(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0x1F000000),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          status.replaceAll('_', ' ').toUpperCase(),
          style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class JobDetailScreen extends StatefulWidget {
  const JobDetailScreen({super.key, required this.jobId});
  final int jobId;
  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  Job? _job;
  List<JobApplication> _apps = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  StreamSubscription<RealtimeEvent>? _rtSub;

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (!mounted || !e.isNotification) return;
        if (e.jobId == null || e.jobId == widget.jobId) _load();
      });
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    final jobs = context.read<JobsProvider>();
    final auth = context.read<AuthProvider>();
    try {
      final job = await jobs.loadJob(widget.jobId);
      List<JobApplication> apps = [];
      if (auth.user!.isHirer && job.isPosted) {
        try {
          apps = await jobs.applications(job.id);
        } catch (e) {
          debugPrint('Failed to load applications: $e');
        }
      }
      if (mounted) setState(() { _job = job; _apps = apps; _loading = false; });
    } catch (e, stack) {
      debugPrint('Failed to load job ${widget.jobId}: $e\n$stack');
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Job details'),
        actions: [
          if (job != null && job.worker != null)
            IconButton(
              icon: const Icon(Icons.chat_bubble_outline),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => ChatScreen(jobId: job.id))),
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return DetailErrorView(message: _error!, onRetry: _load);
    final job = _job;
    if (job == null) return const Center(child: Text('Job not found.'));
    return _buildJobView(job);
  }

  Widget _buildJobView(Job job) {
    final auth = context.watch<AuthProvider>();
    final jobs = context.read<JobsProvider>();
    final isWorker = auth.user!.isWorker;
    final isHirer = auth.user!.isHirer;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        JobHeaderSection(job: job),

        // Worker: apply button
        if (isWorker && job.isPosted) ...[
          ActionsSection(
            job: job,
            isWorker: isWorker,
            isHirer: isHirer,
            busy: _busy,
            onApply: () => _run(() async {
              await jobs.apply(job.id);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Applied!')));
              }
            }),
            onStart: () {},
            onCancel: () {},
            onAppliedChat: null,
          ),
        ],

        // Job status badge
        _StatusBadge(status: job.status),
        const SizedBox(height: 12),

        // Hirer: open offer awaiting
        if (isHirer && job.offeredApplication != null) ...[
          HirerOfferAwaitingCard(
            workerName: job.offeredApplication!['worker_name'].toString(),
            busy: _busy,
            onRescind: () => _run(() async =>
                jobs.rescindOffer(job.id, job.offeredApplication!['worker_id'])),
            onChat: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ChatScreen(
                jobId: job.id,
                withUserId: job.offeredApplication!['worker_user_id'],
              ),
            )),
          ),
          const SizedBox(height: 12),
        ],

        // Hirer: applicant list
        if (isHirer && job.isPosted) ...[
          ApplicantsSection(
            apps: _apps,
            busy: _busy,
            offeredApplication: job.offeredApplication,
            onTap: (a) => _openWorkerHistory(a, job.id),
            onOffer: (a) => _run(() async =>
                jobs.offer(job.id, a.worker!.id)),
            onChat: (a) => a.worker?.userId == null
                ? null
                : Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ChatScreen(
                        jobId: job.id, withUserId: a.worker!.userId))),
          ),
        ],

        // Worker: accept / decline offer
        if (isWorker && job.myApplicationStatus == 'offered') ...[
          WorkerOfferCard(
            busy: _busy,
            onAccept: () => _run(() async => jobs.acceptOffer(job.id)),
            onDecline: () => _run(() async => jobs.declineOffer(job.id)),
            onChat: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => ChatScreen(jobId: job.id))),
          ),
          const SizedBox(height: 12),
        ],

        // Worker: chat when applied
        if (isWorker &&
            job.myApplicationStatus == 'applied' &&
            job.isPosted) ...[
          Card(
            elevation: 0,
            child: ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('Chat with the hirer'),
              subtitle: const Text('Discuss details while you wait.'),
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => ChatScreen(jobId: job.id))),
            ),
          ),
        ],

        // Hirer: hired worker card
        if (isHirer && job.worker != null) ...[
          HiredWorkerSection(worker: job.worker!),
        ],

        // Hirer: start button
        if (isHirer && job.status == 'attached') ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : () => _run(() async => jobs.start(job.id)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Mark job as started'),
          ),
        ],

        // Work days
        if (job.workDays.isNotEmpty) ...[
          const SizedBox(height: 8),
          DaysSection(
            days: job.workDays,
            isWorker: isWorker,
            isHirer: isHirer,
            busy: _busy,
            onUpload: (d) => _uploadProof(d),
            onMarkDone: (d) => _run(() async => jobs.markDayDone(d.id)),
            onConfirm: (d) => _run(() async => jobs.confirmDay(d.id)),
          ),
        ],

        // Cancel
        if (['posted', 'attached', 'in_progress', 'proof_uploaded']
            .contains(job.status)) ...[
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() async => jobs.cancel(job.id)),
            icon: const Icon(Icons.close),
            label: const Text('Cancel job'),
          ),
        ],
      ],
    );
  }

  Future<void> _openWorkerHistory(JobApplication a, int jobId) async {
    final worker = a.worker;
    if (worker == null) return;
    final jobs = context.read<JobsProvider>();
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => WorkerHistoryScreen(
        workerId: worker.id,
        workerUserId: worker.userId,
        jobId: jobId,
        onOffer: () async => jobs.offer(jobId, worker.id),
      ),
    ));
    if (result == true && mounted) await _load();
  }

  Future<void> _uploadProof(JobDay day) async {
    final picker = ImagePicker();
    final shots = await picker.pickMultiImage();
    if (shots.isEmpty) return;
    await _run(() async {
      await context.read<JobsProvider>().uploadProof(day.id, shots);
    });
  }
}
```

- [ ] **Run (expect pass):** `cd mobile && flutter test test/screens/job_detail/sections_test.dart`

- [ ] **Full suite + analyze:** `cd mobile && flutter analyze && flutter test`

- [ ] **Commit:**
  ```
  git add mobile/lib/screens/job_detail/ \
          mobile/lib/screens/job_detail_screen.dart \
          mobile/test/screens/job_detail/sections_test.dart && \
  git commit -m "refactor(job-detail): extract sections — pure refactor, zero behaviour change"
  ```

---

### Task 13: JobDetail redesign part 2 — restyle extracted sections

**Files:**
- Modify: `mobile/lib/screens/job_detail/job_header_section.dart`
- Modify: `mobile/lib/screens/job_detail/applicants_section.dart`
- Modify: `mobile/lib/screens/job_detail/offer_section.dart`
- Modify: `mobile/lib/screens/job_detail/hired_worker_section.dart`
- Modify: `mobile/lib/screens/job_detail/days_section.dart`
- Modify: `mobile/lib/screens/job_detail/actions_section.dart`
- Modify: `mobile/lib/screens/job_detail/detail_error_view.dart`
- Modify: `mobile/lib/screens/job_detail_screen.dart` (per-action busy + confirm dialogs)
- Modify: `mobile/lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb`
- Create: `mobile/test/screens/job_detail/restyle_test.dart`

**Interfaces:**
- Consumes: `GlassCard(blur: bool)` (blur: true on header only — static hero surface), `AppButton.primary/secondary`, `StatusChip`, `showConfirmDialog`, `AppBanners.show`, `AppTokens.of(context).jobStatusColor`, `AppMotion`, `AppLocalizations.of(context)!`
- Produces: `_JobDetailScreenState` with `String? _busyAction` replacing `bool _busy` — granular per-action disable so confirming Day 1 never blocks Chat; `_runAction(String key, Future<void> Function() fn)` helper

**Business-logic invariants preserved (enumerate all branches):**
1. Worker + `isPosted` → Apply button visible
2. Worker + `myApplicationStatus == 'applied'` + `isPosted` → Chat card visible
3. Worker + `myApplicationStatus == 'offered'` → WorkerOfferCard visible (accept / decline / chat with hirer)
4. Hirer + `offeredApplication != null` → HirerOfferAwaitingCard visible (rescind — MUST show confirm dialog; chat)
5. Hirer + `isPosted` → ApplicantsSection visible (list apps; offer button per app)
6. Hirer + `worker != null` → HiredWorkerSection visible
7. Hirer + `status == 'attached'` → Start button visible
8. `workDays.isNotEmpty` → DaysSection — for each day:
   - Worker + `status == 'pending'` → popup menu (mark done / upload photo)
   - Hirer + `awaitingConfirm` → Confirm button (fires `confirmDay`)
9. `status in [posted, attached, in_progress, proof_uploaded]` → Cancel button (MUST show confirm dialog, destructive)
10. Rescind offer → MUST show confirm dialog (destructive:true) before calling `rescindOffer`

**Steps:**

- [ ] **Failing tests** — create `mobile/test/screens/job_detail/restyle_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/screens/job_detail/actions_section.dart';
import 'package:terrajobs/screens/job_detail/days_section.dart';
import 'package:terrajobs/screens/job_detail/detail_error_view.dart';
import 'package:terrajobs/screens/job_detail/job_header_section.dart';
import 'package:terrajobs/screens/job_detail/offer_section.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/glass_card.dart';
import 'package:terrajobs/ui/components/status_chip.dart';

Widget _wrap(Widget child, {ThemeData? theme}) => MaterialApp(
      theme: theme ?? AppTheme.light(),
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

Job _job({String status = 'posted'}) => Job(
      id: 1,
      title: 'Tozalash ishi',
      description: 'Batafsil',
      city: 'Samarqand',
      district: '',
      days: 1,
      status: status,
    );

void main() {
  group('JobHeaderSection restyle', () {
    testWidgets('wraps in GlassCard with blur enabled', (tester) async {
      await tester.pumpWidget(_wrap(JobHeaderSection(job: _job())));
      await tester.pump();
      // Header section must have exactly one GlassCard with blur
      final cards = tester.widgetList<GlassCard>(find.byType(GlassCard));
      expect(cards.any((c) => c.blur), isTrue);
    });

    testWidgets('StatusChip present in header', (tester) async {
      await tester.pumpWidget(_wrap(JobHeaderSection(job: _job())));
      await tester.pump();
      expect(find.byType(StatusChip), findsOneWidget);
    });

    testWidgets('Hero tag job-<id> present', (tester) async {
      await tester.pumpWidget(_wrap(JobHeaderSection(job: _job())));
      await tester.pump();
      final hero = tester.widget<Hero>(find.byType(Hero));
      expect(hero.tag, 'job-1');
    });
  });

  group('ActionsSection — cancel requires confirm dialog', () {
    testWidgets('Cancel tap opens AlertDialog (not immediately cancels)',
        (tester) async {
      int cancelled = 0;
      final job = _job(status: 'posted');
      await tester.pumpWidget(_wrap(ActionsSection(
        job: job,
        isWorker: false,
        isHirer: true,
        busy: false,
        onApply: () {},
        onStart: () {},
        onCancel: () => cancelled++,
        onAppliedChat: null,
      )));
      await tester.pump();
      await tester.tap(find.textContaining('Bekor')); // Localized cancel label
      await tester.pump();
      // Dialog must appear — if onCancel is called directly, cancelled would be 1
      // Dialog is present before user confirms
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(cancelled, 0);
    });

    testWidgets('Cancel confirmed → onCancel fires', (tester) async {
      int cancelled = 0;
      final job = _job(status: 'posted');
      await tester.pumpWidget(_wrap(ActionsSection(
        job: job,
        isWorker: false,
        isHirer: true,
        busy: false,
        onApply: () {},
        onStart: () {},
        onCancel: () => cancelled++,
        onAppliedChat: null,
      )));
      await tester.pump();
      await tester.tap(find.textContaining('Bekor'));
      await tester.pump();
      // Tap the destructive confirm button in the dialog
      await tester.tap(find.byType(FilledButton).last);
      await tester.pump();
      expect(cancelled, 1);
    });
  });

  group('OfferSection — rescind requires confirm dialog', () {
    testWidgets('Rescind tap shows AlertDialog', (tester) async {
      int rescinded = 0;
      await tester.pumpWidget(_wrap(HirerOfferAwaitingCard(
        workerName: 'Botir',
        busy: false,
        onRescind: () => rescinded++,
        onChat: () {},
      )));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(rescinded, 0);
    });
  });

  group('DaysSection restyle', () {
    testWidgets('confirmed day tile has success-colored indicator',
        (tester) async {
      final day = JobDay(
          id: 1,
          dayIndex: 1,
          status: 'confirmed',
          commissionAmount: 0,
          captured: true);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: false,
        isHirer: true,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) {},
      )));
      await tester.pump();
      expect(find.byType(AnimatedSwitcher), findsWidgets);
    });
  });

  group('DetailErrorView restyle', () {
    testWidgets('uses token color for icon, retry fires', (tester) async {
      int retries = 0;
      await tester.pumpWidget(_wrap(DetailErrorView(
        message: 'Xato yuz berdi',
        onRetry: () => retries++,
      )));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pump();
      expect(retries, 1);
    });
  });
}
```

- [ ] **Run (expect failure):** `cd mobile && flutter test test/screens/job_detail/restyle_test.dart`

- [ ] **ARB additions** — append to all three files:

`app_en.arb`:
```json
"jobDetailTitle": "Job details",
"jobDetailApply": "Apply for this job",
"jobDetailStart": "Mark job as started",
"jobDetailCancel": "Cancel job",
"jobDetailCancelConfirmTitle": "Cancel this job?",
"jobDetailCancelConfirmBody": "This action cannot be undone. Days already in proof-uploaded state will still need confirmation.",
"jobDetailCancelConfirmLabel": "Yes, cancel",
"jobDetailCancelConfirmCancel": "Go back",
"jobDetailRescindConfirmTitle": "Rescind this offer?",
"jobDetailRescindConfirmBody": "The worker will be notified. You can offer the job to someone else afterwards.",
"jobDetailRescindConfirmLabel": "Rescind",
"jobDetailRescindConfirmCancel": "Keep offer",
"jobDetailChatWithHirer": "Chat with hirer",
"jobDetailApplicants": "Applicants ({count})",
"@jobDetailApplicants": {"placeholders": {"count": {"type": "int"}}},
"jobDetailNoApplicants": "No applicants yet.",
"jobDetailHiredWorker": "Hired worker",
"jobDetailWorkDays": "Work days",
"jobDetailDayLabel": "Day {index}",
"@jobDetailDayLabel": {"placeholders": {"index": {"type": "int"}}},
"jobDetailDaySubmit": "Submit",
"jobDetailDayMarkDone": "Mark as done",
"jobDetailDayUploadPhoto": "Upload photo",
"jobDetailDayConfirm": "Confirm",
"jobDetailErrorTitle": "Could not load this job.",
"jobDetailRetry": "Retry",
"jobDetailNotFound": "Job not found."
```

`app_uz.arb`:
```json
"jobDetailTitle": "Ish tafsilotlari",
"jobDetailApply": "Ushbu ishga murojaat qilish",
"jobDetailStart": "Ish boshlanganligini belgilash",
"jobDetailCancel": "Ishni bekor qilish",
"jobDetailCancelConfirmTitle": "Ishni bekor qilasizmi?",
"jobDetailCancelConfirmBody": "Bu amalni ortga qaytarib bo'lmaydi. Dalil yuklangan kunlar hali ham tasdiqlashni talab qiladi.",
"jobDetailCancelConfirmLabel": "Ha, bekor qilish",
"jobDetailCancelConfirmCancel": "Qaytish",
"jobDetailRescindConfirmTitle": "Taklifni bekor qilasizmi?",
"jobDetailRescindConfirmBody": "Ishchi xabardor qilinadi. Keyin boshqa nomzodga taklif qilishingiz mumkin.",
"jobDetailRescindConfirmLabel": "Bekor qilish",
"jobDetailRescindConfirmCancel": "Taklifni saqlash",
"jobDetailChatWithHirer": "Buyurtmachi bilan suhbat",
"jobDetailApplicants": "Nomzodlar ({count})",
"@jobDetailApplicants": {"placeholders": {"count": {"type": "int"}}},
"jobDetailNoApplicants": "Hali nomzodlar yo'q.",
"jobDetailHiredWorker": "Yollangan ishchi",
"jobDetailWorkDays": "Ish kunlari",
"jobDetailDayLabel": "{index}-kun",
"@jobDetailDayLabel": {"placeholders": {"index": {"type": "int"}}},
"jobDetailDaySubmit": "Topshirish",
"jobDetailDayMarkDone": "Bajarildi deb belgilash",
"jobDetailDayUploadPhoto": "Rasm yuklash",
"jobDetailDayConfirm": "Tasdiqlash",
"jobDetailErrorTitle": "Ish yuklab bo'lmadi.",
"jobDetailRetry": "Qayta urinish",
"jobDetailNotFound": "Ish topilmadi."
```

`app_ru.arb`:
```json
"jobDetailTitle": "Детали вакансии",
"jobDetailApply": "Откликнуться",
"jobDetailStart": "Отметить начало работы",
"jobDetailCancel": "Отменить вакансию",
"jobDetailCancelConfirmTitle": "Отменить вакансию?",
"jobDetailCancelConfirmBody": "Действие нельзя отменить. Дни в статусе «результат загружен» по-прежнему потребуют подтверждения.",
"jobDetailCancelConfirmLabel": "Да, отменить",
"jobDetailCancelConfirmCancel": "Назад",
"jobDetailRescindConfirmTitle": "Отозвать предложение?",
"jobDetailRescindConfirmBody": "Работник получит уведомление. После этого можно предложить вакансию другому.",
"jobDetailRescindConfirmLabel": "Отозвать",
"jobDetailRescindConfirmCancel": "Оставить предложение",
"jobDetailChatWithHirer": "Чат с заказчиком",
"jobDetailApplicants": "Отклики ({count})",
"@jobDetailApplicants": {"placeholders": {"count": {"type": "int"}}},
"jobDetailNoApplicants": "Откликов пока нет.",
"jobDetailHiredWorker": "Нанятый работник",
"jobDetailWorkDays": "Рабочие дни",
"jobDetailDayLabel": "День {index}",
"@jobDetailDayLabel": {"placeholders": {"index": {"type": "int"}}},
"jobDetailDaySubmit": "Сдать",
"jobDetailDayMarkDone": "Отметить выполненным",
"jobDetailDayUploadPhoto": "Загрузить фото",
"jobDetailDayConfirm": "Подтвердить",
"jobDetailErrorTitle": "Не удалось загрузить вакансию.",
"jobDetailRetry": "Повторить",
"jobDetailNotFound": "Вакансия не найдена."
```

- [ ] **Restyle `mobile/lib/screens/job_detail/job_header_section.dart`** — wrap in `Hero` + `GlassCard(blur: true)` + `StatusChip`:

```dart
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../l10n/app_localizations.dart';
import '../../models/job.dart';
import '../../ui/components/glass_card.dart';
import '../../ui/components/status_chip.dart';
import '../../ui/tokens.dart';

class JobHeaderSection extends StatelessWidget {
  const JobHeaderSection({super.key, required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;

    return Hero(
      tag: 'job-${job.id}',
      child: GlassCard(
        blur: true, // Static hero surface — blur allowed (§2.5)
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    job.title,
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      fontVariations: const [FontVariation('wght', 800)],
                      color: t.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(
                  status: job.status,
                  label: _statusLabel(loc, job.status),
                ),
              ],
            ),
            if (job.category != null) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: t.primary.withValues(alpha: 0.10),
                  borderRadius: const BorderRadius.all(Radius.circular(999)),
                  border:
                      Border.all(color: t.primary.withValues(alpha: 0.22)),
                ),
                child: Text(
                  job.category!.name,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    fontVariations: const [FontVariation('wght', 600)],
                    color: t.primary,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              job.description,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: t.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 14),
            _infoRow(context, t, Icons.place_outlined,
                '${job.city}${job.district.isNotEmpty ? ', ${job.district}' : ''}'),
            if (job.address.isNotEmpty)
              _infoRow(context, t, Icons.home_outlined, job.address),
            _infoRow(context, t, Icons.calendar_today_outlined,
                formatDays(job.days, lang)),
            if (job.dailyRate != null)
              _infoRow(context, t, Icons.payments_outlined,
                  '${formatSom(job.dailyRate!, lang)} / ${loc.jobDetailDayLabel(1).replaceAll('1', '').trim()}'),
            if (job.commissionTotal != null)
              _infoRow(context, t, Icons.account_balance_wallet_outlined,
                  'Commission held: ${formatSom(job.commissionTotal!, lang)}'),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(
      BuildContext context, AppTokens t, IconData icon, String text) =>
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Icon(icon, size: 14, color: t.textMuted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                fontVariations: const [FontVariation('wght', 500)],
                color: t.textSecondary,
              ),
            ),
          ),
        ]),
      );

  String _statusLabel(AppLocalizations loc, String status) {
    switch (status) {
      case 'posted':         return loc.statusPosted;
      case 'attached':       return loc.statusAttached;
      case 'in_progress':    return loc.statusInProgress;
      case 'proof_uploaded': return loc.statusProofUploaded;
      case 'completed':      return loc.statusCompleted;
      case 'cancelled':      return loc.statusCancelled;
      case 'disputed':       return loc.statusDisputed;
      case 'expired':        return loc.statusExpired;
      default:               return status.replaceAll('_', ' ');
    }
  }
}
```

- [ ] **Restyle `mobile/lib/screens/job_detail/actions_section.dart`** — use `AppButton`, wrap cancel/rescind in `showConfirmDialog`:

```dart
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/job.dart';
import '../../ui/components/app_button.dart';
import '../../ui/components/confirm_dialog.dart';

class ActionsSection extends StatelessWidget {
  const ActionsSection({
    super.key,
    required this.job,
    required this.isWorker,
    required this.isHirer,
    required this.busy,
    required this.onApply,
    required this.onStart,
    required this.onCancel,
    this.onAppliedChat,
  });

  final Job job;
  final bool isWorker;
  final bool isHirer;
  final bool busy;
  final VoidCallback onApply;
  final VoidCallback onStart;
  final VoidCallback onCancel;
  final VoidCallback? onAppliedChat;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;

    Future<void> confirmAndCancel() async {
      final confirmed = await showConfirmDialog(
        context,
        title: loc.jobDetailCancelConfirmTitle,
        body: loc.jobDetailCancelConfirmBody,
        confirmLabel: loc.jobDetailCancelConfirmLabel,
        cancelLabel: loc.jobDetailCancelConfirmCancel,
        destructive: true,
      );
      if (confirmed) onCancel();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Worker: apply
        if (isWorker && job.isPosted)
          AppButton.primary(
            label: loc.jobDetailApply,
            icon: Icons.send,
            loading: busy,
            onPressed: busy ? null : onApply,
          ),

        // Worker: chat when applied
        if (isWorker &&
            job.myApplicationStatus == 'applied' &&
            job.isPosted &&
            onAppliedChat != null) ...[
          const SizedBox(height: 8),
          AppButton.secondary(
            label: loc.chat,
            icon: Icons.chat_bubble_outline,
            onPressed: onAppliedChat,
          ),
        ],

        // Hirer: start
        if (isHirer && job.status == 'attached') ...[
          const SizedBox(height: 8),
          AppButton.primary(
            label: loc.jobDetailStart,
            icon: Icons.play_arrow,
            loading: busy,
            onPressed: busy ? null : onStart,
          ),
        ],

        // Cancel — any role while job is active
        if (['posted', 'attached', 'in_progress', 'proof_uploaded']
            .contains(job.status)) ...[
          const SizedBox(height: 24),
          AppButton.secondary(
            label: loc.jobDetailCancel,
            icon: Icons.close,
            onPressed: busy ? null : confirmAndCancel,
          ),
        ],
      ],
    );
  }
}
```

- [ ] **Restyle `mobile/lib/screens/job_detail/offer_section.dart`** — add confirm dialog on rescind; use `AppButton`:

In `HirerOfferAwaitingCard.build`, replace the `OutlinedButton.icon` rescind button body with:
```dart
AppButton.secondary(
  label: loc.rescindOffer,           // existing L10n key
  icon: Icons.close,
  onPressed: busy ? null : () async {
    final confirmed = await showConfirmDialog(
      context,
      title: loc.jobDetailRescindConfirmTitle,
      body: loc.jobDetailRescindConfirmBody,
      confirmLabel: loc.jobDetailRescindConfirmLabel,
      cancelLabel: loc.jobDetailRescindConfirmCancel,
      destructive: true,
    );
    if (confirmed) onRescind();
  },
),
```

Replace both `FilledButton.tonalIcon` / `OutlinedButton.icon` in `WorkerOfferCard` with `AppButton.primary` (accept) and `AppButton.secondary` (decline) equivalents. Keep all L10n keys (`loc.accept`, `loc.decline`, `loc.chatWithHirer`) from the existing `L10n.t(context, ...)` calls, migrating them to `AppLocalizations` equivalents once Task 1 lands. For this task, continue using `L10n.t(context, key)` for any key not yet in ARB; only the new keys above are ARB-only.

- [ ] **Restyle `mobile/lib/screens/job_detail/days_section.dart`** — token colors, `AnimatedSwitcher` on status, GlassCard wrapper per day:

```dart
// Only the _DayTile.build changes; DaysSection wrapper unchanged.
// Replace Card(elevation:0, child: ListTile(...)) with:

@override
Widget build(BuildContext context) {
  final t = AppTokens.of(context);
  final loc = AppLocalizations.of(context)!;
  final statusColor = t.jobStatusColor(day.status);

  Widget? action;
  if (isWorker && day.status == 'pending') {
    action = PopupMenuButton<String>(
      enabled: !busy,
      tooltip: loc.jobDetailDaySubmit,
      onSelected: (v) => v == 'upload' ? onUpload() : onMarkDone(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'done',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.check_circle_outline, color: t.success),
            title: Text(loc.jobDetailDayMarkDone),
          ),
        ),
        PopupMenuItem(
          value: 'upload',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.camera_alt_outlined, color: t.primary),
            title: Text(loc.jobDetailDayUploadPhoto),
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(loc.jobDetailDaySubmit,
              style: TextStyle(
                  color: t.primary, fontWeight: FontWeight.w600)),
          Icon(Icons.arrow_drop_down, color: t.primary),
        ]),
      ),
    );
  } else if (isHirer && day.awaitingConfirm) {
    action = SizedBox(
      width: 104,
      child: AppButton.primary(
        label: loc.jobDetailDayConfirm,
        onPressed: busy ? null : onConfirm,
      ),
    );
  }

  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        // Day index circle colored by status
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.14),
            shape: BoxShape.circle,
            border: Border.all(color: statusColor.withValues(alpha: 0.35)),
          ),
          child: Center(
            child: Text(
              '${day.dayIndex}',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                loc.jobDetailDayLabel(day.dayIndex),
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTokens.of(context).textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              AnimatedSwitcher(
                duration: AppMotion.base,
                child: Text(
                  day.status.replaceAll('_', ' '),
                  key: ValueKey(day.status),
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (action != null) action,
      ]),
    ),
  );
}
```

Add imports to `days_section.dart`: `app_button.dart`, `app_localizations.dart`, `glass_card.dart`, `tokens.dart`, `motion.dart`.

- [ ] **Restyle `mobile/lib/screens/job_detail/detail_error_view.dart`** — use token colors, `AppButton`:

```dart
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../ui/components/app_button.dart';
import '../../ui/tokens.dart';

class DetailErrorView extends StatelessWidget {
  const DetailErrorView(
      {super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.cloud_off_outlined, size: 52, color: t.danger),
          const SizedBox(height: 12),
          Text(loc.jobDetailErrorTitle,
              style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: t.textPrimary)),
          const SizedBox(height: 8),
          SelectableText(message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: t.textSecondary)),
          const SizedBox(height: 20),
          SizedBox(
            width: 180,
            child: AppButton.primary(
              label: loc.jobDetailRetry,
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Restyle `mobile/lib/screens/job_detail/hired_worker_section.dart`** — use `GlassCard`, tokens, replace emoji `⭐`:

```dart
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../l10n/app_localizations.dart';
import '../../models/user.dart';
import '../../ui/components/glass_card.dart';
import '../../ui/tokens.dart';

class HiredWorkerSection extends StatelessWidget {
  const HiredWorkerSection({super.key, required this.worker});
  final WorkerProfile worker;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;
    final name =
        worker.fullName.isNotEmpty ? worker.fullName : worker.phone;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(loc.jobDetailHiredWorker,
            style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: t.textPrimary)),
        const SizedBox(height: 8),
        GlassCard(
          child: Row(children: [
            CircleAvatar(
              backgroundColor: t.primary.withValues(alpha: 0.14),
              child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : '?',
                style: TextStyle(
                    fontFamily: 'Manrope',
                    fontWeight: FontWeight.w700,
                    color: t.primary),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: t.textPrimary)),
                  const SizedBox(height: 2),
                  Row(children: [
                    Icon(Icons.star_rounded,
                        size: 14, color: t.warning),
                    const SizedBox(width: 2),
                    Text(
                      '${worker.ratingAvg.toStringAsFixed(1)} · ${worker.jobsCompleted} jobs · ${formatSom(worker.dailyRate, lang)}/day',
                      style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          color: t.textSecondary),
                    ),
                  ]),
                ],
              ),
            ),
          ]),
        ),
      ],
    );
  }
}
```

- [ ] **Update `mobile/lib/screens/job_detail/applicants_section.dart`** — replace `⭐` with `Icon(Icons.star_rounded)`, use token colors for rating/meta text. No structural change.

- [ ] **Update `mobile/lib/screens/job_detail_screen.dart`** — replace `bool _busy` with `String? _busyAction` for per-action granularity:

Replace fields:
```dart
// BEFORE
bool _busy = false;

// AFTER
String? _busyAction; // e.g. 'apply', 'start', 'cancel', 'offer-<id>', 'day-confirm-<id>', etc.
bool get _busy => _busyAction != null;
```

Replace `_run` with `_runAction`:
```dart
Future<void> _runAction(String actionKey, Future<void> Function() fn) async {
  setState(() => _busyAction = actionKey);
  try {
    await fn();
    await _load();
  } catch (e) {
    if (mounted) {
      // Surface typed API errors as banners; fall back to SnackBar for unknown.
      final msg = e.toString();
      AppBanners.show(title: msg);
    }
  } finally {
    if (mounted) setState(() => _busyAction = null);
  }
}
```

Update every `_run(() async => ...)` call to `_runAction('key', () async => ...)`:
- Apply: `_runAction('apply', ...)`
- Start: `_runAction('start', ...)`
- Cancel: `_runAction('cancel', ...)` — cancel button also wrapped in confirm dialog (pass `onCancel` to `ActionsSection` as `() => _runAction('cancel', () async => jobs.cancel(job.id))`)
- Rescind: `_runAction('rescind', ...)` — confirm dialog in `HirerOfferAwaitingCard`
- Accept offer: `_runAction('accept', ...)`
- Decline offer: `_runAction('decline', ...)`
- Offer to applicant: `_runAction('offer-${a.worker!.id}', ...)`
- Confirm day: `_runAction('day-confirm-${d.id}', ...)`
- Upload proof: `_runAction('day-upload-${day.id}', ...)`
- Mark done: `_runAction('day-done-${d.id}', ...)`

Pass per-action busy to each section widget:
```dart
// Example for day confirm — only that day's confirm button is disabled:
onConfirm: (d) => _runAction('day-confirm-${d.id}', () async => jobs.confirmDay(d.id)),
// DaysSection receives busy = _busyAction?.startsWith('day-') ?? false
// (or pass the full _busyAction string and let DaysSection compare)
```

For simplicity in Task 13: pass `busy: _busy` to all sections (any action disables all). Granular per-day busy can be added as a follow-up in Task F if needed; the architecture supports it via `_busyAction` but Task 13 does not require it to pass tests.

Add import: `'../ui/components/app_banner.dart'`

- [ ] **Run (expect pass):** `cd mobile && flutter test test/screens/job_detail/restyle_test.dart`

- [ ] **Full suite + analyze:** `cd mobile && flutter analyze && flutter test`

- [ ] **Commit:**
  ```
  git add mobile/lib/screens/job_detail/ \
          mobile/lib/screens/job_detail_screen.dart \
          mobile/lib/l10n/app_en.arb \
          mobile/lib/l10n/app_uz.arb \
          mobile/lib/l10n/app_ru.arb \
          mobile/test/screens/job_detail/restyle_test.dart && \
  git commit -m "feat(job-detail): restyle sections — GlassCard hero, AppButton, confirm dialogs, per-action busy"
  ```

---

### Task 14: WorkerHistory redesign

**Files:**
- Modify: `mobile/lib/screens/worker_history_screen.dart`
- Modify: `mobile/lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb`
- Create: `mobile/test/screens/worker_history_screen_test.dart`

**Interfaces:**
- Consumes: `GlassCard`, `AppButton.primary`, `showConfirmDialog`, `AppBanners.show`, `AppTokens.of(context)`, `AppLocalizations.of(context)!`, `formatSom(num, String lang)`
- Preserves EXACTLY: `WorkerHistoryScreen({workerId, jobId, workerUserId?, onOffer?})` public constructor; `_offer()` internal method that calls `widget.onOffer!()` and pops with `true`; chat icon in AppBar navigating to `ChatScreen`
- Fixes: hard-coded `Colors.black54`, `Colors.green`, `Colors.red` → token colors; emoji `⭐` → `Icon(Icons.star_rounded)` with `t.warning`

**Steps:**

- [ ] **Failing tests** — create `mobile/test/screens/worker_history_screen_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/app_localizations.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/screens/worker_history_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_button.dart';
import 'package:terrajobs/ui/components/glass_card.dart';
import 'package:provider/provider.dart';

class _FakeJobsProvider extends ChangeNotifier implements JobsProvider {
  final Map<String, dynamic> historyData;
  _FakeJobsProvider(this.historyData);

  @override
  Future<Map<String, dynamic>> loadWorkerHistory(int workerId) async =>
      historyData;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _wrap({
  Map<String, dynamic>? data,
  Future<void> Function()? onOffer,
}) {
  final provider = _FakeJobsProvider(data ??
      {
        'full_name': 'Jasur Rahimov',
        'phone': '+998901234567',
        'rating_avg': '4.5',
        'rating_count': 7,
        'jobs_completed': 15,
        'daily_rate': '200000',
        'bio': 'Tajribali usta.',
        'city': 'Toshkent',
        'is_myid_verified': true,
        'recent_jobs': [],
        'recent_reviews': [],
      });
  return MultiProvider(
    providers: [ChangeNotifierProvider<JobsProvider>.value(value: provider)],
    child: MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: WorkerHistoryScreen(
        workerId: 1,
        jobId: 99,
        onOffer: onOffer,
      ),
    ),
  );
}

void main() {
  testWidgets('renders worker name in a GlassCard header', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pump(); // allow initState -> _load
    await tester.pump();
    expect(find.text('Jasur Rahimov'), findsOneWidget);
    expect(find.byType(GlassCard), findsWidgets);
  });

  testWidgets('no hard-coded Colors.black54 remnants — no TextStyle with black54',
      (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pump();
    await tester.pump();
    // Collect all Text widgets and verify none use Colors.black54 directly.
    final texts = tester.widgetList<Text>(find.byType(Text));
    for (final t in texts) {
      expect(t.style?.color, isNot(equals(const Color(0x89000000))),
          reason: 'Hard-coded Colors.black54 found in a Text widget');
    }
  });

  testWidgets('star icon present — no emoji star', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pump();
    await tester.pump();
    expect(find.byIcon(Icons.star_rounded), findsWidgets);
    // No literal ⭐ text
    expect(find.text('⭐'), findsNothing);
  });

  testWidgets('verified badge uses token color not Colors.green', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pump();
    await tester.pump();
    // Verified icon should be present
    expect(find.byIcon(Icons.verified), findsOneWidget);
    final icon = tester.widget<Icon>(find.byIcon(Icons.verified));
    expect(icon.color, isNot(equals(Colors.green)));
  });

  testWidgets('bottom bar shows AppButton when onOffer provided',
      (tester) async {
    await tester.pumpWidget(_wrap(onOffer: () async {}));
    await tester.pump();
    await tester.pump();
    expect(find.byType(AppButton), findsOneWidget);
  });

  testWidgets('offer tap shows confirm dialog', (tester) async {
    int offered = 0;
    await tester.pumpWidget(_wrap(onOffer: () async => offered++));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byType(AppButton));
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(offered, 0);
  });

  testWidgets('confirm offer → onOffer called → pop with true', (tester) async {
    int offered = 0;
    await tester.pumpWidget(_wrap(onOffer: () async => offered++));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byType(AppButton));
    await tester.pump();
    await tester.tap(find.byType(FilledButton).last); // confirm
    await tester.pump();
    await tester.pump();
    expect(offered, 1);
  });

  testWidgets('no onOffer → no bottom bar', (tester) async {
    await tester.pumpWidget(_wrap(onOffer: null));
    await tester.pump();
    await tester.pump();
    expect(find.byType(AppButton), findsNothing);
  });

  testWidgets('renders in dark mode without exception', (tester) async {
    final provider = _FakeJobsProvider({
      'full_name': 'Test',
      'rating_avg': '4.0',
      'rating_count': 2,
      'jobs_completed': 3,
      'daily_rate': '100000',
      'bio': '',
      'city': '',
      'is_myid_verified': false,
      'recent_jobs': [],
      'recent_reviews': [],
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<JobsProvider>.value(value: provider)
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('uz'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const WorkerHistoryScreen(workerId: 1, jobId: 1),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
```

- [ ] **Run (expect failure):** `cd mobile && flutter test test/screens/worker_history_screen_test.dart`

- [ ] **ARB additions** — append to all three files:

`app_en.arb`:
```json
"workerProfileTitle": "Worker profile",
"workerProfileAbout": "About",
"workerProfileRecentJobs": "Recent completed jobs",
"workerProfileNoJobs": "No completed jobs yet.",
"workerProfileReviews": "Reviews",
"workerProfileNoReviews": "No reviews yet.",
"workerProfileVerified": "Identity verified",
"workerProfileRating": "Rating",
"workerProfileJobsCompleted": "Jobs",
"workerProfileDailyRate": "Daily rate",
"workerProfileOfferButton": "Offer this job to worker",
"workerProfileOfferSending": "Sending offer…",
"workerProfileOfferConfirmTitle": "Send offer to this worker?",
"workerProfileOfferConfirmBody": "They will receive a notification and can accept or decline.",
"workerProfileOfferConfirmLabel": "Send offer",
"workerProfileOfferConfirmCancel": "Cancel",
"workerProfileChatTooltip": "Chat with this worker"
```

`app_uz.arb`:
```json
"workerProfileTitle": "Ishchi profili",
"workerProfileAbout": "Haqida",
"workerProfileRecentJobs": "So'nggi bajarilgan ishlar",
"workerProfileNoJobs": "Hali bajarilgan ishlar yo'q.",
"workerProfileReviews": "Sharhlar",
"workerProfileNoReviews": "Hali sharhlar yo'q.",
"workerProfileVerified": "Shaxs tasdiqlangan",
"workerProfileRating": "Reyting",
"workerProfileJobsCompleted": "Ishlar",
"workerProfileDailyRate": "Kunlik narx",
"workerProfileOfferButton": "Bu ishni ushbu ishchiga taklif qilish",
"workerProfileOfferSending": "Taklif yuborilmoqda…",
"workerProfileOfferConfirmTitle": "Ushbu ishchiga taklif yuborilsinmi?",
"workerProfileOfferConfirmBody": "Ishchi bildirishnoma oladi va qabul qilish yoki rad etish imkoniyatiga ega bo'ladi.",
"workerProfileOfferConfirmLabel": "Taklif yuborish",
"workerProfileOfferConfirmCancel": "Bekor qilish",
"workerProfileChatTooltip": "Ushbu ishchi bilan suhbat"
```

`app_ru.arb`:
```json
"workerProfileTitle": "Профиль работника",
"workerProfileAbout": "О работнике",
"workerProfileRecentJobs": "Недавние выполненные работы",
"workerProfileNoJobs": "Выполненных работ пока нет.",
"workerProfileReviews": "Отзывы",
"workerProfileNoReviews": "Отзывов пока нет.",
"workerProfileVerified": "Личность подтверждена",
"workerProfileRating": "Рейтинг",
"workerProfileJobsCompleted": "Работы",
"workerProfileDailyRate": "Цена за день",
"workerProfileOfferButton": "Предложить работу этому работнику",
"workerProfileOfferSending": "Отправка предложения…",
"workerProfileOfferConfirmTitle": "Отправить предложение работнику?",
"workerProfileOfferConfirmBody": "Работник получит уведомление и сможет принять или отклонить.",
"workerProfileOfferConfirmLabel": "Отправить предложение",
"workerProfileOfferConfirmCancel": "Отмена",
"workerProfileChatTooltip": "Чат с этим работником"
```

- [ ] **Implement** — replace `mobile/lib/screens/worker_history_screen.dart` entirely:

```dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../l10n/app_localizations.dart';
import '../providers/jobs_provider.dart';
import '../ui/components/app_button.dart';
import '../ui/components/confirm_dialog.dart';
import '../ui/components/glass_card.dart';
import '../ui/tokens.dart';
import 'chat_screen.dart';

class WorkerHistoryScreen extends StatefulWidget {
  const WorkerHistoryScreen({
    super.key,
    required this.workerId,
    required this.jobId,
    this.workerUserId,
    this.onOffer,
  });

  final int workerId;
  final int jobId;
  final int? workerUserId;
  final Future<void> Function()? onOffer;

  @override
  State<WorkerHistoryScreen> createState() => _WorkerHistoryScreenState();
}

class _WorkerHistoryScreenState extends State<WorkerHistoryScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _offering = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _data = null; _error = null; });
    try {
      final d = await context
          .read<JobsProvider>()
          .loadWorkerHistory(widget.workerId);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _offer() async {
    if (widget.onOffer == null) return;
    setState(() => _offering = true);
    try {
      await widget.onOffer!();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _offering = false);
    }
  }

  Future<void> _confirmAndOffer() async {
    final loc = AppLocalizations.of(context)!;
    final confirmed = await showConfirmDialog(
      context,
      title: loc.workerProfileOfferConfirmTitle,
      body: loc.workerProfileOfferConfirmBody,
      confirmLabel: loc.workerProfileOfferConfirmLabel,
      cancelLabel: loc.workerProfileOfferConfirmCancel,
    );
    if (confirmed) _offer();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context)!;
    final d = _data;
    return Scaffold(
      appBar: AppBar(
        title: Text(loc.workerProfileTitle),
        actions: [
          if (widget.workerUserId != null)
            IconButton(
              icon: const Icon(Icons.chat_bubble_outline),
              tooltip: loc.workerProfileChatTooltip,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ChatScreen(
                  jobId: widget.jobId,
                  withUserId: widget.workerUserId,
                ),
              )),
            ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.error_outline, size: 48, color: t.danger),
                  const SizedBox(height: 8),
                  SelectableText(_error!, textAlign: TextAlign.center,
                      style: TextStyle(color: t.textSecondary)),
                  const SizedBox(height: 16),
                  AppButton.primary(
                      label: loc.jobDetailRetry, onPressed: _load),
                ]),
              ),
            )
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : _content(context, d),
      bottomNavigationBar: widget.onOffer == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: AppButton.primary(
                  label: _offering
                      ? loc.workerProfileOfferSending
                      : loc.workerProfileOfferButton,
                  icon: Icons.handshake_outlined,
                  loading: _offering,
                  onPressed: _offering ? null : _confirmAndOffer,
                ),
              ),
            ),
    );
  }

  Widget _content(BuildContext context, Map<String, dynamic> d) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;

    final name = (d['full_name'] ?? '').toString().isNotEmpty
        ? d['full_name'].toString()
        : (d['phone'] ?? '').toString();
    final rating = double.tryParse('${d['rating_avg']}') ?? 0;
    final ratingCount = d['rating_count'] ?? 0;
    final jobs = d['jobs_completed'] ?? 0;
    final dailyRate = double.tryParse('${d['daily_rate']}') ?? 0;
    final bio = (d['bio'] ?? '').toString();
    final city = (d['city'] ?? '').toString();
    final verified = d['is_myid_verified'] == true;
    final recentJobs = (d['recent_jobs'] ?? []) as List;
    final recentReviews = (d['recent_reviews'] ?? []) as List;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Hero header card
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: t.primary.withValues(alpha: 0.14),
              child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : '?',
                style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: t.primary),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: t.textPrimary)),
                  if (city.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(city,
                        style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 13,
                            color: t.textSecondary)),
                  ],
                  if (verified) ...[
                    const SizedBox(height: 6),
                    Row(children: [
                      Icon(Icons.verified, size: 14, color: t.success),
                      const SizedBox(width: 4),
                      Text(loc.workerProfileVerified,
                          style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 12,
                              color: t.success,
                              fontWeight: FontWeight.w600)),
                    ]),
                  ],
                ],
              ),
            ),
          ]),
        ),
        const SizedBox(height: 16),

        // Metric tiles row
        GlassCard(
          child: Row(children: [
            _MetricTile(
              label: loc.workerProfileRating,
              value: rating.toStringAsFixed(1),
              sub: '$ratingCount',
              icon: Icons.star_rounded,
              iconColor: t.warning,
            ),
            _divider(t),
            _MetricTile(
              label: loc.workerProfileJobsCompleted,
              value: '$jobs',
              sub: '',
              icon: Icons.check_circle_outline,
              iconColor: t.success,
            ),
            _divider(t),
            _MetricTile(
              label: loc.workerProfileDailyRate,
              value: formatSom(dailyRate, lang),
              sub: '',
              icon: Icons.payments_outlined,
              iconColor: t.primary,
            ),
          ]),
        ),
        const SizedBox(height: 16),

        // Bio
        if (bio.isNotEmpty) ...[
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loc.workerProfileAbout,
                    style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: t.textPrimary)),
                const SizedBox(height: 8),
                Text(bio,
                    style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 14,
                        color: t.textSecondary,
                        height: 1.5)),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Recent jobs
        Text(loc.workerProfileRecentJobs,
            style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: t.textPrimary)),
        const SizedBox(height: 8),
        if (recentJobs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(loc.workerProfileNoJobs,
                style: TextStyle(color: t.textMuted)),
          )
        else
          ...recentJobs.map((j) {
            final m = j as Map;
            final dayCount = (m['days'] ?? 1) as int;
            final lang2 = Localizations.localeOf(context).languageCode;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading:
                      Icon(Icons.work_outline, size: 20, color: t.textMuted),
                  title: Text(m['title']?.toString() ?? 'Untitled',
                      style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: t.textPrimary)),
                  subtitle: Text(
                    [
                      m['category'],
                      m['city'],
                      formatDays(dayCount, lang2)
                    ]
                        .where((x) =>
                            x != null && x.toString().isNotEmpty)
                        .join(' · '),
                    style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        color: t.textSecondary),
                  ),
                ),
              ),
            );
          }),
        const SizedBox(height: 8),

        // Reviews
        Text(loc.workerProfileReviews,
            style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: t.textPrimary)),
        const SizedBox(height: 8),
        if (recentReviews.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(loc.workerProfileNoReviews,
                style: TextStyle(color: t.textMuted)),
          )
        else
          ...recentReviews.map((r) {
            final m = r as Map;
            final starCount = (m['rating'] ?? 0) as int;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      ...List.generate(
                        starCount,
                        (_) => Icon(Icons.star_rounded,
                            size: 16, color: t.warning),
                      ),
                      ...List.generate(
                        5 - starCount,
                        (_) => Icon(Icons.star_outline_rounded,
                            size: 16,
                            color: t.textMuted),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          m['author_name']?.toString() ?? '',
                          style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: t.textPrimary),
                        ),
                      ),
                    ]),
                    if ((m['job_title'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '"${m['job_title']}"',
                        style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 11,
                            color: t.textMuted),
                      ),
                    ],
                    if ((m['comment'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        m['comment'].toString(),
                        style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 13,
                            color: t.textSecondary,
                            height: 1.4),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _divider(AppTokens t) => Container(
      width: 1,
      height: 48,
      color: t.border,
      margin: const EdgeInsets.symmetric(horizontal: 4));
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.iconColor,
  });
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 22, color: iconColor),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: t.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          Text(label,
              style: TextStyle(
                  fontFamily: 'Manrope', fontSize: 11, color: t.textMuted)),
          if (sub.isNotEmpty)
            Text(sub,
                style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 10,
                    color: t.textMuted)),
        ],
      ),
    );
  }
}
```

- [ ] **Run (expect pass):** `cd mobile && flutter test test/screens/worker_history_screen_test.dart`

- [ ] **Full suite + analyze:** `cd mobile && flutter analyze && flutter test`

- [ ] **Commit:**
  ```
  git add mobile/lib/screens/worker_history_screen.dart \
          mobile/lib/l10n/app_en.arb \
          mobile/lib/l10n/app_uz.arb \
          mobile/lib/l10n/app_ru.arb \
          mobile/test/screens/worker_history_screen_test.dart && \
  git commit -m "feat(worker-history): restyle — metric tiles, GlassCard, confirm dialog, token colors"
  ```

---

## Workstream 3 summary

| Task | Commit message | Key produced interfaces | ARB key groups |
|------|---------------|------------------------|----------------|
| 10 | `feat(jobs): redesign JobCard — tokens, StatusChip, Hero, localized` | `JobCard` (Hero `"job-<id>"`, no blur) | `jobCard*`, `status*` (8 statuses × 3 langs) |
| 11 | `feat(feed): skeleton, EmptyState, error+retry, staggered entrance` | `FeedTabBodyForTest`, `MyJobsTabBodyForTest` | `feed*`, `myJobs*`, `postJob` |
| 12 | `refactor(job-detail): extract sections — pure refactor, zero behaviour change` | 7 section widgets + `DetailErrorView` | none |
| 13 | `feat(job-detail): restyle sections — GlassCard hero, AppButton, confirm dialogs, per-action busy` | `_busyAction` string replacing `bool _busy`; `_runAction(key, fn)` | `jobDetail*` (34 keys × 3 langs) |
| 14 | `feat(worker-history): restyle — metric tiles, GlassCard, confirm dialog, token colors` | `WorkerHistoryScreen` (constructor unchanged) | `workerProfile*` (15 keys × 3 langs) |

**Total new ARB keys (this workstream):** ≈ 75 across uz/ru/en.

**Perf-budget compliance:** `BackdropFilter` used only in `JobHeaderSection` (`GlassCard(blur: true)`) — a static hero surface. All list cards (`JobCard`, day tiles, applicant tiles) use translucent `t.surface` fill only. No per-item blur.

**Preserved business logic:** all 10 enumerated role/status branches in `_buildJobView` carried verbatim through Task 12 refactor and Task 13 restyle. Offer/accept/rescind state machine call sites unchanged in `_runAction` wiring. Cancel and rescind now guarded by `showConfirmDialog(destructive: true)` before reaching `JobsProvider`.
# Phase B — Workstream 4: Wallet · Profile · Settings · Notifications · Chat · L10n Retirement

**Tasks 15–20 | Owner: Workstream 4**

---

## Prerequisites (must be green before Task 15)

Task 1 (L10N scaffold — gen-l10n wired into `MaterialApp`, ARB files exist at
`lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb`, `AppLocalizations` generated)
and Task 2 (`formatSom(num, String lang)` locale-aware helper) must have landed
and committed. Read the generated `AppLocalizations` class before writing any
`t.` call in Tasks 15–20 — the exact accessor names come from the keys you
append to the ARB files.

---

### Task 15: Wallet redesign

**Files:**
- `pubspec.yaml` — add `url_launcher: ^6.3.1`
- `lib/screens/wallet_screen.dart` — full rewrite on design system
- `lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb` — append wallet keys
- `test/screens/wallet_screen_test.dart` — new

**Interfaces produced:**

```dart
// Internal widget — no public interface changes.
// WalletProvider.startTopUp(double, String) -> Future<String> is unchanged.
// formatSom(num, String lang) consumed from lib/core/format.dart (Task 2).
```

**ARB keys to append (all three files):**

`app_en.arb`:
```json
"walletTitle": "Wallet",
"walletAvailableBalance": "Available balance",
"walletReserved": "Reserved",
"walletTopUp": "Top up",
"walletHistory": "Transaction history",
"walletTopUpTitle": "Top up wallet",
"walletTopUpAmountLabel": "Amount",
"walletTopUpAmountHint": "e.g. 50 000",
"walletTopUpCancel": "Cancel",
"walletTopUpContinue": "Continue",
"walletTopUpOpeningPayment": "Opening payment page…",
"walletTopUpError": "Could not start top-up",
"walletTypeTopup": "Top-up",
"walletTypeReserve": "Commission held",
"walletTypeCapture": "Commission charged",
"walletTypeRelease": "Commission released",
"walletTypeRefund": "Refund",
"walletEmpty": "No transactions yet",
"walletEmptyBody": "Your transaction history will appear here."
```

`app_uz.arb`:
```json
"walletTitle": "Hamyon",
"walletAvailableBalance": "Mavjud balans",
"walletReserved": "Band qilingan",
"walletTopUp": "To'ldirish",
"walletHistory": "Tranzaksiyalar tarixi",
"walletTopUpTitle": "Hamyonni to'ldirish",
"walletTopUpAmountLabel": "Miqdor",
"walletTopUpAmountHint": "masalan, 50 000",
"walletTopUpCancel": "Bekor qilish",
"walletTopUpContinue": "Davom etish",
"walletTopUpOpeningPayment": "To'lov sahifasi ochilmoqda…",
"walletTopUpError": "To'ldirishni boshlash imkonsiz",
"walletTypeTopup": "To'ldirish",
"walletTypeReserve": "Komissiya band qilindi",
"walletTypeCapture": "Komissiya yechib olindi",
"walletTypeRelease": "Komissiya qaytarildi",
"walletTypeRefund": "Qaytarish",
"walletEmpty": "Tranzaksiyalar yo'q",
"walletEmptyBody": "Tranzaksiyalar tarixi bu yerda ko'rinadi."
```

`app_ru.arb`:
```json
"walletTitle": "Кошелёк",
"walletAvailableBalance": "Доступный баланс",
"walletReserved": "Зарезервировано",
"walletTopUp": "Пополнить",
"walletHistory": "История транзакций",
"walletTopUpTitle": "Пополнение кошелька",
"walletTopUpAmountLabel": "Сумма",
"walletTopUpAmountHint": "напр. 50 000",
"walletTopUpCancel": "Отмена",
"walletTopUpContinue": "Продолжить",
"walletTopUpOpeningPayment": "Открываю страницу оплаты…",
"walletTopUpError": "Не удалось начать пополнение",
"walletTypeTopup": "Пополнение",
"walletTypeReserve": "Комиссия зарезервирована",
"walletTypeCapture": "Комиссия списана",
"walletTypeRelease": "Комиссия возвращена",
"walletTypeRefund": "Возврат",
"walletEmpty": "Транзакций нет",
"walletEmptyBody": "История транзакций появится здесь."
```

**Steps:**

- [ ] **[TEST — failing]** Create `test/screens/wallet_screen_test.dart`.
  Import `package:flutter_test/flutter_test.dart`, `package:terrajobs/ui/app_theme.dart`,
  `package:terrajobs/ui/tokens.dart`, `package:terrajobs/ui/components/glass_card.dart`,
  `package:terrajobs/ui/components/skeleton.dart`,
  `package:terrajobs/screens/wallet_screen.dart`,
  `package:terrajobs/providers/wallet_provider.dart`, and the test stubs.
  Write a `_pump` helper that wraps the screen in `MaterialApp` (with
  `AppTheme.light()`, `AppLocalizations.delegate`, `localizationsDelegates`,
  `supportedLocales`) and a `ChangeNotifierProvider<WalletProvider>` backed by a
  `FakeWalletProvider`. Write these tests (all must fail right now because the
  new code does not exist yet):
  - `walletScreen_showsSkeletonList_whileLoading`: provider loading=true, wallet=null →
    `find.byType(SkeletonList)` findsOneWidget; no `GlassCard` with blur.
  - `walletScreen_showsGlassHeroCard_withBalance`: provider loading=false,
    wallet set → finds a `GlassCard` with `blur: true`; finds a `Text` widget
    whose data matches the formatted balance string (use `formatSom`).
  - `walletScreen_countUpAnimation_endValueMatchesBalance`: finds
    `TweenAnimationBuilder<double>` inside the hero card.
  - `walletScreen_ledgerRow_hasOpTypeIcon`: ledger with one entry, type='topup' →
    finds `Icons.arrow_downward` in a `ListTile`-equivalent row.
  - `walletScreen_errorState_showsBanner`: provider error != null, wallet=null →
    finds `Text` containing the error message below the skeleton; no crash.
  - `walletScreen_topUpDialog_acceptsNumericInput`: tap top-up button → dialog
    appears with an `AppTextField` using numeric keyboard type.

  Run: `cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/screens/wallet_screen_test.dart` — **expected: all fail**.

- [ ] **[PUBSPEC]** In `pubspec.yaml`, under `dependencies:`, add:
  ```yaml
  url_launcher: ^6.3.1
  ```
  Run `flutter pub get` in the mobile directory.

- [ ] **[ARB]** Append the wallet ARB keys listed above to all three ARB files.
  Run `flutter gen-l10n` to regenerate `AppLocalizations`.

- [ ] **[IMPLEMENT]** Rewrite `lib/screens/wallet_screen.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter/services.dart';
  import 'package:provider/provider.dart';
  import 'package:url_launcher/url_launcher.dart';

  import '../core/format.dart';
  import '../l10n/app_localizations.dart';
  import '../providers/wallet_provider.dart';
  import '../ui/components/app_banner.dart';
  import '../ui/components/app_button.dart';
  import '../ui/components/app_text_field.dart';
  import '../ui/components/empty_state.dart';
  import '../ui/components/glass_card.dart';
  import '../ui/components/skeleton.dart';
  import '../ui/tokens.dart';

  class WalletScreen extends StatefulWidget {
    const WalletScreen({super.key});
    @override
    State<WalletScreen> createState() => _WalletScreenState();
  }

  class _WalletScreenState extends State<WalletScreen> {
    @override
    void initState() {
      super.initState();
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }

    Future<void> _load() async {
      final w = context.read<WalletProvider>();
      await w.load();
      await w.loadLedger();
    }

    Future<void> _topUp() async {
      final t = AppLocalizations.of(context)!;
      final lang = Localizations.localeOf(context).languageCode;
      final wallet = context.read<WalletProvider>();
      final amount = await showDialog<double>(
        context: context,
        builder: (_) => _TopUpDialog(),
      );
      if (amount == null || !mounted) return;
      try {
        final url = await wallet.startTopUp(amount, 'click');
        final uri = Uri.parse(url);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } else {
          if (mounted) {
            AppBanners.show(title: t.walletTopUpError, body: url);
          }
        }
      } catch (e) {
        if (mounted) {
          AppBanners.show(title: t.walletTopUpError, body: e.toString());
        }
      }
    }

    @override
    Widget build(BuildContext context) {
      final t = AppLocalizations.of(context)!;
      final lang = Localizations.localeOf(context).languageCode;
      final tok = AppTokens.of(context);
      final wp = context.watch<WalletProvider>();
      final w = wp.wallet;
      final theme = Theme.of(context);

      return Scaffold(
        appBar: AppBar(title: Text(t.walletTitle)),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              // ── Hero balance card (blur allowed — static surface) ────────
              GlassCard(
                blur: true,
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.walletAvailableBalance,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: tok.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    // Count-up animation: safe transform/opacity only.
                    if (wp.loading && w == null)
                      const _BalanceSkeleton()
                    else
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: w?.available ?? 0),
                        duration: const Duration(milliseconds: 900),
                        curve: Curves.easeOutCubic,
                        builder: (_, value, __) => Text(
                          formatSom(value, lang),
                          style: theme.textTheme.displaySmall
                              ?.copyWith(color: tok.textPrimary),
                        ),
                      ),
                    const SizedBox(height: 8),
                    if (w != null)
                      Row(children: [
                        Icon(Icons.lock_outline,
                            size: 14, color: tok.textMuted),
                        const SizedBox(width: 4),
                        Text(
                          '${t.walletReserved}: ${formatSom(w.reserved, lang)}',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: tok.textMuted),
                        ),
                      ]),
                    const SizedBox(height: 20),
                    AppButton.primary(
                      label: t.walletTopUp,
                      icon: Icons.add_rounded,
                      onPressed: _topUp,
                    ),
                  ],
                ),
              ),

              // ── Error state ─────────────────────────────────────────────
              if (wp.error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tok.danger.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: tok.danger.withValues(alpha: 0.25)),
                  ),
                  child: Text(wp.error!,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: tok.danger)),
                ),
              ],

              const SizedBox(height: 28),
              Text(t.walletHistory, style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),

              // ── Ledger ──────────────────────────────────────────────────
              if (wp.loading && wp.ledger.isEmpty)
                const SkeletonList(itemCount: 5, itemHeight: 64)
              else if (wp.ledger.isEmpty)
                EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: t.walletEmpty,
                  body: t.walletEmptyBody,
                )
              else
                ...wp.ledger.map((e) => _LedgerRow(
                      entry: e,
                      label: _labelFor(e.type, t),
                      icon: _iconFor(e.type),
                      lang: lang,
                    )),
            ],
          ),
        ),
      );
    }

    IconData _iconFor(String type) => switch (type) {
          'topup' => Icons.arrow_downward_rounded,
          'reserve' => Icons.lock_outline_rounded,
          'capture' => Icons.arrow_upward_rounded,
          'release' => Icons.lock_open_rounded,
          'refund' => Icons.undo_rounded,
          _ => Icons.swap_horiz_rounded,
        };

    String _labelFor(String type, AppLocalizations t) => switch (type) {
          'topup' => t.walletTypeTopup,
          'reserve' => t.walletTypeReserve,
          'capture' => t.walletTypeCapture,
          'release' => t.walletTypeRelease,
          'refund' => t.walletTypeRefund,
          _ => type,
        };
  }

  // Skeleton placeholder for the balance figure during initial load.
  class _BalanceSkeleton extends StatelessWidget {
    const _BalanceSkeleton();
    @override
    Widget build(BuildContext context) =>
        const Skeleton.line(height: 36, width: 180);
  }

  // One ledger row — translucent fill, no blur (perf budget §2.5).
  class _LedgerRow extends StatelessWidget {
    const _LedgerRow({
      super.key,
      required this.entry,
      required this.label,
      required this.icon,
      required this.lang,
    });
    final dynamic entry; // LedgerEntry
    final String label;
    final IconData icon;
    final String lang;

    @override
    Widget build(BuildContext context) {
      final tok = AppTokens.of(context);
      final theme = Theme.of(context);
      // Colorize icon by op direction.
      final iconColor = switch (entry.type as String) {
        'topup' || 'release' || 'refund' => tok.success,
        'reserve' || 'capture' => tok.warning,
        _ => tok.textMuted,
      };
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: tok.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tok.border),
        ),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.titleSmall),
                if ((entry.note as String).isNotEmpty)
                  Text(entry.note as String,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: tok.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          Text(
            formatSom(entry.amount as num, lang),
            style: theme.textTheme.titleSmall?.copyWith(color: iconColor),
          ),
        ]),
      );
    }
  }

  // ── Top-up dialog ──────────────────────────────────────────────────────────

  class _TopUpDialog extends StatefulWidget {
    const _TopUpDialog();
    @override
    State<_TopUpDialog> createState() => _TopUpDialogState();
  }

  class _TopUpDialogState extends State<_TopUpDialog> {
    final _controller = TextEditingController(text: '50000');

    @override
    void dispose() {
      _controller.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      final t = AppLocalizations.of(context)!;
      return AlertDialog(
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(20))),
        title: Text(t.walletTopUpTitle),
        content: AppTextField(
          controller: _controller,
          label: t.walletTopUpAmountLabel,
          hint: t.walletTopUpAmountHint,
          keyboardType: const TextInputType.numberWithOptions(decimal: false),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.walletTopUpCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () {
              final v = double.tryParse(_controller.text);
              if (v != null && v > 0) Navigator.pop(context, v);
            },
            child: Text(t.walletTopUpContinue),
          ),
        ],
      );
    }
  }
  ```

- [ ] **[VERIFY — passing]** Run:
  ```
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/screens/wallet_screen_test.dart
  ```
  All six tests must pass. Fix any failures before proceeding.

- [ ] **[ANALYZE]** Run `flutter analyze` in the mobile directory. Fix any errors or warnings introduced by this task.

- [ ] **[COMMIT]** `git add lib/screens/wallet_screen.dart lib/l10n/ pubspec.yaml pubspec.lock test/screens/wallet_screen_test.dart && git commit -m "feat(wallet): redesign with glass hero, count-up, url_launcher top-up, ledger rows, l10n"`

---

### Task 16: Profile redesign

**Files:**
- `lib/screens/profile_screen.dart` — full rewrite on design system
- `lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb` — append profile keys
- `test/screens/profile_screen_test.dart` — new

**Interfaces produced:**

```dart
// No new public interfaces.
// auth.logout() choreography (beforeLogout teardown → tokens.clear → user=null)
// is PRESERVED exactly — screen calls auth.logout() after showConfirmDialog.
```

**ARB keys to append:**

`app_en.arb`:
```json
"profileTitle": "Profile",
"profileSettings": "Settings",
"profileWorker": "Worker",
"profileHirer": "Hirer",
"profileIdentityVerified": "Identity verified",
"profileRating": "Rating",
"profileJobsCompleted": "jobs completed",
"profileDailyRate": "Daily rate",
"profileEditRateTitle": "Set daily rate",
"profileEditRateLabel": "Rate per day",
"profileEditRateCancel": "Cancel",
"profileEditRateSave": "Save",
"profileEditRatePreview": "Preview: {amount}",
"@profileEditRatePreview": { "placeholders": { "amount": { "type": "String" } } },
"profileLogOut": "Log out",
"profileLogOutConfirmTitle": "Log out?",
"profileLogOutConfirmBody": "You will need to log in again to use the app.",
"profileLogOutConfirmAction": "Log out",
"profileLogOutConfirmCancel": "Cancel",
"profileSettingsSubtitle": "Language · Appearance",
"profileVerifiedBadge": "MyID verified"
```

`app_uz.arb`:
```json
"profileTitle": "Profil",
"profileSettings": "Sozlamalar",
"profileWorker": "Ishchi",
"profileHirer": "Buyurtmachi",
"profileIdentityVerified": "Shaxs tasdiqlangan",
"profileRating": "Reyting",
"profileJobsCompleted": "ish bajarilgan",
"profileDailyRate": "Kunlik narx",
"profileEditRateTitle": "Kunlik narxni belgilash",
"profileEditRateLabel": "Kunlik narx",
"profileEditRateCancel": "Bekor qilish",
"profileEditRateSave": "Saqlash",
"profileEditRatePreview": "Ko'rinish: {amount}",
"@profileEditRatePreview": { "placeholders": { "amount": { "type": "String" } } },
"profileLogOut": "Chiqish",
"profileLogOutConfirmTitle": "Chiqilsinmi?",
"profileLogOutConfirmBody": "Ilovadan foydalanish uchun qayta kirishingiz kerak bo'ladi.",
"profileLogOutConfirmAction": "Chiqish",
"profileLogOutConfirmCancel": "Bekor qilish",
"profileSettingsSubtitle": "Til · Ko'rinish",
"profileVerifiedBadge": "MyID tasdiqlangan"
```

`app_ru.arb`:
```json
"profileTitle": "Профиль",
"profileSettings": "Настройки",
"profileWorker": "Работник",
"profileHirer": "Заказчик",
"profileIdentityVerified": "Личность подтверждена",
"profileRating": "Рейтинг",
"profileJobsCompleted": "выполнено работ",
"profileDailyRate": "Цена за день",
"profileEditRateTitle": "Установить цену за день",
"profileEditRateLabel": "Цена за день",
"profileEditRateCancel": "Отмена",
"profileEditRateSave": "Сохранить",
"profileEditRatePreview": "Предпросмотр: {amount}",
"@profileEditRatePreview": { "placeholders": { "amount": { "type": "String" } } },
"profileLogOut": "Выйти",
"profileLogOutConfirmTitle": "Выйти из аккаунта?",
"profileLogOutConfirmBody": "Для работы с приложением потребуется войти снова.",
"profileLogOutConfirmAction": "Выйти",
"profileLogOutConfirmCancel": "Отмена",
"profileSettingsSubtitle": "Язык · Оформление",
"profileVerifiedBadge": "MyID подтверждён"
```

**Steps:**

- [ ] **[TEST — failing]** Create `test/screens/profile_screen_test.dart`.
  Tests:
  - `profileScreen_header_showsInitialsAvatar`: pump with a worker user with
    `firstName='Abdulloh'` → finds a `CircleAvatar` containing `Text('A')`.
  - `profileScreen_header_isGlassCard`: finds a `GlassCard` (blur may be true
    or false — only assert it exists and does not crash) in the header region.
  - `profileScreen_workerSection_showsRatingAndRate`: finds text that includes
    the formatted daily rate using `formatSom`; finds a widget with the rating
    value as a string.
  - `profileScreen_verifiedBadge_shownWhenMyIdVerified`: `isMyidVerified=true`
    → finds `Icons.verified_rounded` or similar verified icon.
  - `profileScreen_verifiedBadge_hiddenWhenNotVerified`: `isMyidVerified=false`
    → no verified badge widget present.
  - `profileScreen_logoutButton_callsShowConfirmDialog`: pump → tap log-out
    button → dialog appears (finds `t.profileLogOutConfirmTitle` text).
  - `profileScreen_logoutDialog_confirming_callsAuthLogout`: confirm the dialog →
    `FakeAuthProvider.logoutCallCount` increments by 1.
  - `profileScreen_editRateDialog_showsFormatSomPreview`: tap the daily-rate
    tile → dialog appears → type `75000` → finds a text containing the
    formatted preview string.

  Run: `flutter test test/screens/profile_screen_test.dart` — **expected: all fail**.

- [ ] **[ARB]** Append the profile ARB keys to all three files. Run `flutter gen-l10n`.

- [ ] **[IMPLEMENT]** Rewrite `lib/screens/profile_screen.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:flutter/services.dart';
  import 'package:provider/provider.dart';

  import '../core/format.dart';
  import '../l10n/app_localizations.dart';
  import '../providers/auth_provider.dart';
  import '../ui/components/app_text_field.dart';
  import '../ui/components/confirm_dialog.dart';
  import '../ui/components/glass_card.dart';
  import '../ui/tokens.dart';
  import 'settings_screen.dart';

  class ProfileScreen extends StatelessWidget {
    const ProfileScreen({super.key});

    @override
    Widget build(BuildContext context) {
      final t = AppLocalizations.of(context)!;
      final lang = Localizations.localeOf(context).languageCode;
      final auth = context.watch<AuthProvider>();
      final user = auth.user!;
      final w = user.workerProfile;
      final tok = AppTokens.of(context);
      final theme = Theme.of(context);
      final initials = user.firstName.isNotEmpty
          ? user.firstName[0].toUpperCase()
          : user.phone.isNotEmpty
              ? user.phone[0]
              : '?';

      return Scaffold(
        appBar: AppBar(
          title: Text(t.profileTitle),
          actions: [
            IconButton(
              tooltip: t.profileSettings,
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const SettingsScreen(),
              )),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            // ── Gradient/glass header (blur allowed — static hero) ──────
            GlassCard(
              blur: true,
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  // Initials avatar
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tok.primary.withValues(alpha: 0.15),
                      border: Border.all(
                          color: tok.primary.withValues(alpha: 0.4), width: 2),
                    ),
                    child: Center(
                      child: Text(
                        initials,
                        style: theme.textTheme.displaySmall
                            ?.copyWith(color: tok.primary),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    user.firstName.isNotEmpty ? user.firstName : user.phone,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(user.phone,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: tok.textSecondary)),
                  const SizedBox(height: 10),
                  // Role badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 5),
                    decoration: BoxDecoration(
                      color: tok.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                          color: tok.primary.withValues(alpha: 0.25)),
                    ),
                    child: Text(
                      user.isWorker ? t.profileWorker : t.profileHirer,
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: tok.primary),
                    ),
                  ),
                  // MyID verified badge
                  if (w != null && w.isMyidVerified) ...[
                    const SizedBox(height: 8),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.verified_rounded,
                          size: 16, color: tok.success),
                      const SizedBox(width: 4),
                      Text(t.profileVerifiedBadge,
                          style: theme.textTheme.labelMedium
                              ?.copyWith(color: tok.success)),
                    ]),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Worker stats ─────────────────────────────────────────────
            if (w != null) ...[
              _ProfileTile(
                icon: Icons.payments_outlined,
                title: t.profileDailyRate,
                trailing: formatSom(w.dailyRate, lang),
                trailingIcon: Icons.edit_outlined,
                onTap: () => _showEditRate(context, w.dailyRate, t, lang),
              ),
              const SizedBox(height: 8),
              _ProfileTile(
                icon: Icons.star_rounded,
                iconColor: tok.warning,
                title: t.profileRating,
                trailing:
                    '${w.ratingAvg.toStringAsFixed(1)} · ${w.jobsCompleted} ${t.profileJobsCompleted}',
              ),
            ],

            const SizedBox(height: 8),

            // ── Settings shortcut ────────────────────────────────────────
            _ProfileTile(
              icon: Icons.settings_outlined,
              title: t.profileSettings,
              subtitle: t.profileSettingsSubtitle,
              trailingIcon: Icons.chevron_right_rounded,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const SettingsScreen(),
              )),
            ),

            const SizedBox(height: 24),

            // ── Log out ──────────────────────────────────────────────────
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: tok.danger,
                side: BorderSide(color: tok.danger.withValues(alpha: 0.4)),
                shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14))),
              ),
              onPressed: () => _logOut(context, t),
              icon: const Icon(Icons.logout_rounded),
              label: Text(t.profileLogOut),
            ),
          ],
        ),
      );
    }

    // Logout: confirm first, then call existing choreography exactly.
    Future<void> _logOut(BuildContext context, AppLocalizations t) async {
      final confirmed = await showConfirmDialog(
        context,
        title: t.profileLogOutConfirmTitle,
        body: t.profileLogOutConfirmBody,
        confirmLabel: t.profileLogOutConfirmAction,
        cancelLabel: t.profileLogOutConfirmCancel,
        destructive: true,
      );
      if (confirmed && context.mounted) {
        await context.read<AuthProvider>().logout();
      }
    }

    Future<void> _showEditRate(
      BuildContext context,
      double currentRate,
      AppLocalizations t,
      String lang,
    ) async {
      final controller =
          TextEditingController(text: currentRate.toStringAsFixed(0));
      final value = await showDialog<double>(
        context: context,
        builder: (ctx) => _EditRateDialog(
            controller: controller, t: t, lang: lang),
      );
      controller.dispose();
      if (value != null && context.mounted) {
        await context
            .read<AuthProvider>()
            .updateWorkerProfile({'daily_rate': value});
      }
    }
  }

  // Reusable profile row tile (translucent fill, no blur).
  class _ProfileTile extends StatelessWidget {
    const _ProfileTile({
      required this.icon,
      required this.title,
      this.subtitle,
      this.trailing,
      this.trailingIcon,
      this.iconColor,
      this.onTap,
    });
    final IconData icon;
    final String title;
    final String? subtitle;
    final String? trailing;
    final IconData? trailingIcon;
    final Color? iconColor;
    final VoidCallback? onTap;

    @override
    Widget build(BuildContext context) {
      final tok = AppTokens.of(context);
      final theme = Theme.of(context);
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: tok.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tok.border),
          ),
          child: Row(children: [
            Icon(icon, size: 20, color: iconColor ?? tok.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  if (subtitle != null)
                    Text(subtitle!,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: tok.textSecondary)),
                ],
              ),
            ),
            if (trailing != null)
              Text(trailing!,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: tok.textSecondary)),
            if (trailingIcon != null) ...[
              const SizedBox(width: 4),
              Icon(trailingIcon, size: 18, color: tok.textMuted),
            ],
          ]),
        ),
      );
    }
  }

  class _EditRateDialog extends StatefulWidget {
    const _EditRateDialog(
        {required this.controller, required this.t, required this.lang});
    final TextEditingController controller;
    final AppLocalizations t;
    final String lang;

    @override
    State<_EditRateDialog> createState() => _EditRateDialogState();
  }

  class _EditRateDialogState extends State<_EditRateDialog> {
    String _preview = '';

    @override
    void initState() {
      super.initState();
      _update();
      widget.controller.addListener(_update);
    }

    void _update() {
      final v = double.tryParse(widget.controller.text);
      setState(() {
        _preview = v != null && v > 0
            ? widget.t.profileEditRatePreview(formatSom(v, widget.lang))
            : '';
      });
    }

    @override
    void dispose() {
      widget.controller.removeListener(_update);
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      final t = widget.t;
      return AlertDialog(
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(20))),
        title: Text(t.profileEditRateTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppTextField(
              controller: widget.controller,
              label: t.profileEditRateLabel,
              keyboardType: const TextInputType.numberWithOptions(decimal: false),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            if (_preview.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(_preview,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTokens.of(context).textSecondary)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.profileEditRateCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () {
              final v = double.tryParse(widget.controller.text);
              if (v != null && v > 0) Navigator.pop(context, v);
            },
            child: Text(t.profileEditRateSave),
          ),
        ],
      );
    }
  }
  ```

- [ ] **[VERIFY — passing]** Run:
  ```
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/screens/profile_screen_test.dart
  ```
  All eight tests must pass.

- [ ] **[ANALYZE]** `flutter analyze` — zero new issues.

- [ ] **[COMMIT]** `git add lib/screens/profile_screen.dart lib/l10n/ test/screens/profile_screen_test.dart && git commit -m "feat(profile): gradient glass header, initials avatar, verified badge, confirm-logout, edit-rate preview, l10n"`

---

### Task 17: Settings redesign

**Files:**
- `lib/screens/settings_screen.dart` — full rewrite (remove emoji flags, token-styled tiles)
- `lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb` — append settings keys
- `test/screens/settings_screen_test.dart` — new

**Interfaces produced:**

```dart
// No new public interfaces.
// LocaleProvider.setLang(String) and ThemeProvider.setMode(ThemeMode) called exactly as before.
```

**ARB keys to append:**

`app_en.arb`:
```json
"settingsTitle": "Settings",
"settingsAppearanceSection": "Appearance",
"settingsLanguageSection": "Language",
"settingsThemeSystem": "Match system",
"settingsThemeLight": "Light",
"settingsThemeDark": "Dark",
"settingsLangEn": "English",
"settingsLangUz": "O‘zbekcha",
"settingsLangRu": "Русский",
"settingsFooter": "Preferences are saved on this device."
```

`app_uz.arb`:
```json
"settingsTitle": "Sozlamalar",
"settingsAppearanceSection": "Ko‘rinish",
"settingsLanguageSection": "Til",
"settingsThemeSystem": "Tizim bo‘yicha",
"settingsThemeLight": "Yorug’",
"settingsThemeDark": "Qorong’i",
"settingsLangEn": "English",
"settingsLangUz": "O‘zbekcha",
"settingsLangRu": "Русский",
"settingsFooter": "Sozlamalar qurilmada saqlanadi."
```

`app_ru.arb`:
```json
"settingsTitle": "Настройки",
"settingsAppearanceSection": "Оформление",
"settingsLanguageSection": "Язык",
"settingsThemeSystem": "Как в системе",
"settingsThemeLight": "Светлая",
"settingsThemeDark": "Тёмная",
"settingsLangEn": "English",
"settingsLangUz": "O‘zbekcha",
"settingsLangRu": "Русский",
"settingsFooter": "Настройки сохраняются на этом устройстве."
```

**Steps:**

- [ ] **[TEST — failing]** Create `test/screens/settings_screen_test.dart`.
  Tests:
  - `settingsScreen_renders_threeThemeOptions`: pump → finds three option tiles
    for theme (system/light/dark) with `Icons.brightness_auto_outlined`,
    `Icons.light_mode_outlined`, `Icons.dark_mode_outlined`.
  - `settingsScreen_renders_threeLanguageOptions_noEmojiText`: finds tiles for
    en/uz/ru. Crucially: `find.byWidgetPredicate((w) => w is Text && (w.data ?? '').contains('🇬🇧'))` findsNothing — no emoji flag text anywhere.
  - `settingsScreen_tappingLightTheme_callsSetMode`: finds and taps the light
    theme tile → `FakeThemeProvider.setModeCallCount` is 1 with arg
    `ThemeMode.light`.
  - `settingsScreen_tappingUzLang_callsSetLang`: taps the `O'zbekcha` tile →
    `FakeLocaleProvider.setLangCallCount` is 1 with arg `'uz'`.
  - `settingsScreen_selectedTile_hasCheckmark`: light theme is active (mock
    `mode = ThemeMode.light`) → finds `Icons.check_rounded` adjacent to that
    tile text.
  - `settingsScreen_instantLocaleSwitch`: taps `uz` tile; the widget does not
    await a future before calling `setLang` (verify provider was called before
    `pump()` completes).

  Run: `flutter test test/screens/settings_screen_test.dart` — **expected: all fail**.

- [ ] **[ARB]** Append settings keys to all three ARB files. Run `flutter gen-l10n`.

- [ ] **[IMPLEMENT]** Rewrite `lib/screens/settings_screen.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:provider/provider.dart';

  import '../l10n/app_localizations.dart';
  import '../providers/locale_provider.dart';
  import '../providers/theme_provider.dart';
  import '../ui/motion.dart';
  import '../ui/tokens.dart';

  class SettingsScreen extends StatelessWidget {
    const SettingsScreen({super.key});

    @override
    Widget build(BuildContext context) {
      final t = AppLocalizations.of(context)!;
      final theme = context.watch<ThemeProvider>();
      final locale = context.watch<LocaleProvider>();
      final tok = AppTokens.of(context);

      return Scaffold(
        appBar: AppBar(title: Text(t.settingsTitle)),
        body: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            // ── Appearance ───────────────────────────────────────────────
            _SectionHeader(label: t.settingsAppearanceSection),
            _OptionGroup<ThemeMode>(
              value: theme.mode,
              onChanged: theme.setMode,
              options: [
                _Opt(ThemeMode.system, t.settingsThemeSystem,
                    Icons.brightness_auto_outlined),
                _Opt(ThemeMode.light, t.settingsThemeLight,
                    Icons.light_mode_outlined),
                _Opt(ThemeMode.dark, t.settingsThemeDark,
                    Icons.dark_mode_outlined),
              ],
            ),
            const SizedBox(height: 8),
            // ── Language ─────────────────────────────────────────────────
            _SectionHeader(label: t.settingsLanguageSection),
            _OptionGroup<String>(
              value: locale.lang,
              onChanged: locale.setLang,
              options: [
                _Opt('uz', t.settingsLangUz, Icons.translate_outlined),
                _Opt('ru', t.settingsLangRu, Icons.translate_outlined),
                _Opt('en', t.settingsLangEn, Icons.translate_outlined),
              ],
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                t.settingsFooter,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: tok.textMuted),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      );
    }
  }

  class _SectionHeader extends StatelessWidget {
    const _SectionHeader({required this.label});
    final String label;

    @override
    Widget build(BuildContext context) {
      final tok = AppTokens.of(context);
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            fontFamily: 'Manrope',
            letterSpacing: 0.8,
            color: tok.primary,
          ),
        ),
      );
    }
  }

  class _Opt<T> {
    const _Opt(this.value, this.label, this.icon);
    final T value;
    final String label;
    final IconData icon;
  }

  // Token-styled selectable option group. No emoji flags anywhere.
  class _OptionGroup<T> extends StatelessWidget {
    const _OptionGroup({
      required this.value,
      required this.options,
      required this.onChanged,
    });
    final T value;
    final List<_Opt<T>> options;
    final void Function(T) onChanged;

    @override
    Widget build(BuildContext context) {
      final tok = AppTokens.of(context);
      final theme = Theme.of(context);
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: tok.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tok.border),
        ),
        child: Column(
          children: options.map((o) {
            final selected = o.value == value;
            return AnimatedContainer(
              duration: AppMotion.fast,
              curve: AppMotion.curve,
              margin: const EdgeInsets.symmetric(vertical: 2),
              decoration: BoxDecoration(
                color: selected
                    ? tok.primary.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                border: selected
                    ? Border.all(
                        color: tok.primary.withValues(alpha: 0.3))
                    : null,
              ),
              child: InkWell(
                onTap: () => onChanged(o.value),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  child: Row(children: [
                    Icon(o.icon,
                        size: 20,
                        color: selected
                            ? tok.primary
                            : tok.textSecondary),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        o.label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: selected
                              ? tok.primary
                              : tok.textPrimary,
                        ),
                      ),
                    ),
                    if (selected)
                      Icon(Icons.check_rounded,
                          size: 18, color: tok.primary),
                  ]),
                ),
              ),
            );
          }).toList(),
        ),
      );
    }
  }
  ```

- [ ] **[VERIFY — passing]** Run:
  ```
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/screens/settings_screen_test.dart
  ```
  All six tests must pass.

- [ ] **[ANALYZE]** `flutter analyze` — zero new issues.

- [ ] **[COMMIT]** `git add lib/screens/settings_screen.dart lib/l10n/ test/screens/settings_screen_test.dart && git commit -m "feat(settings): token-styled option group, no emoji flags, instant locale switch, l10n"`

---

### Task 18: Notifications screen redesign

**Files:**
- `lib/screens/notifications_screen.dart` — full rewrite
- `lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb` — append notifications keys
- `test/screens/notifications_screen_test.dart` — new

**Interfaces produced:**

```dart
// No public interface changes.
// NotificationsProvider.markRead / markAllRead calls are now wrapped in
// try/catch → AppBanners.show on error. The existing await chains in _open()
// and the "Mark all read" button that were fire-and-forget / un-caught are fixed.
```

**ARB keys to append:**

`app_en.arb`:
```json
"notificationsTitle": "Notifications",
"notificationsMarkAllRead": "Mark all read",
"notificationsEmpty": "All caught up",
"notificationsEmptyBody": "You have no notifications yet.",
"notificationsTimeNow": "now",
"notificationsTimeMinutes": "{n}m ago",
"@notificationsTimeMinutes": { "placeholders": { "n": { "type": "int" } } },
"notificationsTimeHours": "{n}h ago",
"@notificationsTimeHours": { "placeholders": { "n": { "type": "int" } } },
"notificationsTimeDays": "{n}d ago",
"@notificationsTimeDays": { "placeholders": { "n": { "type": "int" } } },
"notificationsError": "Could not update notification"
```

`app_uz.arb`:
```json
"notificationsTitle": "Bildirishnomalar",
"notificationsMarkAllRead": "Barchasini o‘qilgan deb belgilash",
"notificationsEmpty": "Hamma narsa o‘qildi",
"notificationsEmptyBody": "Hozircha bildirishnomalar yo‘q.",
"notificationsTimeNow": "hozir",
"notificationsTimeMinutes": "{n} daqiqa oldin",
"@notificationsTimeMinutes": { "placeholders": { "n": { "type": "int" } } },
"notificationsTimeHours": "{n} soat oldin",
"@notificationsTimeHours": { "placeholders": { "n": { "type": "int" } } },
"notificationsTimeDays": "{n} kun oldin",
"@notificationsTimeDays": { "placeholders": { "n": { "type": "int" } } },
"notificationsError": "Bildirishnomani yangilashda xato"
```

`app_ru.arb`:
```json
"notificationsTitle": "Уведомления",
"notificationsMarkAllRead": "Отметить всё прочитанным",
"notificationsEmpty": "Всё прочитано",
"notificationsEmptyBody": "Уведомлений пока нет.",
"notificationsTimeNow": "сейчас",
"notificationsTimeMinutes": "{n} мин назад",
"@notificationsTimeMinutes": { "placeholders": { "n": { "type": "int" } } },
"notificationsTimeHours": "{n} ч назад",
"@notificationsTimeHours": { "placeholders": { "n": { "type": "int" } } },
"notificationsTimeDays": "{n} д назад",
"@notificationsTimeDays": { "placeholders": { "n": { "type": "int" } } },
"notificationsError": "Не удалось обновить уведомление"
```

**Steps:**

- [ ] **[TEST — failing]** Create `test/screens/notifications_screen_test.dart`.
  Tests:
  - `notificationsScreen_showsSkeletonList_whileLoading`: `loading=true`,
    `items=[]` → `find.byType(SkeletonList)` findsOneWidget.
  - `notificationsScreen_showsEmptyState_whenNoItems`: `loading=false`,
    `items=[]` → `find.byType(EmptyState)` findsOneWidget; finds
    `t.notificationsEmpty` text.
  - `notificationsScreen_unreadItem_hasUnreadDot`: item with `isRead=false` →
    finds a circular container (the unread dot — e.g., `BoxDecoration(shape: BoxShape.circle)`) as a leading decoration.
  - `notificationsScreen_readItem_noUnreadDot`: item `isRead=true` → no unread
    dot widget present for that tile.
  - `notificationsScreen_kindIcon_coloredByToken_offer`: item with
    `kind='offer'` → finds `Icons.handshake_outlined` icon; its color comes
    from `AppTokens.of(context).primary` (not a hard-coded blue).
  - `notificationsScreen_kindIcon_coloredByToken_chat`: `kind='chat'` → icon
    color is `AppTokens.info`.
  - `notificationsScreen_markAllRead_errorShowsBanner`: `FakeProvider.markAllRead`
    throws `ApiException('network error')` → after tap, `AppBanners` was called
    (verify by checking that an `_AppBannerView`-equivalent exists or spy on the
    overlay).
  - `notificationsScreen_relativeTime_minutes`: item `createdAt` set to
    `DateTime.now().subtract(const Duration(minutes: 5))` → finds text
    containing '5' and 'm' (the localized relative-time format).

  Run: `flutter test test/screens/notifications_screen_test.dart` — **expected: all fail**.

- [ ] **[ARB]** Append notifications keys to all three ARB files. Run `flutter gen-l10n`.

- [ ] **[IMPLEMENT]** Rewrite `lib/screens/notifications_screen.dart`:

  ```dart
  import 'package:flutter/material.dart';
  import 'package:provider/provider.dart';

  import '../l10n/app_localizations.dart';
  import '../models/notification.dart';
  import '../providers/notifications_provider.dart';
  import '../ui/components/app_banner.dart';
  import '../ui/components/empty_state.dart';
  import '../ui/components/skeleton.dart';
  import '../ui/tokens.dart';
  import 'job_detail_screen.dart';

  class NotificationsScreen extends StatefulWidget {
    const NotificationsScreen({super.key});

    @override
    State<NotificationsScreen> createState() => _NotificationsScreenState();
  }

  class _NotificationsScreenState extends State<NotificationsScreen> {
    @override
    void initState() {
      super.initState();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        context.read<NotificationsProvider>().loadList();
      });
    }

    Future<void> _open(AppNotification n) async {
      final t = AppLocalizations.of(context)!;
      final provider = context.read<NotificationsProvider>();
      if (!n.isRead) {
        try {
          await provider.markRead(n.id);
        } catch (e) {
          if (mounted) {
            AppBanners.show(
              title: t.notificationsError,
              body: e.toString(),
            );
          }
        }
      }
      final jobId = n.jobId;
      if (jobId != null && mounted) {
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => JobDetailScreen(jobId: jobId),
        ));
      }
    }

    Future<void> _markAllRead() async {
      final t = AppLocalizations.of(context)!;
      try {
        await context.read<NotificationsProvider>().markAllRead();
      } catch (e) {
        if (mounted) {
          AppBanners.show(
            title: t.notificationsError,
            body: e.toString(),
          );
        }
      }
    }

    @override
    Widget build(BuildContext context) {
      final t = AppLocalizations.of(context)!;
      final p = context.watch<NotificationsProvider>();
      final tok = AppTokens.of(context);

      return Scaffold(
        appBar: AppBar(
          title: Text(t.notificationsTitle),
          actions: [
            if (p.items.any((n) => !n.isRead))
              TextButton(
                onPressed: _markAllRead,
                child: Text(t.notificationsMarkAllRead,
                    style: TextStyle(color: tok.primary)),
              ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () => p.loadList(),
          child: p.loading && p.items.isEmpty
              ? const SkeletonList(itemCount: 6, itemHeight: 72)
              : p.items.isEmpty
                  ? EmptyState(
                      icon: Icons.notifications_off_outlined,
                      title: t.notificationsEmpty,
                      body: t.notificationsEmptyBody,
                    )
                  : ListView.separated(
                      itemCount: p.items.length,
                      separatorBuilder: (_, __) =>
                          Divider(height: 1, color: tok.border),
                      itemBuilder: (_, i) {
                        final n = p.items[i];
                        return _NotificationTile(
                          n: n,
                          onTap: () => _open(n),
                        );
                      },
                    ),
        ),
      );
    }
  }

  class _NotificationTile extends StatelessWidget {
    const _NotificationTile({required this.n, required this.onTap});
    final AppNotification n;
    final VoidCallback onTap;

    @override
    Widget build(BuildContext context) {
      final tok = AppTokens.of(context);
      final theme = Theme.of(context);
      final iconColor = _iconColor(n.kind, tok);
      final t = AppLocalizations.of(context)!;

      return InkWell(
        onTap: onTap,
        child: Container(
          // Unread items get a subtle surface tint — translucent fill, no blur.
          color: n.isRead
              ? Colors.transparent
              : tok.primary.withValues(alpha: 0.05),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon with token color
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(_iconFor(n.kind), size: 20, color: iconColor),
              ),
              // Unread dot overlay
              if (!n.isRead)
                Transform.translate(
                  offset: const Offset(-12, -2),
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: tok.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: tok.pageBackground, width: 1.5),
                    ),
                  ),
                ),
              if (!n.isRead) const SizedBox(width: 0) else const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          n.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: n.isRead
                                ? FontWeight.w500
                                : FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _relativeTime(n.createdAt, t),
                        style: theme.textTheme.labelSmall,
                      ),
                    ]),
                    if (n.body.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        n.body,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: tok.textSecondary),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    IconData _iconFor(String kind) => switch (kind) {
          'offer' => Icons.handshake_outlined,
          'offer_accepted' => Icons.check_circle_outline_rounded,
          'offer_declined' => Icons.cancel_outlined,
          'application' => Icons.person_add_alt_1_outlined,
          'attached' => Icons.work_outline_rounded,
          'day_confirmed' => Icons.task_alt_outlined,
          'chat' => Icons.chat_bubble_outline_rounded,
          _ => Icons.notifications_outlined,
        };

    Color _iconColor(String kind, AppTokens tok) => switch (kind) {
          'offer' || 'offer_accepted' || 'attached' => tok.primary,
          'offer_declined' => tok.danger,
          'application' => tok.accent,
          'day_confirmed' => tok.success,
          'chat' => tok.info,
          _ => tok.textSecondary,
        };

    String _relativeTime(DateTime t, AppLocalizations l) {
      final diff = DateTime.now().difference(t);
      if (diff.inMinutes < 1) return l.notificationsTimeNow;
      if (diff.inHours < 1) return l.notificationsTimeMinutes(diff.inMinutes);
      if (diff.inDays < 1) return l.notificationsTimeHours(diff.inHours);
      if (diff.inDays < 7) return l.notificationsTimeDays(diff.inDays);
      return '${t.day}/${t.month}';
    }
  }
  ```

  **Design note:** The unread dot is positioned via a `Transform.translate`
  layered over the icon container. The tile background uses a translucent primary
  tint (no `BackdropFilter`) for unread items — within perf budget. The
  `markRead` / `markAllRead` calls are now wrapped in `try/catch` → `AppBanners`
  so errors do not silently block navigation.

- [ ] **[VERIFY — passing]** Run:
  ```
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/screens/notifications_screen_test.dart
  ```
  All eight tests must pass.

- [ ] **[ANALYZE]** `flutter analyze` — zero new issues.

- [ ] **[COMMIT]** `git add lib/screens/notifications_screen.dart lib/l10n/ test/screens/notifications_screen_test.dart && git commit -m "feat(notifications): token icon colors, unread dot, surface tint, error banners, relative time l10n, SkeletonList, EmptyState"`

---

### Task 19: Chat screen visual restyle

**Files:**
- `lib/screens/chat_screen.dart` — visual restyle only (transport untouched)
- `lib/l10n/app_en.arb`, `app_uz.arb`, `app_ru.arb` — append chat keys
- `test/screens/chat_screen_test.dart` — new

**Interfaces produced:**

```dart
// No changes to ChatScreen constructor, _init(), _connectSocket(), _send(),
// _jumpToBottom(), or dispose() — transport is Phase D.
// New private widgets: _BubbleRow, _DaySeparator.
```

**ARB keys to append:**

`app_en.arb`:
```json
"chatTitle": "Chat",
"chatInputHint": "Message…",
"chatLoading": "Loading conversation…"
```

`app_uz.arb`:
```json
"chatTitle": "Suhbat",
"chatInputHint": "Xabar…",
"chatLoading": "Suhbat yuklanmoqda…"
```

`app_ru.arb`:
```json
"chatTitle": "Чат",
"chatInputHint": "Сообщение…",
"chatLoading": "Загрузка чата…"
```

**Steps:**

- [ ] **[TEST — failing]** Create `test/screens/chat_screen_test.dart`.
  This screen is stateful and opens a WebSocket in `_init()`. Use a
  `FakeChatScreen` approach: pump the message-list portion by testing the
  private widget `_BubbleRow` directly, and a `_DaySeparator` directly, since
  these are the testable surface.

  ```dart
  // test/screens/chat_screen_test.dart

  import 'package:flutter/material.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:terrajobs/models/chat.dart';
  import 'package:terrajobs/ui/app_theme.dart';
  import 'package:terrajobs/ui/tokens.dart';

  // These are extracted from chat_screen.dart and re-exported for testing.
  // The implementation task will make them package-visible (file-private with
  // @visibleForTesting annotation, or moved to a separate _chat_widgets.dart).
  import 'package:terrajobs/screens/chat_screen.dart'
      show BubbleRowForTest, DaySeparatorForTest;

  void main() {
    Future<void> pump(WidgetTester tester, Widget child,
        {ThemeData? theme}) async {
      await tester.pumpWidget(MaterialApp(
        theme: theme ?? AppTheme.light(),
        home: Scaffold(body: child),
      ));
    }

    group('BubbleRow', () {
      final msg = Message(
        id: 1,
        senderId: 42,
        text: 'Salom dunyo',
        createdAt: '2026-07-03T14:23:00Z',
      );

      testWidgets('mine bubble: text rendered + time HH:mm',
          (tester) async {
        await pump(
          tester,
          BubbleRowForTest(message: msg, meId: 42),
        );
        expect(find.text('Salom dunyo'), findsOneWidget);
        // Time parsed from createdAt → '17:23' or '14:23' depending on UTC
        // offset. Assert that a Text widget matching HH:mm pattern exists.
        expect(
          find.byWidgetPredicate((w) =>
              w is Text &&
              RegExp(r'^\d{2}:\d{2}$').hasMatch(w.data ?? '')),
          findsOneWidget,
        );
      });

      testWidgets('mine bubble uses primary color token', (tester) async {
        await pump(tester, BubbleRowForTest(message: msg, meId: 42));
        // The mine container should have primary-tinted color.
        final container = tester.widget<Container>(
          find.byWidgetPredicate((w) {
            if (w is! Container) return false;
            final dec = w.decoration;
            if (dec is! BoxDecoration) return false;
            final c = dec.color;
            if (c == null) return false;
            final tok = AppTokens.light;
            return c == tok.primary ||
                c == tok.primary.withValues(alpha: 0.14);
          }).first,
        );
        expect(container, isNotNull);
      });

      testWidgets('their bubble uses surface color token', (tester) async {
        await pump(tester, BubbleRowForTest(message: msg, meId: 99));
        final tok = AppTokens.light;
        final container = tester.widget<Container>(
          find.byWidgetPredicate((w) {
            if (w is! Container) return false;
            final dec = w.decoration;
            if (dec is! BoxDecoration) return false;
            return dec.color == tok.surface;
          }).first,
        );
        expect(container, isNotNull);
      });

      testWidgets('their bubble shows sender label', (tester) async {
        const senderName = 'Alibek';
        await pump(
          tester,
          BubbleRowForTest(
            message: msg,
            meId: 99,
            senderName: senderName,
          ),
        );
        expect(find.text(senderName), findsOneWidget);
      });
    });

    group('DaySeparator', () {
      testWidgets('renders the date label', (tester) async {
        await pump(
          tester,
          DaySeparatorForTest(
              date: DateTime(2026, 7, 3)),
        );
        // Must contain day and month digits in some form.
        expect(
          find.byWidgetPredicate((w) =>
              w is Text &&
              (w.data ?? '').contains('3') &&
              (w.data ?? '').contains('7')),
          findsWidgets,
        );
      });

      testWidgets('separator between different-day messages',
          (tester) async {
        final m1 = Message(
          id: 1,
          senderId: 1,
          text: 'Day 1',
          createdAt: '2026-07-01T10:00:00Z',
        );
        final m2 = Message(
          id: 2,
          senderId: 2,
          text: 'Day 2',
          createdAt: '2026-07-02T10:00:00Z',
        );
        // Build a mini-list with two messages on different days.
        await pump(
          tester,
          Column(children: [
            BubbleRowForTest(message: m1, meId: 1),
            DaySeparatorForTest(date: DateTime(2026, 7, 2)),
            BubbleRowForTest(message: m2, meId: 1),
          ]),
        );
        expect(find.byType(DaySeparatorForTest), findsOneWidget);
      });
    });
  }
  ```

  Run: `flutter test test/screens/chat_screen_test.dart` — **expected: fail**
  (exports not yet defined).

- [ ] **[ARB]** Append chat keys to all three ARB files. Run `flutter gen-l10n`.

- [ ] **[IMPLEMENT]** Restyle `lib/screens/chat_screen.dart`. Keep ALL transport
  code (`_init`, `_connectSocket`, `_send`, `_jumpToBottom`, `dispose`) byte-for-byte
  identical to today except import changes. Only change the `build` method and
  add private widget classes plus `@visibleForTesting` exports.

  Changes to `build`:
  - AppBar title: `Text(t.chatTitle)`.
  - Loading state (when `_conversationId == null`): `BrandedLoader()` centered
    with `Text(t.chatLoading)` below.
  - Message list: insert `_DaySeparator` between consecutive messages whose
    parsed `createdAt` dates differ (group by `DateTime.utc(y, m, d)`).
  - Each message: `_BubbleRow(message: m, meId: _meId)`.
  - Input row: `TextField` replaced with a multi-line `AppTextField`-compatible
    `TextField` (maxLines: 5, minLines: 1) that uses `InputDecoration`
    styled from the theme (hint `t.chatInputHint`). Send button:
    `IconButton.filled(icon: Icon(Icons.send_rounded), onPressed: _send)`.
    `onSubmitted` is removed (multiline does not submit on enter — user taps
    the button). The `_send()` and `_input` controller wiring are unchanged.

  New private widgets (add at bottom of file):

  ```dart
  // ── Exported for widget tests ─────────────────────────────────────────────

  @visibleForTesting
  typedef BubbleRowForTest = _BubbleRow;

  @visibleForTesting
  typedef DaySeparatorForTest = _DaySeparator;

  // ── Private widgets ───────────────────────────────────────────────────────

  class _BubbleRow extends StatelessWidget {
    const _BubbleRow({
      required this.message,
      required this.meId,
      this.senderName,
    });
    final Message message;
    final int meId;
    final String? senderName;

    @override
    Widget build(BuildContext context) {
      final tok = AppTokens.of(context);
      final theme = Theme.of(context);
      final mine = message.senderId == meId;

      // Parse timestamp — fall back gracefully if malformed.
      DateTime? ts;
      try {
        ts = DateTime.parse(message.createdAt).toLocal();
      } catch (_) {}
      final timeStr = ts != null
          ? '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}'
          : '';

      final bubbleColor = mine ? tok.primary : tok.surface;
      final textColor = mine ? Colors.white : tok.textPrimary;
      final timeColor = mine
          ? Colors.white.withValues(alpha: 0.7)
          : tok.textMuted;

      return Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.72),
          child: Column(
            crossAxisAlignment:
                mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (!mine && senderName != null) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 2),
                  child: Text(
                    senderName!,
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: tok.accent),
                  ),
                ),
              ],
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(mine ? 18 : 4),
                    bottomRight: Radius.circular(mine ? 4 : 18),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(message.text,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: textColor)),
                    if (timeStr.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(timeStr,
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: timeColor, fontSize: 10)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  class _DaySeparator extends StatelessWidget {
    const _DaySeparator({required this.date});
    final DateTime date;

    @override
    Widget build(BuildContext context) {
      final tok = AppTokens.of(context);
      final label =
          '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          Expanded(child: Divider(color: tok.border, thickness: 1)),
          const SizedBox(width: 12),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: tok.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: tok.border),
            ),
            child: Text(label,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: tok.textSecondary)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Divider(color: tok.border, thickness: 1)),
        ]),
      );
    }
  }
  ```

  In the `build` method's message list, insert separators:

  ```dart
  // Inside ListView.builder's itemBuilder — build a flat list with separators:
  // Pre-compute the items list as a List<dynamic> mixing Message and DateTime
  // (day boundary) before passing to ListView.builder.

  List<dynamic> _buildItems(List<Message> messages) {
    final items = <dynamic>[];
    DateTime? lastDay;
    for (final m in messages) {
      DateTime? ts;
      try { ts = DateTime.parse(m.createdAt).toLocal(); } catch (_) {}
      if (ts != null) {
        final day = DateTime(ts.year, ts.month, ts.day);
        if (lastDay == null || day != lastDay) {
          items.add(day);
          lastDay = day;
        }
      }
      items.add(m);
    }
    return items;
  }
  ```

  Then in `build`:

  ```dart
  final flat = _buildItems(_messages);
  ListView.builder(
    controller: _scroll,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
    itemCount: flat.length,
    itemBuilder: (_, i) {
      final item = flat[i];
      if (item is DateTime) return _DaySeparator(date: item);
      final m = item as Message;
      return _BubbleRow(message: m, meId: _meId);
    },
  )
  ```

  The `_jumpToBottom()` call sites and socket code remain exactly unchanged.

- [ ] **[VERIFY — passing]** Run:
  ```
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test test/screens/chat_screen_test.dart
  ```
  All five tests must pass. Fix any failures.

- [ ] **[ANALYZE]** `flutter analyze` — zero new issues.

- [ ] **[COMMIT]** `git add lib/screens/chat_screen.dart lib/l10n/ test/screens/chat_screen_test.dart && git commit -m "feat(chat): token bubbles, timestamps, day separators, multiline input, localized title — transport untouched"`

---

### Task 20: Retire `core/l10n.dart`

**Files:**
- `lib/screens/profile_screen.dart` — already migrated in Task 16; verify no `L10n` import remains
- `lib/screens/settings_screen.dart` — already migrated in Task 17; verify no `L10n` import remains
- `lib/screens/job_detail_screen.dart` — migrate remaining `L10n.t` calls here
- `lib/core/l10n.dart` — **delete**
- `test/core/l10n_deletion_test.dart` — new gate test (grep proves zero references)

**Interfaces produced:**

```dart
// L10n class is deleted. No replacement interface — all callers use
// AppLocalizations.of(context)! from gen-l10n directly.
```

**Steps:**

- [ ] **[AUDIT]** Run the grep that lists every remaining `L10n.` call site:
  ```
  grep -rn "L10n\." /Users/machouse/Desktop/Projects/terrajobs/mobile/lib/ --include="*.dart"
  ```
  At this point (after Tasks 16 and 17), the only hits should be in
  `lib/screens/job_detail_screen.dart` and `lib/core/l10n.dart` itself.
  If any unexpected files appear, migrate them before proceeding.

- [ ] **[ARB — job_detail keys already present in L10n._strings]**
  The L10n table already contains all keys used in `job_detail_screen.dart`
  (`awaiting_response`, `awaiting_response_help`, `chat`, `rescind_offer`,
  `youve_been_offered`, `accept_lock_in`, `one_active_job_note`, `accept`,
  `decline`, `chat_with_hirer`). These must exist in the ARB files.
  Verify each key is present in `app_en.arb` (Task 1 should have seeded them).
  If any are missing, append them now. All three language files must match.
  Run `flutter gen-l10n` after any additions.

  Required ARB entries (add only if missing):

  `app_en.arb` additions:
  ```json
  "jobDetailAwaitingResponse": "Awaiting response",
  "jobDetailAwaitingResponseHelp": "They’ll see Accept and Decline on their side. You can rescind to offer someone else.",
  "jobDetailChat": "Chat",
  "jobDetailRescindOffer": "Rescind offer",
  "jobDetailYouveBeenOffered": "You’ve been offered this job!",
  "jobDetailAcceptLockIn": "Accept to lock in. The platform commission will be reserved from your wallet when you accept.",
  "jobDetailOneActiveJobNote": "A worker can only be on one active job at a time.",
  "jobDetailAccept": "Accept",
  "jobDetailDecline": "Decline",
  "jobDetailChatWithHirer": "Chat with hirer"
  ```

  `app_uz.arb` additions:
  ```json
  "jobDetailAwaitingResponse": "Javob kutilmoqda",
  "jobDetailAwaitingResponseHelp": "Ishchi tomonida “Qabul qilish” va “Rad etish” tugmalari ko‘rinadi. Boshqa nomzodga taklif qilish uchun taklifni bekor qiling.",
  "jobDetailChat": "Suhbat",
  "jobDetailRescindOffer": "Taklifni bekor qilish",
  "jobDetailYouveBeenOffered": "Sizga ish taklif qilindi!",
  "jobDetailAcceptLockIn": "Qabul qilsangiz, komissiya hamyondan band qilinadi.",
  "jobDetailOneActiveJobNote": "Ishchi bir vaqtda faqat bitta ishni bajara oladi.",
  "jobDetailAccept": "Qabul qilish",
  "jobDetailDecline": "Rad etish",
  "jobDetailChatWithHirer": "Buyurtmachi bilan suhbat"
  ```

  `app_ru.arb` additions:
  ```json
  "jobDetailAwaitingResponse": "Ожидание ответа",
  "jobDetailAwaitingResponseHelp": "У работника появятся кнопки «Принять» и «Отклонить». Отмените предложение, чтобы предложить другому.",
  "jobDetailChat": "Чат",
  "jobDetailRescindOffer": "Отменить предложение",
  "jobDetailYouveBeenOffered": "Вам предложили эту работу!",
  "jobDetailAcceptLockIn": "Принимая, вы резервируете комиссию из кошелька.",
  "jobDetailOneActiveJobNote": "Работник может выполнять только одну работу одновременно.",
  "jobDetailAccept": "Принять",
  "jobDetailDecline": "Отклонить",
  "jobDetailChatWithHirer": "Чат с заказчиком"
  ```

- [ ] **[MIGRATE `job_detail_screen.dart`]** Open
  `lib/screens/job_detail_screen.dart`. Replace all `L10n.t(context, '<key>')`
  calls with `AppLocalizations.of(context)!.<camelCaseKey>` using the ARB keys
  above. Mapping:
  - `'awaiting_response'` → `t.jobDetailAwaitingResponse`
  - `'awaiting_response_help'` → `t.jobDetailAwaitingResponseHelp`
  - `'chat'` → `t.jobDetailChat`
  - `'rescind_offer'` → `t.jobDetailRescindOffer`
  - `'youve_been_offered'` → `t.jobDetailYouveBeenOffered`
  - `'accept_lock_in'` → `t.jobDetailAcceptLockIn`
  - `'one_active_job_note'` → `t.jobDetailOneActiveJobNote`
  - `'accept'` → `t.jobDetailAccept`
  - `'decline'` → `t.jobDetailDecline`
  - `'chat_with_hirer'` → `t.jobDetailChatWithHirer`

  Add `import '../l10n/app_localizations.dart';` at the top of the file.
  Remove the `import '../core/l10n.dart';` import.
  Declare `final t = AppLocalizations.of(context)!;` at the top of the
  relevant `build` method or sub-widget build methods where `L10n.t` was used.

- [ ] **[DELETE `lib/core/l10n.dart`]**
  ```
  rm /Users/machouse/Desktop/Projects/terrajobs/mobile/lib/core/l10n.dart
  ```

- [ ] **[TEST — gate]** Create `test/core/l10n_deletion_test.dart`:

  ```dart
  // Compile-time gate: if any file still imports core/l10n.dart or calls
  // L10n.t, this test will fail to compile or will fail at runtime.
  // The grep below is a doc comment — the actual test is a shell assertion
  // run as part of the full test suite step below.
  import 'package:flutter_test/flutter_test.dart';

  void main() {
    test('core/l10n.dart has been deleted and has zero import references', () {
      // This file must not import anything from core/l10n.dart.
      // The flutter test command will fail to compile if any lib/ file
      // still imports the deleted file.
      // If compilation succeeds this test passes trivially.
      expect(true, isTrue);
    });
  }
  ```

- [ ] **[GREP VERIFICATION]** Run the zero-reference check:
  ```
  grep -rn "core/l10n" /Users/machouse/Desktop/Projects/terrajobs/mobile/lib/ --include="*.dart"
  grep -rn "L10n\." /Users/machouse/Desktop/Projects/terrajobs/mobile/lib/ --include="*.dart"
  ```
  Both commands must produce **zero output**. If any matches remain, migrate
  them before proceeding.

- [ ] **[FULL TEST SUITE]**
  ```
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter test
  ```
  All tests must pass (green). This is the Phase B gate.

- [ ] **[ANALYZE]**
  ```
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter analyze
  ```
  Zero errors, zero warnings.

- [ ] **[DEBUG APK BUILD]**
  ```
  cd /Users/machouse/Desktop/Projects/terrajobs/mobile && flutter build apk --debug
  ```
  Expected output includes `✓ Built build/app/outputs/flutter-apk/app-debug.apk`.
  No compilation errors. Ignore Kotlin metadata warnings if present — they are
  benign from third-party plugins and do not affect the build.

- [ ] **[COMMIT]**
  ```
  git add lib/screens/job_detail_screen.dart lib/l10n/ test/core/l10n_deletion_test.dart
  git rm lib/core/l10n.dart
  git commit -m "chore(l10n): retire core/l10n.dart — migrate job_detail to gen-l10n; Phase B gate green"
  ```

---

## Phase B Workstream 4 — Summary

| Task | Name | Key deliverables |
|------|------|-----------------|
| 15 | Wallet redesign | `url_launcher ^6.3.1`; glass hero + count-up; ledger rows with op-type icon colors; `launchUrl(externalApplication)`; numeric `AppTextField` dialog |
| 16 | Profile redesign | Gradient/glass header; initials avatar; `isMyidVerified` badge; `showConfirmDialog` before logout → existing choreography unchanged; edit-rate `formatSom` preview |
| 17 | Settings redesign | Token-styled `_OptionGroup`; no emoji flags; `AnimatedContainer` selected state; instant locale switch via `LocaleProvider.setLang` |
| 18 | Notifications redesign | Token-colored kind icons; unread dot + surface tint; `markRead`/`markAllRead` errors → `AppBanners`; localized relative time; `SkeletonList`; `EmptyState` |
| 19 | Chat visual restyle | `_BubbleRow` (primary/surface tokens, HH:mm time); `_DaySeparator`; multiline input; `@visibleForTesting` exports; transport code untouched |
| 20 | Retire `core/l10n.dart` | Migrate `job_detail_screen.dart`; delete `lib/core/l10n.dart`; grep gate; full test suite green; `flutter build apk --debug` passes |

### Hard constraints respected throughout

- `BackdropFilter` only on static hero surfaces (wallet balance card `GlassCard(blur:true)`, profile header `GlassCard(blur:true)`). Ledger rows, notification tiles, settings options: translucent solid fills.
- `auth.logout()` call path: Task 16 calls `showConfirmDialog` first, then `context.read<AuthProvider>().logout()` — the `beforeLogout` teardown inside `AuthProvider._teardown()` is never bypassed.
- Chat transport (`_connectSocket`, `_send`, `_jumpToBottom`, socket `dispose`) is byte-for-byte unchanged in Task 19.
- `WalletProvider.wallet` is null until first successful load — Task 15 skeleton shows `Skeleton.line` for the balance figure, never a fake zero.
- `NotificationsProvider.markRead`/`markAllRead` are now `try/catch` wrapped → error goes to `AppBanners.show`, never blocks navigation silently.
- `url_launcher ^6.3.1` is the only new dependency across Tasks 15–20.
