import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../ui/components/app_banner.dart';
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
  /// Routed through [AppBanners] so a WS frame and an FCM foreground message
  /// for the same notification collapse into ONE banner (dedup by id).
  void _onForeground(RemoteMessage m) {
    final n = m.notification;
    if (n == null) return;
    showForegroundBanner(
      title: n.title,
      body: n.body,
      id: (m.data['notification_id'] ?? m.data['id'])?.toString() ?? n.title,
      jobId: _jobIdFrom(m),
    );
  }

  /// Display half of the foreground handler, extracted so widget tests can
  /// exercise the banner behaviour without initialising Firebase.
  @visibleForTesting
  static void showForegroundBanner({
    required String? title,
    String? body,
    String? id,
    int? jobId,
  }) {
    AppBanners.show(
      id: id,
      title: title ?? 'Notification',
      body: (body == null || body.isEmpty) ? null : body,
      actionLabel: jobId != null ? 'View' : null,
      onAction: jobId != null
          ? () =>
              navigatorKey.currentState?.pushNamed('/job', arguments: jobId)
          : null,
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
