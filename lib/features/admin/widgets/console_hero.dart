/// The console's one brand surface: the navy band.
///
/// Owner brief (8 Dec 2026): most of every screen white and neutral,
/// the brand navy for about a sixth of it, never a screen that is navy
/// all over. The console therefore spends its navy in one place per
/// screen: this band, at the top of the entrance and of each
/// department's dashboard, holding the greeting and the headline
/// figures. Everything under it is white cards on the pale canvas.
///
/// Presentation only: no data, no providers, no behaviour.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

/// The band itself: the brand gradient, a soft light in the far corner
/// and three faint rings, clipped to the band's own shape.
class ConsoleHero extends StatelessWidget {
  const ConsoleHero({
    super.key,
    required this.child,
    // The band is where a screen greets and summarises, not where
    // data is worked: it is meant to breathe.
    this.padding = const EdgeInsets.all(AppSpace.lg), // density: generous
    this.radius = AppRadius.lg,
    this.raised = true,
    this.overhang = 0,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// 0 for a band that runs edge to edge (the entrance).
  final double radius;

  /// The lifted shadow of a card. Off for an edge-to-edge band, which
  /// is part of the page rather than something on it.
  final bool raised;

  /// How far the band's colour runs BELOW its own box, for a band the
  /// next thing on the page rises into (the entrance's cards). The band
  /// is painted taller; nothing is moved. Whatever comes next in the
  /// column lays out normally and simply paints over the overhang, so
  /// taps, hover, focus order and the scroll length are all the plain
  /// ones. (Lifting the cards with a Transform instead left a dead
  /// strip of scrolling as tall as the lift under the last content.)
  /// An overhanging band runs edge to edge: [radius] and [raised] are
  /// not used.
  final double overhang;

  @override
  Widget build(BuildContext context) {
    if (overhang > 0) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: -overhang,
            child: const DecoratedBox(
              decoration: BoxDecoration(gradient: AppColors.heroGradient),
              child: ClipRect(child: CustomPaint(painter: _HeroLight())),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      );
    }
    final shape = BorderRadius.circular(radius);
    return Container(
      width: double.infinity,
      clipBehavior: radius > 0 ? Clip.antiAlias : Clip.hardEdge,
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: shape,
        boxShadow: raised ? AppShadows.e2 : null,
      ),
      child: CustomPaint(
        painter: const _HeroLight(),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// The band's only ornament. Three hairline rings and a soft light,
/// both centred just outside the top-right corner, so the band has a
/// source of light instead of being one flat slab of colour. Drawn
/// once; never animated.
class _HeroLight extends CustomPainter {
  const _HeroLight();

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width * 0.46, 380.0);
    final centre = Offset(size.width - r * 0.10, -r * 0.22);
    final bounds = Offset.zero & size;

    final light = Paint()
      ..shader = const RadialGradient(
        colors: [AppColors.heroLight, AppColors.heroLightEdge],
      ).createShader(Rect.fromCircle(center: centre, radius: r * 1.15));
    canvas.drawRect(bounds, light);

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = AppColors.heroRing;
    for (final k in const [0.42, 0.70, 1.0]) {
      canvas.drawCircle(centre, r * k, ring);
    }
  }

  @override
  bool shouldRepaint(_HeroLight oldDelegate) => false;
}

/// One headline figure on the band: a small label, a large tabular
/// number and a quiet caption, on a pane of lighter glass.
class HeroStat extends StatelessWidget {
  const HeroStat({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.warn = false,
    this.captionLines = 1,
  });

  final String label;
  final String value;
  final String? caption;

  /// An 8 px amber dot before the label: this figure needs a person
  /// (the operations boards' "Not assigned"). Off by default, so every
  /// band that does not ask for it is unchanged. The dot is
  /// `ConsoleDark.warning`, not `cc.warning`: the band is navy in both
  /// brightnesses, and the day amber measures 1.67:1 on its logo blue
  /// where this one measures 5.24:1. Decoration only, so it is left
  /// out of what a screen reader says; the label and figure say it.
  final bool warn;

  /// How many lines the caption may take. 1, the default, is the one
  /// ellipsised line every band has always had. 2 lets a long caption
  /// wrap once instead of ending in "…", in a box of fixed two-line
  /// height, so the tiles in a row stay level whatever their captions;
  /// the box stays, empty, when there is no caption.
  final int captionLines;

  @override
  Widget build(BuildContext context) {
    // The two fixed boxes below grow with the reader's text size, up
    // to one and a half times. At a fixed 14 and 30 px a larger text
    // setting changed nothing: the box shrank the text straight back.
    final scaler = MediaQuery.textScalerOf(context);
    double grown(double h) => math.min(scaler.scale(h), h * 1.5);
    final labelText = Text(label.toUpperCase(),
        maxLines: 1,
        style: AppType.eyebrow(color: AppColors.textOnDarkFaint)
            .copyWith(fontSize: 10.5, letterSpacing: 0.8, height: 1.3));
    final captionStyle = AppType.bodySmall(color: AppColors.textOnDarkFaint)
        .copyWith(fontSize: 12);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.heroTile,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.heroTileLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // A label is never cut short: on a narrow pane it shrinks a
          // little instead ("AWAITING DECI…" told nobody anything).
          // Both scaled boxes have a FIXED height: a FittedBox that
          // shrinks its child also shrinks itself, and two panes side
          // by side then ended at different heights.
          SizedBox(
            height: grown(14),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              // A stated line height that fits the 14 px box, so the
              // box only ever shrinks a label that is too WIDE. The
              // dot sits inside the same box: a label that has to
              // shrink takes its dot with it, and the row holds in a
              // parent of any width.
              child: warn
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const ExcludeSemantics(
                          key: ValueKey('warn-dot'),
                          child: SizedBox.square(
                            dimension: 8,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: ConsoleDark.warning,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.xs2),
                        labelText,
                      ],
                    )
                  : labelText,
            ),
          ),
          const SizedBox(height: 10),
          // A long rupee figure shrinks to fit its pane; it is never
          // cut off and never pushes the pane wider.
          SizedBox(
            height: grown(30),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  maxLines: 1,
                  style: AppType.price(color: AppColors.textOnDark)
                      .copyWith(fontSize: 30, height: 1)),
            ),
          ),
          if (captionLines > 1) ...[
            const SizedBox(height: 6),
            // Fixed at the full height of every line it may take
            // (12 px at 1.5 is 18 a line), so one tile whose caption
            // fits a line stays as tall as its neighbour that wraps,
            // and one with no caption as tall as one with a caption
            // (the hotel band's Leaving figure has none on a day nobody
            // leaves, lead decision L3). The box stops growing at one
            // and a half times the text size; so does the caption in
            // it, or it would spill into the tile's padding.
            SizedBox(
              height: grown(18.0 * captionLines),
              child: switch (caption) {
                final String c when c.isNotEmpty =>
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.5,
                    child: Text(c,
                        maxLines: captionLines,
                        overflow: TextOverflow.ellipsis,
                        style: captionStyle),
                  ),
                _ => null,
              },
            ),
          ] else if (caption case final String c when c.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(c,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: captionStyle),
          ],
        ],
      ),
    );
  }
}

