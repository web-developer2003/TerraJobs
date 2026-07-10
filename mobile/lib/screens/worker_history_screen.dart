import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../core/error_text.dart';
import '../core/format.dart';
import '../l10n/gen/app_localizations.dart';
import '../providers/jobs_provider.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/confirm_dialog.dart';
import '../ui/components/glass_card.dart';
import '../ui/tokens.dart';
import 'chat_screen.dart';

/// Hirer-facing view of an applicant: profile + ratings + completed-job
/// history. The hirer reaches this by tapping an applicant tile on the job
/// detail screen. Popping `true` (after a successful offer) signals the
/// caller (JobDetailScreen._openWorkerHistory) to reload the job so the new
/// OFFERED state shows up — this contract is preserved exactly.
class WorkerHistoryScreen extends StatefulWidget {
  const WorkerHistoryScreen({
    super.key,
    required this.workerId,
    required this.jobId,
    this.workerUserId,
    this.onOffer,
  });

  final int workerId;
  final int jobId;

  /// Pass the worker's user id so the hirer can open a chat with this
  /// applicant.
  final int? workerUserId;

  /// Optional callback: hirer offers the job to this worker.
  final Future<void> Function()? onOffer;

  @override
  State<WorkerHistoryScreen> createState() => _WorkerHistoryScreenState();
}

