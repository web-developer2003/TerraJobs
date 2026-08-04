import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' hide Category;

import '../core/api_client.dart';
import '../core/realtime.dart';
import '../models/job.dart';
import '../models/user.dart';

class JobsProvider extends ChangeNotifier {
  JobsProvider(this.api);
  final ApiClient api;

  List<Job> feed = [];
  List<Job> myJobs = [];
  List<Job> myActiveJobs = [];
  List<Job> offers = [];
  List<Category> categories = [];

  /// Default active-tab status filter (worker + hirer "Active" tabs).
  static const String activeStatuses = 'attached,in_progress,proof_uploaded';

  bool _feedLoading = false;
  bool _myJobsLoading = false;
  bool _myActiveJobsLoading = false;
  bool _offersLoading = false;
  bool _categoriesLoading = false;
  String? _feedError;
  String? _myJobsError;
  String? _myActiveJobsError;
  String? _offersError;
  String? _categoriesError;

  bool get feedLoading => _feedLoading;
  bool get myJobsLoading => _myJobsLoading;
  bool get myActiveJobsLoading => _myActiveJobsLoading;
  bool get offersLoading => _offersLoading;
  bool get categoriesLoading => _categoriesLoading;
  String? get feedError => _feedError;
  String? get myJobsError => _myJobsError;
  String? get myActiveJobsError => _myActiveJobsError;
  String? get offersError => _offersError;
  String? get categoriesError => _categoriesError;

  /// Pending-offer count that drives the Offers-tab badge (Task GM-A2 #2).
  int get offersCount => offers.length;

  /// Legacy alias for the feed spinner (kept until screens migrate).
  bool get loading => _feedLoading;

  // ── Realtime auto-refresh (Task G2) ─────────────────────────────────────
  //
  // Every list remembers the query it was last loaded with, so a live event
  // can re-issue EXACTLY that query (same filters, same status chip) without
  // the screens having to subscribe themselves. One subscription for the
  // whole app replaces the per-tab listeners that used to fire 4 parallel
  // fetches per event on the IndexedStack.
  StreamSubscription<RealtimeEvent>? _rtSub;
  Timer? _rtDebounce;
  Map<String, dynamic>? _lastFeedQuery;
  String? _lastMyJobsRole;
  String? _lastActiveRole;
  String? _lastActiveStatus;
  bool _offersLoaded = false;

  /// Whether a realtime subscription is live (test seam).
  bool get isRealtimeBound => _rtSub != null;

  /// Auto-refresh the loaded job lists when a relevant live event arrives
  /// (offer received/accepted/declined/rescinded, day submitted/confirmed,
  /// job completed, new rating, ...). Bursts are coalesced by [debounce] so
  /// a flurry of events costs one round of fetches, and only lists that have
  /// actually been loaded are re-fetched.
  void bindRealtime(
    Stream<RealtimeEvent> events, {
    Duration debounce = const Duration(milliseconds: 400),
  }) {
    _rtSub?.cancel();
    _rtSub = events.listen((e) {
      if (!e.affectsJobLists) return;
      _rtDebounce?.cancel();
      _rtDebounce = Timer(debounce, refreshLoadedLists);
    });
  }

  /// Re-run the last query of every list that has been loaded at least once.
  Future<void> refreshLoadedLists() async {
    await Future.wait<void>([
      if (_lastFeedQuery != null) _reloadFeed(),
      if (_lastMyJobsRole != null) loadMyJobs(_lastMyJobsRole!),
      if (_lastActiveRole != null)
        loadMyJobsActive(_lastActiveRole!, status: _lastActiveStatus),
      if (_offersLoaded) loadOffers(),
    ]);
  }

  Future<void> _reloadFeed() async {
    _feedLoading = true;
    _feedError = null;
    notifyListeners();
    try {
      feed = _parseList(await api.get('/jobs/', query: _lastFeedQuery));
    } on ApiException catch (e) {
      _feedError = e.message;
    } finally {
      _feedLoading = false;
      notifyListeners();
    }
  }

