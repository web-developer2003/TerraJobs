import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/providers/reviews_provider.dart';

import '../helpers/test_stubs.dart';

/// Scripted ApiClient for `/reviews/`: records the POST body and answers
/// GET with [listResponse] (or throws per [failPost]/[failGet]).
class _ReviewsApi extends ApiClient {
  _ReviewsApi()
      : super(FakeTokenStore()
          ..accessToken = 'tok'
          ..refreshToken = 'r');

  List<Map<String, dynamic>> listResponse = [];
  /// When true, GET returns the real DRF `{count,results}` envelope (the
  /// production shape) instead of a bare list.
  bool paginated = false;
  bool failPost = false;
  bool failGet = false;
  Map<String, dynamic>? lastPostBody;
  Map<String, dynamic>? lastGetQuery;
  String? lastGetPath;

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    lastPostBody = body as Map<String, dynamic>?;
    if (failPost) throw const ServerException('boom', statusCode: 500);
    return {'id': 1, ...?lastPostBody};
  }

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    lastGetPath = path;
    lastGetQuery = query;
    if (failGet) throw const ServerException('boom', statusCode: 500);
    if (paginated) {
      return {
        'count': listResponse.length,
        'next': null,
        'previous': null,
        'results': listResponse,
      };
    }
    return listResponse;
  }
}

void main() {
  group('ReviewsProvider.submitReview', () {
    test('POSTs the exact body the backend contract expects', () async {
      final api = _ReviewsApi();
      final p = ReviewsProvider(api);

      await p.submitReview(
        jobId: 7,
        subjectUserId: 42,
        rating: 5,
        comment: 'Great work',
      );

      expect(api.lastPostBody, {
        'job': 7,
        'subject': 42,
        'rating': 5,
        'comment': 'Great work',
      });
    });

    test('defaults comment to an empty string when omitted', () async {
      final api = _ReviewsApi();
      final p = ReviewsProvider(api);

      await p.submitReview(jobId: 1, subjectUserId: 2, rating: 3);

      expect(api.lastPostBody?['comment'], '');
    });

    test('lets a thrown ApiException propagate to the caller', () async {
      final api = _ReviewsApi()..failPost = true;
      final p = ReviewsProvider(api);

      expect(
        () => p.submitReview(jobId: 1, subjectUserId: 2, rating: 5),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('ReviewsProvider.hasRated', () {
    test('queries by subject and job and returns true for a non-empty list',
        () async {
      final api = _ReviewsApi()
        ..listResponse = [
          {'id': 1, 'rating': 5, 'comment': '', 'created_at': '2026-01-01'},
        ];
      final p = ReviewsProvider(api);

      final rated = await p.hasRated(jobId: 9, subjectUserId: 11);

      expect(rated, isTrue);
      expect(api.lastGetPath, '/reviews/');
      expect(api.lastGetQuery, {'subject': 11, 'job': 9});
    });

    test('returns false for an empty list', () async {
      final api = _ReviewsApi()..listResponse = [];
      final p = ReviewsProvider(api);

      final rated = await p.hasRated(jobId: 9, subjectUserId: 11);

      expect(rated, isFalse);
    });

    test('detects an existing review in the REAL DRF paginated envelope',
        () async {
      // Production `/reviews/` returns {count,results:[...]}, never a bare
      // list — hasRated must unwrap it, else the "already rated" gate never
      // fires and the rate prompt reappears forever.
      final api = _ReviewsApi()
        ..paginated = true
        ..listResponse = [
          {'id': 1, 'rating': 5, 'comment': '', 'created_at': '2026-01-01'},
        ];
      final p = ReviewsProvider(api);

      expect(await p.hasRated(jobId: 9, subjectUserId: 11), isTrue);
    });

    test('returns false for an empty paginated envelope', () async {
      final api = _ReviewsApi()
        ..paginated = true
        ..listResponse = [];
      final p = ReviewsProvider(api);

      expect(await p.hasRated(jobId: 9, subjectUserId: 11), isFalse);
    });

    test('propagates a thrown ApiException to the caller', () async {
      final api = _ReviewsApi()..failGet = true;
      final p = ReviewsProvider(api);

      expect(
        () => p.hasRated(jobId: 1, subjectUserId: 2),
        throwsA(isA<ServerException>()),
      );
    });
  });
}
