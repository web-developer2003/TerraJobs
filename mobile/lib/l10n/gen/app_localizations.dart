import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_uz.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
    Locale('uz')
  ];

  /// App title shown in browser tab / about screen.
  ///
  /// In en, this message translates to:
  /// **'TerraJobs'**
  String get appTitle;

  /// Generic retry button label.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// Generic cancel / dismiss label.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// Generic save / confirm label.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// Generic fallback error message.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get commonError;

  /// Generic in-progress indicator label.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get commonLoading;

  /// Generic load-path message for NetworkException (mirrors loginNetworkError's copy).
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Check your network.'**
  String get commonNetworkError;

  /// Generic load-path message for ApiTimeoutException (mirrors loginTimeoutError's copy).
  ///
  /// In en, this message translates to:
  /// **'Request timed out. Try again.'**
  String get commonTimeoutError;

  /// Day count with plural.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String formatDays(int count);

  /// Worker tab 0: job feed.
  ///
  /// In en, this message translates to:
  /// **'Find work'**
  String get navWorkerFeed;

  /// Worker tab 1: active jobs.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get navWorkerActive;

  /// Chat tab label.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get navChat;

  /// Wallet tab label.
  ///
  /// In en, this message translates to:
  /// **'Wallet'**
  String get navWallet;

  /// Profile tab label.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// Hirer tab 0: all posted jobs.
  ///
  /// In en, this message translates to:
  /// **'My postings'**
  String get navHirerPostings;

  /// Hirer tab 1: in-progress jobs.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get navHirerActive;

  /// Hirer FAB label.
  ///
  /// In en, this message translates to:
  /// **'Post a job'**
  String get navPostJob;

  /// Worker tab: incoming job offers.
  ///
  /// In en, this message translates to:
  /// **'Offers'**
  String get navOffers;

  /// Offers tab empty state title.
  ///
  /// In en, this message translates to:
  /// **'No offers yet'**
  String get offersEmptyTitle;

  /// Offers tab empty state body.
  ///
  /// In en, this message translates to:
  /// **'When a hirer offers you a job, it shows up here.'**
  String get offersEmptyBody;

  /// Find Work filter sheet title.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filterTitle;

  /// Feed filter icon tooltip.
  ///
  /// In en, this message translates to:
  /// **'Filter jobs'**
  String get filterTooltip;

  /// Filter: free-text search field.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get filterSearch;

  /// Filter: minimum budget (UZS).
  ///
  /// In en, this message translates to:
  /// **'Min price'**
  String get filterPriceMin;

  /// Filter: maximum budget (UZS).
  ///
  /// In en, this message translates to:
  /// **'Max price'**
  String get filterPriceMax;

  /// Filter: job category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get filterCategory;

  /// Filter: number of days.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get filterDays;

  /// Filter: ordering label.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get filterSort;

  /// Filter sort: newest first (default).
  ///
  /// In en, this message translates to:
  /// **'Newest'**
  String get filterSortNewest;

  /// Filter sort: budget descending.
  ///
  /// In en, this message translates to:
  /// **'Price: high to low'**
  String get filterSortPriceHigh;

  /// Filter sort: budget ascending.
  ///
  /// In en, this message translates to:
  /// **'Price: low to high'**
  String get filterSortPriceLow;

  /// Filter: apply button.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get filterApply;

  /// Filter: reset/clear button.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get filterReset;

  /// Active-tab status chip: all active.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get statusFilterAll;

  /// Active-tab status chip: attached.
  ///
  /// In en, this message translates to:
  /// **'Attached'**
  String get statusFilterAttached;

  /// Active-tab status chip: in progress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get statusFilterInProgress;

  /// Active-tab status chip: proof uploaded.
  ///
  /// In en, this message translates to:
  /// **'Proof uploaded'**
  String get statusFilterProofUploaded;

  /// Inbox screen app bar title.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get inboxTitle;

  /// Empty state title on inbox.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet'**
  String get inboxEmptyTitle;

  /// Empty state body on inbox.
  ///
  /// In en, this message translates to:
  /// **'Conversations appear here when you contact a job poster.'**
  String get inboxEmptyBody;

  /// Prefix before job id when title is unknown, e.g. 'Job #42'.
  ///
  /// In en, this message translates to:
  /// **'Job'**
  String get inboxJobPrefix;

  /// Chat conversation screen app bar title.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get chatTitle;

  /// Placeholder text in the chat message input field.
  ///
  /// In en, this message translates to:
  /// **'Message…'**
  String get chatInputHint;

  /// Loading label shown while the conversation is being fetched.
  ///
  /// In en, this message translates to:
  /// **'Loading conversation…'**
  String get chatLoading;

  /// Empty state for the worker job feed.
  ///
  /// In en, this message translates to:
  /// **'No open jobs right now.'**
  String get feedEmpty;

  /// Empty state for active jobs tabs (worker and hirer).
  ///
  /// In en, this message translates to:
  /// **'No active jobs yet.'**
  String get activeEmpty;

  /// Empty state for hirer posted jobs tab.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t posted any jobs yet.'**
  String get postingsEmpty;

  /// Login screen headline
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get loginSubtitle;

  /// No description provided for @loginPhoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get loginPhoneLabel;

  /// No description provided for @loginPhoneHint.
  ///
  /// In en, this message translates to:
  /// **'+998 90 123 45 67'**
  String get loginPhoneHint;

  /// No description provided for @loginPhoneValidatorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter your phone number'**
  String get loginPhoneValidatorEmpty;

  /// No description provided for @loginPhoneValidatorShort.
  ///
  /// In en, this message translates to:
  /// **'Enter all 9 digits'**
  String get loginPhoneValidatorShort;

  /// No description provided for @loginPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get loginPasswordLabel;

  /// No description provided for @loginPasswordValidatorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get loginPasswordValidatorEmpty;

  /// No description provided for @loginButton.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get loginButton;

  /// No description provided for @loginNoAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Register'**
  String get loginNoAccount;

  /// No description provided for @loginNetworkError.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Check your network.'**
  String get loginNetworkError;

  /// No description provided for @loginTimeoutError.
  ///
  /// In en, this message translates to:
  /// **'Request timed out. Try again.'**
  String get loginTimeoutError;

  /// No description provided for @registerTitle.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get registerTitle;

  /// No description provided for @registerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your role to get started'**
  String get registerSubtitle;

  /// No description provided for @registerRoleWorkerLabel.
  ///
  /// In en, this message translates to:
  /// **'Work'**
  String get registerRoleWorkerLabel;

  /// No description provided for @registerRoleWorkerDesc.
  ///
  /// In en, this message translates to:
  /// **'Find jobs and earn'**
  String get registerRoleWorkerDesc;

  /// No description provided for @registerRoleHirerLabel.
  ///
  /// In en, this message translates to:
  /// **'Hire'**
  String get registerRoleHirerLabel;

  /// No description provided for @registerRoleHirerDesc.
  ///
  /// In en, this message translates to:
  /// **'Post jobs and hire workers'**
  String get registerRoleHirerDesc;

  /// No description provided for @registerNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get registerNameLabel;

  /// No description provided for @registerNameValidatorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter your name'**
  String get registerNameValidatorEmpty;

  /// No description provided for @registerPhoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get registerPhoneLabel;

  /// No description provided for @registerPhoneHint.
  ///
  /// In en, this message translates to:
  /// **'+998 90 123 45 67'**
  String get registerPhoneHint;

  /// No description provided for @registerPhoneValidatorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter your phone number'**
  String get registerPhoneValidatorEmpty;

  /// No description provided for @registerPhoneValidatorShort.
  ///
  /// In en, this message translates to:
  /// **'Enter all 9 digits'**
  String get registerPhoneValidatorShort;

  /// No description provided for @registerPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get registerPasswordLabel;

  /// No description provided for @registerPasswordValidatorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a password'**
  String get registerPasswordValidatorEmpty;

  /// No description provided for @registerPasswordValidatorShort.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get registerPasswordValidatorShort;

  /// No description provided for @registerConfirmPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get registerConfirmPasswordLabel;

  /// No description provided for @registerConfirmPasswordValidatorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Repeat your password'**
  String get registerConfirmPasswordValidatorEmpty;

  /// No description provided for @registerConfirmPasswordValidatorMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get registerConfirmPasswordValidatorMismatch;

  /// No description provided for @registerButton.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get registerButton;

  /// No description provided for @registerEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get registerEmailLabel;

  /// No description provided for @registerEmailValidatorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter your email'**
  String get registerEmailValidatorEmpty;

  /// No description provided for @registerEmailValidatorInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email'**
  String get registerEmailValidatorInvalid;

  /// No description provided for @verifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify email'**
  String get verifyTitle;

  /// No description provided for @verifySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code sent to {email}'**
  String verifySubtitle(String email);

  /// No description provided for @verifyCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get verifyCodeLabel;

  /// No description provided for @verifyButton.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get verifyButton;

  /// No description provided for @verifyResend.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get verifyResend;

  /// No description provided for @verifyResendIn.
  ///
  /// In en, this message translates to:
  /// **'Resend in {seconds}s'**
  String verifyResendIn(int seconds);

  /// No description provided for @verifyErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid or expired code'**
  String get verifyErrorInvalid;

  /// No description provided for @registerWorkerNote.
  ///
  /// In en, this message translates to:
  /// **'As a worker you will top up your commission wallet before taking jobs.'**
  String get registerWorkerNote;

  /// No description provided for @registerNetworkError.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Check your network.'**
  String get registerNetworkError;

  /// No description provided for @registerTimeoutError.
  ///
  /// In en, this message translates to:
  /// **'Request timed out. Try again.'**
  String get registerTimeoutError;

  /// No description provided for @postJobTitle.
  ///
  /// In en, this message translates to:
  /// **'Post a job'**
  String get postJobTitle;

  /// No description provided for @postJobTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get postJobTitleLabel;

  /// No description provided for @postJobTitleValidatorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a job title'**
  String get postJobTitleValidatorEmpty;

  /// No description provided for @postJobTitleValidatorShort.
  ///
  /// In en, this message translates to:
  /// **'Title must be at least 3 characters'**
  String get postJobTitleValidatorShort;

  /// No description provided for @postJobDescLabel.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get postJobDescLabel;

  /// No description provided for @postJobDescHint.
  ///
  /// In en, this message translates to:
  /// **'Describe the work in detail'**
  String get postJobDescHint;

  /// No description provided for @postJobCategoryLabel.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get postJobCategoryLabel;

  /// No description provided for @postJobCategoryValidatorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Select a category'**
  String get postJobCategoryValidatorEmpty;

  /// No description provided for @postJobCityLabel.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get postJobCityLabel;

  /// No description provided for @postJobDistrictLabel.
  ///
  /// In en, this message translates to:
  /// **'District'**
  String get postJobDistrictLabel;

  /// No description provided for @postJobAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get postJobAddressLabel;

  /// No description provided for @postJobAddressHint.
  ///
  /// In en, this message translates to:
  /// **'Shown only to the hired worker'**
  String get postJobAddressHint;

  /// No description provided for @postJobDaysLabel.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get postJobDaysLabel;

  /// Post-job headcount stepper label — how many workers the job needs.
  ///
  /// In en, this message translates to:
  /// **'Workers'**
  String get postJobWorkersNeededLabel;

  /// No description provided for @postJobBudgetLabel.
  ///
  /// In en, this message translates to:
  /// **'Estimated budget (UZS)'**
  String get postJobBudgetLabel;

  /// No description provided for @postJobBudgetHint.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get postJobBudgetHint;

  /// No description provided for @postJobBudgetValidatorInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount'**
  String get postJobBudgetValidatorInvalid;

  /// No description provided for @postJobButton.
  ///
  /// In en, this message translates to:
  /// **'Post job'**
  String get postJobButton;

  /// No description provided for @postJobLeaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get postJobLeaveTitle;

  /// No description provided for @postJobLeaveBody.
  ///
  /// In en, this message translates to:
  /// **'You have unsaved changes. Leave without posting?'**
  String get postJobLeaveBody;

  /// No description provided for @postJobLeaveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get postJobLeaveConfirm;

  /// No description provided for @postJobLeaveCancel.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get postJobLeaveCancel;

  /// No description provided for @jobCardDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} day} other{{count} days}}'**
  String jobCardDays(int count);

  /// No description provided for @jobCardApplicants.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} applicant} other{{count} applicants}}'**
  String jobCardApplicants(int count);

  /// No description provided for @jobCardPayPerDay.
  ///
  /// In en, this message translates to:
  /// **'{amount}/day'**
  String jobCardPayPerDay(String amount);

  /// No description provided for @jobBudgetLabel.
  ///
  /// In en, this message translates to:
  /// **'Budget: {amount}'**
  String jobBudgetLabel(String amount);

  /// No description provided for @statusPosted.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get statusPosted;

  /// No description provided for @statusAttached.
  ///
  /// In en, this message translates to:
  /// **'Attached'**
  String get statusAttached;

  /// No description provided for @statusInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get statusInProgress;

  /// No description provided for @statusProofUploaded.
  ///
  /// In en, this message translates to:
  /// **'Proof uploaded'**
  String get statusProofUploaded;

  /// No description provided for @statusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get statusCompleted;

  /// No description provided for @statusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get statusCancelled;

  /// No description provided for @statusDisputed.
  ///
  /// In en, this message translates to:
  /// **'Disputed'**
  String get statusDisputed;

  /// No description provided for @statusExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get statusExpired;

  /// JobDay.status=pending — the worker hasn't submitted this day yet.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get dayStatusPending;

  /// JobDay.status=proof_uploaded — awaiting hirer confirmation.
  ///
  /// In en, this message translates to:
  /// **'Proof uploaded'**
  String get dayStatusProofUploaded;

  /// JobDay.status=confirmed — the hirer confirmed this day's work.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get dayStatusConfirmed;

  /// JobDay.status=released — day not worked, commission freed.
  ///
  /// In en, this message translates to:
  /// **'Released'**
  String get dayStatusReleased;

  /// Feed tab empty state title.
  ///
  /// In en, this message translates to:
  /// **'No open jobs right now'**
  String get feedEmptyTitle;

  /// Feed tab empty state body.
  ///
  /// In en, this message translates to:
  /// **'Pull to refresh or check back soon.'**
  String get feedEmptyBody;

  /// Feed tab empty state CTA.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get feedEmptyAction;

  /// Feed tab error retry label.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get feedErrorAction;

  /// Worker my-jobs empty state title.
  ///
  /// In en, this message translates to:
  /// **'No active jobs yet'**
  String get myJobsEmptyWorkerTitle;

  /// Worker my-jobs empty state body.
  ///
  /// In en, this message translates to:
  /// **'Browse the feed and apply to a job.'**
  String get myJobsEmptyWorkerBody;

  /// Hirer my-jobs empty state title.
  ///
  /// In en, this message translates to:
  /// **'No jobs posted yet'**
  String get myJobsEmptyHirerTitle;

  /// Hirer my-jobs empty state body.
  ///
  /// In en, this message translates to:
  /// **'Tap the + button to post your first job.'**
  String get myJobsEmptyHirerBody;

  /// My-jobs tab error retry label.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get myJobsErrorAction;

  /// Active jobs tab empty state title.
  ///
  /// In en, this message translates to:
  /// **'No active jobs yet'**
  String get activeEmptyTitle;

  /// Active jobs tab empty state body.
  ///
  /// In en, this message translates to:
  /// **'Active jobs appear here once you start work.'**
  String get activeEmptyBody;

  /// Active jobs tab error retry label.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get activeErrorAction;

  /// App bar title on the job detail screen.
  ///
  /// In en, this message translates to:
  /// **'Job details'**
  String get jobDetailTitle;

  /// App bar chat icon tooltip on job detail.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get jobDetailChatTooltip;

  /// Worker apply button.
  ///
  /// In en, this message translates to:
  /// **'Apply for this job'**
  String get jobDetailApply;

  /// Confirmation banner after applying.
  ///
  /// In en, this message translates to:
  /// **'Applied!'**
  String get jobDetailApplied;

  /// Title of the chat card shown to an applied worker.
  ///
  /// In en, this message translates to:
  /// **'Chat with the hirer'**
  String get jobDetailChatWithHirerCard;

  /// Body of the chat card shown to an applied worker.
  ///
  /// In en, this message translates to:
  /// **'Discuss details while you wait.'**
  String get jobDetailChatWithHirerCardBody;

  /// Hirer start-job button.
  ///
  /// In en, this message translates to:
  /// **'Mark job as started'**
  String get jobDetailStart;

  /// Cancel job button label.
  ///
  /// In en, this message translates to:
  /// **'Cancel job'**
  String get jobDetailCancel;

  /// No description provided for @jobDetailCancelConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel this job?'**
  String get jobDetailCancelConfirmTitle;

  /// No description provided for @jobDetailCancelConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This action cannot be undone. Days already in proof-uploaded state will still need confirmation.'**
  String get jobDetailCancelConfirmBody;

  /// No description provided for @jobDetailCancelConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Yes, cancel'**
  String get jobDetailCancelConfirmLabel;

  /// No description provided for @jobDetailCancelConfirmCancel.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get jobDetailCancelConfirmCancel;

  /// No description provided for @jobDetailRescindConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Rescind this offer?'**
  String get jobDetailRescindConfirmTitle;

  /// No description provided for @jobDetailRescindConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'The worker will be notified. You can offer the job to someone else afterwards.'**
  String get jobDetailRescindConfirmBody;

  /// No description provided for @jobDetailRescindConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Rescind'**
  String get jobDetailRescindConfirmLabel;

  /// No description provided for @jobDetailRescindConfirmCancel.
  ///
  /// In en, this message translates to:
  /// **'Keep offer'**
  String get jobDetailRescindConfirmCancel;

  /// No description provided for @jobDetailAwaitingResponse.
  ///
  /// In en, this message translates to:
  /// **'Awaiting response'**
  String get jobDetailAwaitingResponse;

  /// No description provided for @jobDetailAwaitingResponseHelp.
  ///
  /// In en, this message translates to:
  /// **'They\'ll see Accept and Decline on their side. You can rescind to offer someone else.'**
  String get jobDetailAwaitingResponseHelp;

  /// No description provided for @jobDetailRescindOffer.
  ///
  /// In en, this message translates to:
  /// **'Rescind offer'**
  String get jobDetailRescindOffer;

  /// No description provided for @jobDetailChat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get jobDetailChat;

  /// No description provided for @jobDetailYouveBeenOffered.
  ///
  /// In en, this message translates to:
  /// **'You\'ve been offered this job!'**
  String get jobDetailYouveBeenOffered;

  /// No description provided for @jobDetailAcceptLockIn.
  ///
  /// In en, this message translates to:
  /// **'Accept to lock in. The platform commission will be reserved from your wallet when you accept.'**
  String get jobDetailAcceptLockIn;

  /// No description provided for @jobDetailOneActiveJobNote.
  ///
  /// In en, this message translates to:
  /// **'A worker can only be on one active job at a time.'**
  String get jobDetailOneActiveJobNote;

  /// No description provided for @jobDetailAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get jobDetailAccept;

  /// No description provided for @jobDetailDecline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get jobDetailDecline;

  /// No description provided for @jobDetailChatWithHirer.
  ///
  /// In en, this message translates to:
  /// **'Chat with hirer'**
  String get jobDetailChatWithHirer;

  /// No description provided for @jobDetailApplicants.
  ///
  /// In en, this message translates to:
  /// **'Applicants ({count})'**
  String jobDetailApplicants(int count);

  /// No description provided for @jobDetailNoApplicants.
  ///
  /// In en, this message translates to:
  /// **'No applicants yet.'**
  String get jobDetailNoApplicants;

  /// Chip shown on the applicant already offered the job.
  ///
  /// In en, this message translates to:
  /// **'Offered'**
  String get jobDetailOffered;

  /// Button to offer the job to an applicant.
  ///
  /// In en, this message translates to:
  /// **'Offer'**
  String get jobDetailOffer;

  /// Applicant tile meta line.
  ///
  /// In en, this message translates to:
  /// **'{rating} · {jobsCompleted} jobs · {dailyRate}/day'**
  String jobDetailApplicantMeta(
      String rating, int jobsCompleted, String dailyRate);

  /// No description provided for @jobDetailHiredWorker.
  ///
  /// In en, this message translates to:
  /// **'Hired worker'**
  String get jobDetailHiredWorker;

  /// Header of the crew list on a multi-worker job.
  ///
  /// In en, this message translates to:
  /// **'Hired workers ({count})'**
  String jobDetailHiredCrew(int count);

  /// Headcount progress line on the job detail.
  ///
  /// In en, this message translates to:
  /// **'{filled} / {needed} workers hired'**
  String workersHiredProgress(int filled, int needed);

  /// Tooltip of the hirer's headcount edit button.
  ///
  /// In en, this message translates to:
  /// **'Change how many workers'**
  String get editWorkersNeeded;

  /// Title of the headcount editing dialog.
  ///
  /// In en, this message translates to:
  /// **'How many workers?'**
  String get workersNeededDialogTitle;

  /// Hint above the applicants list while slots remain.
  ///
  /// In en, this message translates to:
  /// **'{count} more can still be offered this job.'**
  String offerMoreWorkers(int count);

  /// Hint shown when no hiring slot is left.
  ///
  /// In en, this message translates to:
  /// **'Every worker slot is filled.'**
  String get crewAllSlotsFilled;

  /// Header of one crew member's own day track.
  ///
  /// In en, this message translates to:
  /// **'{name} · work days'**
  String crewMemberDays(String name);

  /// Per-worker day progress on a crew tile.
  ///
  /// In en, this message translates to:
  /// **'{confirmed} of {total} days confirmed'**
  String crewMemberDaysProgress(int confirmed, int total);

  /// Title of the hirer's post-completion rate-the-worker card and sheet.
  ///
  /// In en, this message translates to:
  /// **'Rate {name}'**
  String rateWorkerTitle(String name);

  /// Button label that opens the rating sheet.
  ///
  /// In en, this message translates to:
  /// **'Rate the worker'**
  String get rateWorkerCta;

  /// Soft (non-mandatory) framing text on the rate-worker card.
  ///
  /// In en, this message translates to:
  /// **'Let others know how the job went.'**
  String get rateWorkerBody;

  /// Mandatory framing text on the rate-worker card when config.ratingRequired is true (client-only prominence, not a real block).
  ///
  /// In en, this message translates to:
  /// **'Rating is required after every completed job. Please rate the worker to continue.'**
  String get ratingRequiredHint;

  /// Label/hint for the optional comment field in the rating sheet.
  ///
  /// In en, this message translates to:
  /// **'Add a comment (optional)'**
  String get ratingComment;

  /// Submit button in the rating sheet.
  ///
  /// In en, this message translates to:
  /// **'Submit rating'**
  String get ratingSubmit;

  /// Success banner after a rating is submitted.
  ///
  /// In en, this message translates to:
  /// **'Thanks for rating!'**
  String get ratingThanks;

  /// Friendly message when the server rejects a duplicate review submission.
  ///
  /// In en, this message translates to:
  /// **'You\'ve already rated this worker for this job.'**
  String get ratingAlready;

  /// No description provided for @jobDetailWorkDays.
  ///
  /// In en, this message translates to:
  /// **'Work days'**
  String get jobDetailWorkDays;

  /// No description provided for @jobDetailDayLabel.
  ///
  /// In en, this message translates to:
  /// **'Day {index}'**
  String jobDetailDayLabel(int index);

  /// No description provided for @jobDetailDaySubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get jobDetailDaySubmit;

  /// No description provided for @jobDetailDayMarkDone.
  ///
  /// In en, this message translates to:
  /// **'Mark as done'**
  String get jobDetailDayMarkDone;

  /// No description provided for @jobDetailDayUploadPhoto.
  ///
  /// In en, this message translates to:
  /// **'Upload photo'**
  String get jobDetailDayUploadPhoto;

  /// No description provided for @jobDetailDayConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get jobDetailDayConfirm;

  /// Header info row: daily rate.
  ///
  /// In en, this message translates to:
  /// **'{amount} / day (paid in cash)'**
  String jobDetailPayPerDay(String amount);

  /// Header info row: total commission for the whole job (not the amount currently reserved).
  ///
  /// In en, this message translates to:
  /// **'Job commission: {amount}'**
  String jobDetailCommissionTotal(String amount);

  /// No description provided for @jobDetailErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Could not load this job.'**
  String get jobDetailErrorTitle;

  /// No description provided for @jobDetailRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get jobDetailRetry;

  /// No description provided for @jobDetailNotFound.
  ///
  /// In en, this message translates to:
  /// **'Job not found.'**
  String get jobDetailNotFound;

  /// No description provided for @workerProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'Worker profile'**
  String get workerProfileTitle;

  /// No description provided for @workerProfileAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get workerProfileAbout;

  /// No description provided for @workerProfileSkills.
  ///
  /// In en, this message translates to:
  /// **'Skills'**
  String get workerProfileSkills;

  /// No description provided for @workerProfileRecentJobs.
  ///
  /// In en, this message translates to:
  /// **'Recent completed jobs'**
  String get workerProfileRecentJobs;

  /// No description provided for @workerProfileNoJobs.
  ///
  /// In en, this message translates to:
  /// **'No completed jobs yet.'**
  String get workerProfileNoJobs;

  /// No description provided for @workerProfileReviews.
  ///
  /// In en, this message translates to:
  /// **'Reviews'**
  String get workerProfileReviews;

  /// No description provided for @workerProfileNoReviews.
  ///
  /// In en, this message translates to:
  /// **'No reviews yet.'**
  String get workerProfileNoReviews;

  /// No description provided for @workerProfileVerified.
  ///
  /// In en, this message translates to:
  /// **'Identity verified'**
  String get workerProfileVerified;

  /// No description provided for @workerProfileRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get workerProfileRating;

  /// No description provided for @workerProfileJobsCompleted.
  ///
  /// In en, this message translates to:
  /// **'Jobs'**
  String get workerProfileJobsCompleted;

  /// No description provided for @workerProfileDailyRate.
  ///
  /// In en, this message translates to:
  /// **'Daily rate'**
  String get workerProfileDailyRate;

  /// No description provided for @workerProfileOfferButton.
  ///
  /// In en, this message translates to:
  /// **'Offer this job to worker'**
  String get workerProfileOfferButton;

  /// No description provided for @workerProfileOfferSending.
  ///
  /// In en, this message translates to:
  /// **'Sending offer…'**
  String get workerProfileOfferSending;

  /// No description provided for @workerProfileOfferConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Send offer to this worker?'**
  String get workerProfileOfferConfirmTitle;

  /// No description provided for @workerProfileOfferConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'They will receive a notification and can accept or decline.'**
  String get workerProfileOfferConfirmBody;

  /// No description provided for @workerProfileOfferConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Send offer'**
  String get workerProfileOfferConfirmLabel;

  /// No description provided for @workerProfileOfferConfirmCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get workerProfileOfferConfirmCancel;

  /// No description provided for @workerProfileChatTooltip.
  ///
  /// In en, this message translates to:
  /// **'Chat with this worker'**
  String get workerProfileChatTooltip;

  /// Fallback title for a recent job entry with no title in the payload.
  ///
  /// In en, this message translates to:
  /// **'Untitled'**
  String get workerProfileUntitledJob;

  /// No description provided for @walletTitle.
  ///
  /// In en, this message translates to:
  /// **'Wallet'**
  String get walletTitle;

  /// No description provided for @walletAvailableBalance.
  ///
  /// In en, this message translates to:
  /// **'Available balance'**
  String get walletAvailableBalance;

  /// No description provided for @walletReserved.
  ///
  /// In en, this message translates to:
  /// **'Reserved'**
  String get walletReserved;

  /// No description provided for @walletTopUp.
  ///
  /// In en, this message translates to:
  /// **'Top up'**
  String get walletTopUp;

  /// No description provided for @walletHistory.
  ///
  /// In en, this message translates to:
  /// **'Transaction history'**
  String get walletHistory;

  /// No description provided for @walletTopUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Top up wallet'**
  String get walletTopUpTitle;

  /// No description provided for @walletTopUpAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get walletTopUpAmountLabel;

  /// No description provided for @walletTopUpAmountHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 50 000'**
  String get walletTopUpAmountHint;

  /// No description provided for @walletTopUpCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get walletTopUpCancel;

  /// No description provided for @walletTopUpContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get walletTopUpContinue;

  /// No description provided for @walletTopUpOpeningPayment.
  ///
  /// In en, this message translates to:
  /// **'Opening payment page…'**
  String get walletTopUpOpeningPayment;

  /// No description provided for @walletTopUpError.
  ///
  /// In en, this message translates to:
  /// **'Could not start top-up'**
  String get walletTopUpError;

  /// No description provided for @walletTypeTopup.
  ///
  /// In en, this message translates to:
  /// **'Top-up'**
  String get walletTypeTopup;

  /// No description provided for @walletTypeReserve.
  ///
  /// In en, this message translates to:
  /// **'Commission held'**
  String get walletTypeReserve;

  /// No description provided for @walletTypeCapture.
  ///
  /// In en, this message translates to:
  /// **'Commission charged'**
  String get walletTypeCapture;

  /// No description provided for @walletTypeRelease.
  ///
  /// In en, this message translates to:
  /// **'Commission released'**
  String get walletTypeRelease;

  /// No description provided for @walletTypeRefund.
  ///
  /// In en, this message translates to:
  /// **'Refund'**
  String get walletTypeRefund;

  /// No description provided for @walletEmpty.
  ///
  /// In en, this message translates to:
  /// **'No transactions yet'**
  String get walletEmpty;

  /// No description provided for @walletEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Your transaction history will appear here.'**
  String get walletEmptyBody;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// No description provided for @profileSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get profileSettings;

  /// No description provided for @profileWorker.
  ///
  /// In en, this message translates to:
  /// **'Worker'**
  String get profileWorker;

  /// No description provided for @profileHirer.
  ///
  /// In en, this message translates to:
  /// **'Hirer'**
  String get profileHirer;

  /// No description provided for @profileIdentityVerified.
  ///
  /// In en, this message translates to:
  /// **'Identity verified'**
  String get profileIdentityVerified;

  /// No description provided for @profileRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get profileRating;

  /// No description provided for @profileJobsCompleted.
  ///
  /// In en, this message translates to:
  /// **'jobs completed'**
  String get profileJobsCompleted;

  /// No description provided for @profileDailyRate.
  ///
  /// In en, this message translates to:
  /// **'Daily rate'**
  String get profileDailyRate;

  /// No description provided for @profileEditRateTitle.
  ///
  /// In en, this message translates to:
  /// **'Set daily rate'**
  String get profileEditRateTitle;

  /// No description provided for @profileEditRateLabel.
  ///
  /// In en, this message translates to:
  /// **'Rate per day'**
  String get profileEditRateLabel;

  /// No description provided for @profileEditRateCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get profileEditRateCancel;

  /// No description provided for @profileEditRateSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get profileEditRateSave;

  /// No description provided for @profileEditRatePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview: {amount}'**
  String profileEditRatePreview(String amount);

  /// No description provided for @profileLogOut.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get profileLogOut;

  /// No description provided for @profileLogOutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Log out?'**
  String get profileLogOutConfirmTitle;

  /// No description provided for @profileLogOutConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'You will need to log in again to use the app.'**
  String get profileLogOutConfirmBody;

  /// No description provided for @profileLogOutConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get profileLogOutConfirmAction;

  /// No description provided for @profileLogOutConfirmCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get profileLogOutConfirmCancel;

  /// No description provided for @profileSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Language · Appearance'**
  String get profileSettingsSubtitle;

  /// No description provided for @profileVerifiedBadge.
  ///
  /// In en, this message translates to:
  /// **'MyID verified'**
  String get profileVerifiedBadge;

  /// No description provided for @profileEditName.
  ///
  /// In en, this message translates to:
  /// **'Edit name'**
  String get profileEditName;

  /// No description provided for @profileFirstName.
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get profileFirstName;

  /// No description provided for @profileLastName.
  ///
  /// In en, this message translates to:
  /// **'Last name'**
  String get profileLastName;

  /// No description provided for @profileEditNameSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get profileEditNameSave;

  /// No description provided for @profileEditNameCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get profileEditNameCancel;

  /// No description provided for @profileChangePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get profileChangePhoto;

  /// No description provided for @profileTakePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get profileTakePhoto;

  /// No description provided for @profileChooseFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get profileChooseFromGallery;

  /// No description provided for @profileRemovePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get profileRemovePhoto;

  /// No description provided for @profileUploadingPhoto.
  ///
  /// In en, this message translates to:
  /// **'Uploading photo…'**
  String get profileUploadingPhoto;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsAppearanceSection.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearanceSection;

  /// No description provided for @settingsLanguageSection.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguageSection;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'Match system'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsLangEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsLangEn;

  /// No description provided for @settingsLangUz.
  ///
  /// In en, this message translates to:
  /// **'O‘zbekcha'**
  String get settingsLangUz;

  /// No description provided for @settingsLangRu.
  ///
  /// In en, this message translates to:
  /// **'Русский'**
  String get settingsLangRu;

  /// No description provided for @settingsFooter.
  ///
  /// In en, this message translates to:
  /// **'Preferences are saved on this device.'**
  String get settingsFooter;

  /// Settings section header for per-category push preferences (Phase F #6).
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get settingsNotifications;

  /// No description provided for @notifChat.
  ///
  /// In en, this message translates to:
  /// **'Chat messages'**
  String get notifChat;

  /// No description provided for @notifOffers.
  ///
  /// In en, this message translates to:
  /// **'Job offers'**
  String get notifOffers;

  /// No description provided for @notifJobStatus.
  ///
  /// In en, this message translates to:
  /// **'Job status updates'**
  String get notifJobStatus;

  /// Shown when GET /me/notification-settings/ fails.
  ///
  /// In en, this message translates to:
  /// **'Could not load notification settings'**
  String get notifSettingsError;

  /// Shown when a PATCH of one category fails and the switch reverts.
  ///
  /// In en, this message translates to:
  /// **'Could not save the setting'**
  String get notifSettingsSaveError;

  /// No description provided for @notifSettingsFooter.
  ///
  /// In en, this message translates to:
  /// **'Muted categories still appear in your in-app notifications.'**
  String get notifSettingsFooter;

  /// No description provided for @profileChangePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get profileChangePassword;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get confirmPassword;

  /// No description provided for @passwordChanged.
  ///
  /// In en, this message translates to:
  /// **'Password changed'**
  String get passwordChanged;

  /// No description provided for @passwordMismatch.
  ///
  /// In en, this message translates to:
  /// **'The passwords do not match'**
  String get passwordMismatch;

  /// No description provided for @passwordTooShort.
  ///
  /// In en, this message translates to:
  /// **'The password must be at least 8 characters'**
  String get passwordTooShort;

  /// No description provided for @passwordWrongCurrent.
  ///
  /// In en, this message translates to:
  /// **'The current password is incorrect'**
  String get passwordWrongCurrent;

  /// Backend AUTH_PASSWORD_VALIDATORS rejected the new password.
  ///
  /// In en, this message translates to:
  /// **'This password is too simple. Pick a stronger one.'**
  String get passwordTooWeak;

  /// No description provided for @profileChangePhone.
  ///
  /// In en, this message translates to:
  /// **'Change phone number'**
  String get profileChangePhone;

  /// No description provided for @newPhone.
  ///
  /// In en, this message translates to:
  /// **'New phone number'**
  String get newPhone;

  /// No description provided for @phoneChanged.
  ///
  /// In en, this message translates to:
  /// **'Phone number changed'**
  String get phoneChanged;

  /// No description provided for @phoneInUse.
  ///
  /// In en, this message translates to:
  /// **'This phone number is already in use'**
  String get phoneInUse;

  /// No description provided for @phoneInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a full phone number'**
  String get phoneInvalid;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// Honest gate: no reset flow exists until an SMS provider is wired (contract #7).
  ///
  /// In en, this message translates to:
  /// **'Password reset needs SMS verification, which is not enabled yet. Please ask the TerraJobs team to reset your password for now.'**
  String get forgotPasswordSmsSoon;

  /// Generic acknowledge button label.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get commonOk;

  /// No description provided for @notificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// No description provided for @notificationsMarkAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get notificationsMarkAllRead;

  /// No description provided for @notificationsEmpty.
  ///
  /// In en, this message translates to:
  /// **'All caught up'**
  String get notificationsEmpty;

  /// No description provided for @notificationsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'You have no notifications yet.'**
  String get notificationsEmptyBody;

  /// No description provided for @notificationsTimeNow.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get notificationsTimeNow;

  /// No description provided for @notificationsTimeMinutes.
  ///
  /// In en, this message translates to:
  /// **'{n}m ago'**
  String notificationsTimeMinutes(int n);

  /// No description provided for @notificationsTimeHours.
  ///
  /// In en, this message translates to:
  /// **'{n}h ago'**
  String notificationsTimeHours(int n);

  /// No description provided for @notificationsTimeDays.
  ///
  /// In en, this message translates to:
  /// **'{n}d ago'**
  String notificationsTimeDays(int n);

  /// No description provided for @notificationsError.
  ///
  /// In en, this message translates to:
  /// **'Could not update notification'**
  String get notificationsError;

  /// Denied-permission hint title (Task C3).
  ///
  /// In en, this message translates to:
  /// **'Turn on notifications'**
  String get notificationsPermissionDeniedTitle;

  /// Denied-permission hint body.
  ///
  /// In en, this message translates to:
  /// **'You won\'t get alerts for offers, messages, or job updates until notifications are allowed. You can turn them on in your device Settings.'**
  String get notificationsPermissionDeniedBody;

  /// Denied-permission hint close button.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get notificationsPermissionDeniedDismiss;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru', 'uz'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
    case 'uz':
      return AppLocalizationsUz();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
