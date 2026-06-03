import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/l10n.dart';
import '../core/realtime.dart';
import '../models/job.dart';
import '../providers/auth_provider.dart';
import '../providers/jobs_provider.dart';
import '../providers/notifications_provider.dart';
import 'chat_screen.dart';
import 'worker_history_screen.dart';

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
  bool _busy = false;
  String? _error;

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
      if (auth.user!.isHirer && job.isPosted) {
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
      }
    } catch (e, stack) {
      debugPrint('Failed to load job ${widget.jobId}: $e\n$stack');
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Job details'),
        actions: [
          if (job != null && job.worker != null)
            IconButton(
              icon: const Icon(Icons.chat_bubble_outline),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ChatScreen(jobId: job.id))),
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _ErrorView(message: _error!, onRetry: _load);
    final job = _job;
    if (job == null) return const Center(child: Text('Job not found.'));
    return _buildJobView(job);
  }

  Widget _buildJobView(Job job) {
    final auth = context.watch<AuthProvider>();
    final jobs = context.read<JobsProvider>();
    return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(job.title,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (job.category != null)
                  Chip(label: Text(job.category!.name)),
                const SizedBox(height: 12),
                Text(job.description),
                const SizedBox(height: 16),
                _info(Icons.place_outlined,
                    '${job.city}${job.district.isNotEmpty ? ', ${job.district}' : ''}'),
                if (job.address.isNotEmpty)
                  _info(Icons.home_outlined, job.address),
                _info(Icons.calendar_today_outlined,
                    '${job.days} day${job.days > 1 ? 's' : ''}'),
                if (job.dailyRate != null)
                  _info(Icons.payments_outlined,
                      '${formatSom(job.dailyRate!)} / day (paid in cash)'),
                if (job.commissionTotal != null)
                  _info(Icons.account_balance_wallet_outlined,
                      'Commission held: ${formatSom(job.commissionTotal!)}'),
                const Divider(height: 32),

                // --- worker: apply -------------------------------------
                if (auth.user!.isWorker && job.isPosted)
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              await jobs.apply(job.id);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Applied!')));
                              }
                            }),
                    icon: const Icon(Icons.send),
                    label: const Text('Apply for this job'),
                  ),

                // --- job status badge ---------------------------------
                _StatusBadge(status: job.status),
                const SizedBox(height: 12),

                // --- hirer: open offer banner -------------------------
                if (auth.user!.isHirer && job.offeredApplication != null) ...[
                  _OfferAwaitingCard(
                    workerName:
                        job.offeredApplication!['worker_name'].toString(),
                    busy: _busy,
                    onRescind: () => _run(() async => jobs.rescindOffer(
                        job.id, job.offeredApplication!['worker_id'])),
                    onChat: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(
                          jobId: job.id,
                          withUserId:
                              job.offeredApplication!['worker_user_id'],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // --- hirer: applicants ---------------------------------
                if (auth.user!.isHirer && job.isPosted) ...[
                  Text('Applicants (${_apps.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 8),
                  if (_apps.isEmpty)
                    const Text('No applicants yet.')
                  else
                    ..._apps.map((a) => _ApplicantTile(
                          app: a,
                          busy: _busy,
                          isOffered:
                              job.offeredApplication?['worker_id'] == a.worker?.id,
                          onTap: () => _openWorkerHistory(a, job.id),
                          onChat: a.worker?.userId == null
                              ? null
                              : () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ChatScreen(
                                        jobId: job.id,
                                        withUserId: a.worker!.userId,
                                      ),
                                    ),
                                  ),
                          onOffer: a.worker == null
                              ? null
                              : () => _run(() async =>
                                  jobs.offer(job.id, a.worker!.id)),
                        )),
                ],

                // --- worker: accept / decline an open offer -----------
                if (auth.user!.isWorker && job.myApplicationStatus == 'offered') ...[
                  _WorkerOfferCard(
                    busy: _busy,
                    onAccept: () =>
                        _run(() async => jobs.acceptOffer(job.id)),
                    onDecline: () =>
                        _run(() async => jobs.declineOffer(job.id)),
                    onChat: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => ChatScreen(jobId: job.id),
                    )),
                  ),
                  const SizedBox(height: 12),
                ],

                // --- worker: chat with hirer for an active application -
                if (auth.user!.isWorker &&
                    (job.myApplicationStatus == 'applied' ||
                     job.myApplicationStatus == 'offered') &&
                    job.isPosted) ...[
                  if (job.myApplicationStatus == 'applied')
                    Card(
                      elevation: 0,
                      child: ListTile(
                        leading: const Icon(Icons.chat_bubble_outline),
                        title: const Text('Chat with the hirer'),
                        subtitle: const Text('Discuss details while you wait.'),
                        onTap: () =>
                            Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ChatScreen(jobId: job.id),
                        )),
                      ),
                    ),
                ],

                // --- hirer: attached worker info -----------------------
                if (auth.user!.isHirer && job.worker != null) ...[
                  const Text('Hired worker',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 8),
                  Card(
                    elevation: 0,
                    child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person)),
                      title: Text(job.worker!.fullName.isNotEmpty
                          ? job.worker!.fullName
                          : job.worker!.phone),
                      subtitle: Text(
                          '⭐ ${job.worker!.ratingAvg.toStringAsFixed(1)} · ${job.worker!.jobsCompleted} jobs · ${formatSom(job.worker!.dailyRate)}/day'),
                    ),
                  ),
                ],

                // --- hirer: start button when attached ----------------
                if (auth.user!.isHirer && job.status == 'attached') ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async => jobs.start(job.id)),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Mark job as started'),
                  ),
                ],

                // --- the work days -------------------------------------
                if (job.workDays.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('Work days',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 8),
                  ...job.workDays.map((d) => _DayTile(
                        day: d,
                        isWorker: auth.user!.isWorker,
                        isHirer: auth.user!.isHirer,
                        busy: _busy,
                        onUpload: () => _uploadProof(d),
                        onMarkDone: () =>
                            _run(() async => jobs.markDayDone(d.id)),
                        onConfirm: () =>
                            _run(() async => jobs.confirmDay(d.id)),
                      )),
                ],

                // --- cancel --------------------------------------------
                if (['posted', 'attached', 'in_progress', 'proof_uploaded']
                    .contains(job.status)) ...[
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async => jobs.cancel(job.id)),
                    icon: const Icon(Icons.close),
                    label: const Text('Cancel job'),
                  ),
                ],
              ],
            );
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
    await _run(() async {
      // XFile works on both web and native; no need to wrap in dart:io File.
      await context.read<JobsProvider>().uploadProof(day.id, shots);
    });
  }

  Widget _info(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.outline),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );
}

