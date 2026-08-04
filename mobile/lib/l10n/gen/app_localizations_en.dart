// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'TerraJobs';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonError => 'Something went wrong';

  @override
  String get commonLoading => 'Loading…';

  @override
  String get commonNetworkError =>
      'No internet connection. Check your network.';

  @override
  String get commonTimeoutError => 'Request timed out. Try again.';

  @override
  String formatDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get navWorkerFeed => 'Find work';

  @override
  String get navWorkerActive => 'Active';

  @override
  String get navChat => 'Chat';

  @override
  String get navWallet => 'Wallet';

  @override
  String get navProfile => 'Profile';

  @override
  String get navHirerPostings => 'My postings';

  @override
  String get navHirerActive => 'Active';

  @override
  String get navPostJob => 'Post a job';

  @override
  String get navOffers => 'Offers';

  @override
  String get offersEmptyTitle => 'No offers yet';

  @override
  String get offersEmptyBody =>
      'When a hirer offers you a job, it shows up here.';

  @override
  String get filterTitle => 'Filters';

  @override
  String get filterTooltip => 'Filter jobs';

  @override
  String get filterSearch => 'Search';

  @override
  String get filterPriceMin => 'Min price';

  @override
  String get filterPriceMax => 'Max price';

  @override
  String get filterCategory => 'Category';

  @override
  String get filterDays => 'Days';

  @override
  String get filterSort => 'Sort by';

  @override
  String get filterSortNewest => 'Newest';

  @override
  String get filterSortPriceHigh => 'Price: high to low';

  @override
  String get filterSortPriceLow => 'Price: low to high';

  @override
  String get filterApply => 'Apply';

  @override
  String get filterReset => 'Reset';

  @override
  String get statusFilterAll => 'All';

  @override
  String get statusFilterAttached => 'Attached';

  @override
  String get statusFilterInProgress => 'In progress';

  @override
  String get statusFilterProofUploaded => 'Proof uploaded';

  @override
  String get inboxTitle => 'Chat';

  @override
  String get inboxEmptyTitle => 'No conversations yet';

  @override
  String get inboxEmptyBody =>
      'Conversations appear here when you contact a job poster.';

  @override
  String get inboxJobPrefix => 'Job';

  @override
  String get chatTitle => 'Chat';

  @override
  String get chatInputHint => 'Message…';

  @override
  String get chatLoading => 'Loading conversation…';

  @override
  String get feedEmpty => 'No open jobs right now.';

  @override
  String get activeEmpty => 'No active jobs yet.';

  @override
  String get postingsEmpty => 'You haven\'t posted any jobs yet.';

  @override
  String get loginTitle => 'Log in';

  @override
  String get loginSubtitle => 'Welcome back';

  @override
  String get loginPhoneLabel => 'Phone';

  @override
  String get loginPhoneHint => '+998 90 123 45 67';

  @override
  String get loginPhoneValidatorEmpty => 'Enter your phone number';

  @override
  String get loginPhoneValidatorShort => 'Enter all 9 digits';

  @override
  String get loginPasswordLabel => 'Password';

  @override
  String get loginPasswordValidatorEmpty => 'Enter your password';

  @override
  String get loginButton => 'Log in';

  @override
  String get loginNoAccount => 'Don\'t have an account? Register';

  @override
  String get loginNetworkError => 'No internet connection. Check your network.';

  @override
  String get loginTimeoutError => 'Request timed out. Try again.';

  @override
  String get registerTitle => 'Create account';

  @override
  String get registerSubtitle => 'Choose your role to get started';

  @override
  String get registerRoleWorkerLabel => 'Work';

  @override
  String get registerRoleWorkerDesc => 'Find jobs and earn';

  @override
  String get registerRoleHirerLabel => 'Hire';

  @override
  String get registerRoleHirerDesc => 'Post jobs and hire workers';

  @override
  String get registerNameLabel => 'Full name';

  @override
  String get registerNameValidatorEmpty => 'Enter your name';

  @override
  String get registerPhoneLabel => 'Phone';

  @override
  String get registerPhoneHint => '+998 90 123 45 67';

  @override
  String get registerPhoneValidatorEmpty => 'Enter your phone number';

  @override
  String get registerPhoneValidatorShort => 'Enter all 9 digits';

  @override
  String get registerPasswordLabel => 'Password';

  @override
  String get registerPasswordValidatorEmpty => 'Enter a password';

  @override
  String get registerPasswordValidatorShort =>
      'Password must be at least 6 characters';

  @override
  String get registerConfirmPasswordLabel => 'Confirm password';

  @override
  String get registerConfirmPasswordValidatorEmpty => 'Repeat your password';

  @override
  String get registerConfirmPasswordValidatorMismatch =>
      'Passwords do not match';

  @override
  String get registerButton => 'Create account';

  @override
  String get registerEmailLabel => 'Email';

  @override
  String get registerEmailValidatorEmpty => 'Enter your email';

  @override
  String get registerEmailValidatorInvalid => 'Enter a valid email';

  @override
  String get verifyTitle => 'Verify email';

  @override
  String verifySubtitle(String email) {
    return 'Enter the 6-digit code sent to $email';
  }

  @override
  String get verifyCodeLabel => 'Verification code';

  @override
  String get verifyButton => 'Verify';

  @override
  String get verifyResend => 'Resend code';

  @override
  String verifyResendIn(int seconds) {
    return 'Resend in ${seconds}s';
  }

  @override
  String get verifyErrorInvalid => 'Invalid or expired code';

  @override
  String get registerWorkerNote =>
      'As a worker you will top up your commission wallet before taking jobs.';

  @override
  String get registerNetworkError =>
      'No internet connection. Check your network.';

  @override
  String get registerTimeoutError => 'Request timed out. Try again.';

  @override
  String get postJobTitle => 'Post a job';

  @override
  String get postJobTitleLabel => 'Title';

  @override
  String get postJobTitleValidatorEmpty => 'Enter a job title';

  @override
  String get postJobTitleValidatorShort =>
      'Title must be at least 3 characters';

  @override
  String get postJobDescLabel => 'Description';

  @override
  String get postJobDescHint => 'Describe the work in detail';

  @override
  String get postJobCategoryLabel => 'Category';

  @override
  String get postJobCategoryValidatorEmpty => 'Select a category';

  @override
  String get postJobCityLabel => 'City';

  @override
  String get postJobDistrictLabel => 'District';

  @override
  String get postJobAddressLabel => 'Address';

  @override
  String get postJobAddressHint => 'Shown only to the hired worker';

  @override
  String get postJobDaysLabel => 'Days';

  @override
  String get postJobWorkersNeededLabel => 'Workers';

  @override
  String get postJobBudgetLabel => 'Estimated budget (UZS)';

  @override
  String get postJobBudgetHint => 'Optional';

  @override
  String get postJobBudgetValidatorInvalid => 'Enter a valid amount';

  @override
  String get postJobButton => 'Post job';

  @override
  String get postJobLeaveTitle => 'Discard changes?';

  @override
  String get postJobLeaveBody =>
      'You have unsaved changes. Leave without posting?';

  @override
  String get postJobLeaveConfirm => 'Discard';

  @override
  String get postJobLeaveCancel => 'Keep editing';

  @override
  String jobCardDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '$count day',
    );
    return '$_temp0';
  }

  @override
  String jobCardApplicants(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count applicants',
      one: '$count applicant',
    );
    return '$_temp0';
  }

  @override
  String jobCardPayPerDay(String amount) {
    return '$amount/day';
  }

  @override
  String jobBudgetLabel(String amount) {
    return 'Budget: $amount';
  }

  @override
  String get statusPosted => 'Open';

  @override
  String get statusAttached => 'Attached';

  @override
  String get statusInProgress => 'In progress';

  @override
  String get statusProofUploaded => 'Proof uploaded';

  @override
  String get statusCompleted => 'Completed';

  @override
  String get statusCancelled => 'Cancelled';

  @override
  String get statusDisputed => 'Disputed';

  @override
  String get statusExpired => 'Expired';

  @override
  String get dayStatusPending => 'Pending';

  @override
  String get dayStatusProofUploaded => 'Proof uploaded';

  @override
  String get dayStatusConfirmed => 'Confirmed';

  @override
  String get dayStatusReleased => 'Released';

  @override
  String get feedEmptyTitle => 'No open jobs right now';

  @override
  String get feedEmptyBody => 'Pull to refresh or check back soon.';

  @override
  String get feedEmptyAction => 'Refresh';

  @override
  String get feedErrorAction => 'Retry';

  @override
  String get myJobsEmptyWorkerTitle => 'No active jobs yet';

  @override
  String get myJobsEmptyWorkerBody => 'Browse the feed and apply to a job.';

  @override
  String get myJobsEmptyHirerTitle => 'No jobs posted yet';

  @override
  String get myJobsEmptyHirerBody => 'Tap the + button to post your first job.';

  @override
  String get myJobsErrorAction => 'Retry';

  @override
  String get activeEmptyTitle => 'No active jobs yet';

  @override
  String get activeEmptyBody => 'Active jobs appear here once you start work.';

  @override
  String get activeErrorAction => 'Retry';

  @override
  String get jobDetailTitle => 'Job details';

  @override
  String get jobDetailChatTooltip => 'Chat';

  @override
  String get jobDetailApply => 'Apply for this job';

  @override
  String get jobDetailApplied => 'Applied!';

  @override
  String get jobDetailChatWithHirerCard => 'Chat with the hirer';

  @override
  String get jobDetailChatWithHirerCardBody =>
      'Discuss details while you wait.';

  @override
  String get jobDetailStart => 'Mark job as started';

  @override
  String get jobDetailCancel => 'Cancel job';

  @override
  String get jobDetailCancelConfirmTitle => 'Cancel this job?';

  @override
  String get jobDetailCancelConfirmBody =>
      'This action cannot be undone. Days already in proof-uploaded state will still need confirmation.';

  @override
  String get jobDetailCancelConfirmLabel => 'Yes, cancel';

  @override
  String get jobDetailCancelConfirmCancel => 'Go back';

  @override
  String get jobDetailRescindConfirmTitle => 'Rescind this offer?';

  @override
  String get jobDetailRescindConfirmBody =>
      'The worker will be notified. You can offer the job to someone else afterwards.';

  @override
  String get jobDetailRescindConfirmLabel => 'Rescind';

  @override
  String get jobDetailRescindConfirmCancel => 'Keep offer';

  @override
  String get jobDetailAwaitingResponse => 'Awaiting response';

  @override
  String get jobDetailAwaitingResponseHelp =>
      'They\'ll see Accept and Decline on their side. You can rescind to offer someone else.';

  @override
  String get jobDetailRescindOffer => 'Rescind offer';

  @override
  String get jobDetailChat => 'Chat';

  @override
  String get jobDetailYouveBeenOffered => 'You\'ve been offered this job!';

  @override
  String get jobDetailAcceptLockIn =>
      'Accept to lock in. The platform commission will be reserved from your wallet when you accept.';

  @override
  String get jobDetailOneActiveJobNote =>
      'A worker can only be on one active job at a time.';

  @override
  String get jobDetailAccept => 'Accept';

  @override
  String get jobDetailDecline => 'Decline';

  @override
  String get jobDetailChatWithHirer => 'Chat with hirer';

  @override
  String jobDetailApplicants(int count) {
    return 'Applicants ($count)';
  }

  @override
  String get jobDetailNoApplicants => 'No applicants yet.';

  @override
  String get jobDetailOffered => 'Offered';

  @override
  String get jobDetailOffer => 'Offer';

  @override
  String jobDetailApplicantMeta(
      String rating, int jobsCompleted, String dailyRate) {
    return '$rating · $jobsCompleted jobs · $dailyRate/day';
  }

  @override
  String get jobDetailHiredWorker => 'Hired worker';

  @override
  String jobDetailHiredCrew(int count) {
    return 'Hired workers ($count)';
  }

  @override
  String workersHiredProgress(int filled, int needed) {
    return '$filled / $needed workers hired';
  }

  @override
  String get editWorkersNeeded => 'Change how many workers';

  @override
  String get workersNeededDialogTitle => 'How many workers?';

  @override
  String offerMoreWorkers(int count) {
    return '$count more can still be offered this job.';
  }

  @override
  String get crewAllSlotsFilled => 'Every worker slot is filled.';

  @override
  String crewMemberDays(String name) {
    return '$name · work days';
  }

  @override
  String crewMemberDaysProgress(int confirmed, int total) {
    return '$confirmed of $total days confirmed';
  }

  @override
  String rateWorkerTitle(String name) {
    return 'Rate $name';
  }

  @override
  String get rateWorkerCta => 'Rate the worker';

  @override
  String get rateWorkerBody => 'Let others know how the job went.';

  @override
  String get ratingRequiredHint =>
      'Rating is required after every completed job. Please rate the worker to continue.';

  @override
  String get ratingComment => 'Add a comment (optional)';

  @override
  String get ratingSubmit => 'Submit rating';

  @override
  String get ratingThanks => 'Thanks for rating!';

  @override
  String get ratingAlready => 'You\'ve already rated this worker for this job.';

  @override
  String get jobDetailWorkDays => 'Work days';

  @override
  String jobDetailDayLabel(int index) {
    return 'Day $index';
  }

  @override
  String get jobDetailDaySubmit => 'Submit';

  @override
  String get jobDetailDayMarkDone => 'Mark as done';

  @override
  String get jobDetailDayUploadPhoto => 'Upload photo';

  @override
  String get jobDetailDayConfirm => 'Confirm';

  @override
  String jobDetailPayPerDay(String amount) {
    return '$amount / day (paid in cash)';
  }

  @override
  String jobDetailCommissionHeld(String amount) {
    return 'Commission held: $amount';
  }

  @override
  String get jobDetailErrorTitle => 'Could not load this job.';

  @override
  String get jobDetailRetry => 'Retry';

  @override
  String get jobDetailNotFound => 'Job not found.';

  @override
  String get workerProfileTitle => 'Worker profile';

  @override
  String get workerProfileAbout => 'About';

  @override
  String get workerProfileSkills => 'Skills';

  @override
  String get workerProfileRecentJobs => 'Recent completed jobs';

  @override
  String get workerProfileNoJobs => 'No completed jobs yet.';

  @override
  String get workerProfileReviews => 'Reviews';

  @override
  String get workerProfileNoReviews => 'No reviews yet.';

  @override
  String get workerProfileVerified => 'Identity verified';

  @override
  String get workerProfileRating => 'Rating';

  @override
  String get workerProfileJobsCompleted => 'Jobs';

  @override
  String get workerProfileDailyRate => 'Daily rate';

  @override
  String get workerProfileOfferButton => 'Offer this job to worker';

  @override
  String get workerProfileOfferSending => 'Sending offer…';

  @override
  String get workerProfileOfferConfirmTitle => 'Send offer to this worker?';

  @override
  String get workerProfileOfferConfirmBody =>
      'They will receive a notification and can accept or decline.';

  @override
  String get workerProfileOfferConfirmLabel => 'Send offer';

  @override
  String get workerProfileOfferConfirmCancel => 'Cancel';

  @override
  String get workerProfileChatTooltip => 'Chat with this worker';

  @override
  String get workerProfileUntitledJob => 'Untitled';

  @override
  String get walletTitle => 'Wallet';

  @override
  String get walletAvailableBalance => 'Available balance';

  @override
  String get walletReserved => 'Reserved';

  @override
  String get walletTopUp => 'Top up';

  @override
  String get walletHistory => 'Transaction history';

  @override
  String get walletTopUpTitle => 'Top up wallet';

  @override
  String get walletTopUpAmountLabel => 'Amount';

  @override
  String get walletTopUpAmountHint => 'e.g. 50 000';

  @override
  String get walletTopUpCancel => 'Cancel';

  @override
  String get walletTopUpContinue => 'Continue';

  @override
  String get walletTopUpOpeningPayment => 'Opening payment page…';

  @override
  String get walletTopUpError => 'Could not start top-up';

  @override
  String get walletTypeTopup => 'Top-up';

  @override
  String get walletTypeReserve => 'Commission held';

  @override
  String get walletTypeCapture => 'Commission charged';

  @override
  String get walletTypeRelease => 'Commission released';

  @override
  String get walletTypeRefund => 'Refund';

  @override
  String get walletEmpty => 'No transactions yet';

  @override
  String get walletEmptyBody => 'Your transaction history will appear here.';

  @override
  String get profileTitle => 'Profile';

  @override
  String get profileSettings => 'Settings';

  @override
  String get profileWorker => 'Worker';

  @override
  String get profileHirer => 'Hirer';

  @override
  String get profileIdentityVerified => 'Identity verified';

  @override
  String get profileRating => 'Rating';

  @override
  String get profileJobsCompleted => 'jobs completed';

  @override
  String get profileDailyRate => 'Daily rate';

  @override
  String get profileEditRateTitle => 'Set daily rate';

  @override
  String get profileEditRateLabel => 'Rate per day';

  @override
  String get profileEditRateCancel => 'Cancel';

  @override
  String get profileEditRateSave => 'Save';

  @override
  String profileEditRatePreview(String amount) {
    return 'Preview: $amount';
  }

  @override
  String get profileLogOut => 'Log out';

  @override
  String get profileLogOutConfirmTitle => 'Log out?';

  @override
  String get profileLogOutConfirmBody =>
      'You will need to log in again to use the app.';

  @override
  String get profileLogOutConfirmAction => 'Log out';

  @override
  String get profileLogOutConfirmCancel => 'Cancel';

  @override
  String get profileSettingsSubtitle => 'Language · Appearance';

  @override
  String get profileVerifiedBadge => 'MyID verified';

  @override
  String get profileEditName => 'Edit name';

  @override
  String get profileFirstName => 'First name';

  @override
  String get profileLastName => 'Last name';

  @override
  String get profileEditNameSave => 'Save';

  @override
  String get profileEditNameCancel => 'Cancel';

  @override
  String get profileChangePhoto => 'Change photo';

  @override
  String get profileTakePhoto => 'Take photo';

  @override
  String get profileChooseFromGallery => 'Choose from gallery';

  @override
  String get profileRemovePhoto => 'Remove photo';

  @override
  String get profileUploadingPhoto => 'Uploading photo…';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAppearanceSection => 'Appearance';

  @override
  String get settingsLanguageSection => 'Language';

  @override
  String get settingsThemeSystem => 'Match system';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsLangEn => 'English';

  @override
  String get settingsLangUz => 'O‘zbekcha';

  @override
  String get settingsLangRu => 'Русский';

  @override
  String get settingsFooter => 'Preferences are saved on this device.';

  @override
  String get settingsNotifications => 'Notifications';

  @override
  String get notifChat => 'Chat messages';

  @override
  String get notifOffers => 'Job offers';

  @override
  String get notifJobStatus => 'Job status updates';

  @override
  String get notifSettingsError => 'Could not load notification settings';

  @override
  String get notifSettingsSaveError => 'Could not save the setting';

  @override
  String get notifSettingsFooter =>
      'Muted categories still appear in your in-app notifications.';

  @override
  String get profileChangePassword => 'Change password';

  @override
  String get currentPassword => 'Current password';

  @override
  String get newPassword => 'New password';

  @override
  String get confirmPassword => 'Confirm new password';

  @override
  String get passwordChanged => 'Password changed';

  @override
  String get passwordMismatch => 'The passwords do not match';

  @override
  String get passwordTooShort => 'The password must be at least 8 characters';

  @override
  String get passwordWrongCurrent => 'The current password is incorrect';

  @override
  String get passwordTooWeak =>
      'This password is too simple. Pick a stronger one.';

  @override
  String get profileChangePhone => 'Change phone number';

  @override
  String get newPhone => 'New phone number';

  @override
  String get phoneChanged => 'Phone number changed';

  @override
  String get phoneInUse => 'This phone number is already in use';

  @override
  String get phoneInvalid => 'Enter a full phone number';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get forgotPasswordSmsSoon =>
      'Password reset needs SMS verification, which is not enabled yet. Please ask the TerraJobs team to reset your password for now.';

  @override
  String get commonOk => 'OK';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get notificationsMarkAllRead => 'Mark all read';

  @override
  String get notificationsEmpty => 'All caught up';

  @override
  String get notificationsEmptyBody => 'You have no notifications yet.';

  @override
  String get notificationsTimeNow => 'now';

  @override
  String notificationsTimeMinutes(int n) {
    return '${n}m ago';
  }

  @override
  String notificationsTimeHours(int n) {
    return '${n}h ago';
  }

  @override
  String notificationsTimeDays(int n) {
    return '${n}d ago';
  }

  @override
  String get notificationsError => 'Could not update notification';

  @override
  String get notificationsPermissionDeniedTitle => 'Turn on notifications';

  @override
  String get notificationsPermissionDeniedBody =>
      'You won\'t get alerts for offers, messages, or job updates until notifications are allowed. You can turn them on in your device Settings.';

  @override
  String get notificationsPermissionDeniedDismiss => 'Dismiss';
}
