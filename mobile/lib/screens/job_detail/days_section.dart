import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../models/job.dart';
import '../../ui/components/app_button.dart';
import '../../ui/components/glass_card.dart';
import '../../ui/motion.dart';
import '../../ui/tokens.dart';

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
    this.isDayBusy,
  });

  final List<JobDay> days;
  final bool isWorker;
  final bool isHirer;
  final bool busy;
  final void Function(JobDay day) onUpload;
  final void Function(JobDay day) onMarkDone;
  final void Function(JobDay day) onConfirm;

  /// Per-day busy override (Task 13 per-action granularity). When provided,
  /// takes precedence over [busy] for that specific day's action controls.
  final bool Function(JobDay day)? isDayBusy;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(loc.jobDetailWorkDays,
            style: TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: t.textPrimary)),
        const SizedBox(height: 8),
        ...days.map((d) => _DayTile(
              day: d,
              isWorker: isWorker,
              isHirer: isHirer,
              busy: isDayBusy?.call(d) ?? busy,
              onUpload: () => onUpload(d),
              onMarkDone: () => onMarkDone(d),
              onConfirm: () => onConfirm(d),
            )),
      ],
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
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final statusColor = t.jobStatusColor(day.status);

    Widget? action;
    if (isWorker && day.status == 'pending') {
      action = PopupMenuButton<String>(
        enabled: !busy,
        tooltip: loc.jobDetailDaySubmit,
        onSelected: (v) => v == 'upload' ? onUpload() : onMarkDone(),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'done',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.check_circle_outline, color: t.success),
              title: Text(loc.jobDetailDayMarkDone),
            ),
          ),
          PopupMenuItem(
            value: 'upload',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.camera_alt_outlined, color: t.primary),
              title: Text(loc.jobDetailDayUploadPhoto),
            ),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(loc.jobDetailDaySubmit,
                style: TextStyle(
                    fontFamily: 'Manrope',
                    color: t.primary,
                    fontWeight: FontWeight.w600)),
            Icon(Icons.arrow_drop_down, color: t.primary),
          ]),
        ),
      );
    } else if (isHirer && day.awaitingConfirm) {
      action = SizedBox(
        width: 104,
        child: AppButton.primary(
          label: loc.jobDetailDayConfirm,
          onPressed: busy ? null : onConfirm,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(color: statusColor.withValues(alpha: 0.35)),
            ),
            child: Center(
              child: Text(
                '${day.dayIndex}',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc.jobDetailDayLabel(day.dayIndex),
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: t.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                AnimatedSwitcher(
                  duration: AppMotion.base,
                  child: Text(
                    _dayStatusLabel(loc, day.status),
                    key: ValueKey(day.status),
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (action != null) action,
        ]),
      ),
    );
  }

  /// Localizes JobDay.status (see jobs/models.py JobDay.Status). Mirrors
  /// JobHeaderSection._statusLabel's pattern for the job-level status set.
  String _dayStatusLabel(AppLocalizations loc, String status) {
    switch (status) {
      case 'pending':
        return loc.dayStatusPending;
      case 'proof_uploaded':
        return loc.dayStatusProofUploaded;
      case 'confirmed':
        return loc.dayStatusConfirmed;
      case 'released':
        return loc.dayStatusReleased;
      default:
        return status.replaceAll('_', ' ');
    }
  }
}
