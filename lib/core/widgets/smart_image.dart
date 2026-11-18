import 'package:flutter/material.dart';

import '../design/tokens.dart';
import 'geometric_pattern.dart';

/// Network image with fade-in over a branded ground.
///
/// The ground is always painted underneath, which covers all three states
/// with one treatment: still downloading, failed, and loaded.
///
/// Previously only the FAILURE case had a fallback. While a photo was in
/// flight the builder returned the image at opacity 0 — i.e. nothing — so
/// every card, banner and destination tile was an empty box for as long as
/// the download took. On a slow connection, or where the photo CDN is slow
/// (which has bitten this project before), the page read as broken rather
/// than loading. Now something branded is there from the first frame and
/// the photo fades in on top of it.
class SmartImage extends StatelessWidget {
  const SmartImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.semanticLabel,
  });

  final String url;
  final BoxFit fit;

  /// Alt text for the image — rendered as the img alt attribute on web
  /// and announced by screen readers. Null (the default) leaves the
  /// image unlabeled, as before; pass a real description for images
  /// that carry content (heroes, bands), never for decoration.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      // Decode at DISPLAY size, not source size. The CDN serves w=1000
      // and w=1920 files that mostly back ~350px cards: full-res decode
      // lands mid-scroll and blocks the raster thread, and every such
      // bitmap holds 4–16x the needed GPU texture memory. `cacheWidth`
      // makes the decoder downscale once, up front. Unbounded widths
      // (rare) fall back to full-size decode.
      // Quantised up to the next 128px so the same photo at 349px and
      // 351px shares one cache entry instead of decoding twice.
      // maxWidth can be 0 during a first collapsed layout pass, and
      // Image.network asserts cacheWidth > 0 — treat that like unbounded.
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final cacheWidth =
          constraints.maxWidth.isFinite && constraints.maxWidth > 0
              ? ((constraints.maxWidth * dpr) / 128).ceil() * 128
              : null;
      return Stack(
        fit: StackFit.expand,
        children: [
          // Kept beneath the loaded photo rather than swapped out on
          // arrival: removing it at the moment the first frame lands would
          // expose an empty box for the length of the fade. It costs one
          // gradient and one lattice, and GeometricPattern carries its own
          // RepaintBoundary with shouldRepaint false, so it rasterises once
          // and is only composited thereafter.
          const _PatternFallback(),
          Image.network(
            url,
            fit: fit,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: cacheWidth,
            semanticLabel: semanticLabel,
            frameBuilder: (context, child, frame, wasSync) {
              if (wasSync) return child;
              return AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: AppMotion.slow,
                curve: Curves.easeOut,
                child: child,
              );
            },
            // The ground below is the fallback — nothing extra to draw.
            errorBuilder: (context, error, stackTrace) =>
                const SizedBox.shrink(),
          ),
        ],
      );
    });
  }
}

class _PatternFallback extends StatelessWidget {
  const _PatternFallback();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(gradient: AppColors.inkGradient),
      child: GeometricPattern(opacity: 0.07, cell: 72),
    );
  }
}

/// Slow, subtle zoom (Ken Burns effect) for hero photography.
class KenBurns extends StatefulWidget {
  const KenBurns({super.key, required this.child});

  final Widget child;

  @override
  State<KenBurns> createState() => _KenBurnsState();
}

class _KenBurnsState extends State<KenBurns>
    with SingleTickerProviderStateMixin {
  /// This one was invisible to tool/build/check_motion.mjs, and the gap
  /// is worth naming: that guard looks for `.repeat(`, on the reasoning
  /// that "a one-shot forward() is an entrance, not continuous motion".
  /// Usually true. Not here — the one shot runs for TWENTY-FOUR SECONDS
  /// and continuously rescales a full-viewport photograph, which is the
  /// most expensive thing on the page to re-rasterize. By duration and by
  /// cost it is ambient motion wearing a one-shot's clothing, and it was
  /// the only motion primitive on the site reading no flag at all.
  static const _inert = !AppMotion.ambient;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  )..forward();

  @override
  void dispose() {
    // `late final`, so an inert KenBurns never built one to dispose.
    if (!_inert) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_inert || AppMotion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Transform.scale(scale: 1.0 + 0.07 * t, child: child);
      },
      child: widget.child,
    );
  }
}
