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
    this.participants = const [],
  });
  final int id;
  final int jobId;
  final Message? lastMessage;
  final String? lastMessageAt;
  /// Nullable: populated when the backend adds job_title to the serializer
  /// (Phase B separate workstream). Currently always null.
  final String? jobTitle;
  final List<int> participants;

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: j['id'] as int,
        jobId: j['job'] as int,
        lastMessage: j['last_message'] != null
            ? Message.fromJson(j['last_message'] as Map<String, dynamic>)
            : null,
        lastMessageAt: j['last_message_at'] as String?,
        jobTitle: j['job_title'] as String?,
        participants: (j['participants'] as List?)
                ?.map((p) => (p as int))
                .toList() ??
            [],
      );
}
