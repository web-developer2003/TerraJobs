class Message {
  Message({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    this.readAt,
  });
  final int id;
  final int senderId;
  final String text;
  final String createdAt;
  final String? readAt;

  /// Telegram-style delivery state for the sender's own bubbles (Task G2):
  /// false → single tick, true → double tick.
  bool get isRead => readAt != null && readAt!.isNotEmpty;

  Message copyWith({String? readAt}) => Message(
        id: id,
        senderId: senderId,
        text: text,
        createdAt: createdAt,
        readAt: readAt ?? this.readAt,
      );

  factory Message.fromJson(Map<String, dynamic> j) => Message(
        id: j['id'] ?? 0,
        senderId: j['sender'] ?? 0,
        text: j['text'] ?? '',
        createdAt: j['created_at'] ?? '',
        readAt: j['read_at'] as String?,
      );
}

class Conversation {
  Conversation({
    required this.id,
    required this.jobId,
    this.lastMessage,
    this.lastMessageAt,
    this.jobTitle,
    this.unreadCount = 0,
    this.participants = const [],
  });
  final int id;
  final int jobId;
  final Message? lastMessage;
  final String? lastMessageAt;
  /// The conversation's job title (Task C16). Null for older payloads that
  /// predate the `job_title` serializer field; the inbox then shows "#<id>".
  final String? jobTitle;
  /// The current user's unread message count for this conversation (Task C16).
  /// Defaults to 0 for any payload predating the field.
  final int unreadCount;
  final List<int> participants;

  /// In-place update used by the inbox when a `chat_message` frame arrives
  /// (Task G2) — no refetch needed for the common case.
  Conversation copyWith({
    Message? lastMessage,
    String? lastMessageAt,
    int? unreadCount,
  }) =>
      Conversation(
        id: id,
        jobId: jobId,
        lastMessage: lastMessage ?? this.lastMessage,
        lastMessageAt: lastMessageAt ?? this.lastMessageAt,
        jobTitle: jobTitle,
        unreadCount: unreadCount ?? this.unreadCount,
        participants: participants,
      );

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: j['id'] as int,
        jobId: j['job'] as int,
        lastMessage: j['last_message'] != null
            ? Message.fromJson(j['last_message'] as Map<String, dynamic>)
            : null,
        lastMessageAt: j['last_message_at'] as String?,
        jobTitle: j['job_title'] as String?,
        unreadCount: j['unread_count'] as int? ?? 0,
        participants: (j['participants'] as List?)
                ?.map((p) => (p as int))
                .toList() ??
            [],
      );
}
