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

/// Normalizes a masked Uzbek phone number to E.164 format (+998XXXXXXXXX).
///
/// Accepts:
///   - masked form from UzPhoneInputFormatter: "+998 90 123 45 67"
///   - clean E.164: "+998901234567"
///   - bare 9-digit subscriber string: "901234567"
///   - country-code-prefixed without plus: "998901234567"
///
/// Returns "+998XXXXXXXXX" (13 chars total, no spaces).
/// If fewer than 9 subscriber digits can be extracted, returns [masked]
/// unchanged so the server surfaces a 400 (not a client crash).
String e164FromMasked(String masked) {
  // Strip every non-digit character.
  var digits = masked.replaceAll(RegExp(r'\D'), '');

  // If we got 12 digits starting with 998, that's +998 + 9 subscriber digits.
  if (digits.length == 12 && digits.startsWith('998')) {
    digits = digits.substring(3);
  }
  // Also handle edge case of 13 digits (e.g. a user pasted "+998..." as digits
  // with a spurious leading zero). Unlikely but safe to normalise.
  if (digits.length > 9 && digits.startsWith('998')) {
    digits = digits.substring(3);
  }
  // Take at most 9 subscriber digits.
  if (digits.length > 9) digits = digits.substring(0, 9);

  if (digits.length < 9) {
    // Can't form a valid number — return as-is so the backend surfaces 400.
    return masked;
  }

  return '+998$digits';
}