class _WorkerHistoryScreenState extends State<WorkerHistoryScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _offering = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _data = null;
      _error = null;
    });
    try {
      final d = await context
          .read<JobsProvider>()
          .loadWorkerHistory(widget.workerId);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) {
        final loc = AppLocalizations.of(context);
        setState(() => _error = describeApiError(e, loc));
      }
    }
  }

  Future<void> _offer() async {
    if (widget.onOffer == null) return;
    setState(() => _offering = true);
    try {
      await widget.onOffer!();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        final loc = AppLocalizations.of(context);
        if (e is NetworkException) {
          AppBanners.show(title: loc.loginNetworkError);
        } else if (e is ApiTimeoutException) {
          AppBanners.show(title: loc.loginTimeoutError);
        } else if (e is ApiException) {
          AppBanners.show(title: e.message);
        } else {
          AppBanners.show(title: e.toString());
        }
      }
    } finally {
      if (mounted) setState(() => _offering = false);
    }
  }

  Future<void> _confirmAndOffer() async {
    final loc = AppLocalizations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: loc.workerProfileOfferConfirmTitle,
      body: loc.workerProfileOfferConfirmBody,
      confirmLabel: loc.workerProfileOfferConfirmLabel,
      cancelLabel: loc.workerProfileOfferConfirmCancel,
    );
    if (confirmed) _offer();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final d = _data;
    return Scaffold(
      appBar: AppBar(
        title: Text(loc.workerProfileTitle),
        actions: [
          if (widget.workerUserId != null)
            IconButton(
              icon: const Icon(Icons.chat_bubble_outline),
              tooltip: loc.workerProfileChatTooltip,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ChatScreen(
                  jobId: widget.jobId,
                  withUserId: widget.workerUserId,
                ),
              )),
            ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.error_outline, size: 48, color: t.danger),
                  const SizedBox(height: 8),
                  SelectableText(_error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.textSecondary)),
                  const SizedBox(height: 16),
                  AppButton.primary(
                      label: loc.jobDetailRetry, onPressed: _load),
                ]),
              ),
            )
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : _content(context, d),
      bottomNavigationBar: widget.onOffer == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: AppButton.primary(
                  label: _offering
                      ? loc.workerProfileOfferSending
                      : loc.workerProfileOfferButton,
                  icon: Icons.handshake_outlined,
                  loading: _offering,
                  onPressed: _offering ? null : _confirmAndOffer,
                ),
              ),
            ),
    );
  }

  Widget _content(BuildContext context, Map<String, dynamic> d) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;

    final name = (d['full_name'] ?? '').toString().isNotEmpty
        ? d['full_name'].toString()
        : (d['phone'] ?? '').toString();
    final avatarUrl = (d['avatar'] ?? '').toString();
    final rating = double.tryParse('${d['rating_avg']}') ?? 0;
    final ratingCount = d['rating_count'] ?? 0;
    final jobs = d['jobs_completed'] ?? 0;
    final dailyRate = double.tryParse('${d['daily_rate']}') ?? 0;
    final bio = (d['bio'] ?? '').toString();
    final city = (d['city'] ?? '').toString();
    final verified = d['is_myid_verified'] == true;
    final recentJobs = (d['recent_jobs'] ?? []) as List;
    final recentReviews = (d['recent_reviews'] ?? []) as List;
    final skillNames = ((d['categories'] ?? []) as List)
        .map((c) => (c is Map ? (c['name'] ?? '').toString() : ''))
        .where((s) => s.isNotEmpty)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Hero header card.
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            _WorkerAvatar(
              url: avatarUrl,
              initial: name.isNotEmpty ? name[0].toUpperCase() : '?',
              radius: 36,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: t.textPrimary)),
                  if (city.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(city,
                        style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 13,
                            color: t.textSecondary)),
                  ],
                  if (verified) ...[
                    const SizedBox(height: 6),
                    Row(children: [
                      Icon(Icons.verified, size: 14, color: t.success),
                      const SizedBox(width: 4),
                      Text(loc.workerProfileVerified,
                          style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 12,
                              color: t.success,
                              fontWeight: FontWeight.w600)),
                    ]),
                  ],
                ],
              ),
            ),
          ]),
        ),
        const SizedBox(height: 16),

        // Metric tiles row.
        GlassCard(
          child: Row(children: [
            _MetricTile(
              label: loc.workerProfileRating,
              value: rating.toStringAsFixed(1),
              sub: '$ratingCount',
              icon: Icons.star_rounded,
              iconColor: t.warning,
            ),
            _divider(t),
            _MetricTile(
              label: loc.workerProfileJobsCompleted,
              value: '$jobs',
              sub: '',
              icon: Icons.check_circle_outline,
              iconColor: t.success,
            ),
            _divider(t),
            _MetricTile(
              label: loc.workerProfileDailyRate,
              value: formatSom(dailyRate, lang),
              sub: '',
              icon: Icons.payments_outlined,
              iconColor: t.primary,
            ),
          ]),
        ),
        const SizedBox(height: 16),

        // Bio.
        if (bio.isNotEmpty) ...[
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loc.workerProfileAbout,
                    style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: t.textPrimary)),
                const SizedBox(height: 8),
                Text(bio,
                    style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 14,
                        color: t.textSecondary,
                        height: 1.5)),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Skills (worker's categories) — request #10: surface these to the
        // hirer as a plus-for-hiring signal. Hidden entirely when empty.
        if (skillNames.isNotEmpty) ...[
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loc.workerProfileSkills,
                    style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: t.textPrimary)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: skillNames.map((name) {
                    return Chip(
                      label: Text(name),
                      labelStyle: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: t.primary),
                      backgroundColor: t.primary.withValues(alpha: 0.12),
                      side: BorderSide(color: t.primary.withValues(alpha: 0.3)),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                      padding:
                          const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Recent jobs.
        Text(loc.workerProfileRecentJobs,
            style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: t.textPrimary)),
        const SizedBox(height: 8),
        if (recentJobs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(loc.workerProfileNoJobs,
                style: TextStyle(color: t.textMuted)),
          )
        else
          ...recentJobs.map((j) {
            final m = j as Map;
            final dayCount = (m['days'] ?? 1) as int;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading:
                      Icon(Icons.work_outline, size: 20, color: t.textMuted),
                  title: Text(
                      m['title']?.toString() ?? loc.workerProfileUntitledJob,
                      style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: t.textPrimary)),
                  subtitle: Text(
                    [m['category'], m['city'], formatDays(dayCount, lang)]
                        .where((x) => x != null && x.toString().isNotEmpty)
                        .join(' · '),
                    style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        color: t.textSecondary),
                  ),
                ),
              ),
            );
          }),
        const SizedBox(height: 8),

        // Reviews.
        Text(loc.workerProfileReviews,
            style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: t.textPrimary)),
        const SizedBox(height: 8),
        if (recentReviews.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(loc.workerProfileNoReviews,
                style: TextStyle(color: t.textMuted)),
          )
        else
          ...recentReviews.map((r) {
            final m = r as Map;
            final starCount = (m['rating'] ?? 0) as int;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      ...List.generate(
                        starCount,
                        (_) =>
                            Icon(Icons.star_rounded, size: 16, color: t.warning),
                      ),
                      ...List.generate(
                        5 - starCount,
                        (_) => Icon(Icons.star_outline_rounded,
                            size: 16, color: t.textMuted),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          m['author_name']?.toString() ?? '',
                          style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: t.textPrimary),
                        ),
                      ),
                    ]),
                    if ((m['job_title'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '"${m['job_title']}"',
                        style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 11,
                            color: t.textMuted),
                      ),
                    ],
                    if ((m['comment'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        m['comment'].toString(),
                        style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 13,
                            color: t.textSecondary,
                            height: 1.4),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _divider(AppTokens t) => Container(
      width: 1,
      height: 48,
      color: t.border,
      margin: const EdgeInsets.symmetric(horizontal: 4));
}

/// Circular worker avatar: the network [url] when non-empty, with an initials
/// fallback shown if the URL is absent or fails to load.
class _WorkerAvatar extends StatefulWidget {
  const _WorkerAvatar({
    required this.url,
    required this.initial,
    required this.radius,
  });
  final String url;
  final String initial;
  final double radius;

  @override
  State<_WorkerAvatar> createState() => _WorkerAvatarState();
}

class _WorkerAvatarState extends State<_WorkerAvatar> {
  bool _error = false;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final showImage = widget.url.isNotEmpty && !_error;
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: t.primary.withValues(alpha: 0.14),
      backgroundImage: showImage ? NetworkImage(widget.url) : null,
      onBackgroundImageError: showImage
          ? (_, __) {
              if (mounted) setState(() => _error = true);
            }
          : null,
      child: showImage
          ? null
          : Text(
              widget.initial,
              style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: t.primary),
            ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.iconColor,
  });
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 22, color: iconColor),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: t.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          Text(label,
              style: TextStyle(
                  fontFamily: 'Manrope', fontSize: 11, color: t.textMuted)),
          if (sub.isNotEmpty)
            Text(sub,
                style: TextStyle(
                    fontFamily: 'Manrope', fontSize: 10, color: t.textMuted)),
        ],
      ),
    );
  }
}
