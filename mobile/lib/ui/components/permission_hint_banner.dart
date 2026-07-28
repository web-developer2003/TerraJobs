import 'package:flutter/material.dart';

import '../tokens.dart';
import 'glass_card.dart';

/// Dismissible inline hint shown when notification permission was denied,
/// so the user understands why offers/messages/status updates stop
/// arriving. Persistent — unlike [AppBanners], it does not auto-dismiss;
/// only the close button clears it (session-scoped, spec §6.1: a real
/// Settings toggle is Phase-later).
class PermissionHintBanner extends StatelessWidget {
  const PermissionHintBanner({
    super.key,
    required this.title,
    required this.body,
    required this.dismissLabel,
    required this.onDismiss,
  });

  final String title;
  final String body;
  final String dismissLabel;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: GlassCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.notifications_off_outlined, color: t.warning, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(body,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: t.textSecondary)),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              tooltip: dismissLabel,
              onPressed: onDismiss,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ),
      ),
    );
  }
}
