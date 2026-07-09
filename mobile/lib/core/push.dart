import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';
import '../ui/components/app_banner.dart';
import 'api_client.dart';
import 'app_keys.dart';
import 'local_notifications.dart';
import 'notification_dedup.dart';
import 'push_channels.dart';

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
/// Kind-routed data-only messages are shown as a local system notification
/// on the mapped channel (Task C2); messages that already carry a
/// `notification` block are left alone — the OS auto-displays those.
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
  if (message.notification != null) return; // OS already displays these.
  final channel = PushChannels.forKind(message.data['type']?.toString());
  if (channel == null) return;
  final local = LocalNotifications();
  await local.init();
  await local.show(
    channelId: channel,
    title: message.data['title']?.toString() ?? 'Handsman',
    body: message.data['body']?.toString(),
    payload: jsonEncode(message.data),
  );
}

/// Coarse notification-permission state, captured from
/// `FirebaseMessaging.requestPermission`'s result (previously discarded).
/// iOS `provisional` (quiet, no-banner delivery until the user promotes
/// it) counts as [granted] — the app should not nag about it.
enum PushPermissionStatus { unknown, granted, denied }

/// Firebase Cloud Messaging integration: registers this device with the backend
/// and routes incoming pushes.
///
/// Fully optional — if Firebase isn't configured yet (no `firebase_options` /
/// `google-services.json` / `GoogleService-Info.plist`), [start] catches the
/// init error and the app keeps working on websocket + in-app notifications
/// only. System push lights up automatically once the Firebase project files
/// are added; no code change needed.
class PushService {
  PushService(this.api, {LocalNotifications? local})
      : _local = local ?? LocalNotifications();
  final ApiClient api;
  final LocalNotifications _local;

  bool _started = false;

  final ValueNotifier<PushPermissionStatus> _permissionStatus =
      ValueNotifier(PushPermissionStatus.unknown);

  /// Listenable permission state — [NotificationsProvider] forwards changes
  /// as `notifyListeners()` so screens can react without touching FCM
  /// directly.
  ValueListenable<PushPermissionStatus> get permissionStatus =>
      _permissionStatus;

  @visibleForTesting
  void debugSetPermissionStatus(PushPermissionStatus status) =>
      _permissionStatus.value = status;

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

      final settings =
          await messaging.requestPermission(alert: true, badge: true, sound: true);
      _permissionStatus.value = switch (settings.authorizationStatus) {
        AuthorizationStatus.authorized ||
        AuthorizationStatus.provisional =>
          PushPermissionStatus.granted,
        AuthorizationStatus.denied => PushPermissionStatus.denied,
        AuthorizationStatus.notDetermined => PushPermissionStatus.unknown,
      };
      // Let iOS surface notifications while the app is foregrounded too.
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      final token = await messaging.getToken();
      if (token != null) await _register(token);
      messaging.onTokenRefresh.listen(_register);

      await _local.init(onTap: _onLocalNotificationTap);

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

  /// App in foreground: OS won't auto-display, so show our own surface.
  /// Kind-mapped messages (the normal case — every current backend event
  /// carries `type`) render as a local system notification on the mapped
  /// channel; kind-less messages fall back to the pre-existing [AppBanners]
  /// banner. Either way, [NotificationDedup] is the single point both this
  /// path and the WS path (`NotificationsProvider._showBanner`) consult
  /// before displaying anything, so a WS frame and an FCM foreground
  /// message for the same notification never both surface (spec §6.1).
  void _onForeground(RemoteMessage m) {
    final n = m.notification;
    if (n == null) return;
    final routed = routeForeground(
      notificationTitle: n.title,
      notificationBody: n.body,
      data: m.data,
      showLocal: (channelId, title, body, payload) => _local.show(
          channelId: channelId, title: title, body: body, payload: payload),
    );
    if (!routed) return;
    final channel = PushChannels.forKind(m.data['type']?.toString());
    if (channel == null) {
      // Unmapped kind — fall back to the pre-existing in-app banner.
      showForegroundBanner(
        title: n.title,
        body: n.body,
        id: (m.data['notification_id'] ?? m.data['id'])?.toString() ??
            n.title,
        jobId: _jobIdFrom(m),
      );
    }
  }

  /// Pure routing decision for a foreground FCM message: true if this
  /// notification id has not been surfaced yet this session (and the
  /// caller should now display it, via [showLocal] when the kind maps to a
  /// channel, or the AppBanners banner otherwise); false if another surface
  /// already claimed this id (spec §6.1 single dedup point).
  @visibleForTesting
  static bool routeForeground({
    required String? notificationTitle,
    String? notificationBody,
    required Map<String, dynamic> data,
    required void Function(
            String channelId, String title, String? body, String? payload)
        showLocal,
  }) {
    final id = (data['notification_id'] ?? data['id'])?.toString();
    if (!NotificationDedup.claim(id)) return false;
    final channel = PushChannels.forKind(data['type']?.toString());
    if (channel != null) {
      showLocal(channel, notificationTitle ?? 'Handsman', notificationBody,
          jsonEncode(data));
    }
    return true;
  }

  /// User tapped a local system notification shown by [_local]: decode the
  /// original FCM data payload (round-tripped as JSON in [show]'s
  /// `payload`) and deep-link the same way a tapped OS-displayed push does.
  void _onLocalNotificationTap(String? payload) {
    if (payload == null) return;
    try {
      final data = Map<String, dynamic>.from(jsonDecode(payload) as Map);
      _onOpened(RemoteMessage(data: data.map((k, v) => MapEntry(k, '$v'))));
    } catch (_) {}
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
