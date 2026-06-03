import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'api_client.dart';
import 'app_keys.dart';

/// Firebase Cloud Messaging integration: registers this device with the backend
/// and routes incoming pushes.
///
/// Fully optional — if Firebase isn't configured yet (no `firebase_options` /
/// `google-services.json` / `GoogleService-Info.plist`), [start] catches the
/// init error and the app keeps working on websocket + in-app notifications
/// only. System push lights up automatically once the Firebase project files
/// are added; no code change needed.
class PushService {
  PushService(this.api);
  final ApiClient api;

  bool _started = false;

  /// Initialise FCM, register the device token, and wire up message handlers.
  /// Safe to call multiple times and on platforms without FCM (no-op on web).
  Future<void> start() async {
    if (_started || kIsWeb) return;
    try {
      await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;

      await messaging.requestPermission(alert: true, badge: true, sound: true);
      // Let iOS surface notifications while the app is foregrounded too.
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      final token = await messaging.getToken();
      if (token != null) await _register(token);
      messaging.onTokenRefresh.listen(_register);

      FirebaseMessaging.onMessage.listen(_onForeground);
      FirebaseMessaging.onMessageOpenedApp.listen(_onOpened);
      final initial = await messaging.getInitialMessage();
      if (initial != null) _onOpened(initial);

      _started = true;
    } catch (e) {
      // Firebase not configured (yet) — degrade gracefully.
      if (kDebugMode) debugPrint('[Push] FCM disabled: $e');
    }
  }

  /// Drop this device's token on logout so the next user doesn't inherit pushes.
  Future<void> stop() async {
    if (kIsWeb) return;
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
    _started = false;
  }

  Future<void> _register(String token) async {
    try {
      final platform =
          defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
      await api.post(
        '/devices/register/',
        body: {'token': token, 'platform': platform},
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[Push] token register failed: $e');
    }
  }

  int? _jobIdFrom(RemoteMessage m) {
    final raw = m.data['job_id'];
    return raw is int ? raw : int.tryParse('${raw ?? ''}');
  }

  /// App in foreground: OS won't auto-display, so show our own banner.
  void _onForeground(RemoteMessage m) {
    final messenger = scaffoldMessengerKey.currentState;
    final n = m.notification;
    if (messenger == null || n == null) return;
    final jobId = _jobIdFrom(m);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(n.title ?? 'Notification',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            if ((n.body ?? '').isNotEmpty) Text(n.body!),
          ],
        ),
        action: jobId != null
            ? SnackBarAction(
                label: 'View',
                onPressed: () => navigatorKey.currentState
                    ?.pushNamed('/job', arguments: jobId),
              )
            : null,
      ),
    );
  }

  /// User tapped a system notification (background/terminated): deep-link in.
  void _onOpened(RemoteMessage m) {
    final jobId = _jobIdFrom(m);
    if (jobId != null) {
      navigatorKey.currentState?.pushNamed('/job', arguments: jobId);
    }
  }
}
