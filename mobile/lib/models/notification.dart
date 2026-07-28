class AppNotification {
  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.data,
    required this.createdAt,
    this.readAt,
  });

  final int id;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get isRead => readAt != null;
  String get kind => (data['type'] ?? '').toString();
  int? get jobId =>
      data['job_id'] is int ? data['job_id'] as int : int.tryParse('${data['job_id']}');

  AppNotification copyWith({DateTime? readAt}) => AppNotification(
        id: id,
        title: title,
        body: body,
        data: data,
        createdAt: createdAt,
        readAt: readAt ?? this.readAt,
      );

  @override
  String toString() => 'AppNotification(#$id "$title" read=$isRead)';

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'],
        title: (j['title'] ?? '').toString(),
        body: (j['body'] ?? '').toString(),
        data: Map<String, dynamic>.from(j['data'] ?? {}),
        createdAt: DateTime.tryParse(j['created_at'] ?? '') ?? DateTime.now(),
        readAt: j['read_at'] != null && j['read_at'].toString().isNotEmpty
            ? DateTime.tryParse(j['read_at'].toString())
            : null,
      );
}
