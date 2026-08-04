// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Uzbek (`uz`).
class AppLocalizationsUz extends AppLocalizations {
  AppLocalizationsUz([String locale = 'uz']) : super(locale);

  @override
  String get appTitle => 'TerraJobs';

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
  String get commonNetworkError =>
      'Internet aloqasi yo\'q. Tarmoqni tekshiring.';

  @override
  String get commonTimeoutError =>
      'So\'rov vaqti tugadi. Qaytadan urinib ko\'ring.';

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
  String get navOffers => 'Takliflar';

  @override
  String get offersEmptyTitle => 'Hozircha takliflar yo\'q';

  @override
  String get offersEmptyBody =>
      'Ish beruvchi sizga taklif yuborsa, u shu yerda ko\'rinadi.';

  @override
  String get filterTitle => 'Filtrlar';

  @override
  String get filterTooltip => 'Ishlarni filtrlash';

  @override
  String get filterSearch => 'Qidiruv';

  @override
  String get filterPriceMin => 'Eng kam narx';

  @override
  String get filterPriceMax => 'Eng ko\'p narx';

  @override
  String get filterCategory => 'Kategoriya';

  @override
  String get filterDays => 'Kunlar';

  @override
  String get filterSort => 'Saralash';

  @override
  String get filterSortNewest => 'Eng yangi';

  @override
  String get filterSortPriceHigh => 'Narx: yuqoridan pastga';

  @override
  String get filterSortPriceLow => 'Narx: pastdan yuqoriga';

  @override
  String get filterApply => 'Qo\'llash';

  @override
  String get filterReset => 'Tozalash';

  @override
  String get statusFilterAll => 'Hammasi';

  @override
  String get statusFilterAttached => 'Biriktirilgan';

  @override
  String get statusFilterInProgress => 'Jarayonda';

  @override
  String get statusFilterProofUploaded => 'Dalil yuklangan';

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
  String get chatTitle => 'Suhbat';

  @override
  String get chatInputHint => 'Xabar…';

  @override
  String get chatLoading => 'Suhbat yuklanmoqda…';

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
  String get registerEmailLabel => 'Email';

  @override
  String get registerEmailValidatorEmpty => 'Emailingizni kiriting';

  @override
  String get registerEmailValidatorInvalid => 'To\'g\'ri email kiriting';

  @override
  String get verifyTitle => 'Email tasdiqlash';

  @override
  String verifySubtitle(String email) {
    return '$email manziliga yuborilgan 6 xonali kodni kiriting';
  }

  @override
  String get verifyCodeLabel => 'Tasdiqlash kodi';

  @override
  String get verifyButton => 'Tasdiqlash';

  @override
  String get verifyResend => 'Kodni qayta yuborish';

  @override
  String verifyResendIn(int seconds) {
    return '${seconds}s dan keyin qayta yuborish';
  }

  @override
  String get verifyErrorInvalid => 'Kod noto\'g\'ri yoki muddati o\'tgan';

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
  String get postJobWorkersNeededLabel => 'Ishchilar';

  @override
  String get postJobBudgetLabel => 'Taxminiy byudjet (so\'m)';

  @override
  String get postJobBudgetHint => 'Ixtiyoriy';

