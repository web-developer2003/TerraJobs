import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../providers/jobs_provider.dart';
import 'chat_screen.dart';

/// Hirer-facing view of an applicant: profile + ratings + completed-job history.
/// The hirer reaches this by tapping an applicant tile on the job detail screen.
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
  /// Pass the worker's user id so the hirer can open a chat with this applicant.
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
      final d = await context.read<JobsProvider>().loadWorkerHistory(widget.workerId);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _offering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Worker profile'),
        actions: [
          if (widget.workerUserId != null)
            IconButton(
              icon: const Icon(Icons.chat_bubble_outline),
              tooltip: 'Chat with this worker',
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
          ? Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 8),
                SelectableText(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: _load, child: const Text('Retry')),
              ]),
            ))
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : _content(context, d),
      bottomNavigationBar: widget.onOffer == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: _offering ? null : _offer,
                  icon: const Icon(Icons.handshake_outlined),
                  label: Text(_offering ? 'Sending offer…' : 'Offer this job to worker'),
                ),
              ),
            ),
    );
  }

  Widget _content(BuildContext context, Map<String, dynamic> d) {
    final scheme = Theme.of(context).colorScheme;
    final name = (d['full_name'] ?? '').toString().isNotEmpty
        ? d['full_name'].toString()
        : (d['phone'] ?? '').toString();
    final rating = double.tryParse('${d['rating_avg']}') ?? 0;
    final ratingCount = d['rating_count'] ?? 0;
    final jobs = d['jobs_completed'] ?? 0;
    final dailyRate = double.tryParse('${d['daily_rate']}') ?? 0;
    final bio = (d['bio'] ?? '').toString();
    final city = (d['city'] ?? '').toString();
    final verified = d['is_myid_verified'] == true;
    final recentJobs = (d['recent_jobs'] ?? []) as List;
    final recentReviews = (d['recent_reviews'] ?? []) as List;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(children: [
          CircleAvatar(
              radius: 36,
              backgroundColor: scheme.primaryContainer,
              child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: const TextStyle(fontSize: 28))),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold)),
                if (city.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(city, style: const TextStyle(color: Colors.black54)),
                  ),
                if (verified)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Row(children: [
                      Icon(Icons.verified, size: 14, color: Colors.green),
                      SizedBox(width: 4),
                      Text('Identity verified',
                          style: TextStyle(fontSize: 12, color: Colors.green)),
                    ]),
                  ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 20),
        Row(children: [
          _stat('Rating', '⭐ ${rating.toStringAsFixed(1)}',
              sub: '$ratingCount review${ratingCount == 1 ? '' : 's'}'),
          _stat('Jobs', '$jobs', sub: 'completed'),
          _stat('Rate', formatSom(dailyRate), sub: '/ day'),
        ]),
        if (bio.isNotEmpty) ...[
          const SizedBox(height: 24),
          const Text('About', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(bio),
        ],
        const SizedBox(height: 24),
        const Text('Recent completed jobs',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        if (recentJobs.isEmpty)
          const Text('No completed jobs yet.',
              style: TextStyle(color: Colors.black54))
        else
          ...recentJobs.map((j) {
            final m = j as Map;
            return Card(
              elevation: 0,
              child: ListTile(
                leading: const Icon(Icons.work_outline),
                title: Text(m['title']?.toString() ?? 'Untitled'),
                subtitle: Text(
                    [m['category'], m['city'], '${m['days']} day${(m['days'] ?? 1) == 1 ? '' : 's'}']
                        .where((x) => x != null && x.toString().isNotEmpty)
                        .join(' · ')),
              ),
            );
          }),
        const SizedBox(height: 24),
        const Text('Reviews', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        if (recentReviews.isEmpty)
          const Text('No reviews yet.', style: TextStyle(color: Colors.black54))
        else
          ...recentReviews.map((r) {
            final m = r as Map;
            final stars = '⭐' * ((m['rating'] ?? 0) as int);
            return Card(
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text(stars),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(m['author_name']?.toString() ?? '',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ]),
                    if ((m['job_title'] ?? '').toString().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, bottom: 6),
                        child: Text('On "${m['job_title']}"',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.black54)),
                      ),
                    if ((m['comment'] ?? '').toString().isNotEmpty)
                      Text(m['comment'].toString()),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _stat(String label, String value, {String? sub}) {
    return Expanded(
      child: Column(
        children: [
          Text(value,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          Text(label, style: const TextStyle(fontSize: 12)),
          if (sub != null)
            Text(sub, style: const TextStyle(fontSize: 11, color: Colors.black54)),
        ],
      ),
    );
  }
}
