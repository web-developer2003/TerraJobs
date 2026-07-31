import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_text_field.dart';

TextEditingValue fmt(String oldText, String newText) {
  return UzPhoneInputFormatter().formatEditUpdate(
    TextEditingValue(text: oldText),
    TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length),
    ),
  );
}

void main() {
  group('UzPhoneInputFormatter', () {
    test('typing digits builds the mask incrementally', () {
      expect(fmt('', '9').text, '+998 9');
      expect(fmt('+998 9', '+998 90').text, '+998 90');
      expect(fmt('+998 90', '+998 901').text, '+998 90 1');
      expect(fmt('+998 90 123 45 6', '+998 90 123 45 67').text,
          '+998 90 123 45 67');
    });

    test('cursor lands at the end after formatting', () {
      final v = fmt('', '9');
      expect(v.selection.baseOffset, v.text.length);
    });

    test('deleting walks back through the mask', () {
      expect(fmt('+998 90 123 45 67', '+998 90 123 45 6').text,
          '+998 90 123 45 6');
      expect(fmt('+998 90', '+998 9').text, '+998 9');
      // Deleting the last subscriber digit clears the field entirely.
      expect(fmt('+998 9', '+998 ').text, '');
    });

    test('pasting a full number normalises it', () {
      expect(fmt('', '+998901234567').text, '+998 90 123 45 67');
      expect(fmt('', '998901234567').text, '+998 90 123 45 67');
      expect(fmt('', '90 123-45-67').text, '+998 90 123 45 67');
      // Overflow input is clipped to 9 subscriber digits.
      expect(fmt('', '99890123456789').text, '+998 90 123 45 67');
    });
  });

  group('AppTextField', () {
    testWidgets('renders label and forwards input to the controller',
        (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppTextField(controller: controller, label: 'Ism'),
        ),
      ));
      expect(find.text('Ism'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Jamshid');
      expect(controller.text, 'Jamshid');
    });

    testWidgets('obscure shows a working visibility toggle', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: AppTextField(label: 'Parol', obscure: true),
        ),
      ));
      EditableText editable() =>
          tester.widget<EditableText>(find.byType(EditableText));
      expect(editable().obscureText, isTrue);
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(editable().obscureText, isFalse);
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(editable().obscureText, isTrue);
    });

    testWidgets('rebuilding with a different obscure prop resyncs the field',
        (tester) async {
      Future<void> pump(bool obscure) => tester.pumpWidget(MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(body: AppTextField(label: 'Parol', obscure: obscure)),
          ));
      EditableText editable() =>
          tester.widget<EditableText>(find.byType(EditableText));

      await pump(false);
      expect(editable().obscureText, isFalse);

      await pump(true);
      expect(editable().obscureText, isTrue,
          reason: 'didUpdateWidget must resync _obscured to the new prop');
    });
  });
}
