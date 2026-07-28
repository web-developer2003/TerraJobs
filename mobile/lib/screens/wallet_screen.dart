// mobile/lib/screens/wallet_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api_exception.dart';
import '../core/format.dart';
import '../l10n/gen/app_localizations.dart';
import '../models/wallet.dart';
import '../providers/wallet_provider.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/app_text_field.dart';
import '../ui/components/empty_state.dart';
import '../ui/components/glass_card.dart';
import '../ui/components/skeleton.dart';
import '../ui/tokens.dart';

/// Opens [url] in the system browser/app. Indirection over the top-level
/// [launchUrl] function so widget tests can substitute a fake without a
/// live platform channel (url_launcher is the only new dependency this
/// screen introduces — no extra test-only package is pulled in).
Future<bool> defaultUrlLauncher(Uri url, {LaunchMode mode = LaunchMode.platformDefault}) =>
    launchUrl(url, mode: mode);

@visibleForTesting
Future<bool> Function(Uri url, {LaunchMode mode}) urlLauncherOverride = defaultUrlLauncher;

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  /// Single busy flag: this screen has exactly one async action (top-up),
  /// mirroring JobDetailScreen's per-action busy pattern at n=1.
  bool _topUpBusy = false;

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

  Future<void> _retryLedger() => context.read<WalletProvider>().loadLedger();

  Future<void> _topUp() async {
    final t = AppLocalizations.of(context);
    final wallet = context.read<WalletProvider>();
    final amount = await showDialog<double>(
      context: context,
      builder: (_) => const _TopUpDialog(),
    );
    if (amount == null || !mounted) return;

    setState(() => _topUpBusy = true);
    try {
      final url = await wallet.startTopUp(amount, 'click');
      final uri = Uri.tryParse(url);
      final launched = uri != null &&
          await urlLauncherOverride(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        if (mounted) AppBanners.show(title: t.walletTopUpError, body: url);
      }
    } on NetworkException {
      if (mounted) AppBanners.show(title: t.loginNetworkError);
    } on ApiTimeoutException {
      if (mounted) AppBanners.show(title: t.loginTimeoutError);
    } on ApiException catch (e) {
      if (mounted) AppBanners.show(title: e.message);
    } catch (e) {
      if (mounted) AppBanners.show(title: t.walletTopUpError, body: e.toString());
    } finally {
      if (mounted) setState(() => _topUpBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final wp = context.watch<WalletProvider>();
    final w = wp.wallet;

    // First load, nothing to show yet: a single full-page skeleton — no
    // glass hero card until there is real (or errored-out) state to render.
    if (wp.loading && w == null) {
      return Scaffold(
        appBar: AppBar(title: Text(t.walletTitle)),
        body: const SkeletonList(itemCount: 6, itemHeight: 84),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(t.walletTitle)),
      body: Column(
        children: [
          // Hero balance card — pinned above the scroll (not a ListView
          // child): its GlassCard(blur: true) is only within the static
          // surface perf budget (spec §2.5) if it never scrolls.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _HeroBalanceCard(
              wallet: w,
              busy: _topUpBusy,
              onTopUp: _topUpBusy ? null : _topUp,
            ),
          ),

          // Wallet-load error — a separate channel from the ledger error
          // below, so a failed history fetch can never masquerade as a
          // balance failure (and vice versa). Lives alongside the hero
          // (also pinned) since it describes the balance, not the history.
          if (wp.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _InlineError(message: wp.error!, onRetry: _load),
            ),

          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                children: [
                  Text(t.walletHistory, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),

                  if (wp.ledgerLoading && wp.ledger.isEmpty)
                    const SkeletonList(itemCount: 5, itemHeight: 64, shrinkWrap: true)
                  else if (wp.ledgerError != null && wp.ledger.isEmpty)
                    _LedgerErrorBlock(message: wp.ledgerError!, onRetry: _retryLedger)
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
                        )),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static IconData _iconFor(String type) => switch (type) {
        'topup' => Icons.arrow_downward_rounded,
        'reserve' => Icons.lock_outline_rounded,
        'capture' => Icons.arrow_upward_rounded,
        'release' => Icons.lock_open_rounded,
        'refund' => Icons.undo_rounded,
        _ => Icons.swap_horiz_rounded,
      };

  static String _labelFor(String type, AppLocalizations t) => switch (type) {
        'topup' => t.walletTypeTopup,
        'reserve' => t.walletTypeReserve,
        'capture' => t.walletTypeCapture,
        'release' => t.walletTypeRelease,
        'refund' => t.walletTypeRefund,
        _ => type,
      };
}

// ── Hero balance card ────────────────────────────────────────────────────
//
// GlassCard(blur: true) — pinned outside the scrolling ledger list (see
// WalletScreen.build), a genuinely static surface as required by the perf
// budget (spec §2.5). The balance figure is a count-up
// TweenAnimationBuilder that only runs once real wallet data exists;
// whenever [wallet] is null (still loading, or a failed load) we render a
// skeleton placeholder instead of formatting a fake "0 so'm" — the provider
// contract keeps `wallet` null until the first successful fetch, and the UI
// must respect that.
class _HeroBalanceCard extends StatelessWidget {
  const _HeroBalanceCard({
    required this.wallet,
    required this.busy,
    required this.onTopUp,
  });

  final Wallet? wallet;
  final bool busy;
  final VoidCallback? onTopUp;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final tok = AppTokens.of(context);
    final theme = Theme.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final w = wallet;

    return GlassCard(
      blur: true,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.walletAvailableBalance,
            style: theme.textTheme.bodySmall?.copyWith(color: tok.textSecondary),
          ),
          const SizedBox(height: 8),
          if (w == null)
            const _BalanceSkeleton()
          else
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: w.available),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => Text(
                formatSom(value, lang),
                style: theme.textTheme.displaySmall?.copyWith(color: tok.textPrimary),
              ),
            ),
          const SizedBox(height: 8),
          if (w != null)
            Row(children: [
              Icon(Icons.lock_outline, size: 14, color: tok.textMuted),
              const SizedBox(width: 4),
              Text(
                '${t.walletReserved}: ${formatSom(w.reserved, lang)}',
                style: theme.textTheme.bodySmall?.copyWith(color: tok.textMuted),
              ),
            ]),
          const SizedBox(height: 20),
          AppButton.primary(
            label: t.walletTopUp,
            icon: Icons.add_rounded,
            loading: busy,
            onPressed: onTopUp,
          ),
        ],
      ),
    );
  }
}

