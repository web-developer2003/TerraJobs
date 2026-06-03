import 'package:flutter/material.dart';

import '../models/job.dart';

class JobCard extends StatelessWidget {
  const JobCard({super.key, required this.job, required this.onTap});
  final Job job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(job.title,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                  _StatusChip(status: job.status),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.place_outlined, size: 16, color: scheme.outline),
                  const SizedBox(width: 4),
                  Text('${job.city}${job.district.isNotEmpty ? ', ${job.district}' : ''}',
                      style: TextStyle(color: scheme.outline)),
                  const Spacer(),
                  Icon(Icons.calendar_today_outlined,
                      size: 16, color: scheme.outline),
                  const SizedBox(width: 4),
                  Text('${job.days} day${job.days > 1 ? 's' : ''}',
                      style: TextStyle(color: scheme.outline)),
                ],
              ),
              if (job.category != null) ...[
                const SizedBox(height: 10),
                Chip(
                  label: Text(job.category!.name),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: scheme.secondaryContainer,
                  side: BorderSide.none,
                ),
              ],
              if (job.applicationsCount > 0) ...[
                const SizedBox(height: 6),
                Text('${job.applicationsCount} applicant(s)',
                    style: TextStyle(color: scheme.primary, fontSize: 12)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final colors = {
      'posted': Colors.blue,
      'attached': Colors.orange,
      'in_progress': Colors.orange,
      'proof_uploaded': Colors.purple,
      'completed': Colors.green,
      'cancelled': Colors.grey,
      'disputed': Colors.red,
    };
    final c = colors[status] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: c.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20)),
      child: Text(status.replaceAll('_', ' '),
          style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}
