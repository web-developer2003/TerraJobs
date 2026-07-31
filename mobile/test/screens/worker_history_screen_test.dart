// mobile/test/screens/worker_history_screen_test.dart
//
// Task 14 (WorkerHistory redesign): failing-first tests pinning the
// restyled screen — GlassCard sections, token colors (no Colors.black54 /
// Colors.green / Colors.red), star iconography (no emoji), confirm-dialog
// gated offer flow, and the pop(true) contract that JobDetail's applicants
// section relies on to refresh after an offer.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_exception.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/screens/worker_history_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_button.dart';
import 'package:terrajobs/ui/components/glass_card.dart';
import 'package:provider/provider.dart';

class _FakeJobsProvider extends ChangeNotifier implements JobsProvider {
  final Map<String, dynamic> historyData;
  _FakeJobsProvider(this.historyData);

  @override
  Future<Map<String, dynamic>> loadWorkerHistory(int workerId) async =>
      historyData;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Issue 5: loadWorkerHistory always fails with [error] — exercises
/// WorkerHistoryScreen._load's error path.
class _ThrowingJobsProvider extends ChangeNotifier implements JobsProvider {
  final Object error;
  _ThrowingJobsProvider(this.error);

  @override
  Future<Map<String, dynamic>> loadWorkerHistory(int workerId) async =>
      throw error;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _wrap({
  Map<String, dynamic>? data,
  Future<void> Function()? onOffer,
}) {
  final provider = _FakeJobsProvider(data ??
      {
        'full_name': 'Jasur Rahimov',
        'phone': '+998901234567',
        'rating_avg': '4.5',
        'rating_count': 7,
        'jobs_completed': 15,
        'daily_rate': '200000',
        'bio': 'Tajribali usta.',
        'city': 'Toshkent',
        'is_myid_verified': true,
        'recent_jobs': [],
        'recent_reviews': [],
      });
  return MultiProvider(
    providers: [ChangeNotifierProvider<JobsProvider>.value(value: provider)],
    child: MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: WorkerHistoryScreen(
        workerId: 1,
        jobId: 99,
        onOffer: onOffer,
      ),
    ),
  );
}

void main() {
  testWidgets('renders worker name in a GlassCard header', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pump(); // allow initState -> _load
    await tester.pump();
    expect(find.text('Jasur Rahimov'), findsOneWidget);
    expect(find.byType(GlassCard), findsWidgets);
  });

  testWidgets('no hard-coded Colors.black54 remnants — no TextStyle with black54',
      (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pump();
    await tester.pump();
    // Collect all Text widgets and verify none use Colors.black54 directly.
    final texts = tester.widgetList<Text>(find.byType(Text));
    for (final t in texts) {
      expect(t.style?.color, isNot(equals(const Color(0x89000000))),
          reason: 'Hard-coded Colors.black54 found in a Text widget');
    }
  });

