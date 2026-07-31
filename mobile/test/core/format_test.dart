// mobile/test/core/format_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/format.dart';

void main() {
  group('e164FromMasked', () {
    test('converts masked format "+998 90 123 45 67" → "+998901234567"', () {
      expect(e164FromMasked('+998 90 123 45 67'), equals('+998901234567'));
    });

    test('converts masked with varied spacing "+998 71 200 00 01" → "+998712000001"', () {
      expect(e164FromMasked('+998 71 200 00 01'), equals('+998712000001'));
    });

    test('passes through already-clean E.164 "+998901234567" unchanged', () {
      expect(e164FromMasked('+998901234567'), equals('+998901234567'));
    });

    test('converts bare 9-digit subscriber "901234567" → "+998901234567"', () {
      expect(e164FromMasked('901234567'), equals('+998901234567'));
    });

    test('strips leading country code from 12-digit no-plus "998901234567"', () {
      expect(e164FromMasked('998901234567'), equals('+998901234567'));
    });

    test('returns input unchanged when fewer than 9 subscriber digits remain', () {
      const short = '+998 90 12';
      expect(e164FromMasked(short), equals(short));
    });

    test('handles empty string without throwing', () {
      expect(() => e164FromMasked(''), returnsNormally);
    });

    test('maximum 9 subscriber digits — does not over-truncate', () {
      // 9 subscriber digits → exactly +998 + 9 digits = 13 chars
      final result = e164FromMasked('+998 90 123 45 67');
      expect(result.length, equals(13));
      expect(result, startsWith('+998'));
    });
  });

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
