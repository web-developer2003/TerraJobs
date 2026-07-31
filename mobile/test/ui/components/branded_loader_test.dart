import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/branded_loader.dart';

void main() {
  testWidgets('BrandedLoader pulses (scale changes between frames)',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: Center(child: BrandedLoader())),
    ));
    final transformFinder = find.descendant(
      of: find.byType(BrandedLoader),
      matching: find.byType(Transform),
    );
    double scaleNow() =>
        tester.widget<Transform>(transformFinder).transform.storage[0];

    final s1 = scaleNow();
    // pumpAndSettle-free: the controller repeats forever, so tick manually.
    await tester.pump(const Duration(milliseconds: 300));
    final s2 = scaleNow();
    expect(s1, isNot(equals(s2)));
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders in dark mode at a custom size', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const Scaffold(body: Center(child: BrandedLoader(size: 80))),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });
}
