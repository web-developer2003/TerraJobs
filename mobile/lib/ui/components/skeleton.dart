import 'package:flutter/material.dart';

import '../tokens.dart';

/// Placeholder shape with an in-house shimmer sweep (no shimmer package).
class Skeleton extends StatelessWidget {
  const Skeleton.box({super.key, this.width, this.height = 64, this.radius = 12});

  const Skeleton.line({super.key, this.width, this.height = 12, this.radius = 6});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return ShimmerSweep(
      child: Container(
        width: width ?? double.infinity,
        height: height,
        decoration: BoxDecoration(
          color: t.textMuted.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

/// A non-scrollable column of skeleton boxes sized like a list.
class SkeletonList extends StatelessWidget {
  const SkeletonList({
    super.key,
    this.itemCount = 6,
    this.itemHeight = 84,
    this.shrinkWrap = false,
  });

  final int itemCount;
  final double itemHeight;

  /// When true, sizes the internal ListView to its content (and disables
  /// its own scrolling) instead of expanding to fill the viewport. Set
  /// this when embedding SkeletonList as a child of another scrollable —
  /// without it, a bare ListView.separated inside e.g. an outer ListView
  /// throws "Vertical viewport was given unbounded height".
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      shrinkWrap: shrinkWrap,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: itemCount,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, __) => Skeleton.box(height: itemHeight, radius: 16),
    );
  }
}

/// Sweeps a soft highlight across [child] on a repeating 1.2s loop.
/// Built with AnimationController + ShaderMask (transform-only animation,
/// spec §2.4/§2.5).
class ShimmerSweep extends StatefulWidget {
  const ShimmerSweep({super.key, required this.child});

  final Widget child;

  @override
  State<ShimmerSweep> createState() => _ShimmerSweepState();
}

class _ShimmerSweepState extends State<ShimmerSweep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final highlight = t.textMuted.withValues(alpha: 0.10);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            // Slide the highlight band from off-left to off-right.
            final dx = bounds.width * (_controller.value * 4 - 2);
            return LinearGradient(
              colors: [Colors.transparent, highlight, Colors.transparent],
              stops: const [0.35, 0.5, 0.65],
              transform: _SlideGradientTransform(dx),
            ).createShader(bounds);
          },
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class _SlideGradientTransform extends GradientTransform {
  const _SlideGradientTransform(this.dx);

  final double dx;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(dx, 0, 0);
}
