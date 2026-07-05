import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handsman/core/app_keys.dart';
import 'package:handsman/core/push.dart';
import 'package:handsman/ui/app_theme.dart';
import 'package:handsman/ui/components/app_banner.dart';

/// Host app with the global [navigatorKey] and the same `/job` deep-link
/// route shape as main.dart, so the banner's View action can be exercised.
Future<void> pumpHost(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(
    navigatorKey: navigatorKey,
    theme: AppTheme.light(),
    home: const Scaffold(body: SizedBox.shrink()),
    onGenerateRoute: (settings) {
      if (settings.name == '/job' && settings.arguments is int) {
        return MaterialPageRoute(
          builder: (_) => Scaffold(body: Text('JOB ${settings.arguments}')),
        );
      }
      return null;
    },
  ));
}

/// Drain a visible banner's auto-dismiss + slide-out timers.
Future<void> drainBanner(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 4));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}

void main() {
  setUp(AppBanners.resetForTest);

  testWidgets('foreground push shows an AppBanner with title and body',
      (tester) async {
    await pumpHost(tester);
    PushService.showForegroundBanner(
        title: 'Yangi taklif', body: 'Sizga ish taklif qilindi', id: '7');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Yangi taklif'), findsOneWidget);
    expect(find.text('Sizga ish taklif qilindi'), findsOneWidget);
    await drainBanner(tester);
  });

  testWidgets('FCM foreground banner dedups against a WS banner by id',
      (tester) async {
    await pumpHost(tester);
    // WS frame arrives first (NotificationsProvider path)...
    AppBanners.show(id: '7', title: 'WS banner');
    await tester.pump();
    // ...then the FCM foreground duplicate of the SAME notification.
    PushService.showForegroundBanner(title: 'FCM duplicate', id: '7');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('WS banner'), findsOneWidget);
    expect(find.text('FCM duplicate'), findsNothing);
    await drainBanner(tester);
  });

  testWidgets('View action deep-links to /job', (tester) async {
    await pumpHost(tester);
    PushService.showForegroundBanner(
        title: 'Offer', body: 'You got an offer', id: '9', jobId: 42);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(find.text('JOB 42'), findsOneWidget);
  });

  testWidgets('no jobId means no action button; empty body is dropped',
      (tester) async {
    await pumpHost(tester);
    PushService.showForegroundBanner(title: 'Plain', body: '', id: '1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Plain'), findsOneWidget);
    expect(find.text('View'), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    await drainBanner(tester);
  });
}
