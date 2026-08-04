import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../models/job.dart';
import '../../ui/components/glass_card.dart';
import '../../ui/components/network_image_box.dart';
import '../../ui/tokens.dart';

/// Headcount progress for a job: "2 / 3 workers hired".
///
/// Shown whenever the job needs a crew (`workersNeeded > 1`) and, for the
/// hirer of a still-open job, also at 1 — that is the affordance through
/// which a single-worker job becomes a crew job ([onEdit]).
class CrewProgressCard extends StatelessWidget {
  const CrewProgressCard({
    super.key,
    required this.filled,
    required this.needed,
    this.onEdit,
    this.busy = false,
  });

  final int filled;
  final int needed;

  /// Hirer-only headcount editor; null hides the edit affordance.
  final VoidCallback? onEdit;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        Icon(Icons.groups_outlined, size: 20, color: t.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            loc.workersHiredProgress(filled, needed),
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: t.textPrimary,
            ),
          ),
        ),
        if (onEdit != null)
          IconButton(
            tooltip: loc.editWorkersNeeded,
            icon: Icon(Icons.edit_outlined, size: 18, color: t.primary),
            onPressed: busy ? null : onEdit,
          ),
      ]),
    );
  }
}

/// Every worker hired on this job, each with their OWN day-track progress.
///
/// Replaces the single-worker `HiredWorkerSection` on crew jobs: a job can
/// now carry N assignments, and each one completes independently.
class HiredCrewSection extends StatelessWidget {
  const HiredCrewSection({
    super.key,
    required this.assignments,
    this.onTapWorker,
  });

  final List<JobAssignment> assignments;
  final void Function(JobAssignment assignment)? onTapWorker;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          assignments.length == 1
              ? loc.jobDetailHiredWorker
              : loc.jobDetailHiredCrew(assignments.length),
          style: TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: t.textPrimary),
        ),
        const SizedBox(height: 8),
        ...assignments.map((a) => _CrewTile(
              assignment: a,
              onTap: onTapWorker == null ? null : () => onTapWorker!(a),
            )),
      ],
    );
  }
}

class _CrewTile extends StatelessWidget {
  const _CrewTile({required this.assignment, this.onTap});
  final JobAssignment assignment;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final worker = assignment.worker;
    final name = assignment.workerName.isNotEmpty ? assignment.workerName : '—';
    final avatar = worker?.avatar;
    final statusColor = t.jobStatusColor(assignment.status);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            if (avatar != null && avatar.isNotEmpty)
              ClipOval(child: NetworkImageBox(url: avatar, size: 40))
            else
              CircleAvatar(
                backgroundColor: t.primary.withValues(alpha: 0.14),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: TextStyle(
                      fontFamily: 'Manrope',
                      fontWeight: FontWeight.w700,
                      color: t.primary),
                ),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: t.textPrimary)),
                  const SizedBox(height: 2),
                  Row(children: [
                    Icon(Icons.star_rounded, size: 13, color: t.warning),
                    const SizedBox(width: 2),
                    Text((worker?.ratingAvg ?? 0).toStringAsFixed(1),
                        style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 12,
                            color: t.textSecondary)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        loc.crewMemberDaysProgress(
                            assignment.daysConfirmed, assignment.daysTotal),
                        style: TextStyle(
                            fontFamily: 'Manrope',
                            fontSize: 12,
                            color: t.textSecondary),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.14),
                borderRadius: const BorderRadius.all(Radius.circular(999)),
              ),
              child: Text(
                assignmentStatusLabel(loc, assignment.status),
                style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: statusColor),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Assignment statuses mirror the job-level status vocabulary, so they reuse
/// the same localized labels (see JobHeaderSection._statusLabel).
String assignmentStatusLabel(AppLocalizations loc, String status) {
  switch (status) {
    case 'attached':
      return loc.statusAttached;
    case 'in_progress':
      return loc.statusInProgress;
    case 'proof_uploaded':
      return loc.statusProofUploaded;
    case 'completed':
      return loc.statusCompleted;
    case 'cancelled':
      return loc.statusCancelled;
    default:
      return status.replaceAll('_', ' ');
  }
}

/// Hirer's headcount editor. Resolves to the chosen number, or null when the
/// dialog is dismissed / the value is unchanged.
///
/// [min] is the floor the stepper refuses to go below — callers pass the
/// job's filled count so a 2-of-3 job cannot be lowered to 1 (the backend
/// rejects that with a 400).
Future<int?> showWorkersNeededDialog(
  BuildContext context, {
  required int current,
  int min = 1,
  int max = 20,
}) async {
  final loc = AppLocalizations.of(context);
  final floor = min.clamp(1, max);
  int value = current.clamp(floor, max);
  final picked = await showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(loc.workersNeededDialogTitle),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filledTonal(
              key: const Key('workers-needed-minus'),
              onPressed: value > floor ? () => setState(() => value--) : null,
              icon: const Icon(Icons.remove),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text('$value',
                  style: const TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 22,
                      fontWeight: FontWeight.w700)),
            ),
            IconButton.filledTonal(
              key: const Key('workers-needed-plus'),
              onPressed: value < max ? () => setState(() => value++) : null,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(loc.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(value),
            child: Text(loc.commonSave),
          ),
        ],
      ),
    ),
  );
  if (picked == null || picked == current) return null;
  return picked;
}
