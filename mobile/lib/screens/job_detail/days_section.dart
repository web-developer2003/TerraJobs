import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../models/job.dart';
import '../../ui/components/app_button.dart';
import '../../ui/components/glass_card.dart';
import '../../ui/components/network_image_box.dart';
import '../../ui/motion.dart';
import '../../ui/tokens.dart';

class DaysSection extends StatelessWidget {
  const DaysSection({
    super.key,
    required this.days,
    required this.isWorker,
    required this.isHirer,
    required this.busy,
    required this.onUpload,
    required this.onMarkDone,
    required this.onConfirm,
    required this.proofRequired,
    this.isDayBusy,
    this.title,
  });

  /// Section header. Defaults to the generic "Work days"; a crew job passes
  /// one section PER hired worker, each titled with that worker's name.
  final String? title;

  final List<JobDay> days;
  final bool isWorker;
  final bool isHirer;
  final bool busy;

  /// Mirrors `GET /api/config/ -> proof_required`. When set, the API refuses
  /// mark-done until the day has a proof photo, so offering the action first
  /// just produces a failed request.
  final bool proofRequired;
  final void Function(JobDay day) onUpload;
  final void Function(JobDay day) onMarkDone;
  final void Function(JobDay day) onConfirm;

  /// Per-day busy override (Task 13 per-action granularity). When provided,
  /// takes precedence over [busy] for that specific day's action controls.
  final bool Function(JobDay day)? isDayBusy;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title ?? loc.jobDetailWorkDays,
            style: TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: t.textPrimary)),
        const SizedBox(height: 8),
        ...days.map((d) => _DayTile(
              day: d,
              isWorker: isWorker,
              isHirer: isHirer,
              busy: isDayBusy?.call(d) ?? busy,
              onUpload: () => onUpload(d),
              onMarkDone: () => onMarkDone(d),
              onConfirm: () => onConfirm(d),
              proofRequired: proofRequired,
            )),
      ],
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.day,
    required this.isWorker,
    required this.isHirer,
    required this.busy,
    required this.onUpload,
    required this.onMarkDone,
    required this.onConfirm,
    required this.proofRequired,
  });
  final JobDay day;
  final bool isWorker;
  final bool isHirer;
  final bool busy;
  final VoidCallback onUpload;
  final VoidCallback onMarkDone;
  final VoidCallback onConfirm;
  final bool proofRequired;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final statusColor = t.jobStatusColor(day.status);

    Widget? action;
    if (isWorker && day.status == 'pending') {
      action = PopupMenuButton<String>(
        enabled: !busy,
        tooltip: loc.jobDetailDaySubmit,
        onSelected: (v) => v == 'upload' ? onUpload() : onMarkDone(),
        itemBuilder: (_) => [
          // Disabled until a proof photo exists, when the platform requires
          // one — the API rejects mark-done outright in that state.
          PopupMenuItem(
            value: 'done',
            enabled: !proofRequired || day.photos.isNotEmpty,
            child: ListTile(
              dense: true,
              enabled: !proofRequired || day.photos.isNotEmpty,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.check_circle_outline, color: t.success),
              title: Text(loc.jobDetailDayMarkDone),
              subtitle: proofRequired && day.photos.isEmpty
                  ? Text(loc.jobDetailDayUploadPhoto)
                  : null,
            ),
          ),
          PopupMenuItem(
            value: 'upload',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.camera_alt_outlined, color: t.primary),
              title: Text(loc.jobDetailDayUploadPhoto),
            ),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(loc.jobDetailDaySubmit,
                style: TextStyle(
                    fontFamily: 'Manrope',
                    color: t.primary,
                    fontWeight: FontWeight.w600)),
            Icon(Icons.arrow_drop_down, color: t.primary),
          ]),
        ),
      );
    } else if (isHirer && day.awaitingConfirm) {
      action = SizedBox(
        width: 104,
        child: AppButton.primary(
          label: loc.jobDetailDayConfirm,
          onPressed: busy ? null : onConfirm,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border:
                      Border.all(color: statusColor.withValues(alpha: 0.35)),
                ),
                child: Center(
                  child: Text(
                    '${day.dayIndex}',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loc.jobDetailDayLabel(day.dayIndex),
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: t.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    AnimatedSwitcher(
                      duration: AppMotion.base,
                      child: Text(
                        _dayStatusLabel(loc, day.status),
                        key: ValueKey(day.status),
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (action != null) action,
            ]),
            if (day.photos.isNotEmpty) ...[
              const SizedBox(height: 12),
              _ProofPhotoRow(photos: day.photos),
            ],
          ],
        ),
      ),
    );
  }

  /// Localizes JobDay.status (see jobs/models.py JobDay.Status). Mirrors
  /// JobHeaderSection._statusLabel's pattern for the job-level status set.
  String _dayStatusLabel(AppLocalizations loc, String status) {
    switch (status) {
      case 'pending':
        return loc.dayStatusPending;
      case 'proof_uploaded':
        return loc.dayStatusProofUploaded;
      case 'confirmed':
        return loc.dayStatusConfirmed;
      case 'released':
        return loc.dayStatusReleased;
      default:
        return status.replaceAll('_', ' ');
    }
  }
}

/// Horizontal strip of proof-photo thumbnails for one work day. Tapping a
/// thumbnail opens [_PhotoGalleryView] for a full-screen, swipeable,
/// pinch-to-zoom view starting on that photo.
class _ProofPhotoRow extends StatelessWidget {
  const _ProofPhotoRow({required this.photos});
  final List<JobPhoto> photos;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: photos.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) => GestureDetector(
          onTap: () => showDialog(
            context: context,
            builder: (_) => _PhotoGalleryView(photos: photos, initialIndex: i),
          ),
          child: NetworkImageBox(url: photos[i].image, size: 64),
        ),
      ),
    );
  }
}

/// Full-screen proof-photo viewer: swipe between a day's photos,
/// pinch/double-tap-drag to zoom (via [InteractiveViewer]), and read the
/// caption (if any) for the currently-shown photo.
class _PhotoGalleryView extends StatefulWidget {
  const _PhotoGalleryView({required this.photos, required this.initialIndex});
  final List<JobPhoto> photos;
  final int initialIndex;

  @override
  State<_PhotoGalleryView> createState() => _PhotoGalleryViewState();
}

class _PhotoGalleryViewState extends State<_PhotoGalleryView> {
  late final PageController _controller =
      PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final caption = widget.photos[_index].caption;
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.photos.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) => InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Center(
                child: Image.network(
                  widget.photos[i].image,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.white70),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) => const Center(
                    child: Icon(Icons.broken_image_outlined,
                        color: Colors.white54, size: 64),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: SafeArea(
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
          if (caption != null && caption.isNotEmpty)
            Positioned(
              left: 24,
              right: 24,
              bottom: 24,
              child: SafeArea(
                top: false,
                child: Text(
                  caption,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
