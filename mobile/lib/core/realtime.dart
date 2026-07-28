import 'api_client.dart';
import 'config.dart';
import 'reconnecting_socket.dart';

export 'reconnecting_socket.dart' show SocketState, WebSocketConnector;

/// A single live event pushed from the backend over `/ws/user/`.
///
/// `type` is the high-level frame type (`notification`, `connected`, `pong`).
/// For `notification` frames, [event] is the domain event (`offer`,
/// `offer_accepted`, `offer_declined`, `offer_rescinded`, `attached`,
/// `application`, `day_confirmed`, `chat`, ...) and [jobId] / [unread] /
/// [title] / [body] carry the payload the UI reacts to.
class RealtimeEvent {
  RealtimeEvent({
    required this.type,
    this.event,
    this.jobId,
    this.unread,
    this.title,
    this.body,
    this.latestId,
    this.conversationId,
    this.messageId,
    this.senderId,
    this.readerId,
    this.preview,
    this.createdAt,
    this.readAt,
    this.messageIds = const [],
    this.raw = const {},
  });

  final String type;
  final String? event;
  final int? jobId;
  final int? unread;
  final String? title;
  final String? body;
  final int? latestId;

  /// Chat payload (Task G2). Populated for `chat_message` (user socket) and
  /// `messages_read` (conversation socket) frames.
  final int? conversationId;
  final int? messageId;
  final int? senderId;
  final int? readerId;
  final String? preview;
  final String? createdAt;
  final String? readAt;
  final List<int> messageIds;

  final Map<String, dynamic> raw;

  bool get isNotification => type == 'notification';

  /// The connect-time resync frame (Task C13/C14): `{"type":"snapshot",
  /// "unread":<int>,"latest_id":<int|null>}`. Drives client resync — see
  /// `NotificationsProvider._onSnapshot`.
  bool get isSnapshot => type == 'snapshot';

  /// Live chat fan-out on the USER socket (Task G2):
  /// `{"type":"chat_message","conversation_id":..,"message_id":..,
  ///   "sender_id":..,"preview":"..","created_at":".."}`.
  ///
  /// Delivered to every participant except the sender, for both the REST and
  /// the websocket send path, and deliberately NOT backed by a Notification
  /// row — it exists purely to drive the chat badge / inbox live.
  bool get isChatMessage => type == 'chat_message';

  /// Read receipt on the CONVERSATION socket (Task G2):
  /// `{"type":"messages_read","conversation_id":..,"reader_id":..,
  ///   "message_ids":[..],"read_at":".."}`.
  bool get isMessagesRead => type == 'messages_read';

  /// Domain events that can change what a job list contains. Used by
  /// [affectsJobLists] to keep realtime-driven refreshes off the hot path
  /// for events that only matter to the notification feed.
  static const jobListEvents = <String>{
    'offer',
    'offer_accepted',
    'offer_declined',
    'offer_rescinded',
    'attached',
    'application',
    'day_submitted',
    'day_confirmed',
    'job_completed',
    'job_cancelled',
    'job_started',
    'review',
    'rating',
    'payment',
  };

  /// Whether this event should make the job lists (feed / mine / active /
  /// offers) re-fetch. Unknown notification events refresh too — being one
  /// fetch too eager is far cheaper than a stale list (the owner's
  /// complaint), and [JobsProvider] coalesces bursts anyway.
  bool get affectsJobLists =>
      isNotification && (event == null || !_chatOnlyEvents.contains(event));

  static const _chatOnlyEvents = <String>{'chat', 'chat_message', 'message'};

  factory RealtimeEvent.fromJson(Map<String, dynamic> j) {
    int? asInt(dynamic v) =>
        v is int ? v : (v == null ? null : int.tryParse('$v'));
    final note = j['notification'];
    return RealtimeEvent(
      type: (j['type'] ?? '').toString(),
      event: j['event']?.toString(),
      jobId: asInt(j['job_id']),
      unread: asInt(j['unread']),
      title: note is Map ? note['title']?.toString() : null,
      body: note is Map ? note['body']?.toString() : null,
      latestId: asInt(j['latest_id']),
      conversationId: asInt(j['conversation_id']),
      messageId: asInt(j['message_id']),
      senderId: asInt(j['sender_id']),
      readerId: asInt(j['reader_id']),
      preview: j['preview']?.toString(),
      createdAt: j['created_at']?.toString(),
      readAt: j['read_at']?.toString(),
      messageIds: (j['message_ids'] is List)
          ? [
              for (final id in j['message_ids'] as List)
                if (asInt(id) != null) asInt(id)!,
            ]
          : const [],
      raw: j,
    );
  }
}

/// Maintains a single authenticated websocket to `/ws/user/` on top of
/// [ReconnectingSocket] and exposes a broadcast stream of [RealtimeEvent]s.
///
/// If the previous connection was closed with 4401 (token rejected), the
/// next attempt refreshes the JWT first via [ApiClient.refreshTokens].
class RealtimeService {
  RealtimeService(this.api, {WebSocketConnector? connector}) {
    _socket = ReconnectingSocket(buildUri: _buildUri, connector: connector);
    _socket.onReconnected = () => onReconnected?.call();
  }

  final ApiClient api;
  late final ReconnectingSocket _socket;

  /// Fired after a dropped connection is re-established — listeners should
  /// resync state they may have missed (unread count, lists).
  void Function()? onReconnected;

  /// Listen here for live events. Survives reconnects.
  Stream<RealtimeEvent> get events =>
      _socket.frames.map((frame) => RealtimeEvent.fromJson(frame));

  /// Connection state, for status UI.
  Stream<SocketState> get state => _socket.state;

  bool get isConnected => _socket.currentState == SocketState.connected;

  /// Open the connection (idempotent). Call after login.
  void connect() => _socket.connect();

  /// Tear the connection down (e.g. on logout). Stops reconnect attempts.
  void disconnect() {
    _socket.disconnect();
  }

  Future<Uri?> _buildUri() async {
    if (_socket.lastCloseCode == 4401) {
      // The server rejected the last token: mint a fresh one first.
      _socket.lastCloseCode = null;
      try {
        await api.refreshTokens();
      } catch (_) {
        // Network hiccup during refresh — try with the old token; a second
        // 4401 will bring us back here.
      }
    }
    final token = api.tokens.accessToken;
    if (token == null) return null;
    return Uri.parse('${AppConfig.wsBase}/ws/user/?token=$token');
  }

  void dispose() {
    _socket.dispose();
  }
}