  /// PostJob (Task 8) made category REQUIRED, so a swallowed fetch failure
  /// used to leave the picker empty and submission permanently blocked.
  /// Mirrors the feed/myJobs loading+error pattern so callers (PostJobScreen)
  /// can show a retry affordance instead of a silent dead end.
  Future<void> loadCategories() async {
    _categoriesLoading = true;
    _categoriesError = null;
    notifyListeners();
    try {
      final data = await api.get('/categories/');
      categories = (data as List).map((c) => Category.fromJson(c)).toList();
    } on ApiException catch (e) {
      _categoriesError = e.message;
    } finally {
      _categoriesLoading = false;
      notifyListeners();
    }
  }

  /// Find Work feed with the optional discovery filters (Task GM-A2 #8).
  /// All params are optional and AND-combined server-side (contract #2);
  /// omitting everything yields today's unfiltered POSTED feed.
  Future<void> loadFeed({
    int? category,
    String? city,
    int? minPrice,
    int? maxPrice,
    int? days,
    String? search,
    String? ordering,
  }) {
    // Remembered so a realtime refresh re-issues the same filtered query.
    _lastFeedQuery = {
      if (category != null) 'category': category,
      if (city != null && city.isNotEmpty) 'city': city,
      if (minPrice != null) 'min_price': minPrice,
      if (maxPrice != null) 'max_price': maxPrice,
      if (days != null) 'days': days,
      if (search != null && search.isNotEmpty) 'search': search,
      if (ordering != null && ordering.isNotEmpty) 'ordering': ordering,
    };
    return _reloadFeed();
  }

