import 'package:flutter/material.dart';

import '../tokens.dart';

/// Confirmation dialog required before destructive actions (Cancel job,
/// Rescind offer — spec §2.3). Resolves to true ONLY when [confirmLabel]
/// is tapped; cancel and barrier-dismiss both resolve to false. All strings
/// come from the caller.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
}) async {
  final t = AppTokens.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(cancelLabel, style: TextStyle(color: t.textSecondary)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            // The global FilledButton theme is full-width; dialogs need
            // intrinsic width.
            minimumSize: const Size(0, 44),
            backgroundColor: destructive ? t.danger : t.primary,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
