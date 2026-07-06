import 'package:flutter/material.dart';

import '../motion.dart';
import '../tokens.dart';

enum _AppButtonVariant { primary, secondary }

/// Primary / secondary action button with a pressed-scale micro-animation
/// (0.97 via AnimatedScale) and a built-in 20x20 loader that replaces the
/// label while [loading] is true (taps are ignored during loading).
class AppButton extends StatefulWidget {
  const AppButton.primary({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
  }) : _variant = _AppButtonVariant.primary;

  const AppButton.secondary({
    super.key,
    required this.label,
    this.onPressed,
    this.loading = false,
    this.icon,
  }) : _variant = _AppButtonVariant.secondary;

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final _AppButtonVariant _variant;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final isPrimary = widget._variant == _AppButtonVariant.primary;
    final enabled = widget.onPressed != null && !widget.loading;
    final fg = isPrimary ? Colors.white : t.primary;

    return AnimatedScale(
      scale: _pressed ? 0.97 : 1.0,
      duration: AppMotion.fast,
      curve: AppMotion.curve,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedOpacity(
          opacity: enabled || widget.loading ? 1.0 : 0.55,
          duration: AppMotion.fast,
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isPrimary ? t.primary : t.surface,
              border: isPrimary ? null : Border.all(color: t.border),
              borderRadius: const BorderRadius.all(Radius.circular(14)),
            ),
            child: widget.loading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(fg),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.icon != null) ...[
                          Icon(widget.icon, size: 18, color: fg),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              fontVariations: const [
                                FontVariation('wght', 700)
                              ],
                              color: fg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
