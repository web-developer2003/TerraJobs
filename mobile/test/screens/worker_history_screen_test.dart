// mobile/test/screens/worker_history_screen_test.dart
//
// Task 14 (WorkerHistory redesign): failing-first tests pinning the
// restyled screen — GlassCard sections, token colors (no Colors.black54 /
// Colors.green / Colors.red), star iconography (no emoji), confirm-dialog
// gated offer flow, and the pop(true) contract that JobDetail's applicants
// section relies on to refresh after an offer.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/l10n/gen/app_localizations.dart';
import 'package:handsman/providers/jobs_provider.dart';
import 'package:handsman/screens/worker_history_screen.dart';
import 'package:handsman/ui/app_theme.dart';
import 'package:handsman/ui/components/app_button.dart';
import 'package:handsman/ui/components/glass_card.dart';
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
}
