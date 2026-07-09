/// Maps a notification's `data['type']` kind (the same key
/// `AppNotification.kind` reads server-side, see
/// `backend/notifications/services.py`'s `notify_*` helpers) to the
/// Android notification channel it should be posted on (spec §6.1: chat /
/// offers / job_status — user-controllable per-channel in system
/// settings).
class PushChannels {
  PushChannels._();

  static const String chat = 'chat';
  static const String offers = 'offers';
  static const String jobStatus = 'job_status';

  static const Map<String, String> _byKind = {
    'chat': chat,
    'offer': offers,
    'offer_accepted': offers,
    'offer_declined': offers,
    'offer_rescinded': offers,
    'application': jobStatus,
    'attached': jobStatus,
    'day_submitted': jobStatus,
    'day_confirmed': jobStatus,
  };

  /// Null for an absent/unrecognised kind — callers treat that as "fall
  /// back to the in-app banner" (Task C2) rather than guessing a channel.
  static String? forKind(String? kind) => kind == null ? null : _byKind[kind];
}
