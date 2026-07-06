// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Uzbek (`uz`).
class AppLocalizationsUz extends AppLocalizations {
  AppLocalizationsUz([String locale = 'uz']) : super(locale);

  @override
  String get appTitle => 'Handsman';

  @override
  String get commonRetry => 'Qayta urinish';

  @override
  String get commonCancel => 'Bekor qilish';

  @override
  String get commonSave => 'Saqlash';

  @override
  String get commonError => 'Xatolik yuz berdi';

  @override
  String get commonLoading => 'Yuklanmoqda…';

  @override
  String formatDays(int count) {
    return '$count kun';
  }

  @override
  String get navWorkerFeed => 'Ish topish';

  @override
  String get navWorkerActive => 'Faol';

  @override
  String get navChat => 'Chat';

  @override
  String get navWallet => 'Hamyon';

  @override
  String get navProfile => 'Profil';

  @override
  String get navHirerPostings => 'E\'lonlarim';

  @override
  String get navHirerActive => 'Faol';

  @override
  String get navPostJob => 'E\'lon berish';

  @override
  String get inboxTitle => 'Chat';

  @override
  String get inboxEmptyTitle => 'Suhbatlar yo\'q';

  @override
  String get inboxEmptyBody =>
      'Ish e\'lonchisi bilan bog\'langaningizda suhbatlar shu yerda ko\'rinadi.';

  @override
  String get inboxJobPrefix => 'Ish';

  @override
  String get feedEmpty => 'Hozircha ochiq ishlar yo\'q.';

  @override
  String get activeEmpty => 'Hozircha faol ishlar yo\'q.';

  @override
  String get postingsEmpty => 'Siz hali e\'lon joylamagansiz.';

  @override
  String get loginTitle => 'Kirish';

  @override
  String get loginSubtitle => 'Xush kelibsiz';

  @override
  String get loginPhoneLabel => 'Telefon raqam';

  @override
  String get loginPhoneHint => '+998 90 123 45 67';

  @override
  String get loginPhoneValidatorEmpty => 'Telefon raqamingizni kiriting';

  @override
  String get loginPhoneValidatorShort => '9 ta raqamning barchasini kiriting';

  @override
  String get loginPasswordLabel => 'Parol';

  @override
  String get loginPasswordValidatorEmpty => 'Parolingizni kiriting';

  @override
  String get loginButton => 'Kirish';

  @override
  String get loginNoAccount => 'Hisobingiz yo\'qmi? Ro\'yxatdan o\'ting';

  @override
  String get loginNetworkError =>
      'Internet aloqasi yo\'q. Tarmoqni tekshiring.';

  @override
  String get loginTimeoutError =>
      'So\'rov vaqti tugadi. Qaytadan urinib ko\'ring.';
}
