// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Handsman';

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
  String get inboxTitle => 'Chat';

  @override
  String get inboxEmptyTitle => 'No conversations yet';

  @override
  String get inboxEmptyBody =>
      'Conversations appear here when you contact a job poster.';

  @override
  String get inboxJobPrefix => 'Job';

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
}
