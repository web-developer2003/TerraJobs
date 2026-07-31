import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/app_keys.dart';
import 'package:terrajobs/core/deep_link.dart';
import 'package:terrajobs/core/notification_dedup.dart';
import 'package:terrajobs/core/push.dart' show PushService, PushPermissionStatus;
import 'package:terrajobs/screens/chat_screen.dart' show ChatRouteArgs;
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';

import '../helpers/test_stubs.dart';

class _RecordingUnregisterApi extends ApiClient {
  _RecordingUnregisterApi(this.order) : super(FakeTokenStore());
  final List<String> order;
  String? lastUnregisterToken;

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    if (path == '/devices/unregister/') {
      order.add('unregister');
      lastUnregisterToken = (body as Map)['token'] as String?;
    }
    return {};
  }
}

class _ThrowingUnregisterApi extends ApiClient {
  _ThrowingUnregisterApi() : super(FakeTokenStore());
  @override
  Future<dynamic> post(String path, {Object? body}) async {
    if (path == '/devices/unregister/') {
      throw const ServerException('boom', statusCode: 500);
    }
    return {};
  }
}

/// Host app with the global [navigatorKey] and the same `/job`/`/chat`
/// deep-link route shapes as main.dart, so the banner's View action and
/// notification-tap routing (Task C4) can be exercised.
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
      if (settings.name == '/chat' && settings.arguments is ChatRouteArgs) {
        final args = settings.arguments as ChatRouteArgs;
        return MaterialPageRoute(
          builder: (_) => Scaffold(
              body: Text('CHAT job=${args.jobId} convo=${args.conversationId}')),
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

  group('foreground routing (Task C2)', () {
    setUp(NotificationDedup.resetForTest);

    test('kind-mapped data → local notification on the mapped channel, not a banner', () {
      String? shownChannel;
      final routed = PushService.routeForeground(
        notificationTitle: 'New offer',
        notificationBody: 'You got an offer',
        data: {'type': 'offer', 'job_id': '5', 'notification_id': '9'},
        showLocal: (channelId, title, body, payload) => shownChannel = channelId,
      );
      expect(routed, isTrue);
      expect(shownChannel, 'offers');
    });

    test('kind-less data falls back to the AppBanners banner', () {
      var localCalled = false;
      final routed = PushService.routeForeground(
        notificationTitle: 'Plain',
        notificationBody: null,
        data: <String, dynamic>{},
        showLocal: (_, __, ___, ____) => localCalled = true,
      );
      expect(routed, isTrue);
      expect(localCalled, isFalse); // caller falls back to showForegroundBanner
    });

    test('a second delivery of the same notification id is dropped entirely', () {
      final data = {'type': 'offer', 'job_id': '5', 'notification_id': '9'};
      var localCallCount = 0;
      void local(String c, String t, String? b, String? p) => localCallCount++;
      PushService.routeForeground(
          notificationTitle: 'New offer', data: data, showLocal: local);
      final routedAgain = PushService.routeForeground(
          notificationTitle: 'New offer', data: data, showLocal: local);
      expect(routedAgain, isFalse);
      expect(localCallCount, 1);
    });
  });

  group('permission status (Task C3)', () {
    test('starts unknown before any request', () {
      final push = PushService(fakeApiClient());
      expect(push.permissionStatus.value, PushPermissionStatus.unknown);
    });
  });

  group('device token lifecycle on logout (Task C6)', () {
    test('stop() unregisters with the last registered token, then deletes it', () async {
      final order = <String>[];
      final api = _RecordingUnregisterApi(order);
      final push = PushService(api, deleteToken: () async {
        order.add('deleteToken');
      })
        // ignore: invalid_use_of_visible_for_testing_member
        ..debugSetLastToken('tok-abc');

      await push.stop();

      expect(order, ['unregister', 'deleteToken']);
      expect(api.lastUnregisterToken, 'tok-abc');
    });

    test('stop() with no prior successful registration skips unregister '
        'but still deletes the local token', () async {
      final order = <String>[];
      final api = _RecordingUnregisterApi(order);
      final push = PushService(api, deleteToken: () async {
        order.add('deleteToken');
      });

      await push.stop();

      expect(order, ['deleteToken']);
    });

    test('an unregister failure still lets deleteToken run (best-effort, '
        'matches _register\'s error handling)', () async {
      final order = <String>[];
      final push = PushService(_ThrowingUnregisterApi(), deleteToken: () async {
        order.add('deleteToken');
      })
        // ignore: invalid_use_of_visible_for_testing_member
        ..debugSetLastToken('tok-1');

      await push.stop();

      expect(order, ['deleteToken']);
    });
  });

  group('deep link by kind (Task C4)', () {
    testWidgets('chat kind opens /chat with jobId + conversationId', (tester) async {
      await pumpHost(tester);
      openNotificationDeepLink(kind: 'chat', jobId: 7, conversationId: 3);
      await tester.pumpAndSettle();
      expect(find.text('CHAT job=7 convo=3'), findsOneWidget);
    });

    testWidgets('non-chat kind opens /job', (tester) async {
      await pumpHost(tester);
      openNotificationDeepLink(kind: 'offer', jobId: 12);
      await tester.pumpAndSettle();
      expect(find.text('JOB 12'), findsOneWidget);
    });

    testWidgets('a null kind (kind-less banner fallback) still opens /job',
        (tester) async {
      await pumpHost(tester);
      openNotificationDeepLink(kind: null, jobId: 5);
      await tester.pumpAndSettle();
      expect(find.text('JOB 5'), findsOneWidget);
    });

    testWidgets('chat kind with no jobId is a no-op (cannot open ChatScreen without one)',
        (tester) async {
      await pumpHost(tester);
      openNotificationDeepLink(kind: 'chat', jobId: null, conversationId: 3);
      await tester.pumpAndSettle();
      expect(find.textContaining('CHAT'), findsNothing);
      expect(find.textContaining('JOB'), findsNothing);
    });
  });

  group('PushService.routeNotificationTap (Task C4)', () {
    testWidgets('type=chat + conversation_id payload opens /chat with conversationId',
        (tester) async {
      await pumpHost(tester);
      PushService.routeNotificationTap(const RemoteMessage(
          data: {'type': 'chat', 'job_id': '7', 'conversation_id': '3'}));
      await tester.pumpAndSettle();
      expect(find.text('CHAT job=7 convo=3'), findsOneWidget);
    });

    testWidgets('type=offer job payload opens /job', (tester) async {
      await pumpHost(tester);
      PushService.routeNotificationTap(const RemoteMessage(
          data: {'type': 'offer', 'job_id': '12'}));
      await tester.pumpAndSettle();
      expect(find.text('JOB 12'), findsOneWidget);
    });

    testWidgets('route "/chat/<id>" wins over a mismatched/missing type field',
        (tester) async {
      await pumpHost(tester);
      PushService.routeNotificationTap(const RemoteMessage(
          data: {'route': '/chat/7', 'job_id': '4', 'conversation_id': '7'}));
      await tester.pumpAndSettle();
      expect(find.text('CHAT job=4 convo=7'), findsOneWidget);
    });

    testWidgets('route "/chat/<id>" alone (no conversation_id field) still resolves',
        (tester) async {
      await pumpHost(tester);
      PushService.routeNotificationTap(const RemoteMessage(
          data: {'route': '/chat/7', 'job_id': '4'}));
      await tester.pumpAndSettle();
      expect(find.text('CHAT job=4 convo=7'), findsOneWidget);
    });

    testWidgets('route "/job/<id>" alone (no job_id field) still resolves',
        (tester) async {
      await pumpHost(tester);
      PushService.routeNotificationTap(const RemoteMessage(data: {'route': '/job/9'}));
      await tester.pumpAndSettle();
      expect(find.text('JOB 9'), findsOneWidget);
    });

    testWidgets('route "/job/<id>" plus type=offer opens /job (route-first, same result)',
        (tester) async {
      await pumpHost(tester);
      PushService.routeNotificationTap(const RemoteMessage(
          data: {'route': '/job/12', 'type': 'offer', 'job_id': '12'}));
      await tester.pumpAndSettle();
      expect(find.text('JOB 12'), findsOneWidget);
    });

    testWidgets('missing/unknown payload is a safe no-op, not a crash', (tester) async {
      await pumpHost(tester);
      PushService.routeNotificationTap(const RemoteMessage(data: {}));
      await tester.pumpAndSettle();
      expect(find.textContaining('CHAT'), findsNothing);
      expect(find.textContaining('JOB'), findsNothing);
    });

    testWidgets('unrecognised route falls back to type/job_id', (tester) async {
      await pumpHost(tester);
      PushService.routeNotificationTap(const RemoteMessage(
          data: {'route': '/something/else', 'type': 'offer', 'job_id': '3'}));
      await tester.pumpAndSettle();
      expect(find.text('JOB 3'), findsOneWidget);
    });
  });
}
