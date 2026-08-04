import 'user.dart';

/// A single proof photo attached to a [JobDay], as submitted by the worker.
///
/// [image] is the ABSOLUTE URL returned by the backend
/// (`GET /api/jobs/<id>/` → `work_days[].photos[]`) — use it verbatim, no
/// base-URL prefixing needed.
class JobPhoto {
  JobPhoto({
    required this.id,
    required this.image,
    this.caption,
    this.takenAt,
  });
  final int id;
  final String image;
  final String? caption;
  final String? takenAt;

  factory JobPhoto.fromJson(Map<String, dynamic> j) => JobPhoto(
        id: j['id'],
        image: j['image'] ?? '',
        caption: j['caption'],
        takenAt: j['taken_at'],
      );
}

class JobDay {
  JobDay({
    required this.id,
    required this.dayIndex,
    required this.status,
    required this.commissionAmount,
    required this.captured,
    this.photos = const [],
    this.assignmentId,
  });
  final int id;
  final int dayIndex;
  final String status; // pending | proof_uploaded | confirmed | released
  final double commissionAmount;
  final bool captured;
  final List<JobPhoto> photos;

  /// Which [JobAssignment] (hired worker) this day belongs to. A multi-worker
  /// job has one day track PER assignment, so `work_days` interleaves several
  /// workers' days and only this id tells them apart. Null when the backend
  /// does not (yet) expose it — the UI then falls back to one flat track.
  final int? assignmentId;

  bool get isConfirmed => status == 'confirmed';
  bool get awaitingConfirm => status == 'proof_uploaded';

  factory JobDay.fromJson(Map<String, dynamic> j) => JobDay(
        id: j['id'],
        dayIndex: j['day_index'],
        status: j['status'] ?? 'pending',
        commissionAmount: double.tryParse('${j['commission_amount']}') ?? 0,
        captured: j['captured'] ?? false,
        photos: (j['photos'] as List?)
                ?.map((p) => JobPhoto.fromJson(p))
                .toList() ??
            const [],
        assignmentId: _asInt(j['assignment']),
      );
}

/// The handful of worker fields a job's crew list carries
/// (`assignments[].worker`, backend `AssignmentWorkerSerializer`).
///
/// Deliberately narrower than [WorkerProfile]: a job may now carry N workers
/// and the crew list only has to name them, show their avatar and rating.
class AssignmentWorker {
  const AssignmentWorker({
    required this.id,
    this.userId,
    this.name = '',
    this.avatar,
    this.ratingAvg = 0,
  });

  final int id;
  final int? userId;
  final String name;
  final String? avatar;
  final double ratingAvg;

  factory AssignmentWorker.fromJson(Map<String, dynamic> j) => AssignmentWorker(
        id: _asInt(j['id']) ?? 0,
        userId: _asInt(j['user_id']),
        // `full_name` is the WorkerProfileSerializer spelling — accepted so a
        // legacy `worker` payload can be adapted without a second parser.
        name: (j['name'] ?? j['full_name'] ?? j['phone'] ?? '').toString(),
        avatar: j['avatar'] as String?,
        ratingAvg: double.tryParse('${j['rating_avg']}') ?? 0,
      );
}

/// One hired worker on a job, with their own day-track progress
/// (`assignments[]` on the job detail — the authoritative crew list).
class JobAssignment {
  const JobAssignment({
    required this.id,
    this.worker,
    this.status = 'attached',
    this.daysTotal = 0,
    this.daysConfirmed = 0,
  });

  final int id;
  final AssignmentWorker? worker;

  /// attached | in_progress | proof_uploaded | completed (cancelled ones are
  /// dropped by the backend before serialization).
  final String status;
  final int daysTotal;
  final int daysConfirmed;

  String get workerName => worker?.name ?? '';

