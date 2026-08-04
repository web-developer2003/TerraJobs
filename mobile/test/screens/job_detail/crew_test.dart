// mobile/test/screens/job_detail/crew_test.dart
//
// GJ4 (multiple workers per job) — job detail pins for the crew view:
// headcount progress, N hired workers, N open offers, applicants marked
// offered from `open_offers`, and per-worker day tracks. Same path-routing
// stub harness as orchestrator_test.dart, but pinned to the EN copy so the
// assertions read as the contract.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/config_provider.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/providers/locale_provider.dart';
import 'package:terrajobs/providers/notifications_provider.dart';
import 'package:terrajobs/providers/reviews_provider.dart';
import 'package:terrajobs/screens/job_detail/crew_section.dart';
import 'package:terrajobs/screens/job_detail_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';

import '../../helpers/test_stubs.dart';

class _JobDetailStubClient extends http.BaseClient {
  _JobDetailStubClient({required this.jobJson, this.applicationsJson = '[]'});
  final String jobJson;
  final String applicationsJson;

  final List<String> posted = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (request.method == 'POST') posted.add(path);
    if (path.endsWith('/applications/')) return _respond(applicationsJson);
    if (path.contains('/jobs/')) return _respond(jobJson);
    return _respond('[]');
  }

  static http.StreamedResponse _respond(String json) =>
      http.StreamedResponse(Stream.value(utf8.encode(json)), 200);
}

class _FakeAuth extends AuthProvider {
  _FakeAuth(AppUser appUser) : super(fakeApiClient(), FakeTokenStore()) {
    user = appUser;
    loading = false;
  }
}

AppUser _hirerUser() =>
    AppUser(id: 2, phone: '+998901234568', role: 'hirer', firstName: 'Hirer');
AppUser _workerUser({int id = 11}) =>
    AppUser(id: id, phone: '+998901234567', role: 'worker', firstName: 'Ali');

Widget _pump({
  required AppUser appUser,
  required String jobJson,
  String applicationsJson = '[]',
  _JobDetailStubClient? client,
}) {
  mockSecureStorage();
  final api = ApiClient(
    FakeTokenStore(),
    client: client ??
        _JobDetailStubClient(
            jobJson: jobJson, applicationsJson: applicationsJson),
  );
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(appUser)),
      ChangeNotifierProvider(create: (_) => JobsProvider(api)),
      ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
      ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ChangeNotifierProvider(create: (_) => ConfigProvider(api)),
      ChangeNotifierProvider(create: (_) => ReviewsProvider(api)),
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
      locale: const Locale('en'),
      home: const JobDetailScreen(jobId: 1),
    ),
  );
}

/// Tall viewport so the whole (long) crew job detail is laid out.
void _tallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Map<String, dynamic> _assignment({
  required int id,
  required String name,
  required int userId,
  int daysTotal = 2,
  int daysConfirmed = 0,
  String status = 'attached',
}) =>
    {
      'id': id,
      'worker': {
        'id': id * 10,
        'user_id': userId,
        'name': name,
        'avatar': null,
        'rating_avg': '4.50',
      },
      'status': status,
      'days_total': daysTotal,
      'days_confirmed': daysConfirmed,
    };

Map<String, dynamic> _day(int id, int dayIndex, int assignmentId,
        {String status = 'pending'}) =>
    {
      'id': id,
      'day_index': dayIndex,
      'status': status,
      'commission_amount': '0',
      'captured': false,
      'assignment': assignmentId,
    };

String _crewJobJson({
  int workersNeeded = 3,
  List<Map<String, dynamic>> assignments = const [],
  List<Map<String, dynamic>> openOffers = const [],
  List<Map<String, dynamic>> workDays = const [],
  String status = 'posted',
  String? myApplicationStatus,
}) =>
    jsonEncode({
      'id': 1,
      'title': 'Paint the fence',
      'description': '',
      'city': 'Tashkent',
      'district': '',
      'days': 2,
      'status': status,
      'workers_needed': workersNeeded,
      'assignments': assignments,
      'open_offers': openOffers,
      'work_days': workDays,
      if (myApplicationStatus != null)
        'my_application': {'status': myApplicationStatus},
    });

