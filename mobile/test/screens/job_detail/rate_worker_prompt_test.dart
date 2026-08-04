// mobile/test/screens/job_detail/rate_worker_prompt_test.dart
//
// Phase F / Task F3: pins for the hirer's post-completion "rate the worker"
// prompt on job_detail_screen.dart. Drives the REAL JobDetailScreen (same
// stub-HTTP-client harness as orchestrator_test.dart) with real
// ConfigProvider/ReviewsProvider instances so the full load -> hasRated ->
// show-CTA -> submit -> hide-CTA loop is exercised end-to-end, not mocked
// at the widget boundary.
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

/// Stub HTTP client covering everything a completed-job hirer view touches:
///   GET  /jobs/1/    -> completed job JSON, worker attached (user_id 50)
///   GET  /config/    -> {proof_required, rating_required} per [ratingRequired]
///   GET  /reviews/   -> [] until a POST lands, then a single review
///   POST /reviews/   -> 201 + the created review; flips the GET response
class _RatingStubClient extends http.BaseClient {
  _RatingStubClient({required this.ratingRequired});
  final bool ratingRequired;
  bool rated = false;
  int postCalls = 0;
  Map<String, dynamic>? lastPostBody;

  static const _jobJson = '{"id":1,"title":"Test job","status":"completed",'
      '"worker":{"id":5,"user_id":50,"full_name":"Vorker","phone":"+998900000000",'
      '"rating_avg":4.5,"rating_count":3,"jobs_completed":9,'
      '"daily_rate":100000,"is_myid_verified":false,"is_blocked":false}}';

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path.contains('/config/')) {
      return _respond(jsonEncode({
        'proof_required': true,
        'rating_required': ratingRequired,
      }));
    }
    if (path.contains('/reviews/')) {
      if (request.method == 'POST') {
        postCalls++;
        if (request is http.Request) {
          lastPostBody = jsonDecode(request.body) as Map<String, dynamic>;
        }
        rated = true;
        return _respond(jsonEncode({
          'id': 1,
          'job': 1,
          'author': 2,
          'subject': 50,
          'rating': 5,
          'comment': '',
          'author_name': 'Hirer',
          'created_at': '2026-01-01T00:00:00',
        }));
      }
      return _respond(rated
          ? '[{"id":1,"rating":5,"comment":"","created_at":"2026-01-01"}]'
          : '[]');
    }
    if (path.contains('/jobs/')) return _respond(_jobJson);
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

/// Builds the widget tree AND exercises a real `ConfigProvider.refresh()`
/// round-trip against [client] first, so `ratingRequired` reflects the
/// actual `/config/` stub response rather than just the provider's default.
Future<Widget> _pump(_RatingStubClient client) async {
  mockSecureStorage();
  final api = ApiClient(FakeTokenStore(), client: client);
  final config = ConfigProvider(api);
  await config.refresh();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(
          create: (_) => _FakeAuth(_hirerUser())),
      ChangeNotifierProvider(create: (_) => JobsProvider(api)),
      ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
      ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ChangeNotifierProvider<ConfigProvider>.value(value: config),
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

/// Same idea for a COMPLETED **crew** job: two assignments, and `/reviews/`
/// answers PER subject so each worker has an independent already-rated state.
class _CrewRatingStubClient extends http.BaseClient {
  _CrewRatingStubClient({this.ratedSubjects = const {}});
  final Set<int> ratedSubjects;
  int postCalls = 0;
  Map<String, dynamic>? lastPostBody;

  static String _jobJson() => jsonEncode({
        'id': 1,
        'title': 'Test job',
        'status': 'completed',
        'workers_needed': 2,
        'assignments': [
          {
            'id': 1,
            'worker': {'id': 5, 'user_id': 50, 'name': 'Ali', 'rating_avg': '4.5'},
            'status': 'completed',
            'days_total': 2,
            'days_confirmed': 2,
          },
          {
            'id': 2,
            'worker': {'id': 6, 'user_id': 60, 'name': 'Bek', 'rating_avg': '4.0'},
            'status': 'completed',
            'days_total': 2,
            'days_confirmed': 2,
          },
        ],
        // The legacy mirror still names only the FIRST worker — the crew
        // prompts must come from `assignments`, not from this.
        'worker': {
          'id': 5,
          'user_id': 50,
          'full_name': 'Ali',
          'phone': '+998900000000',
          'rating_avg': 4.5,
          'rating_count': 3,
          'jobs_completed': 9,
          'daily_rate': 100000,
          'is_myid_verified': false,
          'is_blocked': false,
        },
      });

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path.contains('/config/')) {
      return _respond(
          jsonEncode({'proof_required': true, 'rating_required': true}));
    }
    if (path.contains('/reviews/')) {
      if (request.method == 'POST') {
        postCalls++;
        if (request is http.Request) {
          lastPostBody = jsonDecode(request.body) as Map<String, dynamic>;
        }
        return _respond(jsonEncode({'id': 1, 'rating': 5}));
      }
      final subject =
          int.tryParse(request.url.queryParameters['subject'] ?? '');
      return _respond(ratedSubjects.contains(subject)
          ? '{"count":1,"results":[{"id":1,"rating":5}]}'
          : '{"count":0,"results":[]}');
    }
    if (path.contains('/jobs/')) return _respond(_jobJson());
    return _respond('[]');
  }

  static http.StreamedResponse _respond(String json) =>
      http.StreamedResponse(Stream.value(utf8.encode(json)), 200);
}

