import 'package:flutter/material.dart';

import '../../core/l10n.dart';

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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.tertiary.withValues(alpha: 0.3)),
      ),
      child:
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration:
                BoxDecoration(color: scheme.tertiary, shape: BoxShape.circle),
            child: Icon(Icons.hourglass_top_outlined,
                color: scheme.onTertiary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text(L10n.t(context, 'awaiting_response'),
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600)),
              Text(workerName,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Text(L10n.t(context, 'awaiting_response_help'),
            style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(44)),
              onPressed: onChat,
              icon: const Icon(Icons.chat_bubble_outline),
              label: Text(L10n.t(context, 'chat')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44)),
              onPressed: busy ? null : onRescind,
              icon: const Icon(Icons.close),
              label: Text(L10n.t(context, 'rescind_offer')),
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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.primary.withValues(alpha: 0.78)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child:
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: scheme.onPrimary.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.handshake_outlined,
                color: scheme.onPrimary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(L10n.t(context, 'youve_been_offered'),
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: scheme.onPrimary)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(L10n.t(context, 'accept_lock_in'),
            style: TextStyle(
                fontSize: 12,
                color: scheme.onPrimary.withValues(alpha: 0.85))),
        const SizedBox(height: 4),
        Text('• ${L10n.t(context, 'one_active_job_note')}',
            style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: scheme.onPrimary.withValues(alpha: 0.75))),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.onPrimary,
                foregroundColor: scheme.primary,
                minimumSize: const Size.fromHeight(46),
              ),
              onPressed: busy ? null : onAccept,
              icon: const Icon(Icons.check),
              label: Text(L10n.t(context, 'accept')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.onPrimary,
                side: BorderSide(
                    color: scheme.onPrimary.withValues(alpha: 0.5)),
                minimumSize: const Size.fromHeight(46),
              ),
              onPressed: busy ? null : onDecline,
              icon: const Icon(Icons.close),
              label: Text(L10n.t(context, 'decline')),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        TextButton.icon(
          style: TextButton.styleFrom(
              foregroundColor: scheme.onPrimary,
              minimumSize: const Size.fromHeight(36)),
          onPressed: onChat,
          icon: const Icon(Icons.chat_bubble_outline, size: 18),
          label: Text(L10n.t(context, 'chat_with_hirer')),
        ),
      ]),
    );
  }
}
