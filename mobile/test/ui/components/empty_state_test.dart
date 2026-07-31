import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/empty_state.dart';

void main() {
  testWidgets('renders icon, title, body and fires the action',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: EmptyState(
          icon: Icons.work_outline,
          title: "E'lonlar yo'q",
          body: "Hozircha bu yerda hech narsa yo'q",
          actionLabel: "E'lon berish",
          onAction: () => tapped = true,
        ),
      ),
    ));
    expect(find.byIcon(Icons.work_outline), findsOneWidget);
    expect(find.text("E'lonlar yo'q"), findsOneWidget);
    expect(find.text("Hozircha bu yerda hech narsa yo'q"), findsOneWidget);
    await tester.tap(find.text("E'lon berish"));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tapped, isTrue);
  });

  testWidgets('renders without body/action in dark mode', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const Scaffold(
        body: EmptyState(icon: Icons.inbox_outlined, title: "Bo'sh"),
      ),
    ));
    expect(find.text("Bo'sh"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
