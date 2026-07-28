import 'dart:ui';

import 'package:flutter/material.dart';

import '../tokens.dart';

/// Frosted-glass card.
///
/// [blur] adds a real [BackdropFilter] and is allowed ONLY on static hero
/// surfaces (nav pill, app bar, balance card, banners). Scrolling list items
/// must keep the default translucent fill — perf budget, spec §2.5.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.blur = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool blur;
  final VoidCallback? onTap;

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(16));

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);

    Widget card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: blur ? t.surfaceStrong : t.surface,
        borderRadius: _radius,
        border: Border.all(color: t.border),
      ),
      child: child,
    );

    if (blur) {
      card = ClipRRect(
        borderRadius: _radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: card,
        ),
      );
    }

    if (onTap != null) {
      card = Material(
        color: Colors.transparent,
        child: InkWell(borderRadius: _radius, onTap: onTap, child: card),
      );
    }
    return card;
  }
}
