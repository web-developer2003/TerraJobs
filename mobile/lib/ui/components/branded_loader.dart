import 'package:flutter/material.dart';

/// Branded pulse loader: the TerraJobs logo mark (the "TJ" tile) looping a
/// gentle scale/opacity pulse. Transform/opacity only — cheap on low-end
/// devices (spec §2.5).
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
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final v = Curves.easeInOut.transform(_controller.value);
        return Transform.scale(
          scale: 0.88 + 0.12 * v,
          child: Opacity(opacity: 0.55 + 0.45 * v, child: child),
        );
      },
      child: Image.asset(
        'assets/brand/logo_mark.png',
        width: widget.size,
        height: widget.size,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}
