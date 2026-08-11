import 'package:flutter/material.dart';

import '../tokens.dart';

/// Branded pulse loader: the TerraJobs logo mark (rounded square + the "Tj"
/// monogram) looping a gentle scale/opacity pulse. Transform/opacity only.
class BrandedLoader extends StatefulWidget {
  const BrandedLoader({super.key, this.size = 56});

  final double size;

  @override
  State<BrandedLoader> createState() => _BrandedLoaderState();
}

class _BrandedLoaderState extends State<BrandedLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final v = Curves.easeInOut.transform(_controller.value);
        return Transform.scale(
          scale: 0.88 + 0.12 * v,
          child: Opacity(opacity: 0.55 + 0.45 * v, child: child),
        );
      },
      child: CustomPaint(
        size: Size.square(widget.size),
        // White on the brand square: the monogram must stay legible in both
        // themes, and `accent` is not guaranteed to contrast with `primary`.
        painter: _LogoMarkPainter(base: t.primary, stroke: Colors.white),
      ),
    );
  }
}

class _LogoMarkPainter extends CustomPainter {
  const _LogoMarkPainter({required this.base, required this.stroke});

  final Color base;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & Size(s, s),
        Radius.circular(s * 0.24),
      ),
      Paint()..color = base,
    );

    // "Tj" monogram — the T's bar and stem, the j's hook curving under it,
    // and the j's dot. Geometry mirrors the web mark's 64-unit viewBox
    // (see terrajobs-website components/ui/Logo.tsx), scaled by s/64.
    final u = s / 64;
    final p = Paint()
      ..color = stroke
      ..strokeWidth = 11 * u
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(Offset(12 * u, 17.5 * u), Offset(38 * u, 17.5 * u), p);
    canvas.drawLine(Offset(21.5 * u, 17.5 * u), Offset(21.5 * u, 34 * u), p);

    // The j: straight down, then a bottom-left arc into the tail.
    final hook = Path()
      ..moveTo(47 * u, 29 * u)
      ..lineTo(47 * u, 37 * u)
      ..arcToPoint(
        Offset(32 * u, 51 * u),
        radius: Radius.circular(14 * u),
        clockwise: true,
      )
      ..lineTo(29 * u, 51 * u);
    canvas.drawPath(hook, p);

    canvas.drawCircle(
      Offset(47 * u, 16 * u),
      5.6 * u,
      Paint()..color = stroke,
    );
  }

  @override
  bool shouldRepaint(_LogoMarkPainter oldDelegate) =>
      oldDelegate.base != base || oldDelegate.stroke != stroke;
}
