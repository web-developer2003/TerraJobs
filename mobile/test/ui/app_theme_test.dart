import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/tokens.dart';

void main() {
  testWidgets('AppTokens.of resolves from the light theme', (tester) async {
    late AppTokens tokens;
    late Brightness brightness;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Builder(builder: (context) {
        tokens = AppTokens.of(context);
        brightness = Theme.of(context).brightness;
        return const SizedBox.shrink();
      }),
    ));
    expect(tokens.primary, const Color(0xFF3C5BE2));
    // The brand blue is shared across modes, so `accent` is what pins the
    // resolved token set to the light palette.
    expect(tokens.accent, const Color(0xFF3C5BE2));
    expect(tokens.pageGradient, isNull);
    expect(brightness, Brightness.light);
  });

  testWidgets('AppTokens.of resolves from the dark theme', (tester) async {
    late AppTokens tokens;
    late Brightness brightness;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(builder: (context) {
        tokens = AppTokens.of(context);
        brightness = Theme.of(context).brightness;
        return const SizedBox.shrink();
      }),
    ));
    expect(tokens.primary, const Color(0xFF5B77F0));
    expect(tokens.accent, const Color(0xFF7C93FF));
    expect(tokens.pageGradient, isNotNull);
    expect(brightness, Brightness.dark);
  });

  test('brightness differs between the two themes', () {
    expect(AppTheme.light().brightness, Brightness.light);
    expect(AppTheme.dark().brightness, Brightness.dark);
  });

  test('text theme is Manrope with a variable wght axis', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final body = theme.textTheme.bodyMedium!;
      expect(body.fontFamily, 'Manrope');
      expect(body.fontVariations, isNotEmpty);
      expect(body.fontVariations!.single.axis, 'wght');
      expect(theme.textTheme.titleLarge!.fontFamily, 'Manrope');
    }
  });

  test('page transitions are Cupertino on Android and iOS', () {
    final builders = AppTheme.light().pageTransitionsTheme.builders;
    expect(builders[TargetPlatform.android],
        isA<CupertinoPageTransitionsBuilder>());
    expect(
        builders[TargetPlatform.iOS], isA<CupertinoPageTransitionsBuilder>());
  });

  test('scaffold background comes from tokens', () {
    expect(AppTheme.light().scaffoldBackgroundColor,
        AppTokens.light.pageBackground);
    expect(AppTheme.dark().scaffoldBackgroundColor,
        AppTokens.dark.pageBackground);
  });
}
