import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/app_keys.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';
import 'package:terrajobs/ui/motion.dart';

Future<void> pumpHost(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(
    navigatorKey: navigatorKey,
    theme: AppTheme.light(),
    home: const Scaffold(body: SizedBox.shrink()),
  ));
}

void main() {
  setUp(AppBanners.resetForTest);

  testWidgets('shows a banner and auto-dismisses after 4 seconds',
      (tester) async {
    await pumpHost(tester);
    AppBanners.show(title: 'Yangi taklif', body: 'Sizga ish taklif qilindi');
    await tester.pump(); // insert overlay entry
    await tester.pump(const Duration(milliseconds: 300)); // slide-in done
    expect(find.text('Yangi taklif'), findsOneWidget);
    expect(find.text('Sizga ish taklif qilindi'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4)); // auto-dismiss fires
    await tester.pump(const Duration(milliseconds: 300)); // slide-out done
    await tester.pump(); // overlay rebuild after entry removal
    expect(find.text('Yangi taklif'), findsNothing);
  });

  testWidgets('dedups by id while the banner is visible', (tester) async {
    await pumpHost(tester);
    AppBanners.show(id: 'n-1', title: 'Birinchi');
    await tester.pump();
    AppBanners.show(id: 'n-1', title: 'Takror');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Birinchi'), findsOneWidget);
    expect(find.text('Takror'), findsNothing);
    // Drain the auto-dismiss timer so the test ends clean.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  });

  testWidgets('newest banner replaces the current one (queue depth 1)',
      (tester) async {
    await pumpHost(tester);
    AppBanners.show(id: 'a', title: 'Eski');
    await tester.pump();
    AppBanners.show(id: 'b', title: 'Yangi');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Eski'), findsNothing);
    expect(find.text('Yangi'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
  });

  testWidgets('action fires the callback and closes the banner',
      (tester) async {
    await pumpHost(tester);
    var opened = false;
    AppBanners.show(
      title: 'Xabar',
      actionLabel: "Ko'rish",
      onAction: () => opened = true,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text("Ko'rish"));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(opened, isTrue);
    expect(find.text('Xabar'), findsNothing);
  });

  testWidgets('swipe-up with sufficient velocity dismisses the banner',
      (tester) async {
    await pumpHost(tester);
    AppBanners.show(title: 'Swipe test');
    await tester.pump(); // insert overlay entry
    await tester.pump(const Duration(milliseconds: 300)); // slide-in done
    expect(find.text('Swipe test'), findsOneWidget);

    // Fling upward with velocity > 100 px/s to satisfy the threshold check
    // (details.primaryVelocity < -100) in onVerticalDragEnd.
    await tester.fling(
      find.byType(GestureDetector).first,
      const Offset(0, -80),
      500,
    );
    // Let the reverse animation and dismiss timer (AppMotion.base = 250 ms) run.
    await tester.pump(AppMotion.base + const Duration(milliseconds: 50));
    await tester.pump(); // overlay rebuild after entry removal
    expect(find.text('Swipe test'), findsNothing);
  });

  testWidgets(
      'replacing a mid-dismiss banner does not crash (race-condition regression)',
      (tester) async {
    await pumpHost(tester);

    // Show banner A and let it fully appear.
    AppBanners.show(id: 'a', title: 'Banner A');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Banner A'), findsOneWidget);

    // Tap banner A to start its close animation (dismiss timer is now pending).
    await tester.tap(find.byType(GestureDetector).first);
    // Do NOT advance past AppMotion.base — the dismiss timer for A is still
    // pending. Show banner B now; this synchronously removes A's overlay entry.
    AppBanners.show(id: 'b', title: 'Banner B');
    await tester.pump();

    // Now advance past AppMotion.base so A's pending timer fires.
    await tester.pump(AppMotion.base + const Duration(milliseconds: 50));
    // Give the framework a chance to settle.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // The race must not have thrown.
    expect(tester.takeException(), isNull);
    // Banner B should be visible; banner A should be gone.
    expect(find.text('Banner B'), findsOneWidget);
    expect(find.text('Banner A'), findsNothing);

    // Drain banner B's auto-dismiss timer so the test ends clean.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(AppMotion.base + const Duration(milliseconds: 50));
    await tester.pump();
  });

  testWidgets('replaced-entry guard set does not grow unboundedly',
      (tester) async {
    await pumpHost(tester);
    for (var i = 0; i < 5; i++) {
      AppBanners.show(title: 'Banner $i', id: 'b$i');
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(AppBanners.removedEntryCountForTest, lessThanOrEqualTo(1));
  });
}
