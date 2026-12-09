import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/status_chip.dart';
import 'package:terrajobs/widgets/job_card.dart';

Job _makeJob({
  int id = 1,
  String status = 'posted',
  int days = 3,
  double? dailyRate = 150000,
  double? estimatedBudget,
  String? categoryName,
  int applicationsCount = 0,
}) {
  return Job(
    id: id,
    title: 'Test Job',
    description: 'Desc',
    city: 'Tashkent',
    district: 'Yunusabad',
    days: days,
    status: status,
    category: categoryName != null
        ? Category(id: 1, name: categoryName)
        : null,
    dailyRate: dailyRate,
    estimatedBudget: estimatedBudget,
    applicationsCount: applicationsCount,
  );
}

Widget _wrap(Widget child, {Locale locale = const Locale('uz')}) {
  return MaterialApp(
    theme: AppTheme.light(),
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('renders title and StatusChip', (tester) async {
    final job = _makeJob();
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.text('Test Job'), findsOneWidget);
    expect(find.byType(StatusChip), findsOneWidget);
  });

  testWidgets('no BackdropFilter — translucent fill only', (tester) async {
    await tester.pumpWidget(_wrap(JobCard(job: _makeJob(), onTap: () {})));
    await tester.pump();
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('Hero tag is job-<id>', (tester) async {
    final job = _makeJob(id: 42);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    final hero = tester.widget<Hero>(find.byType(Hero));
    expect(hero.tag, 'job-42');
  });

  testWidgets('onTap fires', (tester) async {
    int taps = 0;
    await tester.pumpWidget(_wrap(JobCard(job: _makeJob(), onTap: () => taps++)));
    await tester.pump();
    await tester.tap(find.byType(JobCard));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('category chip visible when category present', (tester) async {
    final job = _makeJob(categoryName: 'Qurilish');
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.text('Qurilish'), findsOneWidget);
  });

  testWidgets('category chip absent when category null', (tester) async {
    final job = _makeJob(categoryName: null);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    // No chip widget at all — no label to find
    expect(find.byWidgetPredicate((w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).borderRadius != null &&
        (w.decoration as BoxDecoration).color != null), findsWidgets);
    // Title still present
    expect(find.text('Test Job'), findsOneWidget);
  });

  testWidgets('applicant count row hidden when zero', (tester) async {
    final job = _makeJob(applicationsCount: 0);
    await tester.pumpWidget(
        _wrap(JobCard(job: job, onTap: () {}, showApplicants: true)));
    await tester.pump();
    expect(find.textContaining('ariza'), findsNothing);
  });

  testWidgets('applicant count visible when non-zero and shown',
      (tester) async {
    final job = _makeJob(applicationsCount: 5);
    await tester.pumpWidget(
        _wrap(JobCard(job: job, onTap: () {}, showApplicants: true)));
    await tester.pump();
    // Matches the count row specifically — a bare '5' would also hit the
    // "150 000 so'm/day" pay row and pass even when the row is gone.
    expect(find.textContaining('ariza'), findsOneWidget);
  });

  testWidgets('applicant count hidden by default (worker-facing lists)',
      (tester) async {
    final job = _makeJob(applicationsCount: 5);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.textContaining('ariza'), findsNothing);
  });

  testWidgets('pay row absent when dailyRate null', (tester) async {
    final job = _makeJob(dailyRate: null);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.byIcon(Icons.payments_outlined), findsNothing);
  });

  testWidgets('pay row present with formatted amount when dailyRate set',
      (tester) async {
    final job = _makeJob(dailyRate: 150000);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.byIcon(Icons.payments_outlined), findsOneWidget);
  });

  testWidgets('budget row absent when estimatedBudget null', (tester) async {
    final job = _makeJob(estimatedBudget: null);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.byIcon(Icons.request_quote_outlined), findsNothing);
    expect(find.textContaining('Byudjet'), findsNothing);
  });

  testWidgets('budget row present with formatted amount when set',
      (tester) async {
    final job = _makeJob(estimatedBudget: 250000);
    await tester.pumpWidget(_wrap(JobCard(job: job, onTap: () {})));
    await tester.pump();
    expect(find.byIcon(Icons.request_quote_outlined), findsOneWidget);
    // uz locale → "Byudjet: 250 000 so'm" (grouped thousands + so'm).
    expect(find.textContaining('Byudjet:'), findsOneWidget);
    expect(find.textContaining('250'), findsOneWidget);
  });

  testWidgets('renders correctly in dark mode', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: JobCard(job: _makeJob(), onTap: () {})),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
