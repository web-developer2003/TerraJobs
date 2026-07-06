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
}
