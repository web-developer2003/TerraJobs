import 'package:flutter/foundation.dart';

/// Single dedup point (spec §6.1) for "has this notification id already
/// been surfaced to the user this session, on ANY channel" — in-app
/// banner (WS or FCM) or a local system notification. Both
/// `NotificationsProvider._showBanner` and `PushService._onForeground`
/// call [claim] before displaying anything; only the first caller for a
/// given id wins.
///
/// Deliberately separate from `AppBanners`'s own dedup, which only covers
/// "same id while a banner is currently visible" — this one is
/// session-lifetime, because a WS banner may already have auto-dismissed
/// by the time a slightly-delayed FCM foreground message for the same
/// notification arrives.
class NotificationDedup {
  NotificationDedup._();

  /// Bounded so a very long session can't leak memory — 200 claimed ids
  /// covers many hours of normal notification volume; oldest entries are
  /// evicted first (insertion-ordered `LinkedHashSet`).
  static const int _maxEntries = 200;
  static final Set<String> _claimed = <String>{};

  /// Returns true (and remembers [id]) the first time a non-null id is
  /// claimed this session; false on every later claim of the same id. A
  /// null id can't be deduped and is always claimable.
  static bool claim(String? id) {
    if (id == null) return true;
    if (_claimed.contains(id)) return false;
    if (_claimed.length >= _maxEntries) {
      _claimed.remove(_claimed.first);
    }
    _claimed.add(id);
    return true;
  }

  @visibleForTesting
  static void resetForTest() => _claimed.clear();
}
