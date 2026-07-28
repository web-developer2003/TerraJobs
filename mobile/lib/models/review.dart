/// A single two-sided review left after a completed job (LOCKED contract
/// #3): `GET/POST /api/reviews/` — mirrors `reviews.serializers.ReviewSerializer`
/// field-for-field (`id, job, author, subject, author_name, rating, comment,
/// created_at`).
class Review {
  Review({
    required this.id,
    required this.rating,
    required this.comment,
    required this.createdAt,
    this.authorName,
    this.jobId,
    this.authorId,
    this.subjectId,
  });

  final int id;
  final int rating;
  final String comment;
  final String createdAt;
  final String? authorName;
  final int? jobId;
  final int? authorId;
  final int? subjectId;

  factory Review.fromJson(Map<String, dynamic> j) => Review(
        id: j['id'],
        rating: j['rating'] is int
            ? j['rating'] as int
            : int.tryParse('${j['rating']}') ?? 0,
        comment: j['comment'] ?? '',
        createdAt: j['created_at'] ?? '',
        authorName: j['author_name'],
        jobId: j['job'] is int ? j['job'] as int : null,
        authorId: j['author'] is int ? j['author'] as int : null,
        subjectId: j['subject'] is int ? j['subject'] as int : null,
      );
}
