// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Handsman';

  @override
  String get commonRetry => 'Повторить';

  @override
  String get commonCancel => 'Отмена';

  @override
  String get commonSave => 'Сохранить';

  @override
  String get commonError => 'Что-то пошло не так';

  @override
  String get commonLoading => 'Загрузка…';

  @override
  String formatDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дня',
      many: '$count дней',
      few: '$count дня',
      one: '1 день',
    );
    return '$_temp0';
  }

  @override
  String get navWorkerFeed => 'Найти работу';

  @override
  String get navWorkerActive => 'Активные';

  @override
  String get navChat => 'Чат';

  @override
  String get navWallet => 'Кошелёк';

  @override
  String get navProfile => 'Профиль';

  @override
  String get navHirerPostings => 'Мои объявления';

  @override
  String get navHirerActive => 'Активные';

  @override
  String get navPostJob => 'Разместить';

  @override
  String get inboxTitle => 'Чат';

  @override
  String get inboxEmptyTitle => 'Нет переписок';

  @override
  String get inboxEmptyBody =>
      'Переписки появятся здесь, когда вы свяжетесь с автором объявления.';

  @override
  String get inboxJobPrefix => 'Работа';

  @override
  String get feedEmpty => 'Сейчас нет открытых заказов.';

  @override
  String get activeEmpty => 'Активных заказов пока нет.';

  @override
  String get postingsEmpty => 'Вы ещё не разместили объявлений.';
}