  factory JobAssignment.fromJson(Map<String, dynamic> j) => JobAssignment(
        id: _asInt(j['id']) ?? 0,
        worker: j['worker'] is Map
            ? AssignmentWorker.fromJson(
                Map<String, dynamic>.from(j['worker'] as Map))
            : null,
        status: (j['status'] ?? 'attached').toString(),
        daysTotal: _asInt(j['days_total']) ?? 0,
        daysConfirmed: _asInt(j['days_confirmed']) ?? 0,
      );
}

/// An offer the hirer currently has out to an applicant (`open_offers[]`).
/// A multi-worker job may have SEVERAL open at once. Hirer-only: the backend
/// serves an empty list to everybody else.
class JobOffer {
  const JobOffer({
    required this.id,
    required this.workerId,
    this.workerUserId,
    this.workerName = '',
  });

  final int id;
  final int workerId;
  final int? workerUserId;
  final String workerName;

  factory JobOffer.fromJson(Map<String, dynamic> j) => JobOffer(
        id: _asInt(j['id']) ?? 0,
        workerId: _asInt(j['worker_id']) ?? 0,
        workerUserId: _asInt(j['worker_user_id']),
        workerName: (j['worker_name'] ?? '').toString(),
      );

  /// Adapts the legacy single `offered_application` map so an older backend
  /// (one offer, no `open_offers`) still renders through the same widgets.
  static JobOffer? fromLegacy(Map<String, dynamic>? m) {
    if (m == null) return null;
    final workerId = _asInt(m['worker_id']);
    if (workerId == null) return null;
    return JobOffer(
      id: _asInt(m['id']) ?? 0,
      workerId: workerId,
      workerUserId: _asInt(m['worker_user_id']),
      workerName: (m['worker_name'] ?? '').toString(),
    );
  }
}

/// Tolerant int parse: accepts int, num and numeric String, null otherwise.
int? _asInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('$v');
}

class Job {
  Job({
    required this.id,
    required this.title,
    required this.description,
    required this.city,
    required this.district,
    required this.days,
    required this.status,
    this.category,
    this.hirer,
    this.worker,
    this.address = '',
    this.estimatedBudget,
    this.dailyRate,
    this.commissionTotal,
    this.applicationsCount = 0,
    this.workDays = const [],
    this.myApplicationStatus,
    this.offeredApplication,
    this.workersNeeded = 1,
    this.assignments = const [],
    this.openOffers = const [],
  });

  final int id;
  final String title;
  final String description;
  final String city;
  final String district;
  final int days;
  final String status;
  final Category? category;
  final HirerProfile? hirer;
  final WorkerProfile? worker;
  final String address;
  /// Hirer's optional estimated budget for the whole job (UZS). null if unset.
  final double? estimatedBudget;
  final double? dailyRate;
  final double? commissionTotal;
  final int applicationsCount;
  final List<JobDay> workDays;
  /// For workers: the status of their own application on this job. null if not applied.
  final String? myApplicationStatus;
  /// For hirers: details of the currently-OFFERED application if any.
  ///
  /// LEGACY (single-worker) mirror of the FIRST open offer — kept for
  /// back-compat with an older backend. [openOffers] is authoritative.
  final Map<String, dynamic>? offeredApplication;

  /// How many workers this job needs (hirer-set headcount, default 1).
  final int workersNeeded;

  /// Every worker currently hired on this job — the authoritative crew list
  /// (the legacy single [worker] is only the first of these).
  final List<JobAssignment> assignments;

  /// Hirer-only: every application that currently has an open offer.
  final List<JobOffer> openOffers;

  bool get isPosted => status == 'posted';
  bool get isCompleted => status == 'completed';

  /// Statuses a job never comes back from: nothing can be hired, offered or
  /// re-sized on one of these.
  static const terminalStatuses = {'completed', 'cancelled', 'expired'};

  /// Whether the job is in one of the [terminalStatuses].
  ///
  /// Guards every hiring affordance: a job cancelled while it was still
  /// POSTED keeps `assignments` empty, so [slotsRemaining] stays > 0 forever
  /// and would otherwise keep offering live Offer buttons the backend 400s.
  bool get isTerminal => terminalStatuses.contains(status);

