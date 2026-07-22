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

  static const AppTokens light = AppTokens(
    pageBackground: Color(0xFFEEF2F6),
    pageGradient: null,
    surface: Color(0xD9FFFFFF), // white @ 85%
    surfaceStrong: Color(0xEBFFFFFF), // white @ 92%
    surfaceSheet: Color(0xFFFFFFFF), // opaque — modal sheets/dialogs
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
    // Opaque lifted midnight-purple — modal sheets/dialogs. Roughly
    // surfaceStrong composited over pageBackground, nudged toward the aurora.
    surfaceSheet: Color(0xFF1D1839),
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
