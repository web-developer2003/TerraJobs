import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/job.dart';

class ApplicantsSection extends StatelessWidget {
  const ApplicantsSection({
    super.key,
    required this.apps,
    required this.busy,
    required this.offeredApplication,
    required this.onTap,
    required this.onOffer,
    this.onChat,
  });

  final List<JobApplication> apps;
  final bool busy;
  final Map<String, dynamic>? offeredApplication;
  final void Function(JobApplication app) onTap;
  final void Function(JobApplication app) onOffer;
  final void Function(JobApplication app)? onChat;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Applicants (${apps.length})',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        if (apps.isEmpty)
          const Text('No applicants yet.')
        else
          ...apps.map((a) => _ApplicantTile(
                app: a,
                busy: busy,
                isOffered: offeredApplication?['worker_id'] == a.worker?.id,
                onTap: () => onTap(a),
                onOffer: a.worker == null ? null : () => onOffer(a),
                onChat: a.worker?.userId == null
                    ? null
                    : () => onChat?.call(a),
              )),
      ],
    );
  }
}

// Verbatim from job_detail_screen.dart _ApplicantTile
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
  final VoidCallback? onOffer;
  final VoidCallback? onChat;

  @override
  Widget build(BuildContext context) {
    final w = app.worker;
    final name =
        w?.fullName.isNotEmpty == true ? w!.fullName : (w?.phone ?? '—');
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
                                fontSize: 12,
                                fontStyle: FontStyle.italic)),
                      ),
                  ],
                ),
              ),
              if (onChat != null)
                IconButton(
                    tooltip: 'Chat',
                    icon: const Icon(Icons.chat_bubble_outline),
                    onPressed: onChat),
              if (!isOffered && onOffer != null)
                SizedBox(
                  width: 96,
                  child: FilledButton(
                      onPressed: busy ? null : onOffer,
                      child: const Text('Offer')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
