import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../ui/components/app_button.dart';
import '../../ui/components/confirm_dialog.dart';
import '../../ui/components/glass_card.dart';
import '../../ui/tokens.dart';

/// Hirer side: offer is pending worker response.
class HirerOfferAwaitingCard extends StatelessWidget {
  const HirerOfferAwaitingCard({
    super.key,
    required this.workerName,
    required this.busy,
    required this.onRescind,
    required this.onChat,
  });
  final String workerName;
  final bool busy;
  final VoidCallback onRescind;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);

    Future<void> confirmAndRescind() async {
      final confirmed = await showConfirmDialog(
        context,
        title: loc.jobDetailRescindConfirmTitle,
        body: loc.jobDetailRescindConfirmBody,
        confirmLabel: loc.jobDetailRescindConfirmLabel,
        cancelLabel: loc.jobDetailRescindConfirmCancel,
        destructive: true,
      );
      if (confirmed) onRescind();
    }

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: t.warning.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.hourglass_top_outlined,
                color: t.warning, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text(loc.jobDetailAwaitingResponse,
                  style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: t.textSecondary)),
              Text(workerName,
                  style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: t.textPrimary)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Text(loc.jobDetailAwaitingResponseHelp,
            style: TextStyle(
                fontFamily: 'Manrope', fontSize: 12, color: t.textSecondary)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: AppButton.secondary(
              label: loc.jobDetailChat,
              icon: Icons.chat_bubble_outline,
              onPressed: onChat,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AppButton.secondary(
              label: loc.jobDetailRescindOffer,
              icon: Icons.close,
              onPressed: busy ? null : confirmAndRescind,
            ),
          ),
        ]),
      ]),
    );
  }
}

/// Worker side: they received an offer and can accept/decline.
class WorkerOfferCard extends StatelessWidget {
  const WorkerOfferCard({
    super.key,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
    required this.onChat,
  });
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: t.primary.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child:
                Icon(Icons.handshake_outlined, color: t.primary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(loc.jobDetailYouveBeenOffered,
                style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: t.textPrimary)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(loc.jobDetailAcceptLockIn,
            style: TextStyle(
                fontFamily: 'Manrope', fontSize: 12, color: t.textSecondary)),
        const SizedBox(height: 4),
        Text('• ${loc.jobDetailOneActiveJobNote}',
            style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: t.textMuted)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: AppButton.primary(
              label: loc.jobDetailAccept,
              icon: Icons.check,
              loading: busy,
              onPressed: busy ? null : onAccept,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AppButton.secondary(
              label: loc.jobDetailDecline,
              icon: Icons.close,
              onPressed: busy ? null : onDecline,
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Center(
          child: TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: t.primary),
            onPressed: onChat,
            icon: const Icon(Icons.chat_bubble_outline, size: 18),
            label: Text(loc.jobDetailChatWithHirer),
          ),
        ),
      ]),
    );
  }
}
