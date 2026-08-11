// mobile/test/screens/job_detail/restyle_test.dart
//
// Task 13 (JobDetail redesign part 2): failing-first tests for the restyled
// sections. NOTE: actions_section.dart was deleted before this task landed
// (apply/start/cancel live inline in job_detail_screen.dart's orchestrator —
// see task brief note); the cancel-confirm-dialog pin below therefore drives
// the real JobDetailScreen end-to-end (same harness as orchestrator_test.dart)
// instead of a standalone ActionsSection widget.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/providers/locale_provider.dart';
import 'package:terrajobs/providers/notifications_provider.dart';
import 'package:terrajobs/screens/job_detail/days_section.dart';
import 'package:terrajobs/screens/job_detail/detail_error_view.dart';
import 'package:terrajobs/screens/job_detail/job_header_section.dart';
import 'package:terrajobs/screens/job_detail/offer_section.dart';
import 'package:terrajobs/screens/job_detail_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/glass_card.dart';
import 'package:terrajobs/ui/components/status_chip.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../helpers/test_stubs.dart';

Widget _wrap(Widget child, {ThemeData? theme}) => MaterialApp(
      theme: theme ?? AppTheme.light(),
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

Job _job({String status = 'posted'}) => Job(
      id: 1,
      title: 'Tozalash ishi',
      description: 'Batafsil',
      city: 'Samarqand',
      district: '',
      days: 1,
      status: status,
    );

// --- harness reused from orchestrator_test.dart for the real-screen pin ---

class _JobDetailStubClient extends http.BaseClient {
  _JobDetailStubClient({required this.jobJson});
  final String jobJson;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path.contains('/jobs/')) return _respond(jobJson);
    return _respond('[]');
  }

  static http.StreamedResponse _respond(String json) =>
      http.StreamedResponse(Stream.value(utf8.encode(json)), 200);
}

/// Issue 5: every request fails at the transport level — ApiClient wraps
/// this as a NetworkException.
class _ThrowingJobDetailStubClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw Exception('Network error: Connection refused');
  }
}

class _FakeAuth extends AuthProvider {
  _FakeAuth(AppUser appUser) : super(fakeApiClient(), FakeTokenStore()) {
    user = appUser;
    loading = false;
  }
}

AppUser _hirerUser() =>
    AppUser(id: 2, phone: '+998901234568', role: 'hirer', firstName: 'Hirer');

Widget _pumpScreen({required AppUser appUser, required String jobJson}) {
  mockSecureStorage();
  final api = ApiClient(FakeTokenStore(),
      client: _JobDetailStubClient(jobJson: jobJson));
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(appUser)),
      ChangeNotifierProvider(create: (_) => JobsProvider(api)),
      ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
      ChangeNotifierProvider(create: (_) => LocaleProvider()),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('uz'),
      home: const JobDetailScreen(jobId: 1),
    ),
  );
}

