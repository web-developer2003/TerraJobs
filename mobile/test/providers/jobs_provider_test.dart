// mobile/test/providers/jobs_provider_test.dart
import 'dart:convert';

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/core/realtime.dart';
import 'package:terrajobs/providers/jobs_provider.dart';

import '../helpers/test_stubs.dart';

/// Captures the outbound path / query / body so tests can assert exactly what
/// the client sends. POSTs echo back a minimal Job (201); GETs return a
/// one-element list (200) so list loaders populate.
class _CapturingClient extends http.BaseClient {
  String? lastPath;
  Map<String, String> lastQuery = const {};
  Map<String, dynamic>? lastBody;
  /// Every GET the provider issued, as `path?query` — lets the realtime
  /// tests count fetches instead of only seeing the last one.
  final List<Uri> gets = [];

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
      gets.add(request.url);
      return http.StreamedResponse(Stream.value(utf8.encode('[$_job]')), 200);
    }
    return http.StreamedResponse(Stream.value(utf8.encode(_job)), 201);
  }
}

/// Always answers 400 with a DRF `{"detail": ...}` body — the shape the
/// backend uses for a rejected JobError (e.g. headcount change too late).
class _RejectingClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(
        Stream.value(utf8.encode(
            '{"detail":"Cannot change headcount on a started job."}')),
        400,
      );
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

  // ── GJ4: multi-worker ──────────────────────────────────────────────────
  test('postJob sends workers_needed (default 1)', () async {
    await jobs.postJob(
      title: 'Fix sink',
      description: '',
      categoryId: 1,
      city: 'Tashkent',
      district: '',
      address: '',
      days: 2,
    );
    expect(client.lastBody!['workers_needed'], 1);
  });

  test('postJob sends the requested headcount', () async {
    await jobs.postJob(
      title: 'Paint the fence',
      description: '',
      categoryId: 1,
      city: 'Tashkent',
      district: '',
      address: '',
      days: 2,
      workersNeeded: 4,
    );
    expect(client.lastBody!['workers_needed'], 4);
  });

  test('setWorkersNeeded posts to /jobs/<id>/workers-needed/', () async {
    await jobs.setWorkersNeeded(7, 3);
    expect(client.lastPath, endsWith('/jobs/7/workers-needed/'));
    expect(client.lastBody, {'workers_needed': 3});
  });

  test('setWorkersNeeded surfaces a 400 as an ApiException with its detail',
      () async {
    final failing = _RejectingClient();
    final provider =
        JobsProvider(ApiClient(FakeTokenStore(), client: failing));
    await expectLater(
      provider.setWorkersNeeded(7, 2),
      throwsA(isA<ApiException>().having((e) => e.message, 'message',
          'Cannot change headcount on a started job.')),
    );
  });

  test('offer can be called repeatedly for different applicants', () async {
    await jobs.offer(7, 11);
    expect(client.lastPath, endsWith('/jobs/7/offer/'));
    expect(client.lastBody, {'worker_id': 11});

    await jobs.offer(7, 12);
    expect(client.lastPath, endsWith('/jobs/7/offer/'));
    expect(client.lastBody, {'worker_id': 12});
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

  // ── Offer accept/decline must not drop the active-tab status chip ───────
  //
  // _refreshWorkerOfferLists() used to call loadMyJobsActive('worker') with no
  // status: it re-fetched ALL active statuses (wrong rows on screen) and — far
  // worse — loadMyJobsActive stores whatever it was called with, so the
  // remembered `status` was clobbered and every LATER realtime refresh dropped
  // the user's chip too.
  group('accept/decline offer refresh', () {
    test('acceptOffer re-issues the remembered active status', () async {
      await jobs.loadMyJobsActive('worker', status: 'in_progress');
      client.gets.clear();

      await jobs.acceptOffer(1);

      final active =
          client.gets.where((u) => u.queryParameters.containsKey('mine'));
      expect(active, hasLength(1));
      expect(active.single.queryParameters['status'], 'in_progress',
          reason: "the user's status chip survives accepting an offer");
      expect(
        client.gets.any((u) => u.queryParameters['offered_to_me'] == '1'),
        isTrue,
        reason: 'the offers list is refreshed too',
      );
    });

    test('declineOffer re-issues the remembered active status', () async {
      await jobs.loadMyJobsActive('worker', status: 'attached');
      client.gets.clear();

      await jobs.declineOffer(1);

      final active =
          client.gets.where((u) => u.queryParameters.containsKey('mine'));
      expect(active, hasLength(1));
      expect(active.single.queryParameters['status'], 'attached');
    });

    test('a realtime refresh AFTER a decline still carries the status',
        () async {
      final events = StreamController<RealtimeEvent>.broadcast();
      addTearDown(events.close);
      await jobs.loadMyJobsActive('worker', status: 'proof_uploaded');
      await jobs.declineOffer(1);
      client.gets.clear();

      jobs.bindRealtime(events.stream,
          debounce: const Duration(milliseconds: 10));
      events.add(RealtimeEvent.fromJson(
          {'type': 'notification', 'event': 'day_confirmed', 'job_id': 1}));
      await Future<void>.delayed(const Duration(milliseconds: 80));

      final active =
          client.gets.where((u) => u.queryParameters.containsKey('mine'));
      expect(active, isNotEmpty);
      expect(active.first.queryParameters['status'], 'proof_uploaded',
          reason: 'the decline must not have clobbered the remembered status');
    });
  });

  // ── G2: realtime auto-refresh ──────────────────────────────────────────
  group('bindRealtime (Task G2)', () {
    RealtimeEvent note(String event) =>
        RealtimeEvent.fromJson({'type': 'notification', 'event': event, 'job_id': 1});

    test('a job notification re-fetches the loaded lists with their filters',
        () async {
      final events = StreamController<RealtimeEvent>.broadcast();
      addTearDown(events.close);
      // Only feed + offers have been loaded — myJobs/active must stay quiet.
      await jobs.loadFeed(search: 'sink');
      await jobs.loadOffers();
      client.gets.clear();

      jobs.bindRealtime(events.stream,
          debounce: const Duration(milliseconds: 10));
      expect(jobs.isRealtimeBound, isTrue);
      events.add(note('offer_accepted'));
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(client.gets.length, 2, reason: 'feed + offers, nothing else');
      final feedCall =
          client.gets.firstWhere((u) => u.queryParameters.containsKey('search'));
      expect(feedCall.queryParameters['search'], 'sink',
          reason: 'the live refresh keeps the filters the user set');
      expect(
        client.gets.any((u) => u.queryParameters['offered_to_me'] == '1'),
        isTrue,
      );
      expect(jobs.offers, hasLength(1));
    });

    test('a burst of events collapses into a single round of fetches',
        () async {
      final events = StreamController<RealtimeEvent>.broadcast();
      addTearDown(events.close);
      await jobs.loadMyJobs('hirer');
      client.gets.clear();

      jobs.bindRealtime(events.stream,
          debounce: const Duration(milliseconds: 30));
      for (final e in ['offer', 'attached', 'day_confirmed', 'job_completed']) {
        events.add(note(e));
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(client.gets.length, 1, reason: 'debounced, not one fetch per event');
      expect(client.gets.single.queryParameters['mine'], 'hirer');
    });

    test('chat frames never trigger a job refresh', () async {
      final events = StreamController<RealtimeEvent>.broadcast();
      addTearDown(events.close);
      await jobs.loadMyJobsActive('worker');
      client.gets.clear();

      jobs.bindRealtime(events.stream,
          debounce: const Duration(milliseconds: 10));
      events.add(RealtimeEvent.fromJson(
          {'type': 'chat_message', 'conversation_id': 1, 'message_id': 2}));
      events.add(note('chat'));
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(client.gets, isEmpty);
    });
  });
}
