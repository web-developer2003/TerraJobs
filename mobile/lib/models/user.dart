class Category {
  Category({required this.id, required this.name, this.nameUz = '', this.icon = ''});
  final int id;
  final String name;
  final String nameUz;
  final String icon;

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'],
        name: j['name'] ?? '',
        nameUz: j['name_uz'] ?? '',
        icon: j['icon'] ?? '',
      );
}

class WorkerProfile {
  WorkerProfile({
    required this.id,
    required this.phone,
    required this.fullName,
    required this.dailyRate,
    required this.ratingAvg,
    required this.ratingCount,
    required this.jobsCompleted,
    required this.isMyidVerified,
    required this.isBlocked,
    this.userId,
    this.bio = '',
    this.city = '',
    this.categories = const [],
  });

  final int id;
  final int? userId;
  final String phone;
  final String fullName;
  final double dailyRate;
  final double ratingAvg;
  final int ratingCount;
  final int jobsCompleted;
  final bool isMyidVerified;
  final bool isBlocked;
  final String bio;
  final String city;
  final List<Category> categories;

  factory WorkerProfile.fromJson(Map<String, dynamic> j) => WorkerProfile(
        id: j['id'],
        userId: j['user_id'] is int ? j['user_id'] as int : null,
        phone: j['phone'] ?? '',
        fullName: j['full_name'] ?? '',
        dailyRate: double.tryParse('${j['daily_rate']}') ?? 0,
        ratingAvg: double.tryParse('${j['rating_avg']}') ?? 0,
        ratingCount: j['rating_count'] ?? 0,
        jobsCompleted: j['jobs_completed'] ?? 0,
        isMyidVerified: j['is_myid_verified'] ?? false,
        isBlocked: j['is_blocked'] ?? false,
        bio: j['bio'] ?? '',
        city: j['city'] ?? '',
        categories: ((j['categories'] ?? []) as List)
            .map((c) => Category.fromJson(c))
            .toList(),
      );
}

class HirerProfile {
  HirerProfile({
    required this.id,
    required this.phone,
    required this.fullName,
    required this.ratingAvg,
    required this.jobsPosted,
  });
  final int id;
  final String phone;
  final String fullName;
  final double ratingAvg;
  final int jobsPosted;

  factory HirerProfile.fromJson(Map<String, dynamic> j) => HirerProfile(
        id: j['id'],
        phone: j['phone'] ?? '',
        fullName: j['full_name'] ?? '',
        ratingAvg: double.tryParse('${j['rating_avg']}') ?? 0,
        jobsPosted: j['jobs_posted'] ?? 0,
      );
}

class AppUser {
  AppUser({
    required this.id,
    required this.phone,
    required this.role,
    required this.firstName,
    this.lastName,
    this.avatarUrl,
    this.workerProfile,
    this.hirerProfile,
  });

  final int id;
  final String phone;
  final String role; // 'worker' | 'hirer'
  final String firstName;
  final String? lastName;

  /// Absolute avatar URL from the backend, or null when unset. Use verbatim
  /// (the backend returns an absolute URL — no base-URL prefixing).
  final String? avatarUrl;
  final WorkerProfile? workerProfile;
  final HirerProfile? hirerProfile;

  bool get isWorker => role == 'worker';
  bool get isHirer => role == 'hirer';

  /// First + last name joined, trimmed. Empty when neither is set.
  String get fullName =>
      [firstName, lastName ?? ''].map((s) => s.trim()).where((s) => s.isNotEmpty).join(' ');

  @override
  String toString() => 'AppUser(#$id $role $phone)';

  /// Copy with selected overrides. Pass [clearAvatar] to force [avatarUrl]
  /// to null (used after DELETE /me/avatar/ when the response carries no body).
  AppUser copyWith({
    String? firstName,
    String? lastName,
    String? avatarUrl,
    bool clearAvatar = false,
  }) =>
      AppUser(
        id: id,
        phone: phone,
        role: role,
        firstName: firstName ?? this.firstName,
        lastName: lastName ?? this.lastName,
        avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
        workerProfile: workerProfile,
        hirerProfile: hirerProfile,
      );

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'],
        phone: j['phone'] ?? '',
        role: j['role'] ?? 'hirer',
        firstName: j['first_name'] ?? '',
        lastName: (j['last_name'] as String?)?.isNotEmpty == true
            ? j['last_name'] as String
            : null,
        avatarUrl: (j['avatar'] as String?)?.isNotEmpty == true
            ? j['avatar'] as String
            : null,
        workerProfile: j['worker_profile'] != null
            ? WorkerProfile.fromJson(j['worker_profile'])
            : null,
        hirerProfile: j['hirer_profile'] != null
            ? HirerProfile.fromJson(j['hirer_profile'])
            : null,
      );
}
