import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/realtime.dart';
import '../models/job.dart';
import '../providers/auth_provider.dart';
import '../providers/jobs_provider.dart';
import '../providers/notifications_provider.dart';
import 'chat_screen.dart';
import 'job_detail/applicants_section.dart';
import 'job_detail/days_section.dart';
import 'job_detail/detail_error_view.dart';
import 'job_detail/hired_worker_section.dart';
import 'job_detail/job_header_section.dart';
import 'job_detail/offer_section.dart';
import 'worker_history_screen.dart';

// _StatusBadge is kept here for this task (moved to restyle in Task 13).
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
    if (_error != null) return DetailErrorView(message: _error!, onRetry: _load);
    final job = _job;
    if (job == null) return const Center(child: Text('Job not found.'));
    return _buildJobView(job);
  }

  Widget _buildJobView(Job job) {
    final auth = context.watch<AuthProvider>();
    final jobs = context.read<JobsProvider>();
    final isWorker = auth.user!.isWorker;
    final isHirer = auth.user!.isHirer;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        JobHeaderSection(job: job),

        // --- worker: apply -------------------------------------
        if (isWorker && job.isPosted)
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
        if (isHirer && job.offeredApplication != null) ...[
          HirerOfferAwaitingCard(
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
        if (isHirer && job.isPosted) ...[
          ApplicantsSection(
            apps: _apps,
            busy: _busy,
            offeredApplication: job.offeredApplication,
            onTap: (a) => _openWorkerHistory(a, job.id),
            onOffer: (a) =>
                _run(() async => jobs.offer(job.id, a.worker!.id)),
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
        ],

        // --- worker: accept / decline an open offer -----------
        if (isWorker && job.myApplicationStatus == 'offered') ...[
          WorkerOfferCard(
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
        if (isWorker &&
            job.myApplicationStatus == 'applied' &&
            job.isPosted) ...[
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
        if (isHirer && job.worker != null) ...[
          HiredWorkerSection(worker: job.worker!),
        ],

        // --- hirer: start button when attached ----------------
        if (isHirer && job.status == 'attached') ...[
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
          DaysSection(
            days: job.workDays,
            isWorker: isWorker,
            isHirer: isHirer,
            busy: _busy,
            onUpload: (d) => _uploadProof(d),
            onMarkDone: (d) =>
                _run(() async => jobs.markDayDone(d.id)),
            onConfirm: (d) =>
                _run(() async => jobs.confirmDay(d.id)),
          ),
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
}
