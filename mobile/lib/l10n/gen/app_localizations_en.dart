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
}
