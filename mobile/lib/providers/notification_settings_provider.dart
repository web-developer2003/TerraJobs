import 'package:flutter/foundation.dart';

import '../core/api_client.dart';

/// Per-category push preferences (Phase F, contract #5).
///
/// Backed by `GET/PATCH /api/me/notification-settings/` → `{chat, offers,
/// job_status}` (all default true). Muting a category only suppresses the OS
/// push: the in-app notification row and the websocket event still arrive, so
/// history stays intact.
///
/// This provider is deliberately **screen-scoped** — the settings screen
/// creates and disposes one instance. It is NOT registered app-globally, so
/// nothing else in the app pays for a request it never reads.
class NotificationSettingsProvider extends ChangeNotifier {
  NotificationSettingsProvider(this.api);

  final ApiClient api;

  static const String path = '/me/notification-settings/';

  /// True while the initial GET is in flight.
  bool loading = true;

  /// Non-null when the initial GET failed; the UI offers a retry.
  ApiException? error;

  bool chat = true;
  bool offers = true;
  bool jobStatus = true;

  bool valueOf(String key) => switch (key) {
        'chat' => chat,
        'offers' => offers,
        'job_status' => jobStatus,
        _ => true,
      };

  void _assign(String key, bool value) {
    switch (key) {
      case 'chat':
        chat = value;
      case 'offers':
        offers = value;
      case 'job_status':
        jobStatus = value;
    }
  }

  void _adopt(dynamic data) {
    if (data is! Map) return;
    if (data['chat'] is bool) chat = data['chat'] as bool;
    if (data['offers'] is bool) offers = data['offers'] as bool;
    if (data['job_status'] is bool) jobStatus = data['job_status'] as bool;
  }

  /// Initial load. Never throws — failures land in [error] for the UI.
  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      _adopt(await api.get(path));
    } on ApiException catch (e) {
      error = e;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> setChat(bool v) => setKey('chat', v);
  Future<void> setOffers(bool v) => setKey('offers', v);
  Future<void> setJobStatus(bool v) => setKey('job_status', v);

  /// Optimistically flips [key], PATCHes ONLY that key, and reverts on
  /// failure. The exception is rethrown so the caller can surface a banner.
  Future<void> setKey(String key, bool value) async {
    final previous = valueOf(key);
    if (previous == value) return;
    _assign(key, value); // optimistic
    notifyListeners();
    try {
      _adopt(await api.patch(path, body: {key: value}));
      notifyListeners();
    } catch (_) {
      _assign(key, previous); // revert
      notifyListeners();
      rethrow;
    }
  }
}
