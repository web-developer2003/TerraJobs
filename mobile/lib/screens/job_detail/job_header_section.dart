import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../models/job.dart';
import '../../ui/components/glass_card.dart';
import '../../ui/components/status_chip.dart';
import '../../ui/tokens.dart';

class JobHeaderSection extends StatelessWidget {
  const JobHeaderSection({super.key, required this.job});
  final Job job;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;

    return Hero(
      tag: 'job-${job.id}',
      child: GlassCard(
        blur: true, // Static hero surface — blur allowed (spec §2.5)
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    job.title,
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      fontVariations: const [FontVariation('wght', 800)],
                      color: t.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(
                  status: job.status,
                  label: _statusLabel(loc, job.status),
                ),
              ],
            ),
            if (job.category != null) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: t.primary.withValues(alpha: 0.10),
                  borderRadius: const BorderRadius.all(Radius.circular(999)),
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
            const SizedBox(height: 14),
            Text(
              job.description,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: t.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 14),
            _infoRow(context, t, Icons.place_outlined,
                '${job.city}${job.district.isNotEmpty ? ', ${job.district}' : ''}'),
            if (job.address.isNotEmpty)
              _infoRow(context, t, Icons.home_outlined, job.address),
            _infoRow(context, t, Icons.calendar_today_outlined,
                formatDays(job.days, lang)),
            if (job.estimatedBudget != null)
              _infoRow(
                  context,
                  t,
                  Icons.request_quote_outlined,
                  loc.jobBudgetLabel(formatSom(job.estimatedBudget!, lang))),
            if (job.dailyRate != null)
              _infoRow(
                  context,
                  t,
                  Icons.payments_outlined,
                  loc.jobDetailPayPerDay(formatSom(job.dailyRate!, lang))),
            if (job.commissionTotal != null)
              _infoRow(
                  context,
                  t,
                  Icons.account_balance_wallet_outlined,
                  loc.jobDetailCommissionTotal(
                      formatSom(job.commissionTotal!, lang))),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(
    BuildContext context,
    AppTokens t,
    IconData icon,
    String text,
  ) =>
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Icon(icon, size: 14, color: t.textMuted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                fontVariations: const [FontVariation('wght', 500)],
                color: t.textSecondary,
              ),
            ),
          ),
        ]),
      );

  String _statusLabel(AppLocalizations loc, String status) {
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