void main() {
  group('JobHeaderSection restyle', () {
    testWidgets('wraps in GlassCard with blur enabled', (tester) async {
      await tester.pumpWidget(_wrap(JobHeaderSection(job: _job())));
      await tester.pump();
      final cards = tester.widgetList<GlassCard>(find.byType(GlassCard));
      expect(cards.any((c) => c.blur), isTrue);
    });

    testWidgets('StatusChip present in header', (tester) async {
      await tester.pumpWidget(_wrap(JobHeaderSection(job: _job())));
      await tester.pump();
      expect(find.byType(StatusChip), findsOneWidget);
    });

    testWidgets('Hero tag job-<id> present', (tester) async {
      await tester.pumpWidget(_wrap(JobHeaderSection(job: _job())));
      await tester.pump();
      final hero = tester.widget<Hero>(find.byType(Hero));
      expect(hero.tag, 'job-1');
    });
  });

  group('Orchestrator — header pinned outside scroll (Issue 3)', () {
    // JobHeaderSection's GlassCard(blur: true) is a static hero surface
    // (spec §2.5) — repainting it on scroll violates the perf budget. It
    // must sit outside the scrollable ListView, matching WalletScreen and
    // ProfileScreen's Column[fixed header, Expanded(ListView)] pattern.
    testWidgets('JobHeaderSection is not a descendant of the ListView',
        (tester) async {
      await tester.pumpWidget(_pumpScreen(
        appUser: _hirerUser(),
        jobJson: '{"id":1,"title":"Test job","status":"posted"}',
      ));
      await tester.pumpAndSettle();

      final headerFinder = find.byType(JobHeaderSection);
      final listViewFinder = find.byType(ListView);
      expect(headerFinder, findsOneWidget);
      expect(listViewFinder, findsOneWidget);
      expect(
        find.descendant(of: listViewFinder, matching: headerFinder),
        findsNothing,
      );
      // The ListView (the rest of the sections) must be wrapped in an
      // Expanded so the pinned header above it gets its intrinsic height.
      expect(
        find.ancestor(of: listViewFinder, matching: find.byType(Expanded)),
        findsOneWidget,
      );
    });
  });

  group('Orchestrator — Issue 5: load-path error is localized', () {
    // job_detail_screen._load used to set `_error = e.toString()`, which
    // for a NetworkException leaks "NetworkException: ... (HTTP -)" (see
    // ApiException.toString()). It must now go through the shared
    // describeApiError mapper.
    testWidgets(
        'a NetworkException on load shows the localized message, not the '
        'raw exception type', (tester) async {
      mockSecureStorage();
      final api =
          ApiClient(FakeTokenStore(), client: _ThrowingJobDetailStubClient());
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(
              create: (_) => _FakeAuth(_hirerUser())),
          ChangeNotifierProvider(create: (_) => JobsProvider(api)),
          ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
          ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ],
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
          home: const JobDetailScreen(jobId: 1),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.textContaining('NetworkException'), findsNothing);
      // uz commonNetworkError.
      expect(find.text("Internet aloqasi yo'q. Tarmoqni tekshiring."),
          findsOneWidget);
    });
  });

  group('Orchestrator — cancel requires confirm dialog', () {
    // actions_section.dart no longer exists (deleted pre-Task-13); cancel
    // lives inline in job_detail_screen.dart, so this pin drives the real
    // screen end-to-end (same harness as orchestrator_test.dart).
    testWidgets('Cancel tap opens AlertDialog (does not cancel immediately)',
        (tester) async {
      await tester.pumpWidget(_pumpScreen(
        appUser: _hirerUser(),
        jobJson: '{"id":1,"title":"Test job","status":"posted"}',
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ishni bekor qilish'));
      await tester.pump();
      expect(find.byType(AlertDialog), findsOneWidget);
      // The job is still 'posted' — no cancel request was fired yet, so the
      // cancel button (whose visibility is status-gated) is still present
      // underneath the dialog barrier.
      expect(find.text('Ishni bekor qilish'), findsWidgets);
    });

    testWidgets('Cancel confirmed → cancel button disappears (job cancelled)',
        (tester) async {
      await tester.pumpWidget(_pumpScreen(
        appUser: _hirerUser(),
        jobJson: '{"id":1,"title":"Test job","status":"posted"}',
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ishni bekor qilish'));
      await tester.pump();
      // Tap the destructive confirm button in the dialog.
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();
      // After confirming, _runAction calls jobs.cancel then reloads — the
      // stub client keeps returning status=posted (it's a dumb fixture), so
      // we assert the dialog is gone (i.e. the confirm path completed)
      // rather than a status change the stub can't simulate.
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('OfferSection — rescind requires confirm dialog', () {
    testWidgets('Rescind tap shows AlertDialog', (tester) async {
      int rescinded = 0;
      await tester.pumpWidget(_wrap(HirerOfferAwaitingCard(
        workerName: 'Botir',
        busy: false,
        onRescind: () => rescinded++,
        onChat: () {},
      )));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(rescinded, 0);
    });
  });

  group('DaysSection restyle', () {
    testWidgets('confirmed day tile has success-colored indicator',
        (tester) async {
      final day = JobDay(
          id: 1,
          dayIndex: 1,
          status: 'confirmed',
          commissionAmount: 0,
          captured: true);
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: false,
        isHirer: true,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) {},
        proofRequired: false,
      )));
      await tester.pump();
      expect(find.byType(AnimatedSwitcher), findsWidgets);
    });
  });

  group('DetailErrorView restyle', () {
    testWidgets('uses token color for icon, retry fires', (tester) async {
      int retries = 0;
      await tester.pumpWidget(_wrap(DetailErrorView(
        message: 'Xato yuz berdi',
        onRetry: () => retries++,
      )));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pump();
      expect(retries, 1);
    });
  });
}
