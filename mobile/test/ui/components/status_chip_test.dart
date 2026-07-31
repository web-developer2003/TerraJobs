import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/status_chip.dart';
import 'package:terrajobs/ui/tokens.dart';

void main() {
  testWidgets('colors the localized label via tokens.jobStatusColor',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(
        body: StatusChip(status: 'completed', label: 'Yakunlangan'),
      ),
    ));
    final text = tester.widget<Text>(find.text('Yakunlangan'));
    expect(text.style?.color, AppTokens.light.success);
  });

  testWidgets('falls back to the humanised raw status; dark palette',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const Scaffold(body: StatusChip(status: 'in_progress')),
    ));
    final text = tester.widget<Text>(find.text('in progress'));
    expect(text.style?.color, AppTokens.dark.primary);
  });
}
