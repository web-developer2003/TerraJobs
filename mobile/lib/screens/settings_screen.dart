import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/gen/app_localizations.dart';
import '../providers/locale_provider.dart';
import '../providers/theme_provider.dart';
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
