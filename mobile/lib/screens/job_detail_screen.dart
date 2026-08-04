import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/api_exception.dart';
import '../core/error_text.dart';
import '../core/realtime.dart';
import '../l10n/gen/app_localizations.dart';
import '../models/job.dart';
import '../providers/auth_provider.dart';
import '../providers/config_provider.dart';
import '../providers/jobs_provider.dart';
import '../providers/notifications_provider.dart';
import '../providers/reviews_provider.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/app_button.dart';
import '../ui/components/confirm_dialog.dart';
import '../ui/components/glass_card.dart';
import '../ui/tokens.dart';
import 'chat_screen.dart';
import 'job_detail/applicants_section.dart';
import 'job_detail/crew_section.dart';
import 'job_detail/days_section.dart';
import 'job_detail/detail_error_view.dart';
import 'job_detail/hired_worker_section.dart';
import 'job_detail/job_header_section.dart';
import 'job_detail/offer_section.dart';
import 'job_detail/rate_worker_section.dart';
import 'worker_history_screen.dart';

/// One rendered day track: the days of a single hired worker, plus the name
/// to label them with (null = unlabelled, single-track rendering).
class _DayTrack {
  const _DayTrack(this.workerName, this.days);
  final String? workerName;
  final List<JobDay> days;
}

class JobDetailScreen extends StatefulWidget {
  const JobDetailScreen({super.key, required this.jobId});
  final int jobId;
  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  Job? _job;
  List<JobApplication> _apps = [];
  bool _loading = true;

  /// Per-action busy identifier (Task 13), replacing a single `bool _busy`
  /// that disabled every action on the screen. Confirming e.g. Day 1 now
  /// only disables that day's own control — Chat and other days' actions
  /// stay live. Callers pass a stable key per action instance (see the
  /// `_runAction` call sites below).
  String? _busyAction;
  bool get _busy => _busyAction != null;
  String? _error;

  /// Whether the current (hirer) user has already rated the attached worker
  /// on this COMPLETED job. `null` = unknown/still checking (prompt stays
  /// hidden to avoid a flash); resolved via [ReviewsProvider.hasRated] once
  /// the job loads. Failure fails OPEN (shows the CTA) — worst case is a
  /// redundant prompt, not a missed one.
  bool? _alreadyRated;

  StreamSubscription<RealtimeEvent>? _rtSub;