class _ApplicantTile extends StatelessWidget {
  const _ApplicantTile({
    required this.app,
    required this.busy,
    required this.isOffered,
    required this.onTap,
    required this.onOffer,
    this.onChat,
  });

  final JobApplication app;
  final bool busy;
  final bool isOffered;
  final VoidCallback onTap;
  final Future<void> Function()? onOffer;
  final VoidCallback? onChat;

  @override
  Widget build(BuildContext context) {
    final w = app.worker;
    final name = w?.fullName.isNotEmpty == true ? w!.fullName : (w?.phone ?? '—');
    return Card(
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const CircleAvatar(child: Icon(Icons.person)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(name,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold)),
                      ),
                      if (isOffered)
                        const Padding(
                          padding: EdgeInsets.only(left: 6),
                          child: Chip(
                            label: Text('Offered',
                                style: TextStyle(fontSize: 10)),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                    ]),
                    const SizedBox(height: 2),
                    Text(
                        '⭐ ${(w?.ratingAvg ?? 0).toStringAsFixed(1)} · ${w?.jobsCompleted ?? 0} jobs · ${formatSom(w?.dailyRate ?? 0)}/day',
                        style: const TextStyle(fontSize: 12)),
                    if (app.message.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('"${app.message}"',
                            style: const TextStyle(
                                fontSize: 12, fontStyle: FontStyle.italic)),
                      ),
                  ],
                ),
              ),
              if (onChat != null)
                IconButton(
                  tooltip: 'Chat',
                  icon: const Icon(Icons.chat_bubble_outline),
                  onPressed: onChat,
                ),
              if (!isOffered && onOffer != null)
                SizedBox(
                  width: 96,
                  child: FilledButton(
                    onPressed: busy ? null : () => onOffer!(),
                    child: const Text('Offer'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfferAwaitingCard extends StatelessWidget {
  const _OfferAwaitingCard({
    required this.workerName,
    required this.busy,
    required this.onRescind,
    required this.onChat,
  });
  final String workerName;
  final bool busy;
  final VoidCallback onRescind;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.tertiary.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: scheme.tertiary,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.hourglass_top_outlined,
                color: scheme.onTertiary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(L10n.t(context, 'awaiting_response'),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              Text(workerName,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Text(L10n.t(context, 'awaiting_response_help'),
            style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(44)),
              onPressed: onChat,
              icon: const Icon(Icons.chat_bubble_outline),
              label: Text(L10n.t(context, 'chat')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44)),
              onPressed: busy ? null : onRescind,
              icon: const Icon(Icons.close),
              label: Text(L10n.t(context, 'rescind_offer')),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _WorkerOfferCard extends StatelessWidget {
  const _WorkerOfferCard({
    required this.busy,
    required this.onAccept,
    required this.onDecline,
    required this.onChat,
  });
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.primary.withValues(alpha: 0.78)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: scheme.onPrimary.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.handshake_outlined,
                color: scheme.onPrimary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(L10n.t(context, 'youve_been_offered'),
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: scheme.onPrimary)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(L10n.t(context, 'accept_lock_in'),
            style: TextStyle(
                fontSize: 12,
                color: scheme.onPrimary.withValues(alpha: 0.85))),
        const SizedBox(height: 4),
        Text('• ${L10n.t(context, 'one_active_job_note')}',
            style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: scheme.onPrimary.withValues(alpha: 0.75))),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.onPrimary,
                foregroundColor: scheme.primary,
                minimumSize: const Size.fromHeight(46),
              ),
              onPressed: busy ? null : onAccept,
              icon: const Icon(Icons.check),
              label: Text(L10n.t(context, 'accept')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.onPrimary,
                side: BorderSide(color: scheme.onPrimary.withValues(alpha: 0.5)),
                minimumSize: const Size.fromHeight(46),
              ),
              onPressed: busy ? null : onDecline,
              icon: const Icon(Icons.close),
              label: Text(L10n.t(context, 'decline')),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        TextButton.icon(
          style: TextButton.styleFrom(
              foregroundColor: scheme.onPrimary,
              minimumSize: const Size.fromHeight(36)),
          onPressed: onChat,
          icon: const Icon(Icons.chat_bubble_outline, size: 18),
          label: Text(L10n.t(context, 'chat_with_hirer')),
        ),
      ]),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline,
              size: 48, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 12),
          const Text('Could not load this job.',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SelectableText(message, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  Color _color(BuildContext context) {
    switch (status) {
      case 'posted':
        return Colors.blue;
      case 'attached':
        return Colors.deepPurple;
      case 'in_progress':
      case 'proof_uploaded':
        return Colors.orange;
      case 'completed':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Theme.of(context).colorScheme.outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _color(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0x1F000000), // 12% black, works on any theme
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          status.replaceAll('_', ' ').toUpperCase(),
          style: TextStyle(
              color: c, fontSize: 11, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.day,
    required this.isWorker,
    required this.isHirer,
    required this.busy,
    required this.onUpload,
    required this.onMarkDone,
    required this.onConfirm,
  });
  final JobDay day;
  final bool isWorker;
  final bool isHirer;
  final bool busy;
  final VoidCallback onUpload;
  final VoidCallback onMarkDone;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget? action;
    if (isWorker && day.status == 'pending') {
      // Worker can either attach a photo or just mark the day done — proof is
      // optional, since not every job has a photo.
      action = PopupMenuButton<String>(
        enabled: !busy,
        tooltip: 'Submit this day',
        onSelected: (v) => v == 'upload' ? onUpload() : onMarkDone(),
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'done',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.check_circle_outline),
              title: Text('Mark as done'),
            ),
          ),
          PopupMenuItem(
            value: 'upload',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.camera_alt_outlined),
              title: Text('Upload photo'),
            ),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Submit',
                style: TextStyle(
                    color: scheme.primary, fontWeight: FontWeight.w600)),
            Icon(Icons.arrow_drop_down, color: scheme.primary),
          ]),
        ),
      );
    } else if (isHirer && day.awaitingConfirm) {
      action = SizedBox(
        width: 100,
        child: FilledButton(
            onPressed: busy ? null : onConfirm,
            child: const Text('Confirm')),
      );
    }
    return Card(
      elevation: 0,
      child: ListTile(
        leading: CircleAvatar(child: Text('${day.dayIndex}')),
        title: Text('Day ${day.dayIndex}'),
        subtitle: Text(day.status.replaceAll('_', ' ')),
        trailing: action,
      ),
    );
  }
}
