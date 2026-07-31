import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';
import '../ui/components/app_banner.dart';
import 'api_client.dart';
import 'deep_link.dart';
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
    title: message.data['title']?.toString() ?? 'TerraJobs',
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
  PushService(
    this.api, {
    LocalNotifications? local,
    Future<void> Function()? deleteToken,
  })  : _local = local ?? LocalNotifications(),
        _deleteToken =
            deleteToken ?? (() => FirebaseMessaging.instance.deleteToken());
  final ApiClient api;
  final LocalNotifications _local;
  final Future<void> Function() _deleteToken;

  bool _started = false;

  /// The token the backend currently has on file for this device — null
  /// until [_register] succeeds. [stop] uses this to know what to
  /// unregister; a token that only ever failed to register server-side has
  /// nothing to unregister.
  String? _lastToken;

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

  @visibleForTesting
  void debugSetLastToken(String token) => _lastToken = token;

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

      // iOS needs a real APNs token before FCM will hand out a device
      // token — that requires the Push Notifications entitlement from a
      // PAID Apple Developer account (spec §12/§15). On today's
      // free-signed build (or the simulator) this stays null forever:
      // skip the token round-trip instead of letting getToken() hang or
      // throw, but keep every other listener wired so this starts
      // working the day the entitlement exists — no code change needed
      // then, only the paid-account signing step (see
      // mobile/ios/Runner/Info.plist's PUSH READINESS note).
      var apnsReady = true;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final apnsToken = await messaging.getAPNSToken();
        apnsReady = apnsToken != null;
        if (!apnsReady && kDebugMode) {
          debugPrint('[Push] no APNs token yet (free-signed build or '
              'simulator) — skipping FCM token registration on iOS.');
        }
      }

      if (apnsReady) {
        final token = await messaging.getToken();
        if (token != null) await _register(token);
        messaging.onTokenRefresh.listen(_register);
      }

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

  /// Drop this device's token on logout so the next user doesn't inherit
  /// pushes. Unregisters server-side FIRST (so the backend stops targeting
  /// this token even if the local deleteToken call below fails for any
  /// reason), then deletes the local FCM token. Both steps are
  /// best-effort — a network hiccup during logout must never block the
  /// logout itself (mirrors [AuthProvider]'s teardown contract).
  Future<void> stop() async {
    if (kIsWeb) return;
    if (_lastToken != null) {
      await _unregister(_lastToken!);
      _lastToken = null;
    }
    try {
      await _deleteToken();
    } catch (_) {}
    _started = false;
  }

  Future<void> _unregister(String token) async {
    try {
      await api.post('/devices/unregister/', body: {'token': token});
    } catch (e) {
      if (kDebugMode) debugPrint('[Push] token unregister failed: $e');
    }
  }

  Future<void> _register(String token) async {
    try {
      final platform =
          defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
      await api.post(
        '/devices/register/',
        body: {'token': token, 'platform': platform},
      );
      _lastToken = token;
    } catch (e) {
      if (kDebugMode) debugPrint('[Push] token register failed: $e');
    }
  }

  /// Generic id parser reused for job/conversation/notification ids — FCM
  /// data payloads arrive with every value stringified.
  static int? _idFrom(dynamic raw) =>
      raw is int ? raw : int.tryParse('${raw ?? ''}');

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
        jobId: _idFrom(m.data['job_id']),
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
      showLocal(channel, notificationTitle ?? 'TerraJobs', notificationBody,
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
          ? () => openNotificationDeepLink(kind: null, jobId: jobId)
          : null,
    );
  }

  /// Parses the FCM payload's `route` field (locked cross-workstream
  /// contract: `"/job/<id>"` for job/offer/day kinds, `"/chat/<conversation
  /// _id>"` for chat) into a (kind, jobId, conversationId) tuple. Returns
  /// null when [route] is absent or doesn't match either known shape —
  /// callers fall back to the `type`/`job_id`/`conversation_id` fields.
  static ({String kind, int? jobId, int? conversationId})? _parseRoute(
      String? route) {
    if (route == null) return null;
    final chat = RegExp(r'^/chat/(\d+)$').firstMatch(route);
    if (chat != null) {
      return (
        kind: 'chat',
        jobId: null,
        conversationId: int.tryParse(chat.group(1)!),
      );
    }
    final job = RegExp(r'^/job/(\d+)$').firstMatch(route);
    if (job != null) {
      return (
        kind: 'job',
        jobId: int.tryParse(job.group(1)!),
        conversationId: null,
      );
    }
    return null;
  }

  /// Deep-links from a tapped notification's payload, by kind. Pure/static
  /// (no API access) so it's directly testable without mocking Firebase or
  /// the network — shared by FCM-native taps and locally-posted-
  /// notification taps (`_onLocalNotificationTap`, Task C2). Per the locked
  /// cross-workstream contract, `data['route']` is consulted first (it's
  /// the more specific signal — e.g. still resolves a chat tap even if
  /// `conversation_id` were ever missing from the flat fields) and
  /// `data['type']`/`job_id`/`conversation_id` are the fallback, used
  /// whenever `route` is absent or unrecognised (older payloads, or the
  /// backend gap noted in this task's Interfaces).
  @visibleForTesting
  static void routeNotificationTap(RemoteMessage m) {
    final parsed = _parseRoute(m.data['route']?.toString());
    final kind = parsed?.kind ?? m.data['type']?.toString();
    final jobId = _idFrom(m.data['job_id']) ?? parsed?.jobId;
    final conversationId =
        _idFrom(m.data['conversation_id']) ?? parsed?.conversationId;
    openNotificationDeepLink(
        kind: kind, jobId: jobId, conversationId: conversationId);
  }

  /// User tapped a system notification (background/terminated) or a
  /// locally-posted one (Task C2): deep-link in, then best-effort mark the
  /// source notification read (payload carries the id — spec §6.1 read
  /// reconciliation; a no-op when absent, e.g. chat pushes per C11, or
  /// until the backend workstream populates it for other kinds — see Task
  /// C4's Interfaces).
  void _onOpened(RemoteMessage m) {
    routeNotificationTap(m);
    final notificationId = _idFrom(m.data['notification_id'] ?? m.data['id']);
    if (notificationId != null) _markRead(notificationId);
  }

  Future<void> _markRead(int id) async {
    try {
      await api.post('/notifications/$id/read/');
    } catch (e) {
      if (kDebugMode) debugPrint('[Push] mark-read failed: $e');
    }
  }
}
