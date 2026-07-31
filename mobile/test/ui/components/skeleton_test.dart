import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/skeleton.dart';

void main() {
  testWidgets('SkeletonList renders itemCount shimmering boxes',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: SkeletonList(itemCount: 4, itemHeight: 72)),
    ));
    expect(find.byType(Skeleton), findsNWidgets(4));
    // Animation ticks without settling (repeating controller): pump frames
    // manually — pumpAndSettle would never return.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Skeleton.line renders standalone in dark mode',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const Scaffold(body: Skeleton.line(width: 120)),
    ));
    expect(find.byType(Skeleton), findsOneWidget);
    expect(find.byType(ShimmerSweep), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });
}
