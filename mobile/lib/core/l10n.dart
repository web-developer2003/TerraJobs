import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../providers/locale_provider.dart';

/// Minimal translations table. Add entries as you translate more strings.
/// Lookup falls back to the English string if a key is missing.
class L10n {
  static const _strings = <String, Map<String, String>>{
    'en': {
      // Navigation / general
      'profile': 'Profile',
      'settings': 'Settings',
      'log_out': 'Log out',
      'find_work': 'Find work',
      'my_jobs': 'My jobs',
      'my_work': 'My work',
      'active': 'Active',
      'wallet': 'Wallet',
      'notifications': 'Notifications',
      // Settings
      'appearance': 'Appearance',
      'language': 'Language',
      'theme_system': 'Match system',
      'theme_light': 'Light',
      'theme_dark': 'Dark',
      'lang_en': 'English',
      'lang_uz': 'O‘zbekcha',
      'lang_ru': 'Русский',
      // Profile
      'worker': 'Worker',
      'hirer': 'Hirer',
      'identity_verified': 'Identity verified',
      'rating': 'Rating',
      'jobs_completed': 'Jobs completed',
      'daily_rate': 'Daily rate',
      // Offer / Accept
      'youve_been_offered': "You've been offered this job!",
      'accept_lock_in': 'Accept to lock in. The platform commission will be reserved from your wallet when you accept.',
      'accept': 'Accept',
      'decline': 'Decline',
      'chat_with_hirer': 'Chat with hirer',
      'awaiting_response': 'Awaiting response',
      'awaiting_response_help': 'They\'ll see Accept and Decline on their side. You can rescind to offer someone else.',
      'rescind_offer': 'Rescind offer',
      'chat': 'Chat',
      'offer_job': 'Offer this job to worker',
      'offer': 'Offer',
      'one_active_job_note': 'A worker can only be on one active job at a time.',
    },
    'uz': {
      'profile': 'Profil',
      'settings': 'Sozlamalar',
      'log_out': 'Chiqish',
      'find_work': 'Ish topish',
      'my_jobs': 'Mening ishlarim',
      'my_work': 'Mening ishim',
      'active': 'Faol',
      'wallet': 'Hamyon',
      'notifications': 'Bildirishnomalar',
      'appearance': 'Ko‘rinish',
      'language': 'Til',
      'theme_system': 'Tizim bo‘yicha',
      'theme_light': 'Yorug‘',
      'theme_dark': 'Qorong‘i',
      'lang_en': 'English',
      'lang_uz': 'O‘zbekcha',
      'lang_ru': 'Русский',
      'worker': 'Ishchi',
      'hirer': 'Buyurtmachi',
      'identity_verified': 'Shaxs tasdiqlangan',
      'rating': 'Reyting',
      'jobs_completed': 'Bajarilgan ishlar',
      'daily_rate': 'Kunlik narx',
      'youve_been_offered': 'Sizga ish taklif qilindi!',
      'accept_lock_in': 'Qabul qilsangiz, komissiya hamyondan band qilinadi.',
      'accept': 'Qabul qilish',
      'decline': 'Rad etish',
      'chat_with_hirer': 'Buyurtmachi bilan suhbat',
      'awaiting_response': 'Javob kutilmoqda',
      'awaiting_response_help': 'Ishchi tomonida “Qabul qilish” va “Rad etish” tugmalari ko‘rinadi. Boshqa nomzodga taklif qilish uchun taklifni bekor qiling.',
      'rescind_offer': 'Taklifni bekor qilish',
      'chat': 'Suhbat',
      'offer_job': 'Bu ishni ishchiga taklif qilish',
      'offer': 'Taklif',
      'one_active_job_note': 'Ishchi bir vaqtda faqat bitta ishni bajara oladi.',
    },
    'ru': {
      'profile': 'Профиль',
      'settings': 'Настройки',
      'log_out': 'Выйти',
      'find_work': 'Найти работу',
      'my_jobs': 'Мои заказы',
      'my_work': 'Моя работа',
      'active': 'Активные',
      'wallet': 'Кошелёк',
      'notifications': 'Уведомления',
      'appearance': 'Оформление',
      'language': 'Язык',
      'theme_system': 'Как в системе',
      'theme_light': 'Светлая',
      'theme_dark': 'Тёмная',
      'lang_en': 'English',
      'lang_uz': 'O‘zbekcha',
      'lang_ru': 'Русский',
      'worker': 'Работник',
      'hirer': 'Заказчик',
      'identity_verified': 'Личность подтверждена',
      'rating': 'Рейтинг',
      'jobs_completed': 'Выполнено работ',
      'daily_rate': 'Цена за день',
      'youve_been_offered': 'Вам предложили эту работу!',
      'accept_lock_in': 'Принимая, вы резервируете комиссию из кошелька.',
      'accept': 'Принять',
      'decline': 'Отклонить',
      'chat_with_hirer': 'Чат с заказчиком',
      'awaiting_response': 'Ожидание ответа',
      'awaiting_response_help': 'У работника появятся кнопки «Принять» и «Отклонить». Отмените предложение, чтобы предложить другому.',
      'rescind_offer': 'Отменить предложение',
      'chat': 'Чат',
      'offer_job': 'Предложить работу этому работнику',
      'offer': 'Предложить',
      'one_active_job_note': 'Работник может выполнять только одну работу одновременно.',
    },
  };

  static String t(BuildContext context, String key) {
    final lang = context.watch<LocaleProvider>().lang;
    return _strings[lang]?[key] ?? _strings['en']?[key] ?? key;
  }

  /// Like `t` but doesn't subscribe — useful inside callbacks.
  static String tStatic(BuildContext context, String key) {
    final lang = context.read<LocaleProvider>().lang;
    return _strings[lang]?[key] ?? _strings['en']?[key] ?? key;
  }
}
