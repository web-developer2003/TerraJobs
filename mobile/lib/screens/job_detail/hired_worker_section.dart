import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../models/user.dart';
import '../../ui/components/glass_card.dart';
import '../../ui/tokens.dart';

class HiredWorkerSection extends StatelessWidget {
  const HiredWorkerSection({super.key, required this.worker});
  final WorkerProfile worker;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final name = worker.fullName.isNotEmpty ? worker.fullName : worker.phone;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(loc.jobDetailHiredWorker,
            style: TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: t.textPrimary)),
        const SizedBox(height: 8),
        GlassCard(
          child: Row(children: [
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
                    Icon(Icons.star_rounded, size: 14, color: t.warning),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Text(
                        loc.jobDetailApplicantMeta(
                          worker.ratingAvg.toStringAsFixed(1),
                          worker.jobsCompleted,
                          formatSom(worker.dailyRate, lang),
                        ),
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
          ]),
        ),
      ],
    );
  }
}
