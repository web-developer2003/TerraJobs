import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/tokens.dart';

void main() {
  group('jobStatusColor', () {
    test('maps every job status to its semantic token (light)', () {
      const t = AppTokens.light;
      expect(t.jobStatusColor('posted'), t.info);
      expect(t.jobStatusColor('attached'), t.warning);
      expect(t.jobStatusColor('in_progress'), t.primary);
      expect(t.jobStatusColor('proof_uploaded'), t.accent);
      expect(t.jobStatusColor('completed'), t.success);
      expect(t.jobStatusColor('cancelled'), t.textMuted);
      expect(t.jobStatusColor('disputed'), t.danger);
      expect(t.jobStatusColor('expired'), t.textMuted);
      expect(t.jobStatusColor('unknown_future_status'), t.textMuted);
    });

    test('maps against the dark palette too', () {
      const t = AppTokens.dark;
      expect(t.jobStatusColor('in_progress'), t.primary);
      expect(t.jobStatusColor('proof_uploaded'), t.accent);
      expect(t.jobStatusColor('disputed'), t.danger);
    });
  });

  group('lerp', () {
    test('midpoint blends color fields channel-wise', () {
      final mid = AppTokens.light.lerp(AppTokens.dark, 0.5);
      expect(mid.primary,
          Color.lerp(AppTokens.light.primary, AppTokens.dark.primary, 0.5));
      expect(
          mid.pageBackground,
          Color.lerp(AppTokens.light.pageBackground,
              AppTokens.dark.pageBackground, 0.5));
      expect(
          mid.textPrimary,
          Color.lerp(
              AppTokens.light.textPrimary, AppTokens.dark.textPrimary, 0.5));
      expect(mid.border,
          Color.lerp(AppTokens.light.border, AppTokens.dark.border, 0.5));
      expect(mid.pageGradient,
          Gradient.lerp(null, AppTokens.dark.pageGradient, 0.5));
    });

    test('t=0 keeps start values; non-AppTokens other returns this', () {
      expect(AppTokens.light.lerp(AppTokens.dark, 0).primary,
          AppTokens.light.primary);
      expect(AppTokens.light.lerp(null, 0.5), same(AppTokens.light));
    });
  });

  group('copyWith', () {
    test('overrides only the given fields', () {
      final t = AppTokens.light.copyWith(primary: const Color(0xFF123456));
      expect(t.primary, const Color(0xFF123456));
      expect(t.surface, AppTokens.light.surface);
      expect(t.accent, AppTokens.light.accent);
      expect(t.danger, AppTokens.light.danger);
    });

    test('can clear pageGradient to null', () {
      final cleared = AppTokens.dark.copyWith(pageGradient: null);
      expect(cleared.pageGradient, isNull);
    });
  });

  test('modes carry the contract palette', () {
    // Palette is locked to the terrajobs-website tokens (app/globals.css):
    // brand #3C5BE2 on a light blue-tinted page; navy #070B17 in dark with the
    // lighter brand tints that keep AA contrast there.
    expect(AppTokens.light.pageBackground, const Color(0xFFF3F6FE));
    expect(AppTokens.light.pageGradient, isNull);
    expect(AppTokens.light.primary, const Color(0xFF3C5BE2));
    expect(AppTokens.light.accent, const Color(0xFF3C5BE2));
    expect(AppTokens.dark.pageBackground, const Color(0xFF070B17));
    expect(AppTokens.dark.pageGradient, isA<LinearGradient>());
    expect(AppTokens.dark.primary, const Color(0xFF5B77F0));
    expect(AppTokens.dark.accent, const Color(0xFF7C93FF));
    expect(AppMode.values, hasLength(2));
  });

  test('dark mode keeps accent readable against primary', () {
    // Dark surfaces paint accent text and marks over brand fills, so the two
    // must stay apart there. Light mode deliberately maps both to the
    // website's --brand; that collapse is safe now the logo mark is an asset
    // rather than accent-on-primary vector strokes, but it does make the
    // in_progress and proof_uploaded status chips share a colour.
    expect(AppTokens.dark.accent, isNot(AppTokens.dark.primary));
  });
}
