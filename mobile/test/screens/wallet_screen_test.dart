// mobile/test/screens/wallet_screen_test.dart
//
// Task 15 (Wallet redesign): failing-first tests pinning the restyled
// screen — glass hero balance card with count-up, skeleton/error states
// driven by the provider's split loading/error channels (wallet vs
// ledger), op-type ledger icons, and the numeric top-up dialog. The
// hero balance must NEVER render a fake "0 so'm" while `wallet` is null
// (provider contract: wallet stays null until the first successful load).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode;

import 'package:terrajobs/core/api_exception.dart';
import 'package:terrajobs/core/app_keys.dart';
import 'package:terrajobs/core/format.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/wallet.dart';
import 'package:terrajobs/providers/wallet_provider.dart';
import 'package:terrajobs/screens/wallet_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';
import 'package:terrajobs/ui/components/app_button.dart';
import 'package:terrajobs/ui/components/app_text_field.dart';
import 'package:terrajobs/ui/components/glass_card.dart';
import 'package:terrajobs/ui/components/skeleton.dart';

import '../helpers/test_stubs.dart';

// ---------------------------------------------------------------------------
// Controllable fake WalletProvider — overrides the getters WalletProvider
// exposes (loading/ledgerLoading/error/ledgerError are backed by private
// fields in the real class, so a subclass can only reach them via the
// public getter surface) and no-ops load()/loadLedger() so tests fully
// control the rendered state without touching the network.
// ---------------------------------------------------------------------------
class FakeWalletProvider extends WalletProvider {
  FakeWalletProvider() : super(fakeApiClient());

  bool fakeLoading = false;
  bool fakeLedgerLoading = false;
  String? fakeError;
  String? fakeLedgerError;

  int loadCalls = 0;
  int loadLedgerCalls = 0;

  /// Set by tests to control startTopUp's result/failure.
  String topUpUrl = 'https://pay.example.com/session/abc';
  Object? topUpThrows;
  int startTopUpCalls = 0;
  double? lastTopUpAmount;

  @override
  bool get loading => fakeLoading;
  @override
  bool get ledgerLoading => fakeLedgerLoading;
  @override
  String? get error => fakeError;
  @override
  String? get ledgerError => fakeLedgerError;

  @override
  Future<void> load() async {
    loadCalls++;
  }

  @override
  Future<void> loadLedger() async {
    loadLedgerCalls++;
  }

  @override
  Future<String> startTopUp(double amount, String provider) async {
    startTopUpCalls++;
    lastTopUpAmount = amount;
    if (topUpThrows != null) throw topUpThrows!;
    return topUpUrl;
  }
}

Widget _wrap(
  FakeWalletProvider provider, {
  Locale locale = const Locale('uz'),
  ThemeData? theme,
}) {
  return MultiProvider(
    providers: [ChangeNotifierProvider<WalletProvider>.value(value: provider)],
    child: MaterialApp(
      // Wire the global navigatorKey so AppBanners.show() can reach the
      // overlay (same pattern as login_screen_test.dart).
      navigatorKey: navigatorKey,
      theme: theme ?? AppTheme.light(),
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const WalletScreen(),
    ),
  );
}

Wallet _wallet({double available = 125000, double reserved = 15000}) =>
    Wallet(available: available, reserved: reserved, total: available + reserved, meetsMinimum: true);

LedgerEntry _entry({
  int id = 1,
  String type = 'topup',
  double amount = 50000,
  String note = '',
}) =>
    LedgerEntry(id: id, type: type, amount: amount, note: note, createdAt: '2026-07-01T10:00:00Z');

