import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/app_keys.dart';
import 'package:terrajobs/core/notification_dedup.dart';
import 'package:terrajobs/core/push.dart';
import 'package:terrajobs/core/realtime.dart';
import 'package:terrajobs/providers/notifications_provider.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/app_banner.dart';

import '../helpers/fake_socket.dart';
import '../helpers/test_stubs.dart';

/// Real cross-surface dedup coverage (C2 follow-up): drives BOTH production
/// entry points that call [NotificationDedup.claim] — [PushService]'s FCM
/// foreground path (`PushService.routeForeground`, the exact function
/// `PushService._onForeground` delegates to) and [NotificationsProvider]'s
/// WS banner path (`_onRealtimeEvent` -> `_showBanner`, driven here over a
/// real [RealtimeService] talking to a [FakeWebSocketChannel]) — for the
/// SAME notification id, in both orders, and asserts the second surface
/// never displays anything. `notification_dedup_test.dart` already covers
/// the registry itself in isolation; this file is the "does production
/// wiring actually call it" guarantee.
Future<void> pumpHost(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(
    navigatorKey: navigatorKey,
    theme: AppTheme.light(),
    home: const Scaffold(body: SizedBox.shrink()),
  ));
}

/// Builds a [NotificationsProvider] wired to a real [RealtimeService] over a
/// fake socket, connects it, and returns once the fake channel reports
/// ready — so the caller can immediately push server frames through the
/// real `_onRealtimeEvent` -> `_showBanner` path.
Future<(NotificationsProvider provider, FakeConnector connector)>
    connectedWsProvider(WidgetTester tester) async {
  final tokens = FakeTokenStore()
    ..accessToken = 'tok'
    ..refreshToken = 'r';
  final api = ApiClient(tokens);
  final connector = FakeConnector();
  final realtime = RealtimeService(api, connector: connector.call);
  final provider = NotificationsProvider(api, realtime: realtime);

  realtime.connect();
  await tester.pump();
  connector.channels[0].readyCompleter.complete();
  await tester.pump();
  expect(realtime.isConnected, isTrue,
      reason: 'fake socket must report connected before frames are sent');

  return (provider, connector);
}

void main() {
  setUp(() {
    AppBanners.resetForTest();
    NotificationDedup.resetForTest();
  });

  testWidgets(
      'FCM foreground claims the id first — the later WS banner for the '
      'same id is a no-op', (tester) async {
    await pumpHost(tester);

    // Production FCM path: PushService._onForeground delegates straight to
    // this pure routing function, which claims NotificationDedup before
    // invoking showLocal for a kind-mapped message.
    var localShown = false;
    final routed = PushService.routeForeground(
      notificationTitle: 'New offer',
      notificationBody: 'You got an offer',
      data: {'type': 'offer', 'job_id': '5', 'notification_id': '42'},
      showLocal: (_, __, ___, ____) => localShown = true,
    );
    expect(routed, isTrue);
    expect(localShown, isTrue);

    // Production WS path: a live NotificationsProvider on a fake socket,
    // driving the real _onRealtimeEvent -> _showBanner code for the SAME
    // notification id (42).
    final (provider, connector) = await connectedWsProvider(tester);

    connector.channels[0].serverSends({
      'type': 'notification',
      'event': 'offer',
      'job_id': 5,
      'notification': {
        'id': 42,
        'title': 'WS Offer',
        'body': 'From WS',
        'data': {'type': 'offer', 'job_id': 5},
      },
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // The WS surface must be a no-op — PushService already claimed id 42.
    expect(find.text('WS Offer'), findsNothing);

    // Dispose explicitly (not via addTearDown): the heartbeat timer the
    // fake socket started on connect must be cancelled before this test's
    // FakeAsync zone is torn down, or the framework's pending-timer
    // invariant check fails — addTearDown callbacks run too late for that
    // check (mirrors the explicit-dispose pattern in
    // realtime_service_test.dart).
    provider.dispose();
  });

  testWidgets(
      'WS banner claims the id first — the later FCM foreground delivery '
      'for the same id is a no-op', (tester) async {
    await pumpHost(tester);

    // Production WS path first.
    final (provider, connector) = await connectedWsProvider(tester);

    connector.channels[0].serverSends({
      'type': 'notification',
      'event': 'offer',
      'job_id': 5,
      'notification': {
        'id': 99,
        'title': 'WS First',
        'body': 'From WS',
        'data': {'type': 'offer', 'job_id': 5},
      },
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('WS First'), findsOneWidget,
        reason: 'the WS banner claims first and must display normally');

    // Production FCM path, same notification id (99): must be a no-op.
    var localShown = false;
    final routed = PushService.routeForeground(
      notificationTitle: 'FCM duplicate',
      data: {'type': 'offer', 'job_id': '5', 'notification_id': '99'},
      showLocal: (_, __, ___, ____) => localShown = true,
    );
    expect(routed, isFalse);
    expect(localShown, isFalse);

    // Drain the WS banner's auto-dismiss so the test ends clean.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    // Explicit dispose — see the comment in the previous test for why
    // addTearDown is too late to satisfy the pending-timer invariant here.
    provider.dispose();
  });
}
