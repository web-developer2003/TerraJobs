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

  @override
  String get loginTitle => 'Войти';

  @override
  String get loginSubtitle => 'С возвращением';

  @override
  String get loginPhoneLabel => 'Номер телефона';

  @override
  String get loginPhoneHint => '+998 90 123 45 67';

  @override
  String get loginPhoneValidatorEmpty => 'Введите номер телефона';

  @override
  String get loginPhoneValidatorShort => 'Введите все 9 цифр';

  @override
  String get loginPasswordLabel => 'Пароль';

  @override
  String get loginPasswordValidatorEmpty => 'Введите пароль';

  @override
  String get loginButton => 'Войти';

  @override
  String get loginNoAccount => 'Нет аккаунта? Зарегистрируйтесь';

  @override
  String get loginNetworkError =>
      'Нет подключения к интернету. Проверьте сеть.';

  @override
  String get loginTimeoutError => 'Время запроса истекло. Попробуйте ещё раз.';
}
