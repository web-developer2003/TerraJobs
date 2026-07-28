import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/deep_link.dart';
import '../core/notification_dedup.dart';
import '../core/push.dart';
import '../core/realtime.dart';
import '../models/notification.dart';
import '../ui/components/app_banner.dart';

class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider(this.api, {RealtimeService? realtime, PushService? push})
      : _realtime = realtime ?? RealtimeService(api),
        _push = push ?? PushService(api) {
    _realtimeSub = _realtime.events.listen(_onRealtimeEvent);
    // Resync is entirely snapshot-driven now (see _onSnapshot) — no blind
    // onReconnected reload.
    _push.permissionStatus.addListener(_onPermissionChanged);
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
  /// Infinite-scroll cursor state (Task C15). [hasMore] mirrors the server's
  /// `has_more`; [loadingMore] guards against overlapping [loadMore] calls
  /// while a page is in flight.
  bool hasMore = true;
  bool loadingMore = false;
  String? _error;
  Timer? _poll;

  /// Error from the last [loadList] attempt; null while loading or after a
  /// successful load (mirrors JobsProvider's per-surface error contract).
  String? get error => _error;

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

  /// User closed the denied-permission hint for this session. Not
  /// persisted — a fresh cold start re-shows it if still denied (a real
  /// per-device "don't ask again" belongs to the Phase-later Settings
  /// toggle, spec §6.1).
  bool hintDismissed = false;

  void _onPermissionChanged() => notifyListeners();

  bool get pushPermissionDenied =>
      _push.permissionStatus.value == PushPermissionStatus.denied;

  void dismissPermissionHint() {
    hintDismissed = true;
    notifyListeners();
  }

  void _onRealtimeEvent(RealtimeEvent e) {
    if (e.isSnapshot) {
      _onSnapshot(e);
      return;
    }
    if (!e.isNotification) return;

    // Keep the unread badge instantly in sync.
    if (e.unread != null) {
      unread = e.unread!;
    } else {
      // Never guess locally — re-ask the server for the authoritative count
      // (Task C15).
      refreshUnread();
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

  /// Resync driven by the connect-time `'snapshot'` frame (Task C13/C14) —
  /// replaces a blind `onReconnected` reload with a targeted delta fetch
  /// whenever possible:
  ///  * server has zero notifications, or the local list is already caught
  ///    up with the server's newest id → just adopt `unread`, no network call.
  ///  * local list is empty (cold state) → nothing to diff against, full
  ///    [loadList].
  ///  * otherwise → [loadDelta] for exactly what was missed, prepended.
  void _onSnapshot(RealtimeEvent e) {
    if (e.unread != null) unread = e.unread!;
    final serverLatest = e.latestId;
    final localLatest = items.isNotEmpty ? items.first.id : null;
    if (serverLatest == null || serverLatest == localLatest) {
      notifyListeners();
      return;
    }
    if (localLatest == null) {
      loadList(reset: true);
      return;
    }
    notifyListeners();
    loadDelta(sinceId: localLatest);
  }

  /// Show a tappable in-app banner for a live event. Dedup key is the
  /// notification id, claimed through the shared [NotificationDedup]
  /// registry — the single point both this WS path and the FCM foreground
  /// path (`PushService._onForeground`) consult before displaying anything,
  /// so a WS frame and a slightly-delayed FCM message for the same
  /// notification never both surface (spec §6.1). The "View" action
  /// deep-links by kind (Task C4) — chat opens the conversation, everything
  /// else opens the job. (Strings here move to l10n in Phase B.)
  void _showBanner(RealtimeEvent e) {
    final note = e.raw['notification'];
    final body = e.body;
    final jobId = e.jobId;
    final id = note is Map ? note['id']?.toString() : null;
    if (!NotificationDedup.claim(id)) return;
    // conversation_id isn't hoisted to the WS frame's top level the way
    // job_id is (see backend/notifications/services.py:_broadcast_ws) —
    // it's nested inside notification.data, same shape the REST
    // /notifications/ list endpoint already returns.
    final data = note is Map ? note['data'] : null;
    final conversationId = data is Map
        ? (data['conversation_id'] is int
            ? data['conversation_id'] as int
            : int.tryParse('${data['conversation_id']}'))
        : null;
    AppBanners.show(
      id: id,
      title: e.title ?? 'Notification',
      body: (body == null || body.isEmpty) ? null : body,
      actionLabel: jobId != null ? 'View' : null,
      onAction: jobId != null
          ? () => openNotificationDeepLink(
              kind: e.event, jobId: jobId, conversationId: conversationId)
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

  /// Refresh the notifications list. The existing [items] are only replaced
  /// AFTER a successful fetch — the reconnect path (`reset: true`) must never
  /// blank a list the user is already looking at just because the refresh
  /// failed. On failure [error] is set and the old items are kept.
  ///
  /// [reset] is retained for call-site compatibility; since the list is
  /// replaced wholesale on success, it no longer changes behaviour.
  Future<void> loadList({bool reset = false}) async {
    loading = true;
    _error = null;
    notifyListeners();
    try {
      final data = await api.get('/notifications/');
      final results = data is Map ? (data['results'] ?? data) : data;
      items = (results as List)
          .map((j) => AppNotification.fromJson(j as Map<String, dynamic>))
          .toList();
      hasMore = (data is Map && data['has_more'] is bool)
          ? data['has_more'] as bool
          : false;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Infinite-scroll: fetch the next older page via `?before_id=` and APPEND
  /// the de-duplicated rows to the end of [items] (Task C15). Guarded so a
  /// burst of scroll callbacks can't fire overlapping requests, and a no-op
  /// once the server reports no more rows.
  Future<void> loadMore() async {
    if (loadingMore || !hasMore || items.isEmpty) return;
    loadingMore = true;
    notifyListeners();
    try {
      final data =
          await api.get('/notifications/', query: {'before_id': items.last.id});
      final results = data is Map ? (data['results'] ?? data) : data;
      final older = (results as List)
          .map((j) => AppNotification.fromJson(j as Map<String, dynamic>))
          .toList();
      final existingIds = items.map((n) => n.id).toSet();
      final deduped = older.where((n) => !existingIds.contains(n.id)).toList();
      if (deduped.isNotEmpty) items = [...items, ...deduped];
      hasMore = (data is Map && data['has_more'] is bool)
          ? data['has_more'] as bool
          : false;
    } on ApiException catch (_) {
      // Best-effort — keep what we have; a later scroll can retry.
    } finally {
      loadingMore = false;
      notifyListeners();
    }
  }

  /// Fetch only what was missed since [sinceId] (`?since_id=`) and prepend
  /// the de-duplicated results to [items] — the targeted counterpart to a
  /// full [loadList], driven by [_onSnapshot] when the server's latest id is
  /// ahead of what we already have locally. On network failure, falls back
  /// to a full [loadList] reset per spec.
  Future<void> loadDelta({required int sinceId}) async {
    try {
      final data = await api.get('/notifications/', query: {'since_id': sinceId});
      // The server caps a delta at its page size and flags `has_more` when the
      // gap is larger. Prepending a partial delta would leave an unfillable
      // hole (loadMore cursors from the OLD tail, below the gap), so fall back
      // to a full reload instead of trusting the partial result (Task C14).
      if (data is Map && data['has_more'] == true) {
        return loadList(reset: true);
      }
      final results = data is Map ? (data['results'] ?? data) : data;
      final fresh = (results as List)
          .map((j) => AppNotification.fromJson(j as Map<String, dynamic>))
          .toList();
      final existingIds = items.map((n) => n.id).toSet();
      final deduped = fresh.where((n) => !existingIds.contains(n.id)).toList();
      if (deduped.isNotEmpty) {
        items = [...deduped, ...items];
        notifyListeners();
      }
    } on ApiException catch (_) {
      await loadList(reset: true); // fallback per spec
    }
  }

  Future<void> markRead(int id) async {
    final data = await api.post('/notifications/$id/read/');
    items = [
      for (final n in items)
        n.id == id && !n.isRead ? n.copyWith(readAt: DateTime.now()) : n,
    ];
    // Server-authoritative unread (Task C15) — fall back to local decrement
    // only if the response predates the `unread` field.
    if (data is Map && data['unread'] is int) {
      unread = data['unread'] as int;
    } else if (unread > 0) {
      unread -= 1;
    }
    notifyListeners();
  }

  Future<void> markAllRead() async {
    final data = await api.post('/notifications/read-all/');
    items = [
      for (final n in items)
        n.isRead ? n : n.copyWith(readAt: DateTime.now()),
    ];
    unread = (data is Map && data['unread'] is int) ? data['unread'] as int : 0;
    notifyListeners();
  }

  @override
  void dispose() {
    stopPolling();
    _realtimeSub?.cancel();
    _push.permissionStatus.removeListener(_onPermissionChanged);
    _realtime.dispose();
    super.dispose();
  }
}
