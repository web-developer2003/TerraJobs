import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../models/job.dart';
import '../../ui/components/app_button.dart';
import '../../ui/components/glass_card.dart';
import '../../ui/tokens.dart';

class ApplicantsSection extends StatelessWidget {
  const ApplicantsSection({
    super.key,
    required this.apps,
    required this.busy,
    required this.onTap,
    required this.onOffer,
    this.offeredApplication,
    this.offeredWorkerIds = const <int>{},
    this.canOffer = true,
    this.slotsRemaining,
    this.onChat,
    this.isOfferBusy,
  });

  final List<JobApplication> apps;
  final bool busy;

  /// LEGACY single-offer map (`offered_application`) — still honored so an
  /// older backend keeps marking its one offered applicant.
  final Map<String, dynamic>? offeredApplication;

  /// Worker ids with an OPEN offer right now. A multi-worker job can have
  /// several at once (`open_offers`), so this — not [offeredApplication] —
  /// decides which applicants show the "Offered" chip.
  final Set<int> offeredWorkerIds;

  /// Whether more offers may still be made (i.e. `slotsRemaining > 0`).
  /// When false the Offer buttons disappear: every slot is spoken for.
  final bool canOffer;

  /// Optional headcount hint rendered under the header.
  final int? slotsRemaining;

  final void Function(JobApplication app) onTap;
  final void Function(JobApplication app) onOffer;
  final void Function(JobApplication app)? onChat;

  /// Per-applicant busy override (Task 13 per-action granularity).
  final bool Function(JobApplication app)? isOfferBusy;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(loc.jobDetailApplicants(apps.length),
            style: TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: t.textPrimary)),
        if (slotsRemaining != null) ...[
          const SizedBox(height: 4),
          Text(
            slotsRemaining! > 0
                ? loc.offerMoreWorkers(slotsRemaining!)
                : loc.crewAllSlotsFilled,
            style: TextStyle(
                fontFamily: 'Manrope', fontSize: 12, color: t.textSecondary),
          ),
        ],
        const SizedBox(height: 8),
        if (apps.isEmpty)
          Text(loc.jobDetailNoApplicants,
              style: TextStyle(
                  fontFamily: 'Manrope', fontSize: 13, color: t.textSecondary))
        else
          ...apps.map((a) => _ApplicantTile(
                app: a,
                busy: isOfferBusy?.call(a) ?? busy,
                isOffered: _isOffered(a),
                canOffer: canOffer,
                onTap: () => onTap(a),
                onOffer: a.worker == null ? null : () => onOffer(a),
                onChat: a.worker?.userId == null
                    ? null
                    : () => onChat?.call(a),
              )),
      ],
    );
  }

  bool _isOffered(JobApplication a) {
    final workerId = a.worker?.id;
    if (workerId == null) return false;
    return offeredWorkerIds.contains(workerId) ||
        offeredApplication?['worker_id'] == workerId;
  }
}

class _ApplicantTile extends StatelessWidget {
  const _ApplicantTile({
    required this.app,
    required this.busy,
    required this.isOffered,
    required this.onTap,
    required this.onOffer,
    this.canOffer = true,
    this.onChat,
  });

  final JobApplication app;
  final bool busy;
  final bool isOffered;
  final bool canOffer;
  final VoidCallback onTap;
  final VoidCallback? onOffer;
  final VoidCallback? onChat;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final w = app.worker;
    final name =
        w?.fullName.isNotEmpty == true ? w!.fullName : (w?.phone ?? '—');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: t.primary.withValues(alpha: 0.14),
                child: Icon(Icons.person, color: t.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(name,
                            style: TextStyle(
                                fontFamily: 'Manrope',
                                fontWeight: FontWeight.w700,
                                color: t.textPrimary)),
                      ),
                      if (isOffered)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: t.primary.withValues(alpha: 0.14),
                              borderRadius: const BorderRadius.all(
                                  Radius.circular(999)),
                            ),
                            child: Text(loc.jobDetailOffered,
                                style: TextStyle(
                                    fontFamily: 'Manrope',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: t.primary)),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 2),
                    Row(children: [
                      Icon(Icons.star_rounded, size: 13, color: t.warning),
                      const SizedBox(width: 2),
                      Expanded(
                        child: Text(
                          loc.jobDetailApplicantMeta(
                            (w?.ratingAvg ?? 0).toStringAsFixed(1),
                            w?.jobsCompleted ?? 0,
                            formatSom(w?.dailyRate ?? 0, lang),
                          ),
                          style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 12,
                              color: t.textSecondary),
                        ),
                      ),
                    ]),
                    if (app.message.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('"${app.message}"',
                            style: TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                color: t.textSecondary)),
                      ),
                  ],
                ),
              ),
              if (onChat != null)
                IconButton(
                    tooltip: loc.jobDetailChat,
                    icon: Icon(Icons.chat_bubble_outline, color: t.primary),
                    onPressed: onChat),
              if (!isOffered && canOffer && onOffer != null)
                SizedBox(
                  width: 96,
                  child: AppButton.primary(
                    label: loc.jobDetailOffer,
                    onPressed: busy ? null : onOffer,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