  @override
  void initState() {
    super.initState();
    _load();
    // Auto-refresh this screen the instant a live event touches this job
    // (offer accepted/declined/rescinded, day confirmed, new applicant, ...).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (!mounted || !e.isNotification) return;
        // Reload when the event is for this job (or carries no job id at all).
        if (e.jobId == null || e.jobId == widget.jobId) {
          _load();
        }
      });
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final jobs = context.read<JobsProvider>();
    final auth = context.read<AuthProvider>();
    try {
      final job = await jobs.loadJob(widget.jobId);
      List<JobApplication> apps = [];
      // Multi-worker: a crew job keeps its applicants relevant for as long as
      // ANY slot is open — not only while it is still POSTED with no worker.
      if (auth.user!.isHirer && (job.isPosted || job.slotsRemaining > 0)) {
        try {
          apps = await jobs.applications(job.id);
        } catch (e) {
          debugPrint('Failed to load applications: $e');
        }
      }
      if (mounted) {
        setState(() {
          _job = job;
          _apps = apps;
          _loading = false;
        });
        _refreshRatedState(job, auth);
      }
    } catch (e, stack) {
      debugPrint('Failed to load job ${widget.jobId}: $e\n$stack');
      if (mounted) {
        final loc = AppLocalizations.of(context);
        setState(() {
          _error = describeApiError(e, loc);
          _loading = false;
        });
      }
    }
  }

  /// Runs [fn] under the per-action busy key [actionKey], reloading the job
  /// on success and surfacing typed [ApiException]s as a banner on failure.
  Future<void> _runAction(String actionKey, Future<void> Function() fn) async {
    setState(() => _busyAction = actionKey);
    try {
      await fn();
      await _load();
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
      if (mounted) setState(() => _busyAction = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    final loc = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(loc.jobDetailTitle),
        actions: [
          if (job != null &&
              (job.worker != null || job.assignments.isNotEmpty))
            IconButton(
              tooltip: loc.jobDetailChatTooltip,
              icon: const Icon(Icons.chat_bubble_outline),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => ChatScreen(jobId: job.id))),
            ),
        ],
      ),
      body: _buildBody(loc),
    );
  }

  Widget _buildBody(AppLocalizations loc) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return DetailErrorView(message: _error!, onRetry: _load);
    }
    final job = _job;
    if (job == null) {
      return Center(child: Text(loc.jobDetailNotFound));
    }
    return _buildJobView(job, loc);
  }

  Widget _buildJobView(Job job, AppLocalizations loc) {
    final auth = context.watch<AuthProvider>();
    final jobs = context.read<JobsProvider>();
    final t = AppTokens.of(context);
    final isWorker = auth.user!.isWorker;
    final isHirer = auth.user!.isHirer;

    Future<void> confirmAndCancel() async {
      final confirmed = await showConfirmDialog(
        context,
        title: loc.jobDetailCancelConfirmTitle,
        body: loc.jobDetailCancelConfirmBody,
        confirmLabel: loc.jobDetailCancelConfirmLabel,
        cancelLabel: loc.jobDetailCancelConfirmCancel,
        destructive: true,
      );
      if (confirmed) {
        await _runAction('cancel', () async => jobs.cancel(job.id));
      }
    }

    // Issue 3: the header's GlassCard(blur: true) is a static hero surface
    // (spec §2.5) — it must never repaint on scroll. Pinned above the
    // ListView exactly like WalletScreen's _HeroBalanceCard and
    // ProfileScreen's glass header (Column[fixed header, Expanded(ListView)]).
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: JobHeaderSection(job: job),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            children: [
              // --- headcount progress: "2 / 3 workers hired" -------------
              // Shown on every crew job, and to the hirer of a still-open
              // single-worker job (that edit is how it BECOMES a crew job).
              if (job.isCrewJob || (isHirer && job.isPosted)) ...[
                CrewProgressCard(
                  filled: job.filledCount,
                  needed: job.workersNeeded,
                  busy: _busyAction == 'workers-needed',
                  onEdit: isHirer && job.isPosted
                      ? () => _editWorkersNeeded(job)
                      : null,
                ),
                const SizedBox(height: 12),
              ],

              // --- hirer: rate the worker after completion (Phase F/F3) -
              // Pinned first so it's unmissable — the "mandatory" framing
              // (config.ratingRequired) is client-only prominence, per
              // LOCKED contract #6; the server cannot truly block this.
              if (isHirer && _alreadyRated == false && job.worker != null) ...[
                RateWorkerSection(
                  workerName: job.worker!.fullName.isNotEmpty
                      ? job.worker!.fullName
                      : job.worker!.phone,
                  mandatory: context.watch<ConfigProvider>().ratingRequired,
                  onRate: () => _openRateSheet(job),
                ),
                const SizedBox(height: 12),
              ],

              // --- worker: apply -------------------------------------
              if (isWorker && job.isPosted) ...[
                AppButton.primary(
                  label: loc.jobDetailApply,
                  icon: Icons.send,
                  loading: _busyAction == 'apply',
                  onPressed: _busy
                      ? null
                      : () => _runAction('apply', () async {
                            await jobs.apply(job.id);
                            if (mounted) {
                              AppBanners.show(title: loc.jobDetailApplied);
                            }
                          }),
                ),
                const SizedBox(height: 12),
              ],

              // --- hirer: open offers (several may be out at once) ---
              if (isHirer)
                ...job.effectiveOpenOffers.map((offer) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: HirerOfferAwaitingCard(
                        workerName: offer.workerName,
                        busy: _busyAction == 'rescind-${offer.workerId}',
                        onRescind: () => _runAction(
                            'rescind-${offer.workerId}',
                            () async =>
                                jobs.rescindOffer(job.id, offer.workerId)),
                        onChat: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ChatScreen(
                              jobId: job.id,
                              withUserId: offer.workerUserId,
                            ),
                          ),
                        ),
                      ),
                    )),

              // --- hirer: applicants ---------------------------------
              // Stays visible while ANY slot is open, so the hirer can offer
              // the job to more applicants after the first one accepted.
              if (isHirer && (job.isPosted || job.slotsRemaining > 0)) ...[
                ApplicantsSection(
                  apps: _apps,
                  busy: _busy,
                  isOfferBusy: (a) => _busyAction == 'offer-${a.worker?.id}',
                  offeredApplication: job.offeredApplication,
                  offeredWorkerIds:
                      job.effectiveOpenOffers.map((o) => o.workerId).toSet(),
                  canOffer: job.slotsRemaining > 0,
                  slotsRemaining: job.isCrewJob ? job.slotsRemaining : null,
                  onTap: (a) => _openWorkerHistory(a, job.id),
                  onOffer: (a) => _runAction('offer-${a.worker!.id}',
                      () async => jobs.offer(job.id, a.worker!.id)),
                  onChat: (a) => a.worker?.userId == null
                      ? null
                      : Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ChatScreen(
                              jobId: job.id,
                              withUserId: a.worker!.userId,
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 12),
              ],

              // --- worker: accept / decline an open offer -----------
              if (isWorker && job.myApplicationStatus == 'offered') ...[
                WorkerOfferCard(
                  busy: _busyAction == 'accept' || _busyAction == 'decline',
                  onAccept: () => _runAction(
                      'accept', () async => jobs.acceptOffer(job.id)),
                  onDecline: () => _runAction(
                      'decline', () async => jobs.declineOffer(job.id)),
                  onChat: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ChatScreen(jobId: job.id),
                  )),
                ),
                const SizedBox(height: 12),
              ],

              // --- worker: chat with hirer for an active application -
              if (isWorker &&
                  job.myApplicationStatus == 'applied' &&
                  job.isPosted) ...[
                GlassCard(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ChatScreen(jobId: job.id),
                  )),
                  child: Row(children: [
                    Icon(Icons.chat_bubble_outline, color: t.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(loc.jobDetailChatWithHirerCard,
                              style: TextStyle(
                                  fontFamily: 'Manrope',
                                  fontWeight: FontWeight.w700,
                                  color: t.textPrimary)),
                          Text(loc.jobDetailChatWithHirerCardBody,
                              style: TextStyle(
                                  fontFamily: 'Manrope',
                                  fontSize: 12,
                                  color: t.textSecondary)),
                        ],
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
              ],

              // --- hirer: the hired crew (every assignment) ----------
              if (isHirer && job.assignments.isNotEmpty) ...[
                HiredCrewSection(
                  assignments: job.assignments,
                  onTapWorker: (a) => _openCrewWorker(a, job.id),
                ),
                const SizedBox(height: 12),
              ] else if (isHirer && job.worker != null) ...[
                // Older backend without `assignments`: single-worker view.
                HiredWorkerSection(worker: job.worker!),
                const SizedBox(height: 12),
              ],

              // --- hirer: start button when attached ----------------
              if (isHirer && job.status == 'attached') ...[
                AppButton.primary(
                  label: loc.jobDetailStart,
                  icon: Icons.play_arrow,
                  loading: _busyAction == 'start',
                  onPressed: _busy
                      ? null
                      : () =>
                          _runAction('start', () async => jobs.start(job.id)),
                ),
                const SizedBox(height: 12),
              ],

              // --- the work days -------------------------------------
              // One track per hired worker on a crew job (each confirmed
              // separately); a single flat list otherwise, exactly as before.
              ..._dayTracks(job, isWorker: isWorker, myUserId: auth.user!.id)
                  .map((track) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: DaysSection(
                          title: track.workerName == null
                              ? null
                              : loc.crewMemberDays(track.workerName!),
                          days: track.days,
                          isWorker: isWorker,
                          isHirer: isHirer,
                          busy: _busy,
                          isDayBusy: (d) =>
                              _busyAction == 'day-confirm-${d.id}' ||
                              _busyAction == 'day-upload-${d.id}' ||
                              _busyAction == 'day-done-${d.id}',
                          onUpload: (d) => _uploadProof(d),
                          onMarkDone: (d) => _runAction('day-done-${d.id}',
                              () async => jobs.markDayDone(d.id)),
                          onConfirm: (d) => _runAction('day-confirm-${d.id}',
                              () async => jobs.confirmDay(d.id)),
                        ),
                      )),

              // --- cancel --------------------------------------------
              if (['posted', 'attached', 'in_progress', 'proof_uploaded']
                  .contains(job.status)) ...[
                const SizedBox(height: 12),
                AppButton.secondary(
                  label: loc.jobDetailCancel,
                  icon: Icons.close,
                  onPressed: _busy ? null : confirmAndCancel,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Splits `job.work_days` into the day tracks to render.
  ///
  /// A multi-worker job gives every hired worker their OWN `1..days` track
  /// (`JobDay.assignment`), and `work_days` interleaves them, so:
  ///   * hirer + several assignments → one labelled track per worker, each
  ///     confirmed independently;
  ///   * worker → only THEIR own track (the backend rejects acting on
  ///     anybody else's days anyway);
  ///   * single worker, or a backend that does not expose `assignment` on a
  ///     day → one unlabelled track, byte-for-byte today's rendering.
  List<_DayTrack> _dayTracks(
    Job job, {
    required bool isWorker,
    required int myUserId,
  }) {
    final days = job.workDays;
    if (days.isEmpty) return const [];
    final flat = [_DayTrack(null, days)];
    if (job.assignments.isEmpty) return flat;

    final grouped = <int, List<JobDay>>{};
    for (final d in days) {
      final aid = d.assignmentId;
      if (aid == null) return flat; // can't group reliably — stay flat
      grouped.putIfAbsent(aid, () => []).add(d);
    }

    if (isWorker) {
      for (final a in job.assignments) {
        if (a.worker?.userId == myUserId && grouped[a.id] != null) {
          return [_DayTrack(null, grouped[a.id]!)];
        }
      }
      return flat;
    }

    final tracks = [
      for (final a in job.assignments)
        if (grouped[a.id] != null)
          _DayTrack(job.assignments.length > 1 ? a.workerName : null,
              grouped[a.id]!),
    ];
    return tracks.isEmpty ? flat : tracks;
  }

  /// Hirer changes the headcount while the job is still open. A rejected
  /// change (JobError → 400) surfaces through [_runAction]'s banner.
  Future<void> _editWorkersNeeded(Job job) async {
    final picked = await showWorkersNeededDialog(
      context,
      current: job.workersNeeded,
    );
    if (picked == null || !mounted) return;
    await _runAction('workers-needed',
        () async => context.read<JobsProvider>().setWorkersNeeded(job.id, picked));
  }

  /// Opens a hired crew member's profile — same destination as tapping an
  /// applicant, minus the offer CTA (they are already hired).
  Future<void> _openCrewWorker(JobAssignment a, int jobId) async {
    final worker = a.worker;
    if (worker == null) return;
    await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => WorkerHistoryScreen(
        workerId: worker.id,
        workerUserId: worker.userId,
        jobId: jobId,
      ),
    ));
  }

  /// Recomputes [_alreadyRated] for a hirer viewing a COMPLETED job with an
  /// attached worker; a no-op (leaves it `null`, i.e. hidden) for every
  /// other role/status combination.
  void _refreshRatedState(Job job, AuthProvider auth) {
    final workerUserId = job.worker?.userId;
    if (!auth.user!.isHirer || !job.isCompleted || workerUserId == null) {
      setState(() => _alreadyRated = null);
      return;
    }
    context
        .read<ReviewsProvider>()
        .hasRated(jobId: job.id, subjectUserId: workerUserId)
        .then((rated) {
      if (mounted) setState(() => _alreadyRated = rated);
    }).catchError((_) {
      if (mounted) setState(() => _alreadyRated = false);
    });
  }

  Future<void> _openRateSheet(Job job) async {
    final worker = job.worker;
    final workerUserId = worker?.userId;
    if (worker == null || workerUserId == null) return;
    final name = worker.fullName.isNotEmpty ? worker.fullName : worker.phone;
    final result = await showRateWorkerSheet(
      context,
      jobId: job.id,
      subjectUserId: workerUserId,
      workerName: name,
    );
    if (result == true && mounted) {
      setState(() => _alreadyRated = true);
    }
  }

  Future<void> _openWorkerHistory(JobApplication a, int jobId) async {
    final worker = a.worker;
    if (worker == null) return;
    final jobs = context.read<JobsProvider>();
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => WorkerHistoryScreen(
        workerId: worker.id,
        workerUserId: worker.userId,
        jobId: jobId,
        onOffer: () async => jobs.offer(jobId, worker.id),
      ),
    ));
    if (result == true && mounted) {
      // Refresh job + applicants so the new OFFERED state shows up.
      await _load();
    }
  }

  Future<void> _uploadProof(JobDay day) async {
    final picker = ImagePicker();
    final shots = await picker.pickMultiImage();
    if (shots.isEmpty) return;
    await _runAction('day-upload-${day.id}', () async {
      // XFile works on both web and native; no need to wrap in dart:io File.
      await context.read<JobsProvider>().uploadProof(day.id, shots);
    });
  }
}
