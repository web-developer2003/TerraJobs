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

  @override
  String get registerTitle => 'Hisob yaratish';

  @override
  String get registerSubtitle => 'Boshlash uchun rolingizni tanlang';

  @override
  String get registerRoleWorkerLabel => 'Ishchi';

  @override
  String get registerRoleWorkerDesc => 'Ish toping va pul ishlang';

  @override
  String get registerRoleHirerLabel => 'Ish beruvchi';

  @override
  String get registerRoleHirerDesc => 'E\'lon bering va ishchi yollang';

  @override
  String get registerNameLabel => 'To\'liq ism';

  @override
  String get registerNameValidatorEmpty => 'Ismingizni kiriting';

  @override
  String get registerPhoneLabel => 'Telefon raqam';

  @override
  String get registerPhoneHint => '+998 90 123 45 67';

  @override
  String get registerPhoneValidatorEmpty => 'Telefon raqamingizni kiriting';

  @override
  String get registerPhoneValidatorShort =>
      '9 ta raqamning barchasini kiriting';

  @override
  String get registerPasswordLabel => 'Parol';

  @override
  String get registerPasswordValidatorEmpty => 'Parol kiriting';

  @override
  String get registerPasswordValidatorShort =>
      'Parol kamida 6 ta belgidan iborat bo\'lishi kerak';

  @override
  String get registerConfirmPasswordLabel => 'Parolni tasdiqlang';

  @override
  String get registerConfirmPasswordValidatorEmpty => 'Parolingizni qaytaring';

  @override
  String get registerConfirmPasswordValidatorMismatch => 'Parollar mos kelmadi';

  @override
  String get registerButton => 'Hisob yaratish';

  @override
  String get registerWorkerNote =>
      'Ishchi sifatida siz ishni qabul qilishdan oldin komissiya hamyonini to\'ldirasiz.';

  @override
  String get registerNetworkError =>
      'Internet aloqasi yo\'q. Tarmoqni tekshiring.';

  @override
  String get registerTimeoutError =>
      'So\'rov vaqti tugadi. Qaytadan urinib ko\'ring.';

  @override
  String get postJobTitle => 'E\'lon berish';

  @override
  String get postJobTitleLabel => 'Sarlavha';

  @override
  String get postJobTitleValidatorEmpty => 'Ish sarlavhasini kiriting';

  @override
  String get postJobTitleValidatorShort =>
      'Sarlavha kamida 3 ta belgidan iborat bo\'lishi kerak';

  @override
  String get postJobDescLabel => 'Tavsif';

  @override
  String get postJobDescHint => 'Ishni batafsil tasvirlab bering';

  @override
  String get postJobCategoryLabel => 'Kategoriya';

  @override
  String get postJobCategoryValidatorEmpty => 'Kategoriya tanlang';

  @override
  String get postJobCityLabel => 'Shahar';

  @override
  String get postJobDistrictLabel => 'Tuman';

  @override
  String get postJobAddressLabel => 'Manzil';

  @override
  String get postJobAddressHint => 'Faqat yollangan ishchiga ko\'rsatiladi';

  @override
  String get postJobDaysLabel => 'Kunlar';

  @override
  String get postJobButton => 'E\'lon berish';

  @override
  String get postJobLeaveTitle => 'O\'zgarishlarni bekor qilasizmi?';

  @override
  String get postJobLeaveBody =>
      'Saqlanmagan o\'zgarishlar mavjud. E\'lon bermay chiqasizmi?';

  @override
  String get postJobLeaveConfirm => 'Bekor qilish';

  @override
  String get postJobLeaveCancel => 'Tahrirlashni davom ettirish';

  @override
  String jobCardDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kun',
      one: '$count kun',
    );
    return '$_temp0';
  }

  @override
  String jobCardApplicants(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ta ariza',
      one: '$count ta ariza',
    );
    return '$_temp0';
  }

  @override
  String jobCardPayPerDay(String amount) {
    return '$amount/kun';
  }

  @override
  String get statusPosted => 'Ochiq';

  @override
  String get statusAttached => 'Biriktirilgan';

  @override
  String get statusInProgress => 'Jarayonda';

  @override
  String get statusProofUploaded => 'Dalil yuklangan';

  @override
  String get statusCompleted => 'Yakunlangan';

  @override
  String get statusCancelled => 'Bekor qilingan';

  @override
  String get statusDisputed => 'Bahsli';

  @override
  String get statusExpired => 'Muddati o\'tgan';

  @override
  String get feedEmptyTitle => 'Hozircha ochiq ishlar yo\'q';

  @override
  String get feedEmptyBody =>
      'Yangilash uchun pastga torting yoki keyinroq qaytib keling.';

  @override
  String get feedEmptyAction => 'Yangilash';

  @override
  String get feedErrorAction => 'Qayta urinish';

  @override
  String get myJobsEmptyWorkerTitle => 'Faol ishlar yo\'q';

  @override
  String get myJobsEmptyWorkerBody =>
      'Lentani ko\'rib chiqing va ishga murojaat qiling.';

  @override
  String get myJobsEmptyHirerTitle => 'Hali ish e\'lonlari yo\'q';

  @override
  String get myJobsEmptyHirerBody =>
      'Birinchi ishni e\'lon qilish uchun + tugmasini bosing.';

  @override
  String get myJobsErrorAction => 'Qayta urinish';

  @override
  String get activeEmptyTitle => 'Hozircha faol ishlar yo\'q';

  @override
  String get activeEmptyBody =>
      'Ishni boshlaganingizda faol ishlar shu yerda ko\'rinadi.';

  @override
  String get activeErrorAction => 'Qayta urinish';
}
