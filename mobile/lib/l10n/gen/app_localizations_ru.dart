// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'TerraJobs';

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
  String get commonNetworkError =>
      'Нет подключения к интернету. Проверьте сеть.';

  @override
  String get commonTimeoutError => 'Время запроса истекло. Попробуйте ещё раз.';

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
  String get navWorkerFeed => 'Поиск';

  @override
  String get navWorkerActive => 'В работе';

  @override
  String get navChat => 'Чат';

  @override
  String get navWallet => 'Кошелёк';

  @override
  String get navProfile => 'Профиль';

  @override
  String get navHirerPostings => 'Объявления';

  @override
  String get navHirerActive => 'Активные';

  @override
  String get navPostJob => 'Разместить';

  @override
  String get navOffers => 'Офферы';

  @override
  String get offersEmptyTitle => 'Пока нет предложений';

  @override
  String get offersEmptyBody =>
      'Когда наниматель предложит вам работу, она появится здесь.';

  @override
  String get filterTitle => 'Фильтры';

  @override
  String get filterTooltip => 'Фильтровать работы';

  @override
  String get filterSearch => 'Поиск';

  @override
  String get filterPriceMin => 'Мин. цена';

  @override
  String get filterPriceMax => 'Макс. цена';

  @override
  String get filterCategory => 'Категория';

  @override
  String get filterDays => 'Дней';

  @override
  String get filterSort => 'Сортировка';

  @override
  String get filterSortNewest => 'Сначала новые';

  @override
  String get filterSortPriceHigh => 'Цена: по убыванию';

  @override
  String get filterSortPriceLow => 'Цена: по возрастанию';

  @override
  String get filterApply => 'Применить';

  @override
  String get filterReset => 'Сбросить';

  @override
  String get statusFilterAll => 'Все';

  @override
  String get statusFilterAttached => 'Прикреплён';

  @override
  String get statusFilterInProgress => 'В процессе';

  @override
  String get statusFilterProofUploaded => 'Результат загружен';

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
  String get chatTitle => 'Чат';

  @override
  String get chatInputHint => 'Сообщение…';

  @override
  String get chatLoading => 'Загрузка чата…';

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
  String get registerEmailLabel => 'Email';

  @override
  String get registerEmailValidatorEmpty => 'Введите email';

  @override
  String get registerEmailValidatorInvalid => 'Введите корректный email';

  @override
  String get verifyTitle => 'Подтверждение email';

  @override
  String verifySubtitle(String email) {
    return 'Введите 6-значный код, отправленный на $email';
  }

  @override
  String get verifyCodeLabel => 'Код подтверждения';

  @override
  String get verifyButton => 'Подтвердить';

  @override
  String get verifyResend => 'Отправить код повторно';

  @override
  String verifyResendIn(int seconds) {
    return 'Повтор через $secondsс';
  }

  @override
  String get verifyErrorInvalid => 'Неверный или просроченный код';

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
  String get postJobWorkersNeededLabel => 'Работники';

  @override
  String get postJobBudgetLabel => 'Примерный бюджет (сум)';

  @override
  String get postJobBudgetHint => 'Необязательно';

  @override
  String get postJobBudgetValidatorInvalid => 'Введите корректную сумму';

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
  String jobBudgetLabel(String amount) {
    return 'Бюджет: $amount';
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
  String get dayStatusPending => 'Ожидание';

  @override
  String get dayStatusProofUploaded => 'Результат загружен';

  @override
  String get dayStatusConfirmed => 'Подтверждено';

  @override
  String get dayStatusReleased => 'Освобождено';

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

  @override
  String get jobDetailTitle => 'Детали вакансии';

  @override
  String get jobDetailChatTooltip => 'Чат';

  @override
  String get jobDetailApply => 'Откликнуться';

  @override
  String get jobDetailApplied => 'Отклик отправлен!';

  @override
  String get jobDetailChatWithHirerCard => 'Чат с заказчиком';

  @override
  String get jobDetailChatWithHirerCardBody =>
      'Обсудите детали, пока ждёте ответа.';

  @override
  String get jobDetailStart => 'Отметить начало работы';

  @override
  String get jobDetailCancel => 'Отменить вакансию';

  @override
  String get jobDetailCancelConfirmTitle => 'Отменить вакансию?';

  @override
  String get jobDetailCancelConfirmBody =>
      'Действие нельзя отменить. Дни в статусе «результат загружен» по-прежнему потребуют подтверждения.';

  @override
  String get jobDetailCancelConfirmLabel => 'Да, отменить';

  @override
  String get jobDetailCancelConfirmCancel => 'Назад';

  @override
  String get jobDetailRescindConfirmTitle => 'Отозвать предложение?';

  @override
  String get jobDetailRescindConfirmBody =>
      'Работник получит уведомление. После этого можно предложить вакансию другому.';

  @override
  String get jobDetailRescindConfirmLabel => 'Отозвать';

  @override
  String get jobDetailRescindConfirmCancel => 'Оставить предложение';

  @override
  String get jobDetailAwaitingResponse => 'Ожидание ответа';

  @override
  String get jobDetailAwaitingResponseHelp =>
      'Работник увидит кнопки «Принять» и «Отклонить» на своей стороне. Вы можете отозвать предложение, чтобы предложить его другому.';

  @override
  String get jobDetailRescindOffer => 'Отозвать предложение';

  @override
  String get jobDetailChat => 'Чат';

  @override
  String get jobDetailYouveBeenOffered => 'Вам предложили эту работу!';

  @override
  String get jobDetailAcceptLockIn =>
      'Примите, чтобы закрепить за собой. Комиссия платформы будет зарезервирована из вашего кошелька при принятии.';

  @override
  String get jobDetailOneActiveJobNote =>
      'Работник может вести только одну активную работу одновременно.';

  @override
  String get jobDetailAccept => 'Принять';

  @override
  String get jobDetailDecline => 'Отклонить';

  @override
  String get jobDetailChatWithHirer => 'Чат с заказчиком';

  @override
  String jobDetailApplicants(int count) {
    return 'Отклики ($count)';
  }

  @override
  String get jobDetailNoApplicants => 'Откликов пока нет.';

  @override
  String get jobDetailOffered => 'Предложено';

  @override
  String get jobDetailOffer => 'Предложить';

  @override
  String jobDetailApplicantMeta(
      String rating, int jobsCompleted, String dailyRate) {
    return '$rating · $jobsCompleted работ · $dailyRate/день';
  }

  @override
  String get jobDetailHiredWorker => 'Нанятый работник';

  @override
  String jobDetailHiredCrew(int count) {
    return 'Нанятые работники ($count)';
  }

  @override
  String workersHiredProgress(int filled, int needed) {
    return 'Нанято $filled из $needed работников';
  }

  @override
  String get editWorkersNeeded => 'Изменить число работников';

  @override
  String get workersNeededDialogTitle => 'Сколько работников нужно?';

  @override
  String offerMoreWorkers(int count) {
    return 'Работу можно предложить ещё $count работникам.';
  }

  @override
  String get crewAllSlotsFilled => 'Все места заняты.';

  @override
  String crewMemberDays(String name) {
    return '$name · рабочие дни';
  }

  @override
  String crewMemberDaysProgress(int confirmed, int total) {
    return 'Подтверждено дней: $confirmed из $total';
  }

  @override
  String rateWorkerTitle(String name) {
    return 'Оценить: $name';
  }

  @override
  String get rateWorkerCta => 'Оценить работника';

  @override
  String get rateWorkerBody => 'Расскажите другим, как прошла работа.';

  @override
  String get ratingRequiredHint =>
      'После каждой завершённой работы требуется оценка. Пожалуйста, оцените работника, чтобы продолжить.';

  @override
  String get ratingComment => 'Добавьте комментарий (необязательно)';

  @override
  String get ratingSubmit => 'Отправить оценку';

  @override
  String get ratingThanks => 'Спасибо за оценку!';

  @override
  String get ratingAlready => 'Вы уже оценили этого работника по этой работе.';

  @override
  String get jobDetailWorkDays => 'Рабочие дни';

  @override
  String jobDetailDayLabel(int index) {
    return 'День $index';
  }

  @override
  String get jobDetailDaySubmit => 'Сдать';

  @override
  String get jobDetailDayMarkDone => 'Отметить выполненным';

  @override
  String get jobDetailDayUploadPhoto => 'Загрузить фото';

  @override
  String get jobDetailDayConfirm => 'Подтвердить';

  @override
  String jobDetailPayPerDay(String amount) {
    return '$amount / день (наличными)';
  }

  @override
  String jobDetailCommissionHeld(String amount) {
    return 'Удержанная комиссия: $amount';
  }

  @override
  String get jobDetailErrorTitle => 'Не удалось загрузить вакансию.';

  @override
  String get jobDetailRetry => 'Повторить';

  @override
  String get jobDetailNotFound => 'Вакансия не найдена.';

  @override
  String get workerProfileTitle => 'Профиль работника';

  @override
  String get workerProfileAbout => 'О работнике';

  @override
  String get workerProfileSkills => 'Навыки';

  @override
  String get workerProfileRecentJobs => 'Недавние выполненные работы';

  @override
  String get workerProfileNoJobs => 'Выполненных работ пока нет.';

  @override
  String get workerProfileReviews => 'Отзывы';

  @override
  String get workerProfileNoReviews => 'Отзывов пока нет.';

  @override
  String get workerProfileVerified => 'Личность подтверждена';

  @override
  String get workerProfileRating => 'Рейтинг';

  @override
  String get workerProfileJobsCompleted => 'Работы';

  @override
  String get workerProfileDailyRate => 'Цена за день';

  @override
  String get workerProfileOfferButton => 'Предложить работу этому работнику';

  @override
  String get workerProfileOfferSending => 'Отправка предложения…';

  @override
  String get workerProfileOfferConfirmTitle =>
      'Отправить предложение работнику?';

  @override
  String get workerProfileOfferConfirmBody =>
      'Работник получит уведомление и сможет принять или отклонить.';

  @override
  String get workerProfileOfferConfirmLabel => 'Отправить предложение';

  @override
  String get workerProfileOfferConfirmCancel => 'Отмена';

  @override
  String get workerProfileChatTooltip => 'Чат с этим работником';

  @override
  String get workerProfileUntitledJob => 'Без названия';

  @override
  String get walletTitle => 'Кошелёк';

  @override
  String get walletAvailableBalance => 'Доступный баланс';

  @override
  String get walletReserved => 'Зарезервировано';

  @override
  String get walletTopUp => 'Пополнить';

  @override
  String get walletHistory => 'История транзакций';

  @override
  String get walletTopUpTitle => 'Пополнение кошелька';

  @override
  String get walletTopUpAmountLabel => 'Сумма';

  @override
  String get walletTopUpAmountHint => 'напр. 50 000';

  @override
  String get walletTopUpCancel => 'Отмена';

  @override
  String get walletTopUpContinue => 'Продолжить';

  @override
  String get walletTopUpOpeningPayment => 'Открываю страницу оплаты…';

  @override
  String get walletTopUpError => 'Не удалось начать пополнение';

  @override
  String get walletTypeTopup => 'Пополнение';

  @override
  String get walletTypeReserve => 'Комиссия зарезервирована';

  @override
  String get walletTypeCapture => 'Комиссия списана';

  @override
  String get walletTypeRelease => 'Комиссия возвращена';

  @override
  String get walletTypeRefund => 'Возврат';

  @override
  String get walletEmpty => 'Транзакций нет';

  @override
  String get walletEmptyBody => 'История транзакций появится здесь.';

  @override
  String get profileTitle => 'Профиль';

  @override
  String get profileSettings => 'Настройки';

  @override
  String get profileWorker => 'Работник';

  @override
  String get profileHirer => 'Заказчик';

  @override
  String get profileIdentityVerified => 'Личность подтверждена';

  @override
  String get profileRating => 'Рейтинг';

  @override
  String get profileJobsCompleted => 'выполнено работ';

  @override
  String get profileDailyRate => 'Цена за день';

  @override
  String get profileEditRateTitle => 'Установить цену за день';

  @override
  String get profileEditRateLabel => 'Цена за день';

  @override
  String get profileEditRateCancel => 'Отмена';

  @override
  String get profileEditRateSave => 'Сохранить';

  @override
  String profileEditRatePreview(String amount) {
    return 'Предпросмотр: $amount';
  }

  @override
  String get profileLogOut => 'Выйти';

  @override
  String get profileLogOutConfirmTitle => 'Выйти из аккаунта?';

  @override
  String get profileLogOutConfirmBody =>
      'Для работы с приложением потребуется войти снова.';

  @override
  String get profileLogOutConfirmAction => 'Выйти';

  @override
  String get profileLogOutConfirmCancel => 'Отмена';

  @override
  String get profileSettingsSubtitle => 'Язык · Оформление';

  @override
  String get profileVerifiedBadge => 'MyID подтверждён';

  @override
  String get profileEditName => 'Изменить имя';

  @override
  String get profileFirstName => 'Имя';

  @override
  String get profileLastName => 'Фамилия';

  @override
  String get profileEditNameSave => 'Сохранить';

  @override
  String get profileEditNameCancel => 'Отмена';

  @override
  String get profileChangePhoto => 'Изменить фото';

  @override
  String get profileTakePhoto => 'Сделать фото';

  @override
  String get profileChooseFromGallery => 'Выбрать из галереи';

  @override
  String get profileRemovePhoto => 'Удалить фото';

  @override
  String get profileUploadingPhoto => 'Загрузка фото…';

  @override
  String get settingsTitle => 'Настройки';

  @override
  String get settingsAppearanceSection => 'Оформление';

  @override
  String get settingsLanguageSection => 'Язык';

  @override
  String get settingsThemeSystem => 'Как в системе';

  @override
  String get settingsThemeLight => 'Светлая';

  @override
  String get settingsThemeDark => 'Тёмная';

  @override
  String get settingsLangEn => 'English';

  @override
  String get settingsLangUz => 'O‘zbekcha';

  @override
  String get settingsLangRu => 'Русский';

  @override
  String get settingsFooter => 'Настройки сохраняются на этом устройстве.';

  @override
  String get settingsNotifications => 'Уведомления';

  @override
  String get notifChat => 'Сообщения в чате';

  @override
  String get notifOffers => 'Предложения работы';

  @override
  String get notifJobStatus => 'Обновления статуса работы';

  @override
  String get notifSettingsError => 'Не удалось загрузить настройки уведомлений';

  @override
  String get notifSettingsSaveError => 'Не удалось сохранить настройку';

  @override
  String get notifSettingsFooter =>
      'Отключённые категории всё равно видны в уведомлениях внутри приложения.';

  @override
  String get profileChangePassword => 'Сменить пароль';

  @override
  String get currentPassword => 'Текущий пароль';

  @override
  String get newPassword => 'Новый пароль';

  @override
  String get confirmPassword => 'Подтвердите новый пароль';

  @override
  String get passwordChanged => 'Пароль изменён';

  @override
  String get passwordMismatch => 'Пароли не совпадают';

  @override
  String get passwordTooShort => 'Пароль должен содержать не менее 8 символов';

  @override
  String get passwordWrongCurrent => 'Текущий пароль неверен';

  @override
  String get passwordTooWeak =>
      'Этот пароль слишком простой. Выберите более надёжный.';

  @override
  String get profileChangePhone => 'Сменить номер телефона';

  @override
  String get newPhone => 'Новый номер телефона';

  @override
  String get phoneChanged => 'Номер телефона изменён';

  @override
  String get phoneInUse => 'Этот номер телефона уже используется';

  @override
  String get phoneInvalid => 'Введите номер телефона полностью';

  @override
  String get forgotPassword => 'Забыли пароль?';

  @override
  String get forgotPasswordSmsSoon =>
      'Для восстановления пароля нужна проверка по SMS, а она пока не подключена. Сейчас обратитесь в команду TerraJobs, чтобы сбросить пароль.';

  @override
  String get commonOk => 'ОК';

  @override
  String get notificationsTitle => 'Уведомления';

  @override
  String get notificationsMarkAllRead => 'Отметить всё прочитанным';

  @override
  String get notificationsEmpty => 'Всё прочитано';

  @override
  String get notificationsEmptyBody => 'Уведомлений пока нет.';

  @override
  String get notificationsTimeNow => 'сейчас';

  @override
  String notificationsTimeMinutes(int n) {
    return '$n мин назад';
  }

  @override
  String notificationsTimeHours(int n) {
    return '$n ч назад';
  }

  @override
  String notificationsTimeDays(int n) {
    return '$n д назад';
  }

  @override
  String get notificationsError => 'Не удалось обновить уведомление';

  @override
  String get notificationsPermissionDeniedTitle => 'Включите уведомления';

  @override
  String get notificationsPermissionDeniedBody =>
      'Пока уведомления не разрешены, вы не узнаете о новых предложениях, сообщениях и статусах работ. Их можно включить в настройках устройства.';

  @override
  String get notificationsPermissionDeniedDismiss => 'Закрыть';
}
