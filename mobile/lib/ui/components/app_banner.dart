import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/app_keys.dart';
import '../motion.dart';
import '../tokens.dart';

/// Context-free top-drop glass banner service (replaces the SnackBar hack in
/// NotificationsProvider). Rendered into the root navigator's [Overlay] via
/// the global [navigatorKey], so providers can call it without a context.
///
/// Semantics: slide+fade in, auto-dismiss after 4s, swipe-up to dismiss,
/// dedup by [show]'s `id`, queue depth 1 (newest replaces current).
/// BackdropFilter is allowed here — banners are inside the blur budget
/// (spec §2.5).
class AppBanners {
  AppBanners._();

  static OverlayEntry? _entry;
  static String? _currentId;

  /// Tracks which entries have already been removed so removal is idempotent.
  /// Pruned on each show(): only the just-replaced entry is retained, since
  /// only it can still receive a late dismiss-timer callback.
  static final Set<OverlayEntry> _removed = {};

  static void show({
    required String title,
    String? body,
    String? actionLabel,
    VoidCallback? onAction,
    String? id,
  }) {
    final overlay = navigatorKey.currentState?.overlay;
    if (overlay == null) return;

    // Dedup: the same id while its banner is still visible is a no-op
    // (single dedup point for WS + FCM foreground duplicates, spec §6.1).
    if (id != null && _entry != null && id == _currentId) return;

    // Queue depth 1: the newest banner replaces whatever is showing.
    // Use the idempotent helper so a pending dismiss timer on the old
    // entry can never call remove() a second time on it.
    final replaced = _entry;
    _safeRemove(replaced);
    _removed.removeWhere((e) => !identical(e, replaced));
    _entry = null;
    _currentId = id;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _AppBannerView(
        title: title,
        body: body,
        actionLabel: actionLabel,
        onAction: onAction,
        onClosed: () {
          if (identical(_entry, entry)) {
            _entry = null;
            _currentId = null;
          }
          _safeRemove(entry);
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  /// Removes [entry] from its overlay exactly once, regardless of how many
  /// times it is called. Subsequent calls for the same entry are no-ops.
  static void _safeRemove(OverlayEntry? entry) {
    if (entry == null) return;
    if (!_removed.add(entry)) return; // add() returns false if already present
    entry.remove();
  }

  /// Forget the current entry WITHOUT touching the (possibly already
  /// disposed) overlay. Call from setUp in widget tests.
  @visibleForTesting
  static void resetForTest() {
    _entry = null;
    _currentId = null;
    _removed.clear();
  }

  @visibleForTesting
  static int get removedEntryCountForTest => _removed.length;
}

class _AppBannerView extends StatefulWidget {
  const _AppBannerView({
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    required this.onClosed,
  });

  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onClosed;

  @override
  State<_AppBannerView> createState() => _AppBannerViewState();
}

class _AppBannerViewState extends State<_AppBannerView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.base,
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, -1.2),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _controller, curve: AppMotion.curve));

  Timer? _autoDismiss;
  Timer? _dismissAnim;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _autoDismiss = Timer(const Duration(seconds: 4), _close);
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    _autoDismiss?.cancel();
    _controller.reverse();
    _dismissAnim = Timer(AppMotion.base, () {
      if (mounted) widget.onClosed();
    });
  }

  @override
  void dispose() {
    _autoDismiss?.cancel();
    _dismissAnim?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final theme = Theme.of(context);
    return Positioned(
      top: 0,
      left: 12,
      right: 12,
      child: SafeArea(
        child: SlideTransition(
          position: _slide,
          child: FadeTransition(
            opacity: _controller,
            child: GestureDetector(
              onVerticalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0) < -100) _close();
              },
              child: Material(
                color: Colors.transparent,
                child: ClipRRect(
                  borderRadius: const BorderRadius.all(Radius.circular(16)),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                      decoration: BoxDecoration(
                        color: t.surfaceStrong,
                        borderRadius:
                            const BorderRadius.all(Radius.circular(16)),
                        border: Border.all(color: t.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.title,
                                  style: theme.textTheme.titleSmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (widget.body != null)
                                  Text(
                                    widget.body!,
                                    style: theme.textTheme.bodySmall,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                          if (widget.actionLabel != null)
                            TextButton(
                              onPressed: () {
                                widget.onAction?.call();
                                _close();
                              },
                              child: Text(
                                widget.actionLabel!,
                                style: TextStyle(color: t.primary),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
