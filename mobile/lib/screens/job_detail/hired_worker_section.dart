import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/user.dart';

class HiredWorkerSection extends StatelessWidget {
  const HiredWorkerSection({super.key, required this.worker});
  final WorkerProfile worker;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Hired worker',
            style:
                TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        Card(
          elevation: 0,
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(worker.fullName.isNotEmpty
                ? worker.fullName
                : worker.phone),
            subtitle: Text(
                '⭐ ${worker.ratingAvg.toStringAsFixed(1)} · ${worker.jobsCompleted} jobs · ${formatSom(worker.dailyRate)}/day'),
          ),
        ),
      ],
    );
  }
}