  /// Offers made to the current worker (contract #4): jobs where they hold a
  /// `JobApplication` with status `OFFERED`. Populates [offers] + [offersCount]
  /// (the Offers-tab badge). Worker-only; the backend ignores it for hirers.
  Future<void> loadOffers() async {
    _offersLoaded = true;
    _offersLoading = true;
    _offersError = null;
    notifyListeners();
    try {
      final data = await api.get('/jobs/', query: {'offered_to_me': 1});
      offers = _parseList(data);
    } on ApiException catch (e) {
      _offersError = e.message;
    } finally {
      _offersLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMyJobs(String role) async {
    _lastMyJobsRole = role;
    _myJobsLoading = true;
    _myJobsError = null;
    notifyListeners();
    try {
      final data = await api.get('/jobs/', query: {'mine': role});
      myJobs = _parseList(data);
    } on ApiException catch (e) {
      _myJobsError = e.message;
    } finally {
      _myJobsLoading = false;
      notifyListeners();
    }
  }

  /// Active jobs (attached / in_progress / proof_uploaded) for both hirer and
  /// worker active tabs. Writes ONLY [myActiveJobs] — never touches [myJobs].
  ///
  /// [status] is an optional csv honored by the backend (contract #3) so the
  /// active-tab filter chips can narrow to a single status. Null/empty falls
  /// back to [activeStatuses] (today's "All active" behavior).
  Future<void> loadMyJobsActive(String role, {String? status}) async {
    _lastActiveRole = role;
    _lastActiveStatus = status;
    _myActiveJobsLoading = true;
    _myActiveJobsError = null;
    notifyListeners();
    try {
      final data = await api.get('/jobs/', query: {
        'mine': role,
        'status': (status == null || status.isEmpty) ? activeStatuses : status,
      });
      myActiveJobs = _parseList(data);
    } on ApiException catch (e) {
      _myActiveJobsError = e.message;
    } finally {
      _myActiveJobsLoading = false;
      notifyListeners();
    }
  }

  Future<Job> loadJob(int id) async {
    final data = await api.get('/jobs/$id/');
    return Job.fromJson(data);
  }

  Future<Job> postJob({
    required String title,
    required String description,
    required int categoryId,
    required String city,
    required String district,
    required String address,
    required int days,
    double? estimatedBudget,
    int workersNeeded = 1,
  }) async {
    final data = await api.post('/jobs/', body: {
      'title': title,
      'description': description,
      'category_id': categoryId,
      'city': city,
      'district': district,
      'address': address,
      'days': days,
      'workers_needed': workersNeeded,
      // Omit entirely when null so an empty budget stays null server-side.
      if (estimatedBudget != null) 'estimated_budget': estimatedBudget,
    });
    return Job.fromJson(data);
  }

  Future<void> apply(int jobId, {String message = ''}) =>
      api.post('/jobs/$jobId/apply/', body: {'message': message});

  Future<List<JobApplication>> applications(int jobId) async {
    final data = await api.get('/jobs/$jobId/applications/');
    return (data as List).map((a) => JobApplication.fromJson(a)).toList();
  }

  Future<Job> attach(int jobId, int workerId) async {
    final data =
        await api.post('/jobs/$jobId/attach/', body: {'worker_id': workerId});
    return Job.fromJson(data);
  }

  /// Hirer changes how many workers the job needs, while it is still open
  /// (backend rejects it later with a 400 → [ApiRequestException], whose
  /// message the caller surfaces in a banner).
  Future<Job> setWorkersNeeded(int jobId, int workersNeeded) async {
    final data = await api.post('/jobs/$jobId/workers-needed/',
        body: {'workers_needed': workersNeeded});
    return Job.fromJson(data);
  }

  // --- Offer / Accept / Decline flow ---------------------------------
  //
  // Multi-worker (GJ4): this may be called REPEATEDLY for different
  // applicants — a job with N open slots can have N (or more) offers out at
  // once. Callers reload the job detail after each call, which refreshes
  // `open_offers` and the applicants list.
  Future<void> offer(int jobId, int workerId) =>
      api.post('/jobs/$jobId/offer/', body: {'worker_id': workerId});

  Future<void> rescindOffer(int jobId, int workerId) =>
      api.post('/jobs/$jobId/rescind-offer/', body: {'worker_id': workerId});

  /// Accepting/declining an offer changes what belongs in the worker's Offers
  /// and Active tabs, so both lists (and the Offers badge) are refreshed here —
  /// callers don't need to re-fetch. Failures in the refresh never mask the
  /// mutation result.
  Future<Job> acceptOffer(int jobId) async {
    final job = Job.fromJson(await api.post('/jobs/$jobId/accept-offer/'));
    await _refreshWorkerOfferLists();
    return job;
  }

  Future<void> declineOffer(int jobId) async {
    await api.post('/jobs/$jobId/decline-offer/');
    await _refreshWorkerOfferLists();
  }

  Future<void> _refreshWorkerOfferLists() async {
    // Re-issue the REMEMBERED status, exactly like every other refresh path
    // (refreshLoadedLists). Passing nothing here didn't just show the wrong
    // rows once — loadMyJobsActive also stores the status it was called with,
    // so a bare call clobbered `_lastActiveStatus` and every later realtime
    // refresh silently dropped the user's chip too.
    await Future.wait([
      loadOffers(),
      loadMyJobsActive('worker', status: _lastActiveStatus),
    ]);
  }

  // --- Worker history (used by hirers reviewing applicants) ---------
  Future<Map<String, dynamic>> loadWorkerHistory(int workerId) async {
    final data = await api.get('/workers/$workerId/');
    return data as Map<String, dynamic>;
  }

  Future<Job> start(int jobId) async =>
      Job.fromJson(await api.post('/jobs/$jobId/start/'));

  Future<Job> cancel(int jobId, {String reason = ''}) async =>
      Job.fromJson(await api.post('/jobs/$jobId/cancel/', body: {'reason': reason}));

  Future<void> uploadProof(int dayId, List<XFile> photos) =>
      api.uploadFiles('/job-days/$dayId/upload-proof/', photos);

  /// Mark a day done without a photo (proof is optional).
  Future<void> markDayDone(int dayId) =>
      api.post('/job-days/$dayId/mark-done/');

  Future<void> confirmDay(int dayId) =>
      api.post('/job-days/$dayId/confirm/');

  @override
  void dispose() {
    _rtDebounce?.cancel();
    _rtSub?.cancel();
    super.dispose();
  }

  List<Job> _parseList(dynamic data) {
    final results = data is Map ? (data['results'] ?? []) : data;
    return (results as List).map((j) => Job.fromJson(j)).toList();
  }
}
