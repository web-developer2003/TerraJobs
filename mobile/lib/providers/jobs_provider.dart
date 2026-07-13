import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' hide Category;

import '../core/api_client.dart';
import '../models/job.dart';
import '../models/user.dart';

class JobsProvider extends ChangeNotifier {
  JobsProvider(this.api);
  final ApiClient api;

  List<Job> feed = [];
  List<Job> myJobs = [];
  List<Job> myActiveJobs = [];
  List<Category> categories = [];

  bool _feedLoading = false;
  bool _myJobsLoading = false;
  bool _myActiveJobsLoading = false;
  bool _categoriesLoading = false;
  String? _feedError;
  String? _myJobsError;
  String? _myActiveJobsError;
  String? _categoriesError;

  bool get feedLoading => _feedLoading;
  bool get myJobsLoading => _myJobsLoading;
  bool get myActiveJobsLoading => _myActiveJobsLoading;
  bool get categoriesLoading => _categoriesLoading;
  String? get feedError => _feedError;
  String? get myJobsError => _myJobsError;
  String? get myActiveJobsError => _myActiveJobsError;
  String? get categoriesError => _categoriesError;

  /// Legacy alias for the feed spinner (kept until screens migrate).
  bool get loading => _feedLoading;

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

  Future<void> loadFeed({int? category, String? city}) async {
    _feedLoading = true;
    _feedError = null;
    notifyListeners();
    try {
      final data = await api.get('/jobs/', query: {
        if (category != null) 'category': category,
        if (city != null && city.isNotEmpty) 'city': city,
      });
      feed = _parseList(data);
    } on ApiException catch (e) {
      _feedError = e.message;
    } finally {
      _feedLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMyJobs(String role) async {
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
  Future<void> loadMyJobsActive(String role) async {
    _myActiveJobsLoading = true;
    _myActiveJobsError = null;
    notifyListeners();
    try {
      final data = await api.get('/jobs/', query: {
        'mine': role,
        'status': 'attached,in_progress,proof_uploaded',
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
  }) async {
    final data = await api.post('/jobs/', body: {
      'title': title,
      'description': description,
      'category_id': categoryId,
      'city': city,
      'district': district,
      'address': address,
      'days': days,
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

  // --- Offer / Accept / Decline flow ---------------------------------
  Future<void> offer(int jobId, int workerId) =>
      api.post('/jobs/$jobId/offer/', body: {'worker_id': workerId});

  Future<void> rescindOffer(int jobId, int workerId) =>
      api.post('/jobs/$jobId/rescind-offer/', body: {'worker_id': workerId});

  Future<Job> acceptOffer(int jobId) async =>
      Job.fromJson(await api.post('/jobs/$jobId/accept-offer/'));

  Future<void> declineOffer(int jobId) =>
      api.post('/jobs/$jobId/decline-offer/');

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

  List<Job> _parseList(dynamic data) {
    final results = data is Map ? (data['results'] ?? []) : data;
    return (results as List).map((j) => Job.fromJson(j)).toList();
  }
}
