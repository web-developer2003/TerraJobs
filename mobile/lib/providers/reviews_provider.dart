import 'package:flutter/foundation.dart';

import '../core/api_client.dart';

/// Two-sided review create/lookup (LOCKED contract #3 — Phase F). Errors are
/// left as thrown [ApiException]s for the caller to catch and localize
/// (mirrors JobsProvider's action methods, e.g. `apply`/`offer`).
class ReviewsProvider extends ChangeNotifier {
  ReviewsProvider(this.api);
  final ApiClient api;

  /// `POST /reviews/`. Server-side (do not duplicate here): rejects unless
  /// the job is COMPLETED, the caller is one of the two job parties, and
  /// `subjectUserId` is the OTHER party. A repeat submission for the same
  /// (job, author, subject) triple fails — surfaced to the caller as a
  /// thrown [ApiException] to translate into a friendly message.
  Future<void> submitReview({
    required int jobId,
    required int subjectUserId,
    required int rating,
    String comment = '',
  }) async {
    await api.post('/reviews/', body: {
      'job': jobId,
      'subject': subjectUserId,
      'rating': rating,
      'comment': comment,
    });
  }

  /// Whether a review already exists for this (job, subject) pair. The
  /// query is scoped tightly enough — only the OTHER job party can author a
  /// review of `subjectUserId` for `jobId` (server enforces one review per
  /// job/author/subject triple) — that a non-empty result means "the
  /// current user already rated"; no separate author check is needed.
  Future<bool> hasRated({
    required int jobId,
    required int subjectUserId,
  }) async {
    final data = await api
        .get('/reviews/', query: {'subject': subjectUserId, 'job': jobId});
    // `/reviews/` is DRF-paginated ({count,next,previous,results}) like every
    // other list endpoint — unwrap `results` (a bare-list fallback keeps older
    // stubs working). Reading `data` as a bare List here always saw the Map and
    // returned false, so the "already rated" gate never fired in production.
    final results = data is Map
        ? (data['results'] as List? ?? const [])
        : (data is List ? data : const []);
    return results.isNotEmpty;
  }
}