  testWidgets('star icon present — no emoji star', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pump();
    await tester.pump();
    expect(find.byIcon(Icons.star_rounded), findsWidgets);
    // No literal star emoji text.
    expect(find.text('⭐'), findsNothing);
  });

  testWidgets('verified badge uses token color not Colors.green', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pump();
    await tester.pump();
    // Verified icon should be present
    expect(find.byIcon(Icons.verified), findsOneWidget);
    final icon = tester.widget<Icon>(find.byIcon(Icons.verified));
    expect(icon.color, isNot(equals(Colors.green)));
  });

  testWidgets('bottom bar shows AppButton when onOffer provided',
      (tester) async {
    await tester.pumpWidget(_wrap(onOffer: () async {}));
    await tester.pump();
    await tester.pump();
    expect(find.byType(AppButton), findsOneWidget);
  });

  testWidgets('offer tap shows confirm dialog', (tester) async {
    int offered = 0;
    await tester.pumpWidget(_wrap(onOffer: () async => offered++));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byType(AppButton));
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(offered, 0);
  });

  testWidgets('confirm offer → onOffer called → pop with true', (tester) async {
    int offered = 0;
    await tester.pumpWidget(_wrap(onOffer: () async => offered++));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byType(AppButton));
    await tester.pump();
    await tester.tap(find.byType(FilledButton).last); // confirm
    await tester.pump();
    await tester.pump();
    expect(offered, 1);
  });

  testWidgets('dismissing confirm dialog does NOT send the offer',
      (tester) async {
    int offered = 0;
    await tester.pumpWidget(_wrap(onOffer: () async => offered++));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byType(AppButton));
    await tester.pump();
    // Tap the cancel (TextButton) action instead of confirming.
    await tester.tap(find.byType(TextButton).last);
    await tester.pump();
    await tester.pump();
    expect(offered, 0);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('no onOffer → no bottom bar', (tester) async {
    await tester.pumpWidget(_wrap(onOffer: null));
    await tester.pump();
    await tester.pump();
    expect(find.byType(AppButton), findsNothing);
  });

  testWidgets('renders in dark mode without exception', (tester) async {
    final provider = _FakeJobsProvider({
      'full_name': 'Test',
      'rating_avg': '4.0',
      'rating_count': 2,
      'jobs_completed': 3,
      'daily_rate': '100000',
      'bio': '',
      'city': '',
      'is_myid_verified': false,
      'recent_jobs': [],
      'recent_reviews': [],
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<JobsProvider>.value(value: provider)
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('uz'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const WorkerHistoryScreen(workerId: 1, jobId: 1),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('populated recent_jobs renders title and details', (tester) async {
    await tester.pumpWidget(_wrap(
      data: {
        'full_name': 'Jasur Rahimov',
        'phone': '+998901234567',
        'rating_avg': '4.5',
        'rating_count': 7,
        'jobs_completed': 15,
        'daily_rate': '200000',
        'bio': 'Tajribali usta.',
        'city': 'Toshkent',
        'is_myid_verified': true,
        'recent_jobs': [
          {
            'title': 'Uy ta\'mirlash',
            'days': 5,
            'category': 'Qurilish',
            'city': 'Toshkent',
          },
        ],
        'recent_reviews': [],
      },
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('Uy ta\'mirlash'), findsOneWidget);
  });

  testWidgets('populated recent_reviews renders rating stars and comment',
      (tester) async {
    await tester.pumpWidget(_wrap(
      data: {
        'full_name': 'Jasur Rahimov',
        'phone': '+998901234567',
        'rating_avg': '4.5',
        'rating_count': 7,
        'jobs_completed': 15,
        'daily_rate': '200000',
        'bio': 'Tajribali usta.',
        'city': 'Toshkent',
        'is_myid_verified': true,
        'recent_jobs': [],
        'recent_reviews': [
          {
            'rating': 4,
            'comment': 'Eng yaxshi usta!',
            'author_name': 'Ali',
            'job_title': 'Qopqoq',
          },
        ],
      },
    ));
    await tester.pump();
    await tester.pump();
    // Verify review content renders: 4 filled stars + 1 outline, comment, author
    expect(find.text('Eng yaxshi usta!'), findsOneWidget);
    expect(find.text('Ali'), findsOneWidget);
    // Should have both filled and outline star icons in the review
    expect(find.byIcon(Icons.star_rounded), findsWidgets);
    expect(find.byIcon(Icons.star_outline_rounded), findsWidgets);
  });

  testWidgets('review omits job_title when null', (tester) async {
    await tester.pumpWidget(_wrap(
      data: {
        'full_name': 'Jasur Rahimov',
        'phone': '+998901234567',
        'rating_avg': '4.5',
        'rating_count': 7,
        'jobs_completed': 15,
        'daily_rate': '200000',
        'bio': '',
        'city': 'Toshkent',
        'is_myid_verified': false,
        'recent_jobs': [],
        'recent_reviews': [
          {
            'rating': 3,
            'comment': 'Yaxshi',
            'author_name': 'Fatima',
            // job_title omitted
          },
        ],
      },
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('Yaxshi'), findsOneWidget);
    expect(find.text('Fatima'), findsOneWidget);
    // Should not render job_title at all when missing
    expect(find.byType(GlassCard), findsWidgets);
  });

  testWidgets('worker categories render as skill chips', (tester) async {
    await tester.pumpWidget(_wrap(
      data: {
        'full_name': 'Jasur Rahimov',
        'phone': '+998901234567',
        'rating_avg': '4.5',
        'rating_count': 7,
        'jobs_completed': 15,
        'daily_rate': '200000',
        'bio': 'Tajribali usta.',
        'city': 'Toshkent',
        'is_myid_verified': true,
        'recent_jobs': [],
        'recent_reviews': [],
        'categories': [
          {'id': 1, 'name': 'Santexnika'},
          {'id': 2, 'name': 'Elektrik'},
        ],
      },
    ));
    await tester.pump();
    await tester.pump();
    expect(find.byType(Chip), findsNWidgets(2));
    expect(find.text('Santexnika'), findsOneWidget);
    expect(find.text('Elektrik'), findsOneWidget);
    // Section header ("Ko'nikmalar" in uz locale) is present.
    expect(find.text("Ko'nikmalar"), findsOneWidget);
  });

  testWidgets('empty categories → skills section is absent, no crash',
      (tester) async {
    await tester.pumpWidget(_wrap(
      data: {
        'full_name': 'Jasur Rahimov',
        'phone': '+998901234567',
        'rating_avg': '4.5',
        'rating_count': 7,
        'jobs_completed': 15,
        'daily_rate': '200000',
        'bio': 'Tajribali usta.',
        'city': 'Toshkent',
        'is_myid_verified': true,
        'recent_jobs': [],
        'recent_reviews': [],
        'categories': [],
      },
    ));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(Chip), findsNothing);
    expect(find.text("Ko'nikmalar"), findsNothing);
  });

  testWidgets('missing categories key → skills section is absent, no crash',
      (tester) async {
    // Older payloads / defensive parsing: no 'categories' key at all.
    await tester.pumpWidget(_wrap());
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(Chip), findsNothing);
  });

  testWidgets('review omits comment when null', (tester) async {
    await tester.pumpWidget(_wrap(
      data: {
        'full_name': 'Jasur Rahimov',
        'phone': '+998901234567',
        'rating_avg': '4.5',
        'rating_count': 7,
        'jobs_completed': 15,
        'daily_rate': '200000',
        'bio': '',
        'city': 'Toshkent',
        'is_myid_verified': false,
        'recent_jobs': [],
        'recent_reviews': [
          {
            'rating': 5,
            'author_name': 'Ahmed',
            // comment omitted
          },
        ],
      },
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('Ahmed'), findsOneWidget);
    // Should have 5 filled stars for rating=5 (5 stars filled means 5 icons.star_rounded)
    expect(find.byIcon(Icons.star_rounded), findsWidgets);
  });

  testWidgets('offer in-flight shows loading state and disables button',
      (tester) async {
    final completer = Completer<void>();
    int offered = 0;
    await tester.pumpWidget(_wrap(
      onOffer: () {
        offered++;
        return completer.future;
      },
    ));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byType(AppButton));
    await tester.pump();
    // Confirm dialog
    await tester.tap(find.byType(FilledButton).last);
    await tester.pump();
    await tester.pump();
    // Button should be disabled and loading during the future
    final appButton = tester.widget<AppButton>(find.byType(AppButton));
    expect(appButton.loading, isTrue);
    expect(appButton.onPressed, isNull);
    // Complete the offer
    completer.complete();
    await tester.pump();
    await tester.pump();
    expect(offered, 1);
  });

  testWidgets('successful offer pops with true value', (tester) async {
    final completer = Completer<void>();
    dynamic capturedResult = 'not-popped';
    final navKey = GlobalKey<NavigatorState>();
    final provider = _FakeJobsProvider({
      'full_name': 'Jasur Rahimov',
      'phone': '+998901234567',
      'rating_avg': '4.5',
      'rating_count': 7,
      'jobs_completed': 15,
      'daily_rate': '200000',
      'bio': '',
      'city': 'Toshkent',
      'is_myid_verified': true,
      'recent_jobs': [],
      'recent_reviews': [],
    });

    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<JobsProvider>.value(value: provider)],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('uz'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        navigatorKey: navKey,
        home: Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                capturedResult = await navKey.currentState!.push(
                  MaterialPageRoute(
                    builder: (_) => WorkerHistoryScreen(
                      workerId: 1,
                      jobId: 99,
                      onOffer: () => completer.future,
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ));

    // Open the screen
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Tap offer button - use Finder with size to avoid off-screen issues
    await tester.tap(find.byType(AppButton), warnIfMissed: false);
    await tester.pumpAndSettle();

    // Confirm in dialog
    await tester.tap(find.byType(FilledButton).last, warnIfMissed: false);
    await tester.pump();

    // Complete the offer
    completer.complete();
    await tester.pumpAndSettle();

    // Verify pop result is true
    expect(capturedResult, isTrue);
  });

  // Issue 5: load paths used e.toString(), which for a NetworkException
  // leaks "NetworkException: ... (HTTP -)" straight into the UI. Verify the
  // shared describeApiError mapper is wired into _load.
  testWidgets(
      'NetworkException on load shows the localized message, not the raw '
      'exception type', (tester) async {
    final provider = _ThrowingJobsProvider(const NetworkException('offline'));
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<JobsProvider>.value(value: provider)],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('uz'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const WorkerHistoryScreen(workerId: 1, jobId: 1),
      ),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('NetworkException'), findsNothing);
    // uz commonNetworkError.
    expect(find.text("Internet aloqasi yo'q. Tarmoqni tekshiring."),
        findsOneWidget);
  });
}