void main() {
  setUp(() {
    AppBanners.resetForTest();
  });

  // ── 1. Skeleton while loading, no fake balance card ──────────────────────
  testWidgets('walletScreen_showsSkeletonList_whileLoading', (tester) async {
    final provider = FakeWalletProvider()..fakeLoading = true;
    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    expect(find.byType(SkeletonList), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is GlassCard && w.blur == true),
      findsNothing,
    );
  });

  // ── 1b. Nested ledger skeleton must not throw an unbounded-height error ──
  // Reviewer repro: wallet already loaded (loading=false, wallet!=null) but
  // the ledger fetch just kicked off (ledgerLoading=true, ledger=[]) — the
  // exact state _load() produces on every screen open (load() resolves,
  // then loadLedger() sets ledgerLoading=true + notifyListeners before its
  // own network await) and on every pull-to-refresh.
  testWidgets('walletScreen_ledgerSkeleton_duringLoad_doesNotThrow', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet()
      ..fakeLedgerLoading = true
      ..ledger = [];
    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(SkeletonList), findsOneWidget);
  });

  // ── 2. Glass hero card shows the formatted balance once loaded ──────────
  testWidgets('walletScreen_showsGlassHeroCard_withBalance', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet(available: 125000, reserved: 15000);
    await tester.pumpWidget(_wrap(provider));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000)); // let count-up settle

    expect(
      find.byWidgetPredicate((w) => w is GlassCard && w.blur == true),
      findsOneWidget,
    );
    expect(find.text(formatSom(125000, 'uz')), findsOneWidget);
  });

  // ── 3. Count-up animation widget present in the hero ─────────────────────
  testWidgets('walletScreen_countUpAnimation_endValueMatchesBalance',
      (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet(available: 90000, reserved: 0);
    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text(formatSom(90000, 'uz')), findsOneWidget);
  });

  // ── 4. Ledger row shows the op-type icon ──────────────────────────────────
  testWidgets('walletScreen_ledgerRow_hasOpTypeIcon', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet()
      ..ledger = [_entry(type: 'topup')];
    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
  });

  // ── 5. Wallet-load error surfaces as visible text, no crash ───────────────
  testWidgets('walletScreen_errorState_showsBanner', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..fakeError = 'Network unreachable'
      ..wallet = null;
    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    expect(find.textContaining('Network unreachable'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // No fake zero: the balance area must not render a formatted 0.
    expect(find.text(formatSom(0, 'uz')), findsNothing);
  });

  // ── 6. Top-up dialog: numeric AppTextField ────────────────────────────────
  testWidgets('walletScreen_topUpDialog_acceptsNumericInput', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet();
    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    await tester.tap(find.byType(AppButton).first);
    await tester.pump();

    expect(find.byType(AlertDialog), findsOneWidget);
    final field = tester.widget<AppTextField>(find.byType(AppTextField));
    expect(field.keyboardType, TextInputType.number);
    expect(field.inputFormatters, isNotNull);
    expect(
      field.inputFormatters!.any((f) => f is FilteringTextInputFormatter),
      isTrue,
    );
  });

  // ── 7. No wallet, no error, ledger already loaded/empty → EmptyState ─────
  testWidgets('walletScreen_ledgerEmpty_showsEmptyState', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet()
      ..fakeLedgerLoading = false
      ..ledger = [];
    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    final loc = AppLocalizations.of(tester.element(find.byType(WalletScreen)));
    expect(find.text(loc.walletEmpty), findsOneWidget);
  });

  // ── 8. Ledger error uses ledgerError, independent of wallet error ────────
  testWidgets('walletScreen_ledgerError_usesLedgerErrorChannel', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet() // wallet loaded fine
      ..fakeError = null // no wallet error
      ..fakeLedgerLoading = false
      ..fakeLedgerError = 'Could not load history'
      ..ledger = [];
    await tester.pumpWidget(_wrap(provider));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000)); // let count-up settle

    // Balance renders normally (wallet-level error channel is clean) —
    // the ledger error must NOT block or fake the wallet balance.
    expect(find.text(formatSom(125000, 'uz')), findsOneWidget);
    expect(find.textContaining('Could not load history'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // ── 9. Top-up success launches externally via the injected wrapper ───────
  testWidgets('walletScreen_topUp_launchesExternalUrl', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet()
      ..topUpUrl = 'https://pay.example.com/session/xyz';

    Uri? capturedUri;
    LaunchMode? capturedMode;
    urlLauncherOverride = (url, {mode = LaunchMode.platformDefault}) async {
      capturedUri = url;
      capturedMode = mode;
      return true;
    };
    addTearDown(() => urlLauncherOverride = defaultUrlLauncher);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    await tester.tap(find.byType(AppButton).first);
    await tester.pump();

    await tester.enterText(find.byType(TextField), '75000');
    await tester.tap(find.byType(FilledButton));
    await tester.pump(); // pop dialog, resolve showDialog future
    await tester.pump(); // await startTopUp resolves
    await tester.pump(); // await urlLauncherOverride resolves

    expect(provider.startTopUpCalls, 1);
    expect(provider.lastTopUpAmount, 75000);
    expect(capturedUri, Uri.parse('https://pay.example.com/session/xyz'));
    expect(capturedMode, LaunchMode.externalApplication);
  });

  // ── 10. Top-up typed ApiException surfaces via AppBanners ────────────────
  testWidgets('walletScreen_topUp_apiError_showsBanner', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet()
      ..topUpThrows = const ApiRequestException('Minimum top-up is 10000');

    urlLauncherOverride = (url, {mode = LaunchMode.platformDefault}) async => true;
    addTearDown(() => urlLauncherOverride = defaultUrlLauncher);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    await tester.tap(find.byType(AppButton).first);
    await tester.pump();
    await tester.tap(find.byType(FilledButton)); // accept default amount
    await tester.pump(); // pop dialog, resolve showDialog future
    await tester.pump(); // await startTopUp throws
    await tester.pump(const Duration(milliseconds: 300)); // banner slide-in

    expect(find.textContaining('Minimum top-up is 10000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // ── 11. Top-up: launcher returning false surfaces the generic error ──────
  testWidgets('walletScreen_topUp_launchFails_showsErrorBanner', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet();

    urlLauncherOverride = (url, {mode = LaunchMode.platformDefault}) async => false;
    addTearDown(() => urlLauncherOverride = defaultUrlLauncher);

    await tester.pumpWidget(_wrap(provider));
    await tester.pump();

    await tester.tap(find.byType(AppButton).first);
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pump(); // pop dialog, resolve showDialog future
    await tester.pump(); // await startTopUp resolves
    await tester.pump(const Duration(milliseconds: 300)); // banner slide-in

    final loc = AppLocalizations.of(tester.element(find.byType(WalletScreen)));
    expect(find.textContaining(loc.walletTopUpError), findsOneWidget);
  });

  // ── 12. Renders without crashing in dark mode / other locales ────────────
  testWidgets('walletScreen_rendersInDarkMode_noException', (tester) async {
    final provider = FakeWalletProvider()
      ..fakeLoading = false
      ..wallet = _wallet()
      ..ledger = [_entry(type: 'capture', note: 'Job #4')];
    await tester.pumpWidget(_wrap(provider, theme: AppTheme.dark()));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    testWidgets('walletScreen_localizes_${locale.languageCode}', (tester) async {
      final provider = FakeWalletProvider()
        ..fakeLoading = false
        ..wallet = _wallet()
        ..ledger = [_entry(type: 'refund')];
      await tester.pumpWidget(_wrap(provider, locale: locale));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));

      final loc =
          AppLocalizations.of(tester.element(find.byType(WalletScreen)));
      expect(find.text(loc.walletTitle), findsOneWidget);
      expect(find.text(loc.walletTypeRefund), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
