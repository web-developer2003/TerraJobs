// mobile/test/core/format_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/format.dart';

void main() {
  group('formatSom', () {
    test('uz: groups with narrow no-break space, label so\'m', () {
      expect(formatSom(150000, 'uz'), "150 000 so'm");
    });
    test('en: groups with narrow no-break space, label so\'m', () {
      expect(formatSom(150000, 'en'), "150 000 so'm");
    });
    test('ru: groups with narrow no-break space, label сум', () {
      expect(formatSom(150000, 'ru'), '150 000 сум');
    });
    test('zero amount', () {
      expect(formatSom(0, 'uz'), "0 so'm");
    });
    test('small amount no grouping', () {
      expect(formatSom(500, 'ru'), '500 сум');
    });
  });

  group('formatDays', () {
    test('uz: always kun', () {
      expect(formatDays(1, 'uz'), '1 kun');
      expect(formatDays(5, 'uz'), '5 kun');
      expect(formatDays(21, 'uz'), '21 kun');
    });
    test('en: singular/plural', () {
      expect(formatDays(1, 'en'), '1 day');
      expect(formatDays(2, 'en'), '2 days');
      expect(formatDays(11, 'en'), '11 days');
    });
    test('ru: 1 → день, 2–4 → дня, 5+ → дней, 11 → дней (exception)', () {
      expect(formatDays(1, 'ru'), '1 день');
      expect(formatDays(2, 'ru'), '2 дня');
      expect(formatDays(4, 'ru'), '4 дня');
      expect(formatDays(5, 'ru'), '5 дней');
      expect(formatDays(11, 'ru'), '11 дней');
      expect(formatDays(12, 'ru'), '12 дней');
      expect(formatDays(14, 'ru'), '14 дней');
      expect(formatDays(21, 'ru'), '21 день');
      expect(formatDays(22, 'ru'), '22 дня');
    });
  });
}
