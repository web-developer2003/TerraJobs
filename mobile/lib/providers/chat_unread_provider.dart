import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';

/// Drives the Chat-tab unread badge (Task C16). Deliberately REST-poll-based
/// rather than WS-event-based: after C11 stops writing a Notification row per
/// chat message there is no reliable chat "notification" websocket event to
/// hook, so the badge is refreshed by polling GET /conversations/unread-count/
/// (and on-demand by the inbox after a load or after leaving a chat). Mirrors
/// NotificationsProvider's polling lifecycle so it rides the same auth-driven
/// wiring in main.dart.
class ChatUnreadProvider extends ChangeNotifier {
  ChatUnreadProvider(this.api);
  final ApiClient api;

  int unread = 0;
  Timer? _poll;

  /// Whether the fallback poller is running (test seam).
  bool get isPolling => _poll != null;

  Future<void> refresh() async {
    try {
      final data = await api.get('/conversations/unread-count/');
      unread =
          (data is Map && data['unread'] is int) ? data['unread'] as int : 0;
      notifyListeners();
    } catch (_) {
      // Best-effort — polling must never surface an error to the UI.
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
    stopPolling();
    super.dispose();
  }
}
