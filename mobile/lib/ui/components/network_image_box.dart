import 'package:flutter/material.dart';

import '../tokens.dart';

/// A rounded [Image.network] with a loading placeholder and a graceful
/// error placeholder.
///
/// This is the app's first `Image.network` use (job proof photos, Phase F
/// Task F4) — keep it robust: a bad URL, a 404, or an offline device must
/// never crash the widget tree, just fall back to [errorBuilder]'s icon.
class NetworkImageBox extends StatelessWidget {
  const NetworkImageBox({
    super.key,
    required this.url,
    this.size = 64,
    this.width,
    this.height,
    this.radius = 12,
    this.fit = BoxFit.cover,
  });

  /// Absolute image URL (the backend always returns absolute URLs — use
  /// verbatim, no base-URL prefixing).
  final String url;

  /// Convenience for square boxes; overridden by [width]/[height].
  final double size;
  final double? width;
  final double? height;
  final double radius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final w = width ?? size;
    final h = height ?? size;
    final placeholderColor = t.textMuted.withValues(alpha: 0.14);

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: w,
        height: h,
        child: Image.network(
          url,
          width: w,
          height: h,
          fit: fit,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return Container(
              color: placeholderColor,
              alignment: Alignment.center,
              child: SizedBox(
                width: (w < h ? w : h) * 0.3,
                height: (w < h ? w : h) * 0.3,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: t.primary,
                  value: progress.expectedTotalBytes != null &&
                          progress.expectedTotalBytes! > 0
                      ? progress.cumulativeBytesLoaded /
                          progress.expectedTotalBytes!
                      : null,
                ),
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) => Container(
            color: placeholderColor,
            alignment: Alignment.center,
            child: Icon(
              Icons.broken_image_outlined,
              color: t.textMuted,
              size: (w < h ? w : h) * 0.4,
            ),
          ),
        ),
      ),
    );
  }
}
