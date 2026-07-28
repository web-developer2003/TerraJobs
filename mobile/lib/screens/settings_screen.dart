import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../l10n/gen/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../providers/locale_provider.dart';
import '../providers/notification_settings_provider.dart';
import '../providers/theme_provider.dart';
import '../ui/components/app_banner.dart';
import '../ui/motion.dart';
import '../ui/tokens.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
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
          const SizedBox(height: 8),
          // ── Notifications (Phase F #6) ───────────────────────────────
          _SectionHeader(label: t.settingsNotifications),
          const NotificationSettingsSection(),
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

/// Per-category push switches (contract #5).
///
/// Owns a **screen-scoped** [NotificationSettingsProvider] built from the
/// session's ApiClient — nothing is registered app-globally, so the GET only
/// ever fires when this section is on screen. Toggles are optimistic and
/// revert (with a banner) if the PATCH fails.
class NotificationSettingsSection extends StatefulWidget {
  const NotificationSettingsSection({super.key});

  @override
  State<NotificationSettingsSection> createState() =>
      _NotificationSettingsSectionState();
}

class _NotificationSettingsSectionState
    extends State<NotificationSettingsSection> {
  late final NotificationSettingsProvider _prefs;

  @override
  void initState() {
    super.initState();
    _prefs = NotificationSettingsProvider(context.read<AuthProvider>().api);
    _prefs.load();
  }

  @override
  void dispose() {
    _prefs.dispose();
    super.dispose();
  }

  Future<void> _toggle(String key, bool value) async {
    final t = AppLocalizations.of(context);
    try {
      await _prefs.setKey(key, value);
    } on NetworkException {
      AppBanners.show(title: t.loginNetworkError);
    } on ApiTimeoutException {
      AppBanners.show(title: t.loginTimeoutError);
    } catch (_) {
      AppBanners.show(title: t.notifSettingsSaveError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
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
      child: ListenableBuilder(
        listenable: _prefs,
        builder: (context, _) {
          if (_prefs.loading) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          if (_prefs.error != null) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.notifSettingsError,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: tok.textSecondary)),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _prefs.load,
                    child: Text(t.commonRetry),
                  ),
                ],
              ),
            );
          }
          // The tiles need a Material *below* the decorated container so
          // their ink/overlay is painted where it is visible.
          return Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                SwitchListTile(
                  value: _prefs.chat,
                  title: Text(t.notifChat),
                  secondary: Icon(Icons.chat_bubble_outline,
                      size: 20, color: tok.textSecondary),
                  onChanged: (v) => _toggle('chat', v),
                ),
                SwitchListTile(
                  value: _prefs.offers,
                  title: Text(t.notifOffers),
                  secondary: Icon(Icons.local_offer_outlined,
                      size: 20, color: tok.textSecondary),
                  onChanged: (v) => _toggle('offers', v),
                ),
                SwitchListTile(
                  value: _prefs.jobStatus,
                  title: Text(t.notifJobStatus),
                  secondary: Icon(Icons.work_history_outlined,
                      size: 20, color: tok.textSecondary),
                  onChanged: (v) => _toggle('job_status', v),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    t.notifSettingsFooter,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: tok.textMuted),
                  ),
                ),
              ],
            ),
          );
        },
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
                  ? Border.all(color: tok.primary.withValues(alpha: 0.3))
                  : null,
            ),
            child: InkWell(
              onTap: () => onChanged(o.value),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Icon(o.icon,
                      size: 20,
                      color: selected ? tok.primary : tok.textSecondary),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      o.label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                        color: selected ? tok.primary : tok.textPrimary,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_rounded, size: 18, color: tok.primary),
                ]),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
