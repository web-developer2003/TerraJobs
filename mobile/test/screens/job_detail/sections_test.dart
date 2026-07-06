import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/l10n/gen/app_localizations.dart';
import 'package:handsman/models/job.dart';
import 'package:handsman/models/user.dart';
import 'package:handsman/screens/job_detail/applicants_section.dart';
import 'package:handsman/screens/job_detail/days_section.dart';
import 'package:handsman/screens/job_detail/detail_error_view.dart';
import 'package:handsman/screens/job_detail/job_header_section.dart';
import 'package:handsman/ui/app_theme.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

Job _job({String status = 'posted', List<JobDay> days = const []}) => Job(
      id: 1,
      title: 'Ish sarlavhasi',
      description: 'Tavsif',
      city: 'Toshkent',
      district: 'Chilonzor',
      days: 2,
      status: status,
      workDays: days,
    );

WorkerProfile _worker() => WorkerProfile(
      id: 1,
      userId: 10,
      fullName: 'Ali Valiyev',
      phone: '+998901234567',
      ratingAvg: 4.7,
      ratingCount: 5,
      jobsCompleted: 12,
      dailyRate: 120000,
      isMyidVerified: false,
      isBlocked: false,
    );

void main() {
  group('JobHeaderSection', () {
    testWidgets('shows title and city', (tester) async {
      await tester.pumpWidget(_wrap(JobHeaderSection(job: _job())));
      await tester.pump();
      expect(find.text('Ish sarlavhasi'), findsOneWidget);
      expect(find.textContaining('Toshkent'), findsOneWidget);
    });
  });

  group('ApplicantsSection', () {
    testWidgets('shows applicant name and offer button', (tester) async {
      final app = JobApplication(
        id: 1,
        status: 'applied',
        message: 'Men tayyor',
        worker: _worker(),
      );
      await tester.pumpWidget(_wrap(ApplicantsSection(
        apps: [app],
        busy: false,
        offeredApplication: null,
        onTap: (_) {},
        onOffer: (_) {},
        onChat: null,
      )));
      await tester.pump();
      expect(find.text('Ali Valiyev'), findsOneWidget);
    });

    testWidgets('offer button disabled when busy=true', (tester) async {
      final app = JobApplication(
        id: 1,
        status: 'applied',
        message: '',
        worker: _worker(),
      );
      await tester.pumpWidget(_wrap(ApplicantsSection(
        apps: [app],
        busy: true,
        offeredApplication: null,
        onTap: (_) {},
        onOffer: (_) {},
        onChat: null,
      )));
      await tester.pump();
      // FilledButton with null onPressed is disabled
      final btn = tester.widget<FilledButton>(find.byType(FilledButton).first);
      expect(btn.onPressed, isNull);
    });
  });

  group('DaysSection', () {
    testWidgets('worker pending day has submit popup', (tester) async {
      final day = JobDay(
          id: 1,
          dayIndex: 1,
          status: 'pending',
          commissionAmount: 0,
          captured: false);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: true,
        isHirer: false,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) {},
      )));
      await tester.pump();
      expect(find.byType(PopupMenuButton<String>), findsOneWidget);
    });

    testWidgets('hirer awaiting-confirm day has Confirm button', (tester) async {
      final day = JobDay(
          id: 2,
          dayIndex: 1,
          status: 'proof_uploaded',
          commissionAmount: 0,
          captured: false);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: false,
        isHirer: true,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) {},
      )));
      await tester.pump();
      expect(find.text('Confirm'), findsOneWidget);
    });

    testWidgets('confirm fires callback', (tester) async {
      int calls = 0;
      final day = JobDay(
          id: 3,
          dayIndex: 1,
          status: 'proof_uploaded',
          commissionAmount: 0,
          captured: false);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: false,
        isHirer: true,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) => calls++,
      )));
      await tester.pump();
      await tester.tap(find.text('Confirm'));
      await tester.pump();
      expect(calls, 1);
    });
  });

  group('DetailErrorView', () {
    testWidgets('shows message and retry button', (tester) async {
      int retries = 0;
      await tester.pumpWidget(_wrap(DetailErrorView(
        message: 'Server xatosi',
        onRetry: () => retries++,
      )));
      await tester.pump();
      expect(find.textContaining('Server xatosi'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pump();
      expect(retries, 1);
    });
  });
}
