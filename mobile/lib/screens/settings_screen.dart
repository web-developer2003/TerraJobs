import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../providers/locale_provider.dart';
import '../providers/theme_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final locale = context.watch<LocaleProvider>();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(L10n.t(context, 'settings'))),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          // ---- Appearance ----------------------------------------
          _SectionHeader(label: L10n.t(context, 'appearance')),
          _PickerTile<ThemeMode>(
            icon: Icons.brightness_6_outlined,
            label: L10n.t(context, 'appearance'),
            value: theme.mode,
            options: [
              _Opt(ThemeMode.system, L10n.t(context, 'theme_system'),
                  Icons.brightness_auto_outlined),
              _Opt(ThemeMode.light, L10n.t(context, 'theme_light'),
                  Icons.light_mode_outlined),
              _Opt(ThemeMode.dark, L10n.t(context, 'theme_dark'),
                  Icons.dark_mode_outlined),
            ],
            onChanged: theme.setMode,
          ),

          const SizedBox(height: 8),
          // ---- Language ------------------------------------------
          _SectionHeader(label: L10n.t(context, 'language')),
          _PickerTile<String>(
            icon: Icons.language_outlined,
            label: L10n.t(context, 'language'),
            value: locale.lang,
            options: [
              _Opt('en', L10n.t(context, 'lang_en'), null, flag: '🇬🇧'),
              _Opt('uz', L10n.t(context, 'lang_uz'), null, flag: '🇺🇿'),
              _Opt('ru', L10n.t(context, 'lang_ru'), null, flag: '🇷🇺'),
            ],
            onChanged: locale.setLang,
          ),

          const SizedBox(height: 24),
          // Footer hint
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Preferences are saved on this device.',
              style: TextStyle(fontSize: 12, color: scheme.outline),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _Opt<T> {
  const _Opt(this.value, this.label, this.icon, {this.flag});
  final T value;
  final String label;
  final IconData? icon;
  final String? flag;
}

class _PickerTile<T> extends StatelessWidget {
  const _PickerTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final T value;
  final List<_Opt<T>> options;
  final void Function(T) onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: options.map((o) {
          final selected = o.value == value;
          return InkWell(
            onTap: () => onChanged(o.value),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: selected ? scheme.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  if (o.flag != null)
                    Text(o.flag!, style: const TextStyle(fontSize: 22))
                  else if (o.icon != null)
                    Icon(o.icon,
                        color: selected ? scheme.onPrimary : scheme.onSurface),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      o.label,
                      style: TextStyle(
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                          color: selected ? scheme.onPrimary : scheme.onSurface),
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_rounded, color: scheme.onPrimary),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
