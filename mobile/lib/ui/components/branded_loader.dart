import 'package:flutter/material.dart';

import '../tokens.dart';

/// Branded pulse loader: the TerraJobs logo mark (rounded square + stylized
/// H strokes) looping a gentle scale/opacity pulse. Transform/opacity only.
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
        painter: _LogoMarkPainter(base: t.primary, stroke: t.accent),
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

    final p = Paint()
      ..color = stroke
      ..strokeWidth = s * 0.14
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final left = s * 0.32;
    final right = s * 0.68;
    canvas.drawLine(Offset(left, s * 0.28), Offset(left, s * 0.72), p);
    canvas.drawLine(Offset(right, s * 0.28), Offset(right, s * 0.72), p);
    canvas.drawLine(Offset(left, s * 0.5), Offset(right, s * 0.5), p);
  }

  @override
  bool shouldRepaint(_LogoMarkPainter oldDelegate) =>
      oldDelegate.base != base || oldDelegate.stroke != stroke;
}
