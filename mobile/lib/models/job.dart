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
  });
  final int id;
  final int dayIndex;
  final String status; // pending | proof_uploaded | confirmed | released
  final double commissionAmount;
  final bool captured;
  final List<JobPhoto> photos;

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
      );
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
  final Map<String, dynamic>? offeredApplication;

  bool get isPosted => status == 'posted';
  bool get isCompleted => status == 'completed';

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
