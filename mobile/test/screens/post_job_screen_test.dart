// mobile/test/screens/post_job_screen_test.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/app_keys.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/models/user.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/screens/post_job_screen.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';
import 'package:terrajobs/ui/components/app_button.dart';
import 'package:terrajobs/ui/components/app_text_field.dart';

import '../helpers/test_stubs.dart';

// ---------------------------------------------------------------------------
// Controllable fake JobsProvider
// ---------------------------------------------------------------------------

/// Minimal stub job returned by postJob.
Job _stubJob() => Job(
      id: 1,
      title: 'Test job',
      description: '',
      city: 'Tashkent',
      district: '',
      days: 1,
      status: 'posted',
    );

class FakeJobsProvider extends JobsProvider {
  FakeJobsProvider() : super(fakeApiClient());

  int loadCategoriesCalls = 0;

  @override
  Future<void> loadCategories() async {
    loadCategoriesCalls += 1;
    notifyListeners();
  }

  /// Records the args of the last postJob call.
  Map<String, Object?>? lastPostJob;

  /// Called by [postJob] after recording args; defaults to success.
  Future<Job> Function() postJobStub = () async => _stubJob();

  @override
  Future<Job> postJob({
    required String title,
    required String description,
    required int categoryId,
    required String city,
    required String district,
    required String address,
    required int days,
    double? estimatedBudget,
    int workersNeeded = 1,
  }) {
    lastPostJob = {
      'title': title,
      'description': description,
      'categoryId': categoryId,
      'city': city,
      'district': district,
      'address': address,
      'days': days,
      'estimatedBudget': estimatedBudget,
      'workersNeeded': workersNeeded,
    };
    return postJobStub();
  }
}

// ---------------------------------------------------------------------------
// Harness
// ---------------------------------------------------------------------------

/// Give the form room so all fields (lazy ListView children) are built.
void _tallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _app(FakeJobsProvider jobs, {required Widget home}) => MultiProvider(
      providers: [ChangeNotifierProvider<JobsProvider>.value(value: jobs)],
      child: MaterialApp(
        // Wire the global navigatorKey so AppBanners.show() can reach the
        // overlay and so tests can push routes.
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('uz'), Locale('ru')],
        home: home,
      ),
    );

Widget _wrap(FakeJobsProvider jobs) =>
    _app(jobs, home: const PostJobScreen());

/// Same MaterialApp shell as [_app], but for a plain (non-Fake) JobsProvider
/// — used by the Issue 2 categories-retry tests, which need loadCategories'
/// REAL implementation (FakeJobsProvider overrides it away entirely).
Widget _appReal(JobsProvider jobs) => MultiProvider(
      providers: [ChangeNotifierProvider<JobsProvider>.value(value: jobs)],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('uz'), Locale('ru')],
        home: const PostJobScreen(),
      ),
    );

/// GET /categories/ fails once (500), then succeeds — for the Issue 2
/// retry test. Every other endpoint returns an empty list.
class _CategoriesRetryStubClient extends http.BaseClient {
  int calls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path.endsWith('/categories/')) {
      calls += 1;
      if (calls == 1) {
        return http.StreamedResponse(
            Stream.value(utf8.encode('{"detail":"boom"}')), 500);
      }
      return http.StreamedResponse(
          Stream.value(utf8.encode('[{"id":1,"name":"Plumbing"}]')), 200);
    }
    return http.StreamedResponse(Stream.value(utf8.encode('[]')), 200);
  }
}

/// Pumps the app with a placeholder home, then pushes PostJobScreen so the
/// AppBar shows a real BackButton (needed for the leave-guard tests).
Future<void> _pumpPushed(WidgetTester tester, FakeJobsProvider jobs) async {
  await tester.pumpWidget(
      _app(jobs, home: const Scaffold(body: SizedBox.shrink())));
  navigatorKey.currentState!
      .push(MaterialPageRoute(builder: (_) => const PostJobScreen()));
  await tester.pumpAndSettle();
}

