import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';
import '../ui/components/app_banner.dart';
import 'api_client.dart';
import 'app_keys.dart';

/// Handles FCM messages that arrive while the app is backgrounded or fully
/// killed. Runs in its own background isolate — no widget tree, no
/// Provider context, no [navigatorKey] — so only isolate-safe work belongs
/// here. Messages that carry a `notification` block are already
/// auto-displayed by the OS; this only needs to act on pure data messages.
///
/// MUST stay a top-level (or static) function annotated
/// `@pragma('vm:entry-point')` — otherwise Flutter's release-build
/// tree-shaker can strip it and the native side silently fails to find it
/// by name (a classic, hard-to-diagnose "background push just doesn't
/// work in release" bug).
///
/// Local-notification display for kind-routed data-only messages is added
/// in Task C2 (needs `PushChannels` + `LocalNotifications`, introduced
/// there); this stub only proves the registration wires up correctly.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
  }
  if (kDebugMode) {
    debugPrint(
      '[Push] background message ${message.messageId}: data=${message.data}',
    );
  }
}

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
      // main.dart already initializes the default app before runApp (needed so
      // the background handler can register early) — guard against
      // re-initializing it here, which firebase_core throws on
      // ([core/duplicate-app]). Keeping this call also means PushService still
      // self-initializes correctly if ever used from an entry point that
      // skipped main.dart's early init (e.g. a future test harness).
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
            options: DefaultFirebaseOptions.currentPlatform);
      }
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
