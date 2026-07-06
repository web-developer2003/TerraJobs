import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/l10n/gen/app_localizations.dart';
import 'package:handsman/models/job.dart';
import 'package:handsman/models/user.dart';
import 'package:handsman/providers/locale_provider.dart';
import 'package:handsman/screens/job_detail/applicants_section.dart';
import 'package:handsman/screens/job_detail/days_section.dart';
import 'package:handsman/screens/job_detail/detail_error_view.dart';
import 'package:handsman/screens/job_detail/job_header_section.dart';
import 'package:handsman/screens/job_detail/offer_section.dart';
import 'package:handsman/ui/app_theme.dart';
import 'package:provider/provider.dart';

import '../../helpers/test_stubs.dart';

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

// offer_section.dart widgets use L10n.t(context, ...), which reads
// LocaleProvider from the tree — wrap with that provider too, and stub
// secure storage since LocaleProvider's constructor reads from it.
Widget _wrapWithLocale(Widget child) {
  mockSecureStorage();
  return ChangeNotifierProvider<LocaleProvider>(
    create: (_) => LocaleProvider(),
    child: _wrap(child),
  );
}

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

    // Item 2b: PopupMenu routing pin. A swapped 'upload' <-> 'done' mapping
    // in _DayTile.onSelected must fail this test.
    testWidgets(
        "selecting 'upload' menu item fires onUpload, not onMarkDone",
        (tester) async {
      int uploadCalls = 0;
      int markDoneCalls = 0;
      final day = JobDay(
          id: 4,
          dayIndex: 1,
          status: 'pending',
          commissionAmount: 0,
          captured: false);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: true,
        isHirer: false,
        busy: false,
        onUpload: (_) => uploadCalls++,
        onMarkDone: (_) => markDoneCalls++,
        onConfirm: (_) {},
      )));
      await tester.pump();
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upload photo'));
      await tester.pumpAndSettle();
      expect(uploadCalls, 1);
      expect(markDoneCalls, 0);
    });

    testWidgets(
        "selecting 'Mark as done' menu item fires onMarkDone, not onUpload",
        (tester) async {
      int uploadCalls = 0;
      int markDoneCalls = 0;
      final day = JobDay(
          id: 5,
          dayIndex: 1,
          status: 'pending',
          commissionAmount: 0,
          captured: false);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: true,
        isHirer: false,
        busy: false,
        onUpload: (_) => uploadCalls++,
        onMarkDone: (_) => markDoneCalls++,
        onConfirm: (_) {},
      )));
      await tester.pump();
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as done'));
      await tester.pumpAndSettle();
      expect(markDoneCalls, 1);
      expect(uploadCalls, 0);
    });

    // Item 2c: hirer confirm-day busy pin.
    testWidgets('busy:true disables the Confirm button', (tester) async {
      final day = JobDay(
          id: 6,
          dayIndex: 1,
          status: 'proof_uploaded',
          commissionAmount: 0,
          captured: false);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: false,
        isHirer: true,
        busy: true,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) {},
      )));
      await tester.pump();
      final btn = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirm'));
      expect(btn.onPressed, isNull);
    });
  });

  group('WorkerOfferCard (offer_section.dart)', () {
    testWidgets(
        'renders accept+decline buttons and commission/lock-in copy',
        (tester) async {
      await tester.pumpWidget(_wrapWithLocale(WorkerOfferCard(
        busy: false,
        onAccept: () {},
        onDecline: () {},
        onChat: () {},
      )));
      await tester.pump();
      expect(find.text("You've been offered this job!"), findsOneWidget);
      expect(
          find.text(
              'Accept to lock in. The platform commission will be reserved from your wallet when you accept.'),
          findsOneWidget);
      expect(
          find.text(
              '• A worker can only be on one active job at a time.'),
          findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Accept'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Decline'), findsOneWidget);
    });

    testWidgets('accept fires onAccept once', (tester) async {
      int calls = 0;
      await tester.pumpWidget(_wrapWithLocale(WorkerOfferCard(
        busy: false,
        onAccept: () => calls++,
        onDecline: () {},
        onChat: () {},
      )));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Accept'));
      await tester.pump();
      expect(calls, 1);
    });

    testWidgets('decline fires onDecline once', (tester) async {
      int calls = 0;
      await tester.pumpWidget(_wrapWithLocale(WorkerOfferCard(
        busy: false,
        onAccept: () {},
        onDecline: () => calls++,
        onChat: () {},
      )));
      await tester.pump();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Decline'));
      await tester.pump();
      expect(calls, 1);
    });

    testWidgets('busy:true disables BOTH accept and decline', (tester) async {
      await tester.pumpWidget(_wrapWithLocale(WorkerOfferCard(
        busy: true,
        onAccept: () {},
        onDecline: () {},
        onChat: () {},
      )));
      await tester.pump();
      final accept =
          tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Accept'));
      final decline = tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Decline'));
      expect(accept.onPressed, isNull);
      expect(decline.onPressed, isNull);
    });
  });

  group('HirerOfferAwaitingCard (offer_section.dart)', () {
    testWidgets('renders rescind button', (tester) async {
      await tester.pumpWidget(_wrapWithLocale(HirerOfferAwaitingCard(
        workerName: 'Ali Valiyev',
        busy: false,
        onRescind: () {},
        onChat: () {},
      )));
      await tester.pump();
      expect(find.text('Ali Valiyev'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Rescind offer'),
          findsOneWidget);
    });

    testWidgets('fires onRescind', (tester) async {
      int calls = 0;
      await tester.pumpWidget(_wrapWithLocale(HirerOfferAwaitingCard(
        workerName: 'Ali Valiyev',
        busy: false,
        onRescind: () => calls++,
        onChat: () {},
      )));
      await tester.pump();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Rescind offer'));
      await tester.pump();
      expect(calls, 1);
    });

    testWidgets('busy:true disables rescind', (tester) async {
      await tester.pumpWidget(_wrapWithLocale(HirerOfferAwaitingCard(
        workerName: 'Ali Valiyev',
        busy: true,
        onRescind: () {},
        onChat: () {},
      )));
      await tester.pump();
      final btn = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Rescind offer'));
      expect(btn.onPressed, isNull);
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
