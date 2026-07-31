import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/glass_card.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child,
      {ThemeData? theme}) async {
    await tester.pumpWidget(MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: Scaffold(body: Center(child: child)),
    ));
  }

  testWidgets('renders child on a translucent fill without blur by default',
      (tester) async {
    await pump(tester, const GlassCard(child: Text('Salom')));
    expect(find.text('Salom'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('blur: true adds a BackdropFilter', (tester) async {
    await pump(tester, const GlassCard(blur: true, child: Text('Hero')));
    expect(find.descendant(
      of: find.byType(GlassCard),
      matching: find.byType(BackdropFilter),
    ), findsOneWidget);
  });

  testWidgets('onTap fires', (tester) async {
    var taps = 0;
    await pump(
        tester, GlassCard(onTap: () => taps++, child: const Text('Bos')));
    await tester.tap(find.text('Bos'));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('renders in dark mode', (tester) async {
    await pump(tester, const GlassCard(child: Text('Tungi')),
        theme: AppTheme.dark());
    expect(find.text('Tungi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
