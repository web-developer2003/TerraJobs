import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/app_keys.dart';
import '../core/push.dart';
import '../core/realtime.dart';
import '../models/notification.dart';
import '../ui/components/app_banner.dart';

class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider(this.api, {RealtimeService? realtime, PushService? push})
      : _realtime = realtime ?? RealtimeService(api),
        _push = push ?? PushService(api) {
    _realtimeSub = _realtime.events.listen(_onRealtimeEvent);
    // After any reconnect, pull whatever we missed while offline.
    _realtime.onReconnected = () {
      refreshUnread();
      loadList(reset: true);
    };
  }
  final ApiClient api;
  final RealtimeService _realtime;
  final PushService _push;
  StreamSubscription<RealtimeEvent>? _realtimeSub;

  /// Screens (job detail, job lists) listen here to auto-refresh themselves
  /// when a relevant live event arrives.
  Stream<RealtimeEvent> get events => _realtime.events;

  List<AppNotification> items = [];
  int unread = 0;
  bool loading = false;
  Timer? _poll;

  /// Open the live websocket + register for system push. Call once after login.
  void connectRealtime() {
    _realtime.connect();
    _push.start();
  }

  /// Close the live websocket + drop the push token. Call on logout.
  void disconnectRealtime() {
    _realtime.disconnect();
    _push.stop();
  }

  /// Background pause: drop the socket but KEEP the push registration —
  /// system push is exactly what should keep working while backgrounded.
  void pauseRealtime() {
    _realtime.disconnect();
  }

  /// Whether the unread-count fallback poller is running (test seam).
  bool get isPolling => _poll != null;

  void _onRealtimeEvent(RealtimeEvent e) {
    if (!e.isNotification) return;

    // Keep the unread badge instantly in sync.
    if (e.unread != null) {
      unread = e.unread!;
    } else {
      unread += 1;
    }

    // Prepend to the in-memory list so the notifications screen is fresh.
    final note = e.raw['notification'];
    if (note is Map) {
      try {
        items = [
          AppNotification.fromJson(Map<String, dynamic>.from(note)),
          ...items,
        ];
      } catch (_) {}
    }
    notifyListeners();

    _showBanner(e);
  }

  /// Show a tappable in-app banner for a live event. Dedup key is the
  /// notification id, so a WS frame and a future FCM foreground message for
  /// the same notification produce ONE banner. The "View" action keeps the
  /// existing /job deep-link. (Strings here move to l10n in Phase B.)
  void _showBanner(RealtimeEvent e) {
    final note = e.raw['notification'];
    final body = e.body;
    final jobId = e.jobId;
    AppBanners.show(
      id: note is Map ? note['id']?.toString() : null,
      title: e.title ?? 'Notification',
      body: (body == null || body.isEmpty) ? null : body,
      actionLabel: jobId != null ? 'View' : null,
      onAction: jobId != null
          ? () => navigatorKey.currentState?.pushNamed('/job', arguments: jobId)
          : null,
    );
  }

  /// Start polling the unread-count endpoint as a fallback for when the live
  /// socket is down. Safe to call multiple times.
  void startPolling({Duration interval = const Duration(seconds: 30)}) {
    _poll?.cancel();
    refreshUnread();
    _poll = Timer.periodic(interval, (_) => refreshUnread());
  }

  void stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  Future<void> refreshUnread() async {
    try {
      final data = await api.get('/notifications/unread-count/');
      unread = (data['unread'] ?? 0) as int;
      notifyListeners();
    } catch (_) {
      // Silently ignore — polling is best-effort.
    }
  }

  Future<void> loadList({bool reset = false}) async {
    loading = true;
    if (reset) items = [];
    notifyListeners();
    try {
      final data = await api.get('/notifications/');
      final results = data is Map ? (data['results'] ?? data) : data;
      items = (results as List)
          .map((j) => AppNotification.fromJson(j as Map<String, dynamic>))
          .toList();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> markRead(int id) async {
    await api.post('/notifications/$id/read/');
    items = items
        .map((n) => n.id == id
            ? AppNotification(
                id: n.id,
                title: n.title,
                body: n.body,
                data: n.data,
                createdAt: n.createdAt,
                readAt: n.readAt ?? DateTime.now(),
              )
            : n)
        .toList();
    if (unread > 0) unread -= 1;
    notifyListeners();
  }

  Future<void> markAllRead() async {
    await api.post('/notifications/read-all/');
    items = items
        .map((n) => n.isRead
            ? n
            : AppNotification(
                id: n.id,
                title: n.title,
                body: n.body,
                data: n.data,
                createdAt: n.createdAt,
                readAt: DateTime.now(),
              ))
        .toList();
    unread = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    stopPolling();
    _realtimeSub?.cancel();
    _realtime.dispose();
    super.dispose();
  }
}
