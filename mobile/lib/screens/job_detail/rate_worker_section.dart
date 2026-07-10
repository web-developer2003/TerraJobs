import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_exception.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../providers/reviews_provider.dart';
import '../../ui/components/app_banner.dart';
import '../../ui/components/app_button.dart';
import '../../ui/components/app_text_field.dart';
import '../../ui/components/glass_card.dart';
import '../../ui/tokens.dart';

/// Hirer-facing call-to-action on a COMPLETED job's detail screen (Phase F
/// task F3): "rate the worker". [mandatory] mirrors
/// `ConfigProvider.ratingRequired` — the server cannot force a rating (LOCKED
/// contract #6), so this is purely a client-side prominence bump (accent
/// border/icon + a stricter hint) rather than an actual block.
class RateWorkerSection extends StatelessWidget {
  const RateWorkerSection({
    super.key,
    required this.workerName,
    required this.mandatory,
    required this.onRate,
  });

  final String workerName;
  final bool mandatory;
  final VoidCallback onRate;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final accent = mandatory ? t.warning : t.primary;

    return Container(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: mandatory ? Border.all(color: accent, width: 1.5) : null,
      ),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.star_rounded, color: accent, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(loc.rateWorkerTitle(workerName),
                  style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: t.textPrimary)),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            mandatory ? loc.ratingRequiredHint : loc.rateWorkerBody,
            style: TextStyle(
                fontFamily: 'Manrope', fontSize: 12, color: t.textSecondary),
          ),
          const SizedBox(height: 14),
          AppButton.primary(
            label: loc.rateWorkerCta,
            icon: Icons.star_rounded,
            onPressed: onRate,
          ),
        ]),
      ),
    );
  }
}

/// Modal bottom sheet: 1-5 star selector + optional comment + submit.
///
/// Resolves `true` when the prompt should be dismissed for good (a
/// successful submit, OR a duplicate-review rejection — from the caller's
/// point of view both mean "there is nothing left to rate"); `false`/`null`
/// if the user backs out without submitting.
Future<bool?> showRateWorkerSheet(
  BuildContext context, {
  required int jobId,
  required int subjectUserId,
  required String workerName,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _RateWorkerSheet(
      jobId: jobId,
      subjectUserId: subjectUserId,
      workerName: workerName,
    ),
  );
}

class _RateWorkerSheet extends StatefulWidget {
  const _RateWorkerSheet({
    required this.jobId,
    required this.subjectUserId,
    required this.workerName,
  });

  final int jobId;
  final int subjectUserId;
  final String workerName;

  @override
  State<_RateWorkerSheet> createState() => _RateWorkerSheetState();
}

class _RateWorkerSheetState extends State<_RateWorkerSheet> {
  int _rating = 0;
  final _commentController = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating == 0 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final loc = AppLocalizations.of(context);
    try {
      await context.read<ReviewsProvider>().submitReview(
            jobId: widget.jobId,
            subjectUserId: widget.subjectUserId,
            rating: _rating,
            comment: _commentController.text.trim(),
          );
      if (!mounted) return;
      AppBanners.show(title: loc.ratingThanks);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      // The server rejects a second review for the same (job, author,
      // subject) triple as a 400 — that isn't actionable by the user, so
      // treat it as "already rated" and close the sheet as done instead of
      // showing a scary inline error.
      if (e is ApiException && e.statusCode == 400) {
        AppBanners.show(title: loc.ratingAlready);
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _error = e is ApiException ? e.message : loc.commonError;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        decoration: BoxDecoration(
          color: t.surfaceStrong,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(loc.rateWorkerTitle(widget.workerName),
                style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: t.textPrimary)),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (i) {
                final filled = i < _rating;
                return IconButton(
                  onPressed:
                      _busy ? null : () => setState(() => _rating = i + 1),
                  icon: Icon(
                    filled ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 36,
                    color: filled ? t.warning : t.textMuted,
                  ),
                );
              }),
            ),
            const SizedBox(height: 8),
            AppTextField(
              controller: _commentController,
              label: loc.ratingComment,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: t.danger, fontSize: 13)),
            ],
            const SizedBox(height: 16),
            AppButton.primary(
              label: loc.ratingSubmit,
              loading: _busy,
              onPressed: _rating == 0 || _busy ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
