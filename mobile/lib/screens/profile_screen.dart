// mobile/lib/screens/profile_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../core/format.dart';
import '../l10n/gen/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/app_text_field.dart';
import '../ui/components/confirm_dialog.dart';
import '../ui/components/glass_card.dart';
import '../ui/tokens.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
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
      body: Column(
        children: [
          // Glass header — pinned above the scroll (not a ListView child),
          // matching WalletScreen's hero pattern: GlassCard(blur: true) is
          // only within the static-surface perf budget (spec §2.5) if it
          // never scrolls.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: GlassCard(
              blur: true,
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundColor: tok.primary.withValues(alpha: 0.15),
                    child: Text(
                      initials,
                      style: theme.textTheme.displaySmall
                          ?.copyWith(color: tok.primary),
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
                      border:
                          Border.all(color: tok.primary.withValues(alpha: 0.25)),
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
          ),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                // ── Worker stats ──────────────────────────────────────────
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
                  const SizedBox(height: 8),
                ],

                // ── Settings shortcut ─────────────────────────────────────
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

                // ── Log out ────────────────────────────────────────────────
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
          ),
        ],
      ),
    );
  }

  // Logout: confirm first, then call the EXISTING choreography exactly —
  // AuthProvider.logout() runs beforeLogout teardown (push unregister,
  // realtime disconnect) before clearing tokens. Never reimplement any of
  // that here.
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
    await showDialog(
      context: context,
      builder: (ctx) =>
          _EditRateDialog(controller: controller, t: t, lang: lang),
    );
    controller.dispose();
  }
}

// Reusable profile row tile (translucent fill, no blur — perf budget §2.5).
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
  bool _busy = false;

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

  Future<void> _save() async {
    final v = double.tryParse(widget.controller.text);
    if (v == null || v <= 0) return;

    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().updateWorkerProfile({'daily_rate': v});
      if (mounted) Navigator.pop(context);
    } on NetworkException {
      if (mounted) AppBanners.show(title: widget.t.loginNetworkError);
    } on ApiTimeoutException {
      if (mounted) AppBanners.show(title: widget.t.loginTimeoutError);
    } on ApiException catch (e) {
      if (mounted) AppBanners.show(title: e.message);
    } catch (e) {
      if (mounted) AppBanners.show(title: e.toString());
    }
    if (mounted) setState(() => _busy = false);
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
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppTokens.of(context).textSecondary)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(t.profileEditRateCancel),
        ),
        AppButton.primary(
          loading: _busy,
          onPressed: _busy ? null : _save,
          label: t.profileEditRateSave,
        ),
      ],
    );
  }
}
