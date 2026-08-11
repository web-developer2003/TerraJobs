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
  /// Sentinel object for [copyWith] to distinguish "no pageGradient passed"
  /// from "pageGradient: null passed" (to allow clearing the gradient).
  static const Object _unsetGradient = Object();
  const AppTokens({
    required this.pageBackground,
    required this.pageGradient,
    required this.surface,
    required this.surfaceStrong,
    required this.surfaceSheet,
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

  /// OPAQUE fill for modal surfaces (bottom sheets, dialogs). [surface] and
  /// [surfaceStrong] are translucent glass meant to sit on the solid page
  /// background; a modal floats over arbitrary content, so reusing them makes
  /// dark-mode sheets ~88% see-through and unreadable. Always use this for a
  /// sheet/dialog body.
  final Color surfaceSheet;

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

  // Palette aligned with the TerraJobs website (globals.css): brand #3C5BE2 on
  // a soft blue-tinted light surface.
  static const AppTokens light = AppTokens(
    pageBackground: Color(0xFFF3F6FE), // website --surface
    pageGradient: null,
    surface: Color(0xD9FFFFFF), // white @ 85% glass card
    surfaceStrong: Color(0xEBFFFFFF), // white @ 92%
    surfaceSheet: Color(0xFFFFFFFF), // opaque — modal sheets/dialogs
    border: Color(0xFFE2E8F7), // website --border
    primary: Color(0xFF3C5BE2), // website --brand
    accent: Color(0xFF3C5BE2),
    textPrimary: Color(0xFF0A0F1E), // website --foreground
    textSecondary: Color(0xFF5A6478), // website --muted
    textMuted: Color(0xFF8B95AD),
    success: Color(0xFF12B76A),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
    info: Color(0xFF3B82F6),
  );

  // Website dark mode: navy-tinted (not pure black), brand-blue accents.
  static const AppTokens dark = AppTokens(
    pageBackground: Color(0xFF070B17), // website dark --background
    // Subtle navy sweep through the website's dark surface tones for depth.
    pageGradient: LinearGradient(
      begin: Alignment(-0.26, -1.0),
      end: Alignment(0.26, 1.0),
      stops: [0.0, 0.55, 1.0],
      colors: [Color(0xFF070B17), Color(0xFF131C42), Color(0xFF05070E)],
    ),
    surface: Color(0x12FFFFFF), // white @ 7%
    surfaceStrong: Color(0x1FFFFFFF), // white @ 12%
    surfaceSheet: Color(0xFF131C42), // website dark --surface-2 (opaque modal)
    border: Color(0x2E97A2C4), // website dark --border rgba(151,162,196,.18)
    primary: Color(0xFF5B77F0), // website dark --brand-strong
    accent: Color(0xFF7C93FF), // website dark --brand-text
    textPrimary: Color(0xFFF2F5FF), // website dark --foreground
    textSecondary: Color(0xFF97A2C4), // website dark --muted
    textMuted: Color(0x8F97A2C4),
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
    Object? pageGradient = _unsetGradient,
    Color? surface,
    Color? surfaceStrong,
    Color? surfaceSheet,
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
      pageGradient: identical(pageGradient, _unsetGradient)
          ? this.pageGradient
          : pageGradient as Gradient?,
      surface: surface ?? this.surface,
      surfaceStrong: surfaceStrong ?? this.surfaceStrong,
      surfaceSheet: surfaceSheet ?? this.surfaceSheet,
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
      surfaceSheet: Color.lerp(surfaceSheet, other.surfaceSheet, t)!,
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
