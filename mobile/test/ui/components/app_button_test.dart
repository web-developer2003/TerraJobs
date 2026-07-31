import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_button.dart';

void main() {
  testWidgets('primary button fires onPressed', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: AppButton.primary(label: 'Davom etish', onPressed: () => taps++),
      ),
    ));
    await tester.tap(find.text('Davom etish'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(taps, 1);
  });

  testWidgets('loading replaces the label with a 20x20 loader and blocks taps',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: AppButton.primary(
          label: 'Yuborish',
          loading: true,
          onPressed: () => taps++,
        ),
      ),
    ));
    expect(find.text('Yuborish'), findsNothing);
    final loader = find.byType(CircularProgressIndicator);
    expect(loader, findsOneWidget);
    final box = tester.widget<SizedBox>(
      find.ancestor(of: loader, matching: find.byType(SizedBox)).first,
    );
    expect(box.width, 20);
    expect(box.height, 20);
    await tester.tap(find.byType(AppButton), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 200));
    expect(taps, 0);
  });

  testWidgets('null onPressed disables the button', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: AppButton.primary(label: 'Kutish')),
    ));
    await tester.tap(find.text('Kutish'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
  });

  testWidgets('secondary variant renders in dark mode', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const Scaffold(
        body: AppButton.secondary(label: 'Bekor qilish', icon: Icons.close),
      ),
    ));
    expect(find.text('Bekor qilish'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