String _applicantsJson(List<Map<String, dynamic>> workers) => jsonEncode([
      for (final w in workers)
        {
          'id': w['app_id'],
          'status': 'applied',
          'message': '',
          'worker': {
            'id': w['id'],
            'user_id': w['user_id'],
            'full_name': w['name'],
            'phone': '+998900000000',
            'rating_avg': 4.5,
            'rating_count': 3,
            'jobs_completed': 9,
            'daily_rate': 100000,
            'is_myid_verified': false,
            'is_blocked': false,
          },
        }
    ]);

void main() {
  group('Crew view (hirer)', () {
    testWidgets('2-of-3 crew job shows the progress line and BOTH workers',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          workersNeeded: 3,
          assignments: [
            _assignment(id: 1, name: 'Ali Valiyev', userId: 11, daysConfirmed: 1),
            _assignment(id: 2, name: 'Bek Toshev', userId: 12),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('2 / 3 workers hired'), findsOneWidget);
      expect(find.text('Hired workers (2)'), findsOneWidget);
      expect(find.text('Ali Valiyev'), findsOneWidget);
      expect(find.text('Bek Toshev'), findsOneWidget);
      // Each crew member carries their OWN day progress.
      expect(find.text('1 of 2 days confirmed'), findsOneWidget);
      expect(find.text('0 of 2 days confirmed'), findsOneWidget);
    });

    testWidgets('renders ALL open offers, not just one', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          workersNeeded: 3,
          openOffers: [
            {
              'id': 1,
              'worker_id': 21,
              'worker_user_id': 31,
              'worker_name': 'Sardor'
            },
            {
              'id': 2,
              'worker_id': 22,
              'worker_user_id': 32,
              'worker_name': 'Jasur'
            },
          ],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Sardor'), findsOneWidget);
      expect(find.text('Jasur'), findsOneWidget);
      expect(find.text('Awaiting response'), findsNWidgets(2));
    });

    testWidgets('an applicant with an open offer is marked Offered',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          workersNeeded: 3,
          openOffers: [
            {
              'id': 1,
              'worker_id': 21,
              'worker_user_id': 31,
              'worker_name': 'Sardor'
            },
          ],
        ),
        applicationsJson: _applicantsJson([
          {'app_id': 1, 'id': 21, 'user_id': 31, 'name': 'Sardor'},
          {'app_id': 2, 'id': 22, 'user_id': 32, 'name': 'Jasur'},
        ]),
      ));
      await tester.pumpAndSettle();

      // Exactly one applicant tile carries the chip — the offered one.
      expect(find.text('Offered'), findsOneWidget);
      // The other one can still be offered while slots remain.
      expect(find.text('Offer'), findsOneWidget);
      expect(find.text('3 more can still be offered this job.'), findsOneWidget);
    });

    testWidgets(
        'applicants stay visible (and offerable) after the first worker was hired',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          status: 'posted',
          workersNeeded: 2,
          assignments: [_assignment(id: 1, name: 'Ali', userId: 11)],
        ),
        applicationsJson: _applicantsJson([
          {'app_id': 2, 'id': 22, 'user_id': 32, 'name': 'Jasur'},
        ]),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Jasur'), findsOneWidget);
      expect(find.text('Offer'), findsOneWidget);
      expect(find.text('1 / 2 workers hired'), findsOneWidget);
    });

    testWidgets('no Offer button once every slot is filled', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          status: 'posted',
          workersNeeded: 1,
          assignments: [_assignment(id: 1, name: 'Ali', userId: 11)],
        ),
        applicationsJson: _applicantsJson([
          {'app_id': 2, 'id': 22, 'user_id': 32, 'name': 'Jasur'},
        ]),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Jasur'), findsOneWidget);
      expect(find.text('Offer'), findsNothing);
    });

    testWidgets('headcount edit dialog posts to workers-needed',
        (tester) async {
      _tallViewport(tester);
      final client = _JobDetailStubClient(
          jobJson: _crewJobJson(workersNeeded: 2, assignments: const []));
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: '',
        client: client,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      expect(find.text('How many workers?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('workers-needed-plus')));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(client.posted.where((p) => p.endsWith('/jobs/1/workers-needed/')),
          isNotEmpty);
    });
  });

  group('Per-worker day tracks', () {
    testWidgets('crew job groups days per worker, each track labelled',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          status: 'in_progress',
          workersNeeded: 2,
          assignments: [
            _assignment(id: 1, name: 'Ali Valiyev', userId: 11),
            _assignment(id: 2, name: 'Bek Toshev', userId: 12),
          ],
          workDays: [
            _day(101, 1, 1),
            _day(102, 1, 2),
            _day(103, 2, 1),
            _day(104, 2, 2),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Ali Valiyev · work days'), findsOneWidget);
      expect(find.text('Bek Toshev · work days'), findsOneWidget);
      // Two tracks of two days each — Day 1 / Day 2 render twice.
      expect(find.text('Day 1'), findsNWidgets(2));
      expect(find.text('Day 2'), findsNWidgets(2));
      // The generic single-track header is gone on a crew job.
      expect(find.text('Work days'), findsNothing);
    });

    testWidgets('single-worker job renders exactly one unlabelled track',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          status: 'in_progress',
          workersNeeded: 1,
          assignments: [_assignment(id: 1, name: 'Ali Valiyev', userId: 11)],
          workDays: [_day(101, 1, 1), _day(102, 2, 1)],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Work days'), findsOneWidget);
      expect(find.text('Ali Valiyev · work days'), findsNothing);
      expect(find.text('Day 1'), findsOneWidget);
      expect(find.text('Day 2'), findsOneWidget);
      // No crew progress line on a plain single-worker job in progress.
      expect(find.textContaining('workers hired'), findsNothing);
    });

    testWidgets('a crew worker sees only their OWN day track', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _workerUser(id: 12), // Bek
        jobJson: _crewJobJson(
          status: 'in_progress',
          workersNeeded: 2,
          assignments: [
            _assignment(id: 1, name: 'Ali Valiyev', userId: 11),
            _assignment(id: 2, name: 'Bek Toshev', userId: 12),
          ],
          workDays: [
            _day(101, 1, 1),
            _day(102, 1, 2),
            _day(103, 2, 1),
            _day(104, 2, 2),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Work days'), findsOneWidget);
      expect(find.text('Day 1'), findsOneWidget);
      expect(find.text('Day 2'), findsOneWidget);
    });

    testWidgets('days without an assignment id stay one flat track',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          status: 'in_progress',
          workersNeeded: 2,
          assignments: [
            _assignment(id: 1, name: 'Ali Valiyev', userId: 11),
            _assignment(id: 2, name: 'Bek Toshev', userId: 12),
          ],
          workDays: [
            {
              'id': 101,
              'day_index': 1,
              'status': 'pending',
              'commission_amount': '0',
              'captured': false,
            },
          ],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Work days'), findsOneWidget);
      expect(find.text('Ali Valiyev · work days'), findsNothing);
    });
  });

  // --- block-review #1: nothing hiring-related on a terminal job ---------
  //
  // A job cancelled while it was POSTED keeps `assignments` empty, so
  // `slotsRemaining` stays > 0 forever. The hirer must NOT be shown the
  // applicants list, live Offer buttons or a headcount line for it.
  group('Terminal-state guards (hirer)', () {
    for (final status in ['cancelled', 'expired', 'completed']) {
      testWidgets('$status single-worker job: no applicants, no crew progress',
          (tester) async {
        _tallViewport(tester);
        await tester.pumpWidget(_pump(
          appUser: _hirerUser(),
          jobJson: _crewJobJson(status: status, workersNeeded: 1),
          applicationsJson: _applicantsJson([
            {'app_id': 2, 'id': 22, 'user_id': 32, 'name': 'Jasur'},
          ]),
        ));
        await tester.pumpAndSettle();

        expect(find.text('Jasur'), findsNothing);
        expect(find.text('Offer'), findsNothing);
        expect(find.textContaining('workers hired'), findsNothing);
        expect(find.byIcon(Icons.edit_outlined), findsNothing);
      });

      testWidgets('$status crew job: no applicants, no crew progress',
          (tester) async {
        _tallViewport(tester);
        await tester.pumpWidget(_pump(
          appUser: _hirerUser(),
          jobJson: _crewJobJson(
            status: status,
            workersNeeded: 3,
            assignments: [_assignment(id: 1, name: 'Ali', userId: 11)],
          ),
          applicationsJson: _applicantsJson([
            {'app_id': 2, 'id': 22, 'user_id': 32, 'name': 'Jasur'},
          ]),
        ));
        await tester.pumpAndSettle();

        expect(find.text('Jasur'), findsNothing);
        expect(find.text('Offer'), findsNothing);
        expect(find.textContaining('workers hired'), findsNothing);
      });
    }

    testWidgets('a cancelled job shows no open-offer card either',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          status: 'cancelled',
          workersNeeded: 3,
          openOffers: [
            {
              'id': 1,
              'worker_id': 21,
              'worker_user_id': 31,
              'worker_name': 'Sardor'
            },
          ],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Sardor'), findsNothing);
      expect(find.text('Awaiting response'), findsNothing);
    });

    testWidgets('a LIVE 1-of-3 job still shows progress AND applicants',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          status: 'posted',
          workersNeeded: 3,
          assignments: [_assignment(id: 1, name: 'Ali', userId: 11)],
        ),
        applicationsJson: _applicantsJson([
          {'app_id': 2, 'id': 22, 'user_id': 32, 'name': 'Jasur'},
        ]),
      ));
      await tester.pumpAndSettle();

      expect(find.text('1 / 3 workers hired'), findsOneWidget);
      expect(find.text('Jasur'), findsOneWidget);
      expect(find.text('Offer'), findsOneWidget);
    });
  });

  // --- block-review #3: no Apply CTA for a worker already on the crew ----
  group('Worker Apply CTA on a crew job', () {
    testWidgets('a hired worker on a still-POSTED crew job sees no Apply',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _workerUser(id: 12), // Bek, already attached
        jobJson: _crewJobJson(
          status: 'posted',
          workersNeeded: 3,
          myApplicationStatus: 'accepted',
          assignments: [
            _assignment(id: 1, name: 'Ali Valiyev', userId: 11),
            _assignment(id: 2, name: 'Bek Toshev', userId: 12),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Apply for this job'), findsNothing);
    });

    testWidgets('a worker who already applied sees no Apply either',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _workerUser(id: 99),
        jobJson: _crewJobJson(
          status: 'posted',
          workersNeeded: 3,
          myApplicationStatus: 'applied',
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Apply for this job'), findsNothing);
    });

    testWidgets('a fresh worker still sees the Apply CTA', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _workerUser(id: 99),
        jobJson: _crewJobJson(
          status: 'posted',
          workersNeeded: 3,
          assignments: [_assignment(id: 1, name: 'Ali Valiyev', userId: 11)],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Apply for this job'), findsOneWidget);
    });
  });

  // --- block-review #4 + #5: headcount editing --------------------------
  group('Headcount editing', () {
    testWidgets('an ATTACHED (full) job still offers the edit — the reopen path',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          status: 'attached',
          workersNeeded: 2,
          assignments: [
            _assignment(id: 1, name: 'Ali', userId: 11),
            _assignment(id: 2, name: 'Bek', userId: 12),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('2 / 2 workers hired'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    });

    testWidgets('a COMPLETED job offers no edit affordance', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          status: 'completed',
          workersNeeded: 2,
          assignments: [
            _assignment(id: 1, name: 'Ali', userId: 11, status: 'completed'),
            _assignment(id: 2, name: 'Bek', userId: 12, status: 'completed'),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.edit_outlined), findsNothing);
    });

    testWidgets('the stepper cannot go below the filled count', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _crewJobJson(
          status: 'posted',
          workersNeeded: 3,
          assignments: [
            _assignment(id: 1, name: 'Ali', userId: 11),
            _assignment(id: 2, name: 'Bek', userId: 12),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);

      final minus = find.byKey(const Key('workers-needed-minus'));
      await tester.tap(minus);
      await tester.pump();
      expect(find.text('2'), findsOneWidget, reason: '3 -> 2 is allowed');

      // 2 is the filled count — the backend rejects anything lower, so the
      // minus button must now be disabled rather than buying a 400.
      expect(tester.widget<IconButton>(minus).onPressed, isNull);
      await tester.tap(minus);
      await tester.pump();
      expect(find.text('2'), findsOneWidget);
      expect(find.text('1'), findsNothing);
    });
  });

  group('CrewProgressCard', () {
    testWidgets('hides the edit affordance when onEdit is null',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: CrewProgressCard(filled: 1, needed: 4),
        ),
      ));
      await tester.pump();

      expect(find.text('1 / 4 workers hired'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
    });
  });
}
