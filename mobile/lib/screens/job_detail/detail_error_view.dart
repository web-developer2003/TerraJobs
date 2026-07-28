import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../ui/components/app_button.dart';
import '../../ui/tokens.dart';

class DetailErrorView extends StatelessWidget {
  const DetailErrorView(
      {super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.cloud_off_outlined, size: 52, color: t.danger),
          const SizedBox(height: 12),
          Text(loc.jobDetailErrorTitle,
              style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: t.textPrimary)),
          const SizedBox(height: 8),
          SelectableText(message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: t.textSecondary)),
          const SizedBox(height: 20),
          SizedBox(
            width: 180,
            child: AppButton.primary(
              label: loc.jobDetailRetry,
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
          ),
        ],
      ),
    );
  }
}
