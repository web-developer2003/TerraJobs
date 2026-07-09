import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'push_channels.dart';

/// Thin wrapper around `flutter_local_notifications` so `PushService` and
/// tests never touch the plugin singleton directly (mirrors how
/// `ApiClient`/`RealtimeService` are constructor-injected elsewhere in
/// this codebase).
class LocalNotifications {
  LocalNotifications([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const List<AndroidNotificationChannel> _channels = [
    AndroidNotificationChannel(
      PushChannels.chat,
      'Chat',
      description: 'New messages',
      importance: Importance.high,
    ),
    AndroidNotificationChannel(
      PushChannels.offers,
      'Offers',
      // Offer-family per the LOCKED cross-workstream contract: offer/
      // offer_accepted/offer_declined/offer_rescinded/application/attached.
      description: 'New and updated job offers, applications, and attachments',
      importance: Importance.high,
    ),
    AndroidNotificationChannel(
      PushChannels.jobStatus,
      'Job status',
      description: 'Work day submissions and confirmations',
      importance: Importance.defaultImportance,
    ),
  ];

  /// Creates the Android channels and wires the tap callback. Safe to call
  /// multiple times (no-ops after the first) and safe on platforms
  /// without the plugin registered — matches [PushService.start]'s
  /// graceful-degradation contract (a device without Play Services must
  /// never crash the app).
  Future<void> init({void Function(String? payload)? onTap}) async {
    if (_initialized) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      // Alert/badge/sound permission is requested once via
      // FirebaseMessaging.requestPermission (Task C3) — don't ask twice.
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        settings:
            const InitializationSettings(android: androidInit, iOS: iosInit),
        onDidReceiveNotificationResponse: (response) =>
            onTap?.call(response.payload),
      );
      // Mark initialized as soon as the plugin itself is up — channel
      // creation below is best-effort (e.g. no-op on iOS/web platform
      // implementations) and must not make init() re-run on the next call.
      // Tradeoff (deliberate): if channel creation throws below, this flag
      // is already true, so a later call to init() won't retry it — the
      // gate is "did plugin.initialize() succeed", not "did every channel
      // get created". Acceptable because createNotificationChannel is
      // idempotent and near-infallible on a device where initialize() just
      // succeeded; a genuinely broken channel would keep failing on retry
      // anyway.
      _initialized = true;
      try {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        for (final channel in _channels) {
          await androidPlugin?.createNotificationChannel(channel);
        }
      } catch (e) {
        if (kDebugMode) debugPrint('[Push] channel creation failed: $e');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[Push] local notifications init failed: $e');
    }
  }

  /// Shows a notification on [channelId] (must be one of
  /// [PushChannels.chat]/[PushChannels.offers]/[PushChannels.jobStatus]).
  /// `id` is derived from [payload]'s hash so re-showing the same
  /// notification (e.g. a retried FCM delivery) updates it in place
  /// instead of stacking duplicates in the shade.
  Future<void> show({
    required String channelId,
    required String title,
    String? body,
    String? payload,
  }) async {
    try {
      await _plugin.show(
        id: payload?.hashCode ?? DateTime.now().millisecondsSinceEpoch,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelId,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: payload,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[Push] local notification show failed: $e');
    }
  }
}
