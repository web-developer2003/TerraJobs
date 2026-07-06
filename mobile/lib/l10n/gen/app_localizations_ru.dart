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

  @override
  String get registerTitle => 'Создать аккаунт';

  @override
  String get registerSubtitle => 'Выберите роль, чтобы начать';

  @override
  String get registerRoleWorkerLabel => 'Работник';

  @override
  String get registerRoleWorkerDesc => 'Ищите работу и зарабатывайте';

  @override
  String get registerRoleHirerLabel => 'Работодатель';

  @override
  String get registerRoleHirerDesc =>
      'Размещайте вакансии и нанимайте работников';

  @override
  String get registerNameLabel => 'Полное имя';

  @override
  String get registerNameValidatorEmpty => 'Введите ваше имя';

  @override
  String get registerPhoneLabel => 'Номер телефона';

  @override
  String get registerPhoneHint => '+998 90 123 45 67';

  @override
  String get registerPhoneValidatorEmpty => 'Введите номер телефона';

  @override
  String get registerPhoneValidatorShort => 'Введите все 9 цифр';

  @override
  String get registerPasswordLabel => 'Пароль';

  @override
  String get registerPasswordValidatorEmpty => 'Введите пароль';

  @override
  String get registerPasswordValidatorShort =>
      'Пароль должен содержать не менее 6 символов';

  @override
  String get registerConfirmPasswordLabel => 'Подтвердите пароль';

  @override
  String get registerConfirmPasswordValidatorEmpty => 'Повторите пароль';

  @override
  String get registerConfirmPasswordValidatorMismatch => 'Пароли не совпадают';

  @override
  String get registerButton => 'Создать аккаунт';

  @override
  String get registerWorkerNote =>
      'Как работник вы пополните комиссионный кошелёк перед принятием заказов.';

  @override
  String get registerNetworkError =>
      'Нет подключения к интернету. Проверьте сеть.';

  @override
  String get registerTimeoutError =>
      'Время запроса истекло. Попробуйте ещё раз.';

  @override
  String get postJobTitle => 'Разместить вакансию';

  @override
  String get postJobTitleLabel => 'Заголовок';

  @override
  String get postJobTitleValidatorEmpty => 'Введите название работы';

  @override
  String get postJobTitleValidatorShort =>
      'Название должно содержать не менее 3 символов';

  @override
  String get postJobDescLabel => 'Описание';

  @override
  String get postJobDescHint => 'Подробно опишите работу';

  @override
  String get postJobCategoryLabel => 'Категория';

  @override
  String get postJobCategoryValidatorEmpty => 'Выберите категорию';

  @override
  String get postJobCityLabel => 'Город';

  @override
  String get postJobDistrictLabel => 'Район';

  @override
  String get postJobAddressLabel => 'Адрес';

  @override
  String get postJobAddressHint => 'Показывается только нанятому работнику';

  @override
  String get postJobDaysLabel => 'Дни';

  @override
  String get postJobButton => 'Разместить вакансию';

  @override
  String get postJobLeaveTitle => 'Отменить изменения?';

  @override
  String get postJobLeaveBody =>
      'Есть несохранённые изменения. Выйти без публикации?';

  @override
  String get postJobLeaveConfirm => 'Отменить';

  @override
  String get postJobLeaveCancel => 'Продолжить редактирование';

  @override
  String jobCardDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дней',
      few: '$count дня',
      one: '$count день',
    );
    return '$_temp0';
  }

  @override
  String jobCardApplicants(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count заявок',
      few: '$count заявки',
      one: '$count заявка',
    );
    return '$_temp0';
  }

  @override
  String jobCardPayPerDay(String amount) {
    return '$amount/день';
  }

  @override
  String get statusPosted => 'Открыт';

  @override
  String get statusAttached => 'Назначен';

  @override
  String get statusInProgress => 'В процессе';

  @override
  String get statusProofUploaded => 'Результат загружен';

  @override
  String get statusCompleted => 'Завершён';

  @override
  String get statusCancelled => 'Отменён';

  @override
  String get statusDisputed => 'Спор';

  @override
  String get statusExpired => 'Просрочен';

  @override
  String get feedEmptyTitle => 'Открытых вакансий пока нет';

  @override
  String get feedEmptyBody =>
      'Потяните вниз для обновления или загляните позже.';

  @override
  String get feedEmptyAction => 'Обновить';

  @override
  String get feedErrorAction => 'Повторить';

  @override
  String get myJobsEmptyWorkerTitle => 'Активных работ нет';

  @override
  String get myJobsEmptyWorkerBody =>
      'Просмотрите ленту и откликнитесь на вакансию.';

  @override
  String get myJobsEmptyHirerTitle => 'Вакансий ещё нет';

  @override
  String get myJobsEmptyHirerBody =>
      'Нажмите + чтобы разместить первую вакансию.';

  @override
  String get myJobsErrorAction => 'Повторить';

  @override
  String get activeEmptyTitle => 'Активных работ пока нет';

  @override
  String get activeEmptyBody =>
      'Активные работы появятся здесь, когда вы начнёте работать.';

  @override
  String get activeErrorAction => 'Повторить';
}
