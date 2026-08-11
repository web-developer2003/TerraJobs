import 'package:flutter/material.dart';

import '../l10n/gen/app_localizations.dart';
import '../models/job.dart';
import '../ui/components/status_chip.dart';
import '../ui/tokens.dart';
import '../core/format.dart';

class JobCard extends StatelessWidget {
  const JobCard({
    super.key,
    required this.job,
    required this.onTap,
    this.showApplicants = false,
  });
  final Job job;
  final VoidCallback onTap;

  /// Whether to surface the applicant count. This card renders in lists for
  /// both roles, and the count only means something to the hirer who owns
  /// the posting — a worker seeing "1 applicant" on their own job is noise.
  final bool showApplicants;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;

    return Hero(
      tag: 'job-${job.id}',
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              // Translucent fill — NO BackdropFilter (perf budget §2.5)
              color: t.surface,
              borderRadius: const BorderRadius.all(Radius.circular(16)),
              border: Border.all(color: t.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title row + status chip
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        job.title,
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          fontVariations: const [FontVariation('wght', 700)],
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusChip(
                      status: job.status,
                      label: _localizedStatus(loc, job.status),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Location + days row
                Row(
                  children: [
                    Icon(Icons.place_outlined, size: 14, color: t.textMuted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${job.city}${job.district.isNotEmpty ? ', ${job.district}' : ''}',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          fontVariations: const [FontVariation('wght', 500)],
                          color: t.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.calendar_today_outlined,
                        size: 14, color: t.textMuted),
                    const SizedBox(width: 4),
                    Text(
                      formatDays(job.days, lang),
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        fontVariations: const [FontVariation('wght', 500)],
                        color: t.textSecondary,
                      ),
                    ),
                  ],
                ),
                // Pay row — only when dailyRate present
                if (job.dailyRate != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.payments_outlined,
                          size: 14, color: t.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        loc.jobCardPayPerDay(formatSom(job.dailyRate!, lang)),
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontVariations: const [FontVariation('wght', 600)],
                          color: t.primary,
                        ),
                      ),
                    ],
                  ),
                ],
                // Estimated budget row — only when set by the hirer
                if (job.estimatedBudget != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.request_quote_outlined,
                          size: 14, color: t.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        loc.jobBudgetLabel(
                            formatSom(job.estimatedBudget!, lang)),
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontVariations: const [FontVariation('wght', 600)],
                          color: t.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
                // Category chip row
                if (job.category != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: t.primary.withValues(alpha: 0.10),
                      borderRadius:
                          const BorderRadius.all(Radius.circular(999)),
                      border:
                          Border.all(color: t.primary.withValues(alpha: 0.22)),
                    ),
                    child: Text(
                      job.category!.name,
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        fontVariations: const [FontVariation('wght', 600)],
                        color: t.primary,
                      ),
                    ),
                  ),
                ],
                // Applicant count — hirer-facing info, only when > 0
                if (showApplicants && job.applicationsCount > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    loc.jobCardApplicants(job.applicationsCount),
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      fontVariations: const [FontVariation('wght', 500)],
                      color: t.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _localizedStatus(AppLocalizations loc, String status) {
    switch (status) {
      case 'posted':
        return loc.statusPosted;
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
      case 'disputed':
        return loc.statusDisputed;
      case 'expired':
        return loc.statusExpired;
      default:
        return status.replaceAll('_', ' ');
    }
  }
}