  @override
  String get postJobBudgetValidatorInvalid => 'To\'g\'ri summa kiriting';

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
  String jobBudgetLabel(String amount) {
    return 'Byudjet: $amount';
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
  String get dayStatusPending => 'Kutilmoqda';

  @override
  String get dayStatusProofUploaded => 'Dalil yuklangan';

  @override
  String get dayStatusConfirmed => 'Tasdiqlangan';

  @override
  String get dayStatusReleased => 'Bo\'shatilgan';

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

  @override
  String get jobDetailTitle => 'Ish tafsilotlari';

  @override
  String get jobDetailChatTooltip => 'Chat';

  @override
  String get jobDetailApply => 'Ushbu ishga murojaat qilish';

  @override
  String get jobDetailApplied => 'Murojaat yuborildi!';

  @override
  String get jobDetailChatWithHirerCard => 'Buyurtmachi bilan suhbat';

  @override
  String get jobDetailChatWithHirerCardBody =>
      'Kutish vaqtida tafsilotlarni muhokama qiling.';

  @override
  String get jobDetailStart => 'Ish boshlanganligini belgilash';

  @override
  String get jobDetailCancel => 'Ishni bekor qilish';

  @override
  String get jobDetailCancelConfirmTitle => 'Ishni bekor qilasizmi?';

  @override
  String get jobDetailCancelConfirmBody =>
      'Bu amalni ortga qaytarib bo\'lmaydi. Dalil yuklangan kunlar hali ham tasdiqlashni talab qiladi.';

  @override
  String get jobDetailCancelConfirmLabel => 'Ha, bekor qilish';

  @override
  String get jobDetailCancelConfirmCancel => 'Qaytish';

  @override
  String get jobDetailRescindConfirmTitle => 'Taklifni bekor qilasizmi?';

  @override
  String get jobDetailRescindConfirmBody =>
      'Ishchi xabardor qilinadi. Keyin boshqa nomzodga taklif qilishingiz mumkin.';

  @override
  String get jobDetailRescindConfirmLabel => 'Bekor qilish';

  @override
  String get jobDetailRescindConfirmCancel => 'Taklifni saqlash';

  @override
  String get jobDetailAwaitingResponse => 'Javob kutilmoqda';

  @override
  String get jobDetailAwaitingResponseHelp =>
      'Ular o\'z tomonidan Qabul qilish va Rad etishni ko\'radi. Boshqa nomzodga taklif qilish uchun bekor qilishingiz mumkin.';

  @override
  String get jobDetailRescindOffer => 'Taklifni bekor qilish';

  @override
  String get jobDetailChat => 'Chat';

  @override
  String get jobDetailYouveBeenOffered => 'Sizga ish taklif qilindi!';

  @override
  String get jobDetailAcceptLockIn =>
      'Qabul qilsangiz, komissiya hamyondan band qilinadi.';

  @override
  String get jobDetailOneActiveJobNote =>
      'Ishchi bir vaqtning o\'zida faqat bitta faol ishga ega bo\'lishi mumkin.';

  @override
  String get jobDetailAccept => 'Qabul qilish';

  @override
  String get jobDetailDecline => 'Rad etish';

  @override
  String get jobDetailChatWithHirer => 'Buyurtmachi bilan suhbat';

  @override
  String jobDetailApplicants(int count) {
    return 'Nomzodlar ($count)';
  }

  @override
  String get jobDetailNoApplicants => 'Hali nomzodlar yo\'q.';

  @override
  String get jobDetailOffered => 'Taklif qilingan';

  @override
  String get jobDetailOffer => 'Taklif qilish';

  @override
  String jobDetailApplicantMeta(
      String rating, int jobsCompleted, String dailyRate) {
    return '$rating · $jobsCompleted ta ish · $dailyRate/kun';
  }

  @override
  String get jobDetailHiredWorker => 'Yollangan ishchi';

  @override
  String jobDetailHiredCrew(int count) {
    return 'Yollangan ishchilar ($count)';
  }

  @override
  String workersHiredProgress(int filled, int needed) {
    return '$needed tadan $filled ta ishchi yollandi';
  }

  @override
  String get editWorkersNeeded => 'Ishchilar sonini o\'zgartirish';

  @override
  String get workersNeededDialogTitle => 'Nechta ishchi kerak?';

  @override
  String offerMoreWorkers(int count) {
    return 'Yana $count ta ishchiga taklif yuborish mumkin.';
  }

  @override
  String get crewAllSlotsFilled => 'Barcha ish o\'rinlari to\'ldi.';

  @override
  String crewMemberDays(String name) {
    return '$name · ish kunlari';
  }

  @override
  String crewMemberDaysProgress(int confirmed, int total) {
    return '$total kundan $confirmed tasi tasdiqlandi';
  }

  @override
  String rateWorkerTitle(String name) {
    return 'Baholang: $name';
  }

  @override
  String get rateWorkerCta => 'Ishchini baholash';

  @override
  String get rateWorkerBody => 'Ish qanday o\'tganini boshqalarga bildiring.';

  @override
  String get ratingRequiredHint =>
      'Har bir tugallangan ish uchun baholash talab qilinadi. Davom etish uchun ishchini baholang.';

  @override
  String get ratingComment => 'Izoh qoldiring (ixtiyoriy)';

  @override
  String get ratingSubmit => 'Baholashni yuborish';

  @override
  String get ratingThanks => 'Baholaganingiz uchun rahmat!';

  @override
  String get ratingAlready =>
      'Siz bu ishchini ushbu ish uchun allaqachon baholagansiz.';

  @override
  String get jobDetailWorkDays => 'Ish kunlari';

  @override
  String jobDetailDayLabel(int index) {
    return '$index-kun';
  }

  @override
  String get jobDetailDaySubmit => 'Topshirish';

  @override
  String get jobDetailDayMarkDone => 'Bajarildi deb belgilash';

  @override
  String get jobDetailDayUploadPhoto => 'Rasm yuklash';

  @override
  String get jobDetailDayConfirm => 'Tasdiqlash';

  @override
  String jobDetailPayPerDay(String amount) {
    return '$amount / kun (naqd to\'lanadi)';
  }

  @override
  String jobDetailCommissionHeld(String amount) {
    return 'Ushlab turilgan komissiya: $amount';
  }

  @override
  String get jobDetailErrorTitle => 'Ish yuklab bo\'lmadi.';

  @override
  String get jobDetailRetry => 'Qayta urinish';

  @override
  String get jobDetailNotFound => 'Ish topilmadi.';

  @override
  String get workerProfileTitle => 'Ishchi profili';

  @override
  String get workerProfileAbout => 'Haqida';

  @override
  String get workerProfileSkills => 'Ko\'nikmalar';

  @override
  String get workerProfileRecentJobs => 'So\'nggi bajarilgan ishlar';

  @override
  String get workerProfileNoJobs => 'Hali bajarilgan ishlar yo\'q.';

  @override
  String get workerProfileReviews => 'Sharhlar';

  @override
  String get workerProfileNoReviews => 'Hali sharhlar yo\'q.';

  @override
  String get workerProfileVerified => 'Shaxs tasdiqlangan';

  @override
  String get workerProfileRating => 'Reyting';

  @override
  String get workerProfileJobsCompleted => 'Ishlar';

  @override
  String get workerProfileDailyRate => 'Kunlik narx';

  @override
  String get workerProfileOfferButton =>
      'Bu ishni ushbu ishchiga taklif qilish';

  @override
  String get workerProfileOfferSending => 'Taklif yuborilmoqda…';

  @override
  String get workerProfileOfferConfirmTitle =>
      'Ushbu ishchiga taklif yuborilsinmi?';

  @override
  String get workerProfileOfferConfirmBody =>
      'Ishchi bildirishnoma oladi va qabul qilish yoki rad etish imkoniyatiga ega bo\'ladi.';

  @override
  String get workerProfileOfferConfirmLabel => 'Taklif yuborish';

  @override
  String get workerProfileOfferConfirmCancel => 'Bekor qilish';

  @override
  String get workerProfileChatTooltip => 'Ushbu ishchi bilan suhbat';

  @override
  String get workerProfileUntitledJob => 'Nomsiz';

  @override
  String get walletTitle => 'Hamyon';

  @override
  String get walletAvailableBalance => 'Mavjud balans';

  @override
  String get walletReserved => 'Band qilingan';

  @override
  String get walletTopUp => 'To\'ldirish';

  @override
  String get walletHistory => 'Tranzaksiyalar tarixi';

  @override
  String get walletTopUpTitle => 'Hamyonni to\'ldirish';

  @override
  String get walletTopUpAmountLabel => 'Miqdor';

  @override
  String get walletTopUpAmountHint => 'masalan, 50 000';

  @override
  String get walletTopUpCancel => 'Bekor qilish';

  @override
  String get walletTopUpContinue => 'Davom etish';

  @override
  String get walletTopUpOpeningPayment => 'To\'lov sahifasi ochilmoqda…';

  @override
  String get walletTopUpError => 'To\'ldirishni boshlash imkonsiz';

  @override
  String get walletTypeTopup => 'To\'ldirish';

  @override
  String get walletTypeReserve => 'Komissiya band qilindi';

  @override
  String get walletTypeCapture => 'Komissiya yechib olindi';

  @override
  String get walletTypeRelease => 'Komissiya qaytarildi';

  @override
  String get walletTypeRefund => 'Qaytarish';

  @override
  String get walletEmpty => 'Tranzaksiyalar yo\'q';

  @override
  String get walletEmptyBody => 'Tranzaksiyalar tarixi bu yerda ko\'rinadi.';

  @override
  String get profileTitle => 'Profil';

  @override
  String get profileSettings => 'Sozlamalar';

  @override
  String get profileWorker => 'Ishchi';

  @override
  String get profileHirer => 'Buyurtmachi';

  @override
  String get profileIdentityVerified => 'Shaxs tasdiqlangan';

  @override
  String get profileRating => 'Reyting';

  @override
  String get profileJobsCompleted => 'ish bajarilgan';

  @override
  String get profileDailyRate => 'Kunlik narx';

  @override
  String get profileEditRateTitle => 'Kunlik narxni belgilash';

  @override
  String get profileEditRateLabel => 'Kunlik narx';

  @override
  String get profileEditRateCancel => 'Bekor qilish';

  @override
  String get profileEditRateSave => 'Saqlash';

  @override
  String profileEditRatePreview(String amount) {
    return 'Ko\'rinish: $amount';
  }

  @override
  String get profileLogOut => 'Chiqish';

  @override
  String get profileLogOutConfirmTitle => 'Chiqilsinmi?';

  @override
  String get profileLogOutConfirmBody =>
      'Ilovadan foydalanish uchun qayta kirishingiz kerak bo\'ladi.';

  @override
  String get profileLogOutConfirmAction => 'Chiqish';

  @override
  String get profileLogOutConfirmCancel => 'Bekor qilish';

  @override
  String get profileSettingsSubtitle => 'Til · Ko\'rinish';

  @override
  String get profileVerifiedBadge => 'MyID tasdiqlangan';

  @override
  String get profileEditName => 'Ismni tahrirlash';

  @override
  String get profileFirstName => 'Ism';

  @override
  String get profileLastName => 'Familiya';

  @override
  String get profileEditNameSave => 'Saqlash';

  @override
  String get profileEditNameCancel => 'Bekor qilish';

  @override
  String get profileChangePhoto => 'Rasmni o\'zgartirish';

  @override
  String get profileTakePhoto => 'Suratga olish';

  @override
  String get profileChooseFromGallery => 'Galereyadan tanlash';

  @override
  String get profileRemovePhoto => 'Rasmni o\'chirish';

  @override
  String get profileUploadingPhoto => 'Rasm yuklanmoqda…';

  @override
  String get settingsTitle => 'Sozlamalar';

  @override
  String get settingsAppearanceSection => 'Ko‘rinish';

  @override
  String get settingsLanguageSection => 'Til';

  @override
  String get settingsThemeSystem => 'Tizim bo‘yicha';

  @override
  String get settingsThemeLight => 'Yorug’';

  @override
  String get settingsThemeDark => 'Qorong’i';

  @override
  String get settingsLangEn => 'English';

  @override
  String get settingsLangUz => 'O‘zbekcha';

  @override
  String get settingsLangRu => 'Русский';

  @override
  String get settingsFooter => 'Sozlamalar qurilmada saqlanadi.';

  @override
  String get settingsNotifications => 'Bildirishnomalar';

  @override
  String get notifChat => 'Chat xabarlari';

  @override
  String get notifOffers => 'Ish takliflari';

  @override
  String get notifJobStatus => 'Ish holati yangilanishlari';

  @override
  String get notifSettingsError =>
      'Bildirishnoma sozlamalarini yuklab bo\'lmadi';

  @override
  String get notifSettingsSaveError => 'Sozlamani saqlab bo\'lmadi';

  @override
  String get notifSettingsFooter =>
      'O\'chirilgan turdagi bildirishnomalar ilova ichida baribir ko\'rinadi.';

  @override
  String get profileChangePassword => 'Parolni o\'zgartirish';

  @override
  String get currentPassword => 'Joriy parol';

  @override
  String get newPassword => 'Yangi parol';

  @override
  String get confirmPassword => 'Yangi parolni tasdiqlang';

  @override
  String get passwordChanged => 'Parol o\'zgartirildi';

  @override
  String get passwordMismatch => 'Parollar mos kelmadi';

  @override
  String get passwordTooShort =>
      'Parol kamida 8 ta belgidan iborat bo\'lishi kerak';

  @override
  String get passwordWrongCurrent => 'Joriy parol noto\'g\'ri';

  @override
  String get passwordTooWeak => 'Bu parol juda oddiy. Kuchliroq parol tanlang.';

  @override
  String get profileChangePhone => 'Telefon raqamini o\'zgartirish';

  @override
  String get newPhone => 'Yangi telefon raqami';

  @override
  String get phoneChanged => 'Telefon raqami o\'zgartirildi';

  @override
  String get phoneInUse => 'Bu telefon raqami allaqachon band';

  @override
  String get phoneInvalid => 'Telefon raqamini to\'liq kiriting';

  @override
  String get forgotPassword => 'Parolni unutdingizmi?';

  @override
  String get forgotPasswordSmsSoon =>
      'Parolni tiklash uchun SMS orqali tasdiqlash kerak, lekin u hali yoqilmagan. Hozircha parolni tiklash uchun TerraJobs jamoasiga murojaat qiling.';

  @override
  String get commonOk => 'Yaxshi';

  @override
  String get notificationsTitle => 'Bildirishnomalar';

  @override
  String get notificationsMarkAllRead => 'Barchasini o‘qilgan deb belgilash';

  @override
  String get notificationsEmpty => 'Hamma narsa o‘qildi';

  @override
  String get notificationsEmptyBody => 'Hozircha bildirishnomalar yo‘q.';

  @override
  String get notificationsTimeNow => 'hozir';

  @override
  String notificationsTimeMinutes(int n) {
    return '$n daqiqa oldin';
  }

  @override
  String notificationsTimeHours(int n) {
    return '$n soat oldin';
  }

  @override
  String notificationsTimeDays(int n) {
    return '$n kun oldin';
  }

  @override
  String get notificationsError => 'Bildirishnomani yangilashda xato';

  @override
  String get notificationsPermissionDeniedTitle => 'Bildirishnomalarni yoqing';

  @override
  String get notificationsPermissionDeniedBody =>
      'Ruxsat berilmaguncha takliflar, xabarlar va ish yangilanishlari haqida ogohlantirilmaysiz. Buni qurilma Sozlamalaridan yoqishingiz mumkin.';

  @override
  String get notificationsPermissionDeniedDismiss => 'Yopish';
}
