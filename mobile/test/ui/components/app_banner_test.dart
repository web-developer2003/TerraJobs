import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/app_keys.dart';
import 'package:handsman/ui/app_theme.dart';
import 'package:handsman/ui/components/app_banner.dart';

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
}
