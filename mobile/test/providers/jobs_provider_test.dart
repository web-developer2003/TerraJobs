// mobile/test/providers/jobs_provider_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:handsman/core/api_client.dart';
import 'package:handsman/providers/jobs_provider.dart';

import '../helpers/test_stubs.dart';

/// Captures the outbound path / query / body so tests can assert exactly what
/// the client sends. POSTs echo back a minimal Job (201); GETs return a
/// one-element list (200) so list loaders populate.
class _CapturingClient extends http.BaseClient {
  String? lastPath;
  Map<String, String> lastQuery = const {};
  Map<String, dynamic>? lastBody;

  static const _job =
      '{"id":1,"title":"Fix sink","description":"","city":"Tashkent",'
      '"district":"","days":2,"status":"posted"}';

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    lastPath = request.url.path;
    lastQuery = request.url.queryParameters;
    if (request is http.Request && request.body.isNotEmpty) {
      lastBody = jsonDecode(request.body) as Map<String, dynamic>;
    }
    if (request.method == 'GET') {
      return http.StreamedResponse(Stream.value(utf8.encode('[$_job]')), 200);
    }
    return http.StreamedResponse(Stream.value(utf8.encode(_job)), 201);
  }
}

void main() {
  late _CapturingClient client;
  late JobsProvider jobs;

  setUp(() {
    client = _CapturingClient();
    jobs = JobsProvider(ApiClient(FakeTokenStore(), client: client));
  });

  test('postJob includes estimated_budget when provided', () async {
    await jobs.postJob(
      title: 'Fix sink',
      description: '',
      categoryId: 1,
      city: 'Tashkent',
      district: '',
      address: '',
      days: 2,
      estimatedBudget: 250000,
    );

    expect(client.lastPath, endsWith('/jobs/'));
    expect(client.lastBody!.containsKey('estimated_budget'), isTrue);
    expect(client.lastBody!['estimated_budget'], 250000);
  });

  test('postJob omits estimated_budget when null', () async {
    await jobs.postJob(
      title: 'Fix sink',
      description: '',
      categoryId: 1,
      city: 'Tashkent',
      district: '',
      address: '',
      days: 2,
    );

    expect(client.lastBody!.containsKey('estimated_budget'), isFalse);
  });

  // ── GM-A2 #4: offered_to_me ────────────────────────────────────────────
  test('loadOffers hits ?offered_to_me=1 and populates list + count',
      () async {
    await jobs.loadOffers();

    expect(client.lastPath, endsWith('/jobs/'));
    expect(client.lastQuery['offered_to_me'], '1');
    expect(jobs.offers, hasLength(1));
    expect(jobs.offersCount, 1);
    expect(jobs.offersError, isNull);
  });

  // ── GM-A2 #8: feed filters ─────────────────────────────────────────────
  test('loadFeed forwards min_price/max_price/days/search/ordering', () async {
    await jobs.loadFeed(
      category: 2,
      minPrice: 100000,
      maxPrice: 500000,
      days: 3,
      search: 'sink',
      ordering: '-estimated_budget',
    );

    expect(client.lastQuery['category'], '2');
    expect(client.lastQuery['min_price'], '100000');
    expect(client.lastQuery['max_price'], '500000');
    expect(client.lastQuery['days'], '3');
    expect(client.lastQuery['search'], 'sink');
    expect(client.lastQuery['ordering'], '-estimated_budget');
  });

  test('loadFeed with no filters sends only the default query', () async {
    await jobs.loadFeed();

    expect(client.lastQuery.containsKey('min_price'), isFalse);
    expect(client.lastQuery.containsKey('search'), isFalse);
    expect(client.lastQuery.containsKey('ordering'), isFalse);
  });

  // ── GM-A2 #3: active status csv ────────────────────────────────────────
  test('loadMyJobsActive forwards the given status csv', () async {
    await jobs.loadMyJobsActive('worker', status: 'in_progress');

    expect(client.lastQuery['mine'], 'worker');
    expect(client.lastQuery['status'], 'in_progress');
  });

  test('loadMyJobsActive defaults to the active-status csv', () async {
    await jobs.loadMyJobsActive('hirer');

    expect(client.lastQuery['mine'], 'hirer');
    expect(client.lastQuery['status'], 'attached,in_progress,proof_uploaded');
  });
}
