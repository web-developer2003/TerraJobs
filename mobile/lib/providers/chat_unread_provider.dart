import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/realtime.dart';

/// Drives the Chat-tab unread badge (Task C16) AND fans the live
/// `chat_message` frames out to the chat surfaces (Task G2).
///
/// History: the badge started out purely REST-poll-based because C11 stopped
/// writing a Notification row per chat message, leaving no websocket event to
/// hook. The backend now pushes a dedicated `chat_message` frame on the user
/// socket (not backed by a Notification row), so the badge reacts instantly
/// via [bindRealtime] and the 30s poll stays only as a safety net for a
/// dropped socket.
class ChatUnreadProvider extends ChangeNotifier {
  ChatUnreadProvider(this.api);
  final ApiClient api;

  int unread = 0;
  Timer? _poll;
  StreamSubscription<RealtimeEvent>? _rtSub;
  final _chatMessages = StreamController<RealtimeEvent>.broadcast();
  bool _refreshing = false;
  bool _refreshQueued = false;
  bool _disposed = false;

  /// Live `chat_message` frames, re-broadcast for the chat surfaces (the
  /// inbox) so they need a single provider dependency instead of reaching
  /// into NotificationsProvider's raw event stream.
  Stream<RealtimeEvent> get chatMessages => _chatMessages.stream;

  /// The conversation whose [ChatScreen] is currently on screen, if any.
  /// A `chat_message` for it must NOT inflate the badge: the user is reading
  /// it and the server marks websocket-delivered messages read anyway.
  int? activeConversationId;

  /// Whether the fallback poller is running (test seam).
  bool get isPolling => _poll != null;

  /// Subscribe to the user socket. Safe to call more than once — a second
  /// call replaces the previous subscription.
  void bindRealtime(Stream<RealtimeEvent> events) {
    _rtSub?.cancel();
    _rtSub = events.listen(_onEvent);
  }

  void _onEvent(RealtimeEvent e) {
    if (!e.isChatMessage) return;
    if (!_chatMessages.isClosed) _chatMessages.add(e);
    // The thread is open — the message is read as it arrives, so the badge
    // must not move. (Server-side, the WS delivery marks it read.)
    if (e.conversationId != null && e.conversationId == activeConversationId) {
      return;
    }
    // Optimistic bump so the badge moves in the same frame as the message,
    // then reconcile with the server: [refresh] OVERWRITES rather than
    // accumulates, so the optimistic path and the authoritative count can
    // never double-count each other.
    unread += 1;
    notifyListeners();
    refresh();
  }

  /// Called by ChatScreen while a thread is on screen.
  void enterConversation(int id) {
    activeConversationId = id;
  }

  void leaveConversation(int id) {
    if (activeConversationId == id) activeConversationId = null;
    refresh();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    // Coalesce bursts: while one refresh is in flight, remember that another
    // was asked for and run exactly one more afterwards.
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }
    _refreshing = true;
    try {
      final data = await api.get('/conversations/unread-count/');
      if (_disposed) return;
      unread =
          (data is Map && data['unread'] is int) ? data['unread'] as int : 0;
      notifyListeners();
    } catch (_) {
      // Best-effort — polling must never surface an error to the UI.
    } finally {
      _refreshing = false;
    }
    if (_refreshQueued) {
      _refreshQueued = false;
      await refresh();
    }
  }

  void startPolling({Duration interval = const Duration(seconds: 30)}) {
    _poll?.cancel();
    refresh();
    _poll = Timer.periodic(interval, (_) => refresh());
  }

  void stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    _rtSub?.cancel();
    _chatMessages.close();
    super.dispose();
  }
}