Future<Widget> _pumpCrew(_CrewRatingStubClient client) async {
  mockSecureStorage();
  final api = ApiClient(FakeTokenStore(), client: client);
  final config = ConfigProvider(api);
  await config.refresh();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(
          create: (_) => _FakeAuth(_hirerUser())),
      ChangeNotifierProvider(create: (_) => JobsProvider(api)),
      ChangeNotifierProvider(create: (_) => NotificationsProvider(api)),
      ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ChangeNotifierProvider<ConfigProvider>.value(value: config),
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

void _tallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
      'hirer + completed job + ratingRequired true shows the mandatory CTA',
      (tester) async {
    final client = _RatingStubClient(ratingRequired: true);
    await tester.pumpWidget(await _pump(client));
    await tester.pumpAndSettle();

    expect(find.text('Rate Vorker'), findsOneWidget);
    expect(find.text('Rate the worker'), findsOneWidget);
    expect(
      find.text(
          'Rating is required after every completed job. Please rate the worker to continue.'),
      findsOneWidget,
    );
  });

  testWidgets('CTA is absent once the worker has already been rated',
      (tester) async {
    final client = _RatingStubClient(ratingRequired: true)..rated = true;
    await tester.pumpWidget(await _pump(client));
    await tester.pumpAndSettle();

    expect(find.text('Rate the worker'), findsNothing);
  });

  testWidgets('submitting a rating posts the body and hides the CTA',
      (tester) async {
    final client = _RatingStubClient(ratingRequired: true);
    await tester.pumpWidget(await _pump(client));
    await tester.pumpAndSettle();

    expect(find.text('Rate the worker'), findsOneWidget);
    await tester.tap(find.text('Rate the worker'));
    await tester.pumpAndSettle(); // bottom sheet slide-in

    // Tap the 5th star (stars render left-to-right as IconButtons).
    final stars = find.byIcon(Icons.star_outline_rounded);
    expect(stars, findsNWidgets(5));
    await tester.tap(stars.last);
    await tester.pump();

    await tester.tap(find.text('Submit rating'));
    await tester.pumpAndSettle(); // POST + sheet close + reload

    expect(client.postCalls, 1);
    expect(client.lastPostBody, {
      'job': 1,
      'subject': 50,
      'rating': 5,
      'comment': '',
    });
    expect(find.text('Rate the worker'), findsNothing,
        reason: 'the CTA must hide once the job has been rated');
  });

  // --- block-review #2: EVERY crew member must be ratable ---------------
  group('Completed crew job', () {
    testWidgets('shows a rate prompt for BOTH hired workers', (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(await _pumpCrew(_CrewRatingStubClient()));
      await tester.pumpAndSettle();

      expect(find.text('Rate Ali'), findsOneWidget);
      expect(find.text('Rate Bek'), findsOneWidget);
      expect(find.text('Rate the worker'), findsNWidgets(2));
    });

    testWidgets('an already-rated crew member drops out, the other stays',
        (tester) async {
      _tallViewport(tester);
      await tester.pumpWidget(
          await _pumpCrew(_CrewRatingStubClient(ratedSubjects: const {50})));
      await tester.pumpAndSettle();

      expect(find.text('Rate Ali'), findsNothing);
      expect(find.text('Rate Bek'), findsOneWidget);
    });

    testWidgets('rating the SECOND worker submits with that worker\'s user id',
        (tester) async {
      _tallViewport(tester);
      final client = _CrewRatingStubClient();
      await tester.pumpWidget(await _pumpCrew(client));
      await tester.pumpAndSettle();

      // Tap the CTA inside Bek's card specifically (user id 60).
      await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('rate-worker-60')),
        matching: find.text('Rate the worker'),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Rate Bek'), findsWidgets);
      final stars = find.byIcon(Icons.star_outline_rounded);
      await tester.tap(stars.last);
      await tester.pump();
      await tester.tap(find.text('Submit rating'));
      await tester.pumpAndSettle();

      expect(client.postCalls, 1);
      expect(client.lastPostBody?['subject'], 60,
          reason: 'worker B must be rated as B, not as the legacy job.worker');
      // Ali is still unrated, so his prompt survives.
      expect(find.text('Rate Ali'), findsOneWidget);
      expect(find.text('Rate Bek'), findsNothing);
    });
  });
}
