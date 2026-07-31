// mobile/test/screens/home_screen_tabs_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/empty_state.dart';
import 'package:terrajobs/ui/components/skeleton.dart';
import 'package:terrajobs/screens/home_screen.dart';

// _FeedTabBody and _MyJobsTabBody are package-private in home_screen.dart.
// We expose them via @visibleForTesting top-level functions FeedTabBodyForTest
// and MyJobsTabBodyForTest so tests import them without duplicating logic.

Widget _l10nWrap(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('FeedTab body shows SkeletonList while loading', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      FeedTabBodyForTest(loading: true),
    ));
    await tester.pump();
    expect(find.byType(SkeletonList), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('FeedTab body shows EmptyState when feed empty', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      FeedTabBodyForTest(loading: false, feed: const []),
    ));
    await tester.pump();
    expect(find.byType(EmptyState), findsOneWidget);
  });

  testWidgets('FeedTab body shows error text + retry on error', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      FeedTabBodyForTest(
          loading: false, feed: const [], error: "Ulanib bo'lmadi"),
    ));
    await tester.pump();
    expect(find.textContaining("Ulanib bo'lmadi"), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsOneWidget);
  });

  testWidgets('FeedTab list has no BackdropFilter (perf budget)', (tester) async {
    final jobs = List.generate(
      3,
      (i) => Job(
          id: i,
          title: 'Job $i',
          description: '',
          city: 'Toshkent',
          district: '',
          days: 1,
          status: 'posted'),
    );
    await tester.pumpWidget(_l10nWrap(
      FeedTabBodyForTest(loading: false, feed: jobs),
    ));
    // Drain staggered-entrance timers (index * 40 ms, max 8 items → 320 ms).
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('OffersTab body shows EmptyState when there are no offers',
      (tester) async {
    await tester.pumpWidget(_l10nWrap(
      OffersTabBodyForTest(loading: false, offers: const []),
    ));
    await tester.pump();
    expect(find.byType(EmptyState), findsOneWidget);
  });

  testWidgets('OffersTab body renders a JobCard per offered job', (tester) async {
    final offers = [
      Job(
          id: 7,
          title: 'Offered job',
          description: '',
          city: 'Toshkent',
          district: '',
          days: 1,
          status: 'posted'),
    ];
    await tester.pumpWidget(_l10nWrap(
      OffersTabBodyForTest(loading: false, offers: offers),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Offered job'), findsOneWidget);
    expect(find.byType(EmptyState), findsNothing);
  });

  testWidgets('MyJobsTab body hirer empty state — no CTA button', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      MyJobsTabBodyForTest(
          loading: false, myJobs: const [], role: 'hirer'),
    ));
    await tester.pump();
    expect(find.byType(EmptyState), findsOneWidget);
    // Hirer uses FAB, not an in-EmptyState button
    expect(find.byType(ElevatedButton), findsNothing);
  });

  testWidgets('MyJobsTab body worker empty — has action label', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      MyJobsTabBodyForTest(
          loading: false, myJobs: const [], role: 'worker'),
    ));
    await tester.pump();
    expect(find.byType(EmptyState), findsOneWidget);
    // Worker empty state shows a CTA pointing to feed
    final emptyState = tester.widget<EmptyState>(find.byType(EmptyState));
    expect(emptyState.actionLabel, isNotNull);
  });

  testWidgets('ActiveTab worker empty state has onGoToFeed action', (tester) async {
    bool actionTapped = false;
    await tester.pumpWidget(_l10nWrap(
      ActiveTabBodyForTest(
        loading: false,
        activeJobs: const [],
        isHirer: false,
        onGoToFeed: () => actionTapped = true,
      ),
    ));
    await tester.pump();
    expect(find.byType(EmptyState), findsOneWidget);
    final emptyState = tester.widget<EmptyState>(find.byType(EmptyState));
    expect(emptyState.actionLabel, isNotNull);
    expect(emptyState.onAction, isNotNull);
    // Simulate tapping the action
    emptyState.onAction?.call();
    expect(actionTapped, isTrue);
  });

  testWidgets('ActiveTab hirer empty state has no action button', (tester) async {
    await tester.pumpWidget(_l10nWrap(
      ActiveTabBodyForTest(
        loading: false,
        activeJobs: const [],
        isHirer: true,
      ),
    ));
    await tester.pump();
    expect(find.byType(EmptyState), findsOneWidget);
    final emptyState = tester.widget<EmptyState>(find.byType(EmptyState));
    expect(emptyState.actionLabel, isNull);
    expect(emptyState.onAction, isNull);
  });

  testWidgets('ActiveTab uses normal padding when hasFab is false', (tester) async {
    final jobs = [
      Job(
        id: 1,
        title: 'Job 1',
        description: '',
        city: 'Toshkent',
        district: '',
        days: 1,
        status: 'attached',
      ),
    ];
    await tester.pumpWidget(_l10nWrap(
      ActiveTabBodyForTest(
        loading: false,
        activeJobs: jobs,
        hasFab: false,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final listView = tester.widget<ListView>(find.byType(ListView));
    // When hasFab is false, bottom padding should be 16
    expect((listView.padding as EdgeInsets).bottom, 16.0);
  });

  testWidgets('ActiveTab uses FAB padding when hasFab is true', (tester) async {
    final jobs = [
      Job(
        id: 1,
        title: 'Job 1',
        description: '',
        city: 'Toshkent',
        district: '',
        days: 1,
        status: 'attached',
      ),
    ];
    await tester.pumpWidget(_l10nWrap(
      ActiveTabBodyForTest(
        loading: false,
        activeJobs: jobs,
        hasFab: true,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final listView = tester.widget<ListView>(find.byType(ListView));
    // When hasFab is true, bottom padding should be 88 + status bar height
    // We'll check that it's at least 88
    expect((listView.padding as EdgeInsets).bottom, greaterThanOrEqualTo(88.0));
  });
}