/// Skeleton placeholder for the balance figure while it is unknown (either
/// still loading, or after a failed load — never a fake zero).
class _BalanceSkeleton extends StatelessWidget {
  const _BalanceSkeleton();
  @override
  Widget build(BuildContext context) => const Skeleton.line(height: 36, width: 180);
}

/// Inline, non-blurred wallet-balance error with a retry action (perf
/// budget §2.5 — no blur off the static hero surface). Mirrors
/// [_LedgerErrorBlock]'s retry affordance so a failed balance fetch is as
/// recoverable as a failed history fetch.
class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final tok = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tok.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tok.danger.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tok.danger)),
          const SizedBox(height: 8),
          SizedBox(
            width: 140,
            child: AppButton.secondary(
              label: t.commonRetry,
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
          ),
        ],
      ),
    );
  }
}

/// Ledger-history error block with its own retry — driven by
/// [WalletProvider.ledgerError], independent of the wallet-balance error.
class _LedgerErrorBlock extends StatelessWidget {
  const _LedgerErrorBlock({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final tok = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tok.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tok.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.cloud_off_outlined, size: 18, color: tok.danger),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: tok.textSecondary)),
            ),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            width: 140,
            child: AppButton.secondary(
              label: t.jobDetailRetry,
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
          ),
        ],
      ),
    );
  }
}

// One ledger row — translucent fill, no blur (perf budget §2.5).
class _LedgerRow extends StatelessWidget {
  const _LedgerRow({
    required this.entry,
    required this.label,
    required this.icon,
  });
  final LedgerEntry entry;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tok = AppTokens.of(context);
    final theme = Theme.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final type = entry.type;
    final note = entry.note;
    final iconColor = switch (type) {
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
              if (note.isNotEmpty)
                Text(note,
                    style: theme.textTheme.bodySmall?.copyWith(color: tok.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        Text(
          formatSom(entry.amount, lang),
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
    final t = AppLocalizations.of(context);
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
