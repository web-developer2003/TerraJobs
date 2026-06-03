class Message {
  Message({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
  });
  final int id;
  final int senderId;
  final String text;
  final String createdAt;

  factory Message.fromJson(Map<String, dynamic> j) => Message(
        id: j['id'] ?? 0,
        senderId: j['sender'] ?? 0,
        text: j['text'] ?? '',
        createdAt: j['created_at'] ?? '',
      );
}

class Conversation {
  Conversation({required this.id, required this.jobId, this.lastMessage});
  final int id;
  final int jobId;
  final Message? lastMessage;

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: j['id'],
        jobId: j['job'],
        lastMessage: j['last_message'] != null
            ? Message.fromJson(j['last_message'])
            : null,
      );
}
