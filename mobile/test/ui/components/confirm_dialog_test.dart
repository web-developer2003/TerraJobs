import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/confirm_dialog.dart';
import 'package:terrajobs/ui/tokens.dart';

void main() {
  Future<void> pumpOpener(
    WidgetTester tester,
    void Function(BuildContext) onOpen,
  ) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => onOpen(context),
            child: const Text('open'),
          ),
        ),
      ),
    ));
  }

  testWidgets('confirm returns true, cancel returns false', (tester) async {
    Future<bool>? result;
    await pumpOpener(tester, (context) {
      result = showConfirmDialog(
        context,
        title: 'Ishni bekor qilish',
        body: "Bu amalni qaytarib bo'lmaydi.",
        confirmLabel: 'Ha, bekor qilish',
        cancelLabel: 'Orqaga',
        destructive: true,
      );
    });

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Ishni bekor qilish'), findsOneWidget);
    await tester.tap(find.text('Ha, bekor qilish'));
    await tester.pumpAndSettle();
    expect(await result, isTrue);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Orqaga'));
    await tester.pumpAndSettle();
    expect(await result, isFalse);
  });

  testWidgets('destructive styles the confirm button with the danger token',
      (tester) async {
    await pumpOpener(tester, (context) {
      showConfirmDialog(
        context,
        title: "O'chirish",
        body: 'Aniqmi?',
        confirmLabel: "Ha, o'chirish",
        cancelLabel: "Yo'q",
        destructive: true,
      );
    });
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(
      button.style?.backgroundColor?.resolve({}),
      AppTokens.light.danger,
    );
    await tester.tap(find.text("Yo'q"));
    await tester.pumpAndSettle();
  });

  testWidgets('barrier dismiss returns false', (tester) async {
    bool? result;
    await pumpOpener(tester, (context) {
      showConfirmDialog(
        context,
        title: 'Confirm',
        body: 'Are you sure?',
        confirmLabel: 'Yes',
        cancelLabel: 'No',
      ).then((value) => result = value);
    });

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm'), findsOneWidget);

    // Tap the barrier (outside the dialog) to dismiss
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result, isFalse);
  });
}
