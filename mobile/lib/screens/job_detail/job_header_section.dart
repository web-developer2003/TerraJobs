import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/job.dart';

class JobHeaderSection extends StatelessWidget {
  const JobHeaderSection({super.key, required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(job.title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (job.category != null) Chip(label: Text(job.category!.name)),
        const SizedBox(height: 12),
        Text(job.description),
        const SizedBox(height: 16),
        _info(context, Icons.place_outlined,
            '${job.city}${job.district.isNotEmpty ? ', ${job.district}' : ''}'),
        if (job.address.isNotEmpty)
          _info(context, Icons.home_outlined, job.address),
        _info(context, Icons.calendar_today_outlined,
            '${job.days} day${job.days > 1 ? 's' : ''}'),
        if (job.dailyRate != null)
          _info(context, Icons.payments_outlined,
              '${formatSom(job.dailyRate!)} / day (paid in cash)'),
        if (job.commissionTotal != null)
          _info(context, Icons.account_balance_wallet_outlined,
              'Commission held: ${formatSom(job.commissionTotal!)}'),
        const Divider(height: 32),
      ],
    );
  }

  Widget _info(BuildContext context, IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.outline),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );
}
