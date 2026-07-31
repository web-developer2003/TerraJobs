import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/lifecycle.dart';
import 'package:terrajobs/core/realtime.dart';
import 'package:terrajobs/main.dart';
import 'package:terrajobs/providers/auth_provider.dart';
import 'package:terrajobs/providers/chat_unread_provider.dart';
import 'package:terrajobs/providers/config_provider.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/providers/locale_provider.dart';
import 'package:terrajobs/providers/notifications_provider.dart';
import 'package:terrajobs/providers/reviews_provider.dart';
import 'package:terrajobs/providers/theme_provider.dart';
import 'package:terrajobs/providers/wallet_provider.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_socket.dart';
import '../helpers/test_stubs.dart';

MockClient _backend() => MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/auth/login/') {
        return http.Response(
            jsonEncode({
              'access': 't',
              'refresh': 'r',
              'user': {
                'id': 1,
                'phone': '+998900000000',
                'role': 'worker',
                'first_name': 'T',
              },
            }),
            200);
      }
      if (path == '/api/notifications/unread-count/') {
        return http.Response(jsonEncode({'unread': 0}), 200);
      }
      if (path == '/api/wallet/') {
        return http.Response(
            jsonEncode({
              'available': '0',
              'reserved': '0',
              'total': '0',
              'meets_minimum': false,
            }),
            200);
      }
      // jobs feed, notifications list, ledger, categories...
      return http.Response(jsonEncode([]), 200);
    });

void main() {
  testWidgets('AppLifecycleManager dispatches pause/resume + resumed stream',
      (tester) async {
    var pauses = 0;
    var resumes = 0;
    var resumedEvents = 0;
    final manager = AppLifecycleManager(
      onPause: () => pauses++,
      onResume: () => resumes++,
    )..start();
    manager.resumed.listen((_) => resumedEvents++);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(pauses, 1);
    expect(resumes, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(resumes, 1);
    expect(resumedEvents, 1);

    manager.dispose();
  });

  testWidgets('realtime starts on login, pauses in background, resumes',
      (tester) async {
    mockSecureStorage();
    final tokens = FakeTokenStore();
    final api = ApiClient(tokens, client: _backend());
    final connector = FakeConnector();
    final notifications = NotificationsProvider(api,
        realtime: RealtimeService(api, connector: connector.call));
    final auth = AuthProvider(api, tokens)..loading = false;

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider(create: (_) => JobsProvider(api)),
        ChangeNotifierProvider(create: (_) => WalletProvider(api)),
        ChangeNotifierProvider<NotificationsProvider>.value(
            value: notifications),
        ChangeNotifierProvider(create: (_) => ChatUnreadProvider(api)),
        ChangeNotifierProvider(create: (_) => ConfigProvider(api)),
        ChangeNotifierProvider(create: (_) => ReviewsProvider(api)),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ],
      child: const TerraJobsApp(),
    ));
    await tester.pump();
    expect(notifications.isPolling, isFalse); // logged out: nothing runs

    await auth.login('+998900000000', 'pw');
    await tester.pump(); // rebuild into HomeScreen
    await tester.pump(); // post-frame tab loads
    expect(notifications.isPolling, isTrue);
    expect(connector.channels, isNotEmpty); // socket bootstrap happened

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(notifications.isPolling, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(notifications.isPolling, isTrue);

    // Leave the app "paused" so no periodic timers outlive the test.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
  });

  testWidgets(
      'logout stops polling + disconnects the socket; a later resume does '
      'not restart them while logged out', (tester) async {
    mockSecureStorage();
    final tokens = FakeTokenStore();
    final api = ApiClient(tokens, client: _backend());
    final connector = FakeConnector();
    final notifications = NotificationsProvider(api,
        realtime: RealtimeService(api, connector: connector.call));
    final auth = AuthProvider(api, tokens)..loading = false;
    // Mirror main(): full teardown runs before the tokens are cleared.
    auth.beforeLogout = () async {
      notifications.stopPolling();
      notifications.disconnectRealtime();
    };

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider(create: (_) => JobsProvider(api)),
        ChangeNotifierProvider(create: (_) => WalletProvider(api)),
        ChangeNotifierProvider<NotificationsProvider>.value(
            value: notifications),
        ChangeNotifierProvider(create: (_) => ChatUnreadProvider(api)),
        ChangeNotifierProvider(create: (_) => ConfigProvider(api)),
        ChangeNotifierProvider(create: (_) => ReviewsProvider(api)),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ],
      child: const TerraJobsApp(),
    ));
    await tester.pump();

    await auth.login('+998900000000', 'pw');
    await tester.pump(); // rebuild into HomeScreen
    await tester.pump(); // post-frame tab loads
    expect(notifications.isPolling, isTrue);
    expect(connector.channels, isNotEmpty);

    await auth.logout();
    await tester.pump();
    expect(notifications.isPolling, isFalse,
        reason: 'logout must stop the unread poller');
    expect(connector.channels.last.closedByClient, isTrue,
        reason: 'logout must close the live socket');

    // Backgrounding + resuming while logged out must NOT restart anything.
    // The LoginScreen (visible after logout) hosts AppLifecycleListeners that
    // assert LEGAL state transitions, so route through `inactive`.
    final channelsBefore = connector.channels.length;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(notifications.isPolling, isFalse,
        reason: 'resume while logged out must not restart polling');
    expect(connector.channels.length, channelsBefore,
        reason: 'resume while logged out must not reopen the socket');
  });
}