/// The small pill above a band's title ("SALES DEPARTMENT").
class HeroChip extends StatelessWidget {
  const HeroChip({super.key, required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.heroTile,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.heroTileLine),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: AppColors.heroAccent),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.eyebrow(color: AppColors.heroAccent)
                  .copyWith(fontSize: 10.5, letterSpacing: 0.9)),
        ),
      ]),
    );
  }
}

/// Button styles for controls that sit ON the band.
///
/// The console theme marks keyboard focus with a navy ring, which is
/// invisible on a navy band, so the band's buttons state their own:
/// a bright-blue ring on the white primary (it shows against the white
/// fill and against the navy around it), a solid white outline on the
/// secondaries.
abstract final class HeroButtons {
  /// The band's one primary: white on navy.
  static ButtonStyle primary() => FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.ink800,
        minimumSize: const Size(0, 44),
      ).copyWith(
        side: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.focused)
                ? const BorderSide(color: AppColors.gold400, width: 3)
                : BorderSide.none),
      );

  /// Everything else on the band: a white outline.
  static ButtonStyle secondary() => OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
      ).copyWith(
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return const BorderSide(color: Colors.white, width: 2);
          }
          return BorderSide(
            color: Colors.white.withValues(
                alpha: states.contains(WidgetState.hovered) ? .85 : .45),
            width: 1.2,
          );
        }),
        overlayColor:
            WidgetStatePropertyAll(Colors.white.withValues(alpha: .08)),
      );
}
