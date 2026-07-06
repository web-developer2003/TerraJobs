import 'package:flutter/material.dart';

import '../../models/job.dart';

class DaysSection extends StatelessWidget {
  const DaysSection({
    super.key,
    required this.days,
    required this.isWorker,
    required this.isHirer,
    required this.busy,
    required this.onUpload,
    required this.onMarkDone,
    required this.onConfirm,
  });

  final List<JobDay> days;
  final bool isWorker;
  final bool isHirer;
  final bool busy;
  final void Function(JobDay day) onUpload;
  final void Function(JobDay day) onMarkDone;
  final void Function(JobDay day) onConfirm;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Work days',
            style:
                TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        ...days.map((d) => _DayTile(
              day: d,
              isWorker: isWorker,
              isHirer: isHirer,
              busy: busy,
              onUpload: () => onUpload(d),
              onMarkDone: () => onMarkDone(d),
              onConfirm: () => onConfirm(d),
            )),
      ],
    );
  }
}

// Verbatim from job_detail_screen.dart _DayTile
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
                    color: scheme.primary,
                    fontWeight: FontWeight.w600)),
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
