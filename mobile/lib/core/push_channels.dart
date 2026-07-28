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
    // Offer-family per the LOCKED cross-workstream contract (Phase C plan
    // header + C8 backend section): offer/offer_accepted/offer_declined/
    // offer_rescinded/application/attached all post to `offers` —
    // `application`/`attached` are NOT job_status despite the name.
    'offer': offers,
    'offer_accepted': offers,
    'offer_declined': offers,
    'offer_rescinded': offers,
    'application': offers,
    'attached': offers,
    'day_submitted': jobStatus,
    'day_confirmed': jobStatus,
  };

  /// Null for an absent/unrecognised kind — callers treat that as "fall
  /// back to the in-app banner" (Task C2) rather than guessing a channel.
  static String? forKind(String? kind) => kind == null ? null : _byKind[kind];
}
