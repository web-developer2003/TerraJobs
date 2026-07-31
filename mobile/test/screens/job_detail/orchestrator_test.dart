// mobile/test/screens/job_detail/orchestrator_test.dart
//
// Item 2d (pre-Task-13 hardening): pins for the branch logic that lives
// directly in job_detail_screen.dart's _buildJobView, not in an extracted
// section widget. Uses a path-routing stub ApiClient (same pattern as
// test/screens/home_screen_test.dart's splitJobsApiClient) so the real
// JobDetailScreen can load a crafted job JSON end-to-end.
//
// Task 13: job_detail_screen.dart migrated off hardcoded English literals
// onto AppLocalizations, which honors MaterialApp.locale (uz, set in _pump
// below) — so button-label pins now assert the uz copy. The BRANCH LOGIC
// asserted here (visible/absent per role+status) is unchanged.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/config_provider.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/providers/locale_provider.dart';
import 'package:terrajobs/providers/notifications_provider.dart';
import 'package:terrajobs/providers/reviews_provider.dart';
import 'package:terrajobs/screens/job_detail_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../helpers/test_stubs.dart';

/// Stub HTTP client for a single job detail screen load:
///   GET /jobs/1/               -> jobJson
///   GET /jobs/1/applications/   -> applicationsJson (only hit for hirer+posted)
///   everything else            -> []
class _JobDetailStubClient extends http.BaseClient {
  _JobDetailStubClient({required this.jobJson, this.applicationsJson = '[]'});
  final String jobJson;
  final String applicationsJson;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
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

AppUser _workerUser() =>
    AppUser(id: 1, phone: '+998901234567', role: 'worker', firstName: 'Test');
AppUser _hirerUser() =>
    AppUser(id: 2, phone: '+998901234568', role: 'hirer', firstName: 'Hirer');

Widget _pump({
  required AppUser appUser,
  required String jobJson,
  String applicationsJson = '[]',
}) {
  mockSecureStorage();
  final api = ApiClient(FakeTokenStore(),
      client: _JobDetailStubClient(
          jobJson: jobJson, applicationsJson: applicationsJson));
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _FakeAuth(appUser)),
      ChangeNotifierProvider(create: (_) => JobsProvider(api)),
      ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
      ChangeNotifierProvider(create: (_) => LocaleProvider()),
      // Phase F/F3: JobDetailScreen now reads these for the hirer's
      // post-completion "rate the worker" prompt.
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
      locale: const Locale('uz'),
      home: const JobDetailScreen(jobId: 1),
    ),
  );
}

String _jobJson({
  required String status,
  String? myApplicationStatus,
  bool withWorker = false,
}) {
  final myApp =
      myApplicationStatus != null ? '"status":"$myApplicationStatus"' : null;
  final buf = StringBuffer('{"id":1,"title":"Test job","status":"$status"');
  if (myApp != null) buf.write(',"my_application":{$myApp}');
  if (withWorker) {
    buf.write(
        ',"worker":{"id":5,"user_id":50,"full_name":"Vorker","phone":"+998900000000",'
        '"rating_avg":4.5,"rating_count":3,"jobs_completed":9,'
        '"daily_rate":100000,"is_myid_verified":false,"is_blocked":false}');
  }
  buf.write('}');
  return buf.toString();
}

void main() {
  group('Orchestrator branch pins (job_detail_screen.dart)', () {
    // (i) apply button visible for worker on posted job, absent for hirer.
    testWidgets('apply button visible for worker on posted job',
        (tester) async {
      await tester.pumpWidget(_pump(
        appUser: _workerUser(),
        jobJson: _jobJson(status: 'posted'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Ushbu ishga murojaat qilish'), findsOneWidget);
    });

    testWidgets('apply button absent for hirer on posted job',
        (tester) async {
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _jobJson(status: 'posted'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Ushbu ishga murojaat qilish'), findsNothing);
    });

    // (ii) start-job visible for hirer only when status=='attached'.
    testWidgets('start-job button visible for hirer when status=attached',
        (tester) async {
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _jobJson(status: 'attached', withWorker: true),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Ish boshlanganligini belgilash'), findsOneWidget);
    });

    testWidgets('start-job button absent for hirer when status=posted',
        (tester) async {
      await tester.pumpWidget(_pump(
        appUser: _hirerUser(),
        jobJson: _jobJson(status: 'posted'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Ish boshlanganligini belgilash'), findsNothing);
    });

    testWidgets('start-job button absent for worker even when status=attached',
        (tester) async {
      await tester.pumpWidget(_pump(
        appUser: _workerUser(),
        jobJson: _jobJson(status: 'attached', withWorker: true),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Ish boshlanganligini belgilash'), findsNothing);
    });

    // (iii) cancel visible for posted/attached/in_progress/proof_uploaded,
    // absent for completed/cancelled.
    for (final status in [
      'posted',
      'attached',
      'in_progress',
      'proof_uploaded'
    ]) {
      testWidgets('cancel visible for status=$status', (tester) async {
        await tester.pumpWidget(_pump(
          appUser: _hirerUser(),
          jobJson: _jobJson(status: status, withWorker: status != 'posted'),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Ishni bekor qilish'), findsOneWidget);
      });
    }

    for (final status in ['completed', 'cancelled']) {
      testWidgets('cancel absent for status=$status', (tester) async {
        await tester.pumpWidget(_pump(
          appUser: _hirerUser(),
          jobJson: _jobJson(status: status, withWorker: true),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Ishni bekor qilish'), findsNothing);
      });
    }

    // (iv) offer-received card shown only when myApplicationStatus=='offered'.
    testWidgets(
        'offer-received card (WorkerOfferCard) shown when myApplicationStatus=offered',
        (tester) async {
      await tester.pumpWidget(_pump(
        appUser: _workerUser(),
        jobJson: _jobJson(status: 'posted', myApplicationStatus: 'offered'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Sizga ish taklif qilindi!'), findsOneWidget);
    });

    testWidgets(
        'offer-received card absent when myApplicationStatus=applied',
        (tester) async {
      await tester.pumpWidget(_pump(
        appUser: _workerUser(),
        jobJson: _jobJson(status: 'posted', myApplicationStatus: 'applied'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Sizga ish taklif qilindi!'), findsNothing);
    });

    testWidgets('offer-received card absent when myApplicationStatus is null',
        (tester) async {
      await tester.pumpWidget(_pump(
        appUser: _workerUser(),
        jobJson: _jobJson(status: 'posted'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Sizga ish taklif qilindi!'), findsNothing);
    });
  });
}
