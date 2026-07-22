import 'package:flutter/cupertino.dart';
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
      // Modals float over arbitrary content, so they must be OPAQUE — the
      // translucent glass tokens (surface/surfaceStrong) are only readable on
      // top of the solid page background. Sheets that draw their own container
      // still pass backgroundColor: Colors.transparent explicitly.
      //
      // Deliberately NO `showDragHandle: true` here: a global default adds the
      // framework handle (plus a 48px top inset) to EVERY modal: it
      // double-stacks with the filter sheet's own hand-drawn grab handle and
      // leaves a handle floating over the bare scrim on the sheets that pass
      // `backgroundColor: Colors.transparent` and draw their own container.
      // Sheets that want a handle draw or request it themselves.
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.surfaceSheet,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: t.surfaceSheet,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surfaceSheet,
        surfaceTintColor: Colors.transparent,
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
