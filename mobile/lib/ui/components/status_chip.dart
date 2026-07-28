import 'package:flutter/material.dart';

import '../tokens.dart';

/// Pill chip for a job status, colored by the single shared status map
/// (AppTokens.jobStatusColor). Replaces the divergent per-screen maps.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, this.label});

  /// Raw backend status value, e.g. 'in_progress' — drives the color.
  final String status;

  /// Localized display text; falls back to the humanised raw status.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = AppTokens.of(context).jobStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Text(
        label ?? status.replaceAll('_', ' '),
        style: TextStyle(
          fontFamily: 'Manrope',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          fontVariations: const [FontVariation('wght', 700)],
          color: c,
        ),
      ),
    );
  }
}
