// mobile/lib/core/format.dart
import 'package:intl/intl.dart';

// Narrow no-break space (U+202F) is the SI standard digit-group separator.
// Uzbekistan uses it; it also matches the Russian typographic convention.
final _fmt = NumberFormat('#,##0', 'en_US');

String _group(num amount) =>
    _fmt.format(amount).replaceAll(',', ' ');

/// Format an amount as localised currency string.
///
/// uz / en → "150 000 so'm"
/// ru      → "150 000 сум"
String formatSom(num amount, [String lang = 'uz']) {
  final label = lang == 'ru' ? 'сум' : "so'm";
  return '${_group(amount)} $label';
}

/// Format a day count with correct locale plural.
///
/// uz → "n kun"
/// en → "n day / n days"
/// ru → Russian plural rules for "день"
String formatDays(int n, String lang) {
  switch (lang) {
    case 'ru':
      return '$n ${_ruDayPlural(n)}';
    case 'en':
      return n == 1 ? '$n day' : '$n days';
    default: // uz
      return '$n kun';
  }
}

String _ruDayPlural(int n) {
  final mod100 = n % 100;
  final mod10 = n % 10;
  if (mod100 >= 11 && mod100 <= 14) return 'дней';
  if (mod10 == 1) return 'день';
  if (mod10 >= 2 && mod10 <= 4) return 'дня';
  return 'дней';
}
