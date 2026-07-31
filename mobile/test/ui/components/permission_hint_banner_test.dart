import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/permission_hint_banner.dart';

void main() {
  testWidgets('shows title/body and calls onDismiss on close tap',
      (tester) async {
    var dismissed = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: PermissionHintBanner(
          title: 'Turn on notifications',
          body: 'You will miss offers and messages.',
          dismissLabel: 'Dismiss',
          onDismiss: () => dismissed = true,
        ),
      ),
    ));
    expect(find.text('Turn on notifications'), findsOneWidget);
    expect(find.text('You will miss offers and messages.'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(dismissed, isTrue);
  });
}