  /// How many of the [workersNeeded] slots are already filled.
  int get filledCount => assignments.isNotEmpty
      ? assignments.length
      // Older backend without `assignments`: the single legacy worker counts.
      : (worker != null ? 1 : 0);

  /// Slots still open for hiring (never negative).
  int get slotsRemaining =>
      (workersNeeded - filledCount).clamp(0, workersNeeded);

  /// Whether this job needs more than one worker (drives the crew UI).
  bool get isCrewJob => workersNeeded > 1;

  /// Whether the hirer can still act on applicants (list them, offer them the
  /// job). True for a job that is still POSTED, and for a crew job that moved
  /// on (attached/in_progress) while some slot is still open — but NEVER for
  /// a terminal one.
  bool get isOpenForHiring => !isTerminal && (isPosted || slotsRemaining > 0);

  /// Whether the hirer may still change the headcount. Includes ATTACHED (=
  /// every slot filled) on purpose: raising the number there is exactly how a
  /// full job is REOPENED for more workers.
  bool get canEditHeadcount =>
      !isTerminal && (isPosted || status == 'attached');

  /// Every open offer, falling back to the legacy single
  /// `offered_application` when the backend predates `open_offers`.
  List<JobOffer> get effectiveOpenOffers {
    if (openOffers.isNotEmpty) return openOffers;
    final legacy = JobOffer.fromLegacy(offeredApplication);
    return legacy == null ? const [] : [legacy];
  }

  @override
  String toString() => 'Job(#$id "$title" $status, $days d, $city)';

  factory Job.fromJson(Map<String, dynamic> j) => Job(
        id: j['id'],
        title: j['title'] ?? '',
        description: j['description'] ?? '',
        city: j['city'] ?? '',
        district: j['district'] ?? '',
        days: j['days'] ?? 1,
        status: j['status'] ?? 'posted',
        category:
            j['category'] != null ? Category.fromJson(j['category']) : null,
        hirer: j['hirer'] != null ? HirerProfile.fromJson(j['hirer']) : null,
        worker: j['worker'] != null ? WorkerProfile.fromJson(j['worker']) : null,
        address: j['address'] ?? '',
        estimatedBudget: j['estimated_budget'] != null
            ? double.tryParse('${j['estimated_budget']}')
            : null,
        dailyRate: j['daily_rate_locked'] != null
            ? double.tryParse('${j['daily_rate_locked']}')
            : null,
        commissionTotal: j['commission_total'] != null
            ? double.tryParse('${j['commission_total']}')
            : null,
        applicationsCount: j['applications_count'] ?? 0,
        workDays: ((j['work_days'] ?? []) as List)
            .map((d) => JobDay.fromJson(d))
            .toList(),
        myApplicationStatus:
            j['my_application'] is Map ? j['my_application']['status'] : null,
        offeredApplication: j['offered_application'] is Map
            ? Map<String, dynamic>.from(j['offered_application'])
            : null,
        // Multi-worker (GJ4). All three are parsed defensively so an OLDER
        // backend (no such keys) yields 1 / [] / [] instead of crashing.
        workersNeeded: _asInt(j['workers_needed']) ?? 1,
        assignments: ((j['assignments'] ?? const []) as List)
            .whereType<Map>()
            .map((a) => JobAssignment.fromJson(Map<String, dynamic>.from(a)))
            .toList(),
        openOffers: ((j['open_offers'] ?? const []) as List)
            .whereType<Map>()
            .map((o) => JobOffer.fromJson(Map<String, dynamic>.from(o)))
            .toList(),
      );
}

class JobApplication {
  JobApplication({
    required this.id,
    required this.status,
    required this.message,
    this.worker,
  });
  final int id;
  final String status;
  final String message;
  final WorkerProfile? worker;

  factory JobApplication.fromJson(Map<String, dynamic> j) => JobApplication(
        id: j['id'],
        status: j['status'] ?? 'applied',
        message: j['message'] ?? '',
        worker:
            j['worker'] != null ? WorkerProfile.fromJson(j['worker']) : null,
      );
}
