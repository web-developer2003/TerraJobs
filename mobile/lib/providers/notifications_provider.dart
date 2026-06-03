import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/app_keys.dart';
import '../core/push.dart';
import '../core/realtime.dart';
import '../models/notification.dart';

class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider(this.api)
      : _realtime = RealtimeService(api.tokens),
        _push = PushService(api) {
    _realtimeSub = _realtime.events.listen(_onRealtimeEvent);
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

  /// Show a tappable in-app banner for a live event.
  void _showBanner(RealtimeEvent e) {
    final messenger = scaffoldMessengerKey.currentState;
    if (messenger == null) return;
    final title = e.title ?? 'Notification';
    final body = e.body ?? '';
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            if (body.isNotEmpty) Text(body),
          ],
        ),
        action: e.jobId != null
            ? SnackBarAction(
                label: 'View',
                onPressed: () {
                  final nav = navigatorKey.currentState;
                  if (nav != null) {
                    nav.pushNamed('/job', arguments: e.jobId);
                  }
                },
              )
            : null,
      ),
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

  Future<void> loadList() async {
    loading = true;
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