// ── Stepper finders (GJ4: two steppers now render the same +/- icons) ──────
final Finder _daysStepper = find.byKey(PostJobScreen.daysStepperKey);
final Finder _workersStepper = find.byKey(PostJobScreen.workersStepperKey);
Finder _stepperButton(Finder stepper, IconData icon) => find.descendant(
    of: stepper, matching: find.widgetWithIcon(IconButton, icon));
final Finder _daysPlus = _stepperButton(_daysStepper, Icons.add);
final Finder _daysMinus = _stepperButton(_daysStepper, Icons.remove);
final Finder _workersPlus = _stepperButton(_workersStepper, Icons.add);
final Finder _workersMinus = _stepperButton(_workersStepper, Icons.remove);

void main() {
  late FakeJobsProvider jobs;

  setUp(() {
    jobs = FakeJobsProvider();
    AppBanners.resetForTest();
  });

  // ── 1. Init: loads categories, renders all form fields ────────────────────
  testWidgets('loads categories on init and renders form fields',
      (tester) async {
    _tallViewport(tester);
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    expect(jobs.loadCategoriesCalls, 1);

    expect(find.widgetWithText(AppTextField, 'Title'), findsOneWidget);
    expect(find.widgetWithText(AppTextField, 'Description'), findsOneWidget);
    expect(find.widgetWithText(AppTextField, 'City'), findsOneWidget);
    expect(find.widgetWithText(AppTextField, 'District'), findsOneWidget);
    expect(find.widgetWithText(AppTextField, 'Address'), findsOneWidget);
    // Days stepper — default value "1"
    expect(find.text('1'), findsWidgets);
    // Submit button
    expect(find.widgetWithText(AppButton, 'Post job'), findsOneWidget);
  });

  // ── 2. Title validators ────────────────────────────────────────────────────
  testWidgets('title validator fires on submit without title', (tester) async {
    _tallViewport(tester);
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump();

    expect(find.text('Enter a job title'), findsOneWidget);
    expect(jobs.lastPostJob, isNull);
  });

  testWidgets('title validator rejects fewer than 3 characters',
      (tester) async {
    _tallViewport(tester);
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    await tester.enterText(find.widgetWithText(AppTextField, 'Title'), 'ab');
    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump();

    expect(find.text('Title must be at least 3 characters'), findsOneWidget);
    expect(jobs.lastPostJob, isNull);
  });

  // ── 3. Category is required ────────────────────────────────────────────────
  testWidgets('category is required — shows error when not selected',
      (tester) async {
    _tallViewport(tester);
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Plumbing work');
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump();

    expect(find.text('Select a category'), findsOneWidget);
    expect(jobs.lastPostJob, isNull);
  });

  // ── 4. Category chips come from live provider categories ─────────────────
  testWidgets('renders a FilterChip per provider category', (tester) async {
    _tallViewport(tester);
    jobs.categories = [
      Category(id: 1, name: 'Plumbing'),
      Category(id: 2, name: 'Painting'),
    ];
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    expect(find.widgetWithText(FilterChip, 'Plumbing'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Painting'), findsOneWidget);
  });

  // ── 5. Days stepper: increments, decrements, clamps to 1..30 ─────────────
  // GJ4: the form now has TWO steppers (days + workers), so every finder
  // here is scoped to the days stepper by key.
  testWidgets('days stepper increments, decrements and clamps to 1..30',
      (tester) async {
    _tallViewport(tester);
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    // Lower bound: minus is disabled at 1.
    expect(tester.widget<IconButton>(_daysMinus).onPressed, isNull);

    await tester.tap(_daysPlus);
    await tester.pump();
    expect(find.descendant(of: _daysStepper, matching: find.text('2')),
        findsOneWidget);

    await tester.tap(_daysMinus);
    await tester.pump();
    expect(find.descendant(of: _daysStepper, matching: find.text('1')),
        findsOneWidget);
    expect(tester.widget<IconButton>(_daysMinus).onPressed, isNull);

    // Upper bound: plus disables at 30.
    for (var i = 0; i < 40; i++) {
      await tester.tap(_daysPlus, warnIfMissed: false);
      await tester.pump();
    }
    expect(find.descendant(of: _daysStepper, matching: find.text('30')),
        findsOneWidget);
    expect(tester.widget<IconButton>(_daysPlus).onPressed, isNull);
  });

  // ── 5b. GJ4: headcount stepper → workers_needed ──────────────────────────
  testWidgets('renders the workers stepper, defaulting to 1', (tester) async {
    _tallViewport(tester);
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    expect(_workersStepper, findsOneWidget);
    expect(find.descendant(of: _workersStepper, matching: find.text('Workers:')),
        findsOneWidget);
    expect(find.descendant(of: _workersStepper, matching: find.text('1')),
        findsOneWidget);
    // Min is 1 — the minus button starts disabled.
    expect(tester.widget<IconButton>(_workersMinus).onPressed, isNull);
  });

  testWidgets('submitting untouched sends workersNeeded: 1', (tester) async {
    _tallViewport(tester);
    jobs.categories = [Category(id: 1, name: 'Plumbing')];
    await _pumpPushed(tester, jobs);

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Plumbing work');
    await tester.tap(find.widgetWithText(FilterChip, 'Plumbing'));
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(jobs.lastPostJob!['workersNeeded'], 1);
  });

  testWidgets('raising the workers stepper sends workers_needed: 3',
      (tester) async {
    _tallViewport(tester);
    jobs.categories = [Category(id: 1, name: 'Plumbing')];
    await _pumpPushed(tester, jobs);

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Plumbing work');
    await tester.tap(find.widgetWithText(FilterChip, 'Plumbing'));
    await tester.pump();

    await tester.tap(_workersPlus); // 1 → 2
    await tester.pump();
    await tester.tap(_workersPlus); // 2 → 3
    await tester.pump();
    expect(find.descendant(of: _workersStepper, matching: find.text('3')),
        findsOneWidget);

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(jobs.lastPostJob!['workersNeeded'], 3);
    // The days stepper is untouched by the headcount one.
    expect(jobs.lastPostJob!['days'], 1);
  });

  testWidgets('workers stepper clamps at 20', (tester) async {
    _tallViewport(tester);
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    for (var i = 0; i < 30; i++) {
      await tester.tap(_workersPlus, warnIfMissed: false);
      await tester.pump();
    }
    expect(find.descendant(of: _workersStepper, matching: find.text('20')),
        findsOneWidget);
    expect(tester.widget<IconButton>(_workersPlus).onPressed, isNull);
  });

  // ── 6. Dirty-form leave guard ────────────────────────────────────────────
  testWidgets('dirty form: back shows confirm dialog; Keep editing stays',
      (tester) async {
    _tallViewport(tester);
    await _pumpPushed(tester, jobs);

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Something');
    await tester.pump();

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);

    // Cancel keeps editing.
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(PostJobScreen), findsOneWidget);

    // Back again, confirm discard → screen pops.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(PostJobScreen), findsNothing);
  });

  testWidgets('pristine form: back pops without dialog', (tester) async {
    _tallViewport(tester);
    await _pumpPushed(tester, jobs);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(PostJobScreen), findsNothing);
  });

  // ── 7. Successful submit calls postJob and pops ────────────────────────
  testWidgets('successful submit calls postJob with form values and pops',
      (tester) async {
    _tallViewport(tester);
    jobs.categories = [Category(id: 1, name: 'Plumbing')];
    await _pumpPushed(tester, jobs);

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Plumbing work');
    await tester.pump();

    await tester.tap(find.widgetWithText(FilterChip, 'Plumbing'));
    await tester.pump();

    await tester.tap(_daysPlus); // days: 1 → 2
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump(); // kick off async
    await tester.pumpAndSettle(); // pop transition

    expect(jobs.lastPostJob, isNotNull);
    expect(jobs.lastPostJob!['title'], 'Plumbing work');
    expect(jobs.lastPostJob!['categoryId'], 1);
    expect(jobs.lastPostJob!['days'], 2);
    expect(jobs.lastPostJob!['city'], 'Tashkent');
    expect(find.byType(PostJobScreen), findsNothing);
  });

  // ── 7b. Estimated budget field: renders, optional, passes through ──────
  testWidgets('renders the optional estimated budget field', (tester) async {
    _tallViewport(tester);
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();
    expect(find.widgetWithText(AppTextField, 'Estimated budget (UZS)'),
        findsOneWidget);
  });

  testWidgets('entering a budget passes it through to postJob',
      (tester) async {
    _tallViewport(tester);
    jobs.categories = [Category(id: 1, name: 'Plumbing')];
    await _pumpPushed(tester, jobs);

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Plumbing work');
    await tester.tap(find.widgetWithText(FilterChip, 'Plumbing'));
    await tester.enterText(
        find.widgetWithText(AppTextField, 'Estimated budget (UZS)'), '250000');
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(jobs.lastPostJob!['estimatedBudget'], 250000.0);
  });

  testWidgets('empty budget passes null (stays null server-side)',
      (tester) async {
    _tallViewport(tester);
    jobs.categories = [Category(id: 1, name: 'Plumbing')];
    await _pumpPushed(tester, jobs);

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Plumbing work');
    await tester.tap(find.widgetWithText(FilterChip, 'Plumbing'));
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(jobs.lastPostJob, isNotNull);
    expect(jobs.lastPostJob!['estimatedBudget'], isNull);
  });

  // ── 8. ValidationException shows inline field error ────────────────────
  testWidgets('ValidationException surfaces title field error inline',
      (tester) async {
    _tallViewport(tester);
    jobs.categories = [Category(id: 1, name: 'Plumbing')];
    jobs.postJobStub = () async => throw const ValidationException(
          'Validation failed',
          fieldErrors: {
            'title': ['Too spammy.']
          },
          statusCode: 400,
        );
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Plumbing work');
    await tester.tap(find.widgetWithText(FilterChip, 'Plumbing'));
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump(); // kick off async
    await tester.pump(); // settle state

    expect(find.text('Too spammy.'), findsOneWidget);
    expect(find.byType(PostJobScreen), findsOneWidget); // no pop on failure
  });

  // ── 9. NetworkException surfaces via AppBanners ───────────────────────────
  testWidgets('NetworkException surfaces via AppBanners (not inline)',
      (tester) async {
    _tallViewport(tester);
    jobs.categories = [Category(id: 1, name: 'Plumbing')];
    jobs.postJobStub = () async => throw const NetworkException('offline');
    await tester.pumpWidget(_wrap(jobs));
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(AppTextField, 'Title'), 'Plumbing work');
    await tester.tap(find.widgetWithText(FilterChip, 'Plumbing'));
    await tester.pump();

    await tester.tap(find.widgetWithText(AppButton, 'Post job'));
    await tester.pump(); // kick off async
    await tester.pump(); // settle state
    await tester.pump(const Duration(milliseconds: 300)); // banner slide-in

    expect(find.textContaining('No internet connection'), findsOneWidget);
  });

  // ── 10. Issue 2: categories fetch failure shows retry, not a dead end ──
  group('Issue 2: categories fetch error + retry', () {
    testWidgets(
        'throwing categories stub shows error + retry; retrying with a '
        'working stub renders the chips', (tester) async {
      _tallViewport(tester);
      final stub = _CategoriesRetryStubClient();
      final realJobs = JobsProvider(ApiClient(FakeTokenStore(), client: stub));
      await tester.pumpWidget(_appReal(realJobs));
      await tester.pumpAndSettle();

      // First load failed — error + retry visible, no category chips yet.
      expect(find.byType(FilterChip), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.textContaining('Server error'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilterChip, 'Plumbing'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  });
}
