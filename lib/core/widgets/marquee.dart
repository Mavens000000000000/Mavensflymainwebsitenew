import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Endless horizontal marquee — drifts its children slowly leftward,
/// looping seamlessly. Used for the destination strip.
///
/// [scrollFactor] links the strip to the PAGE scroll: scrolling down
/// nudges the marquee along its track, so the strip feels physically
/// geared to the user's own movement (desktop and mobile).
class Marquee extends StatefulWidget {
  const Marquee({
    super.key,
    required this.children,
    this.height = 56,
    this.velocity = 28, // logical px per second
    this.spacing = 40,
    this.scrollFactor = 0.35,
  });

  final List<Widget> children;
  final double height;
  final double velocity;
  final double spacing;
  final double scrollFactor;

  @override
  State<Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<Marquee>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  )..repeat();

  final _contentKey = GlobalKey();
  double _contentWidth = 0;
  ScrollPosition? _position;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _position = Scrollable.maybeOf(context)?.position;
      final box =
          _contentKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null) {
        setState(() => _contentWidth = box.size.width);
        // Re-time the loop so speed matches [velocity] for this width.
        _controller.duration = Duration(
            milliseconds:
                (box.size.width / widget.velocity * 1000).round());
        _controller.reset();
        _syncMotion();
      } else {
        setState(() {}); // attach _position to the AnimatedBuilder
      }
    });
  }

  /// A strip that slides on its own, forever, is the single most
  /// literal thing on the page that prefers-reduced-motion is asking to
  /// stop — and it was the one piece of continuous motion with no way to
  /// pause it. Under the preference the destinations simply sit still
  /// and stay readable; none of them are removed.
  void _syncMotion() {
    if (!mounted) return;
    if (AppMotion.reduced(context) || _holdsFocus) {
      if (_controller.isAnimating) _controller.stop();
      if (AppMotion.reduced(context)) _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  /// True while a link inside the strip has keyboard focus.
  ///
  /// The destinations in here are real links, so they are real tab stops
  /// — twenty of them — and they must stay reachable from the keyboard.
  /// But the strip carries on sliding while one of them is focused,
  /// which means the thing the user has just selected is travelling
  /// leftwards out from under them, and off the edge of the screen if
  /// they pause to read it. Focus stops the belt; moving on starts it
  /// again. It also gives every keyboard user the pause control that
  /// continuously moving content is supposed to have.
  bool _holdsFocus = false;

  /// Where the belt was when focus arrived. Stopping the controller
  /// alone is not enough: the strip is ALSO geared to page scroll, so a
  /// focused link would still slide away as soon as the reader scrolled.
  /// The offset is latched for as long as focus is inside.
  double? _frozenDx;

  void _onFocusChange(bool has) {
    if (has == _holdsFocus) return;
    setState(() {
      _holdsFocus = has;
      if (!has) _frozenDx = null;
    });
    _syncMotion();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _row({Key? key}) => Row(
        key: key,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final child in widget.children)
            Padding(
              padding: EdgeInsets.only(right: widget.spacing),
              child: child,
            ),
        ],
      );

  /// The second copy of the row exists so the loop has no seam: it is
  /// the same destinations again, drawn one content-width to the right.
  ///
  /// It is a painting artefact and should not be part of the document,
  /// so it is excluded from focus and from the semantics tree. To be
  /// straight about what this bought: the tab-stop count across the
  /// strip measured 20 — one row's worth — both before and after, so
  /// Flutter was evidently already skipping it. This is here so that
  /// stays true, not because it fixed an observed defect.
  Widget _paintingCopy() => ExcludeFocus(
        child: ExcludeSemantics(child: _row()),
      );

  @override
  Widget build(BuildContext context) {
    // Decide BEFORE constructing the AnimatedBuilder. The old shape
    // checked reduced-motion inside the builder — correct visually, but
    // the builder stayed subscribed to the ScrollPosition, so a
    // byte-identical Row of twenty stateful links was rebuilt on every
    // scroll pixel, directly under the hero. Static strip = no
    // listenable at all.
    if (AppMotion.reduced(context)) {
      return SizedBox(
        height: widget.height,
        child: RepaintBoundary(
          child: ClipRect(
            child: OverflowBox(
              maxWidth: double.infinity,
              alignment: Alignment.centerLeft,
              child: _row(key: _contentKey),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      height: widget.height,
      // RepaintBoundary: the drift repaints only this strip, never the
      // surrounding page.
      child: RepaintBoundary(
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: _onFocusChange,
          child: ClipRect(
        child: AnimatedBuilder(
          animation: _position == null
              ? _controller
              : Listenable.merge([_controller, _position]),
          builder: (context, _) {
            // Autonomous drift + scroll-geared nudge, wrapped onto the
            // seamless loop so the strip never shows a seam.
            final scroll = (_position?.hasPixels ?? false)
                ? _position!.pixels * widget.scrollFactor
                : 0.0;
            double dx = 0;
            if (_contentWidth > 0) {
              final travel =
                  _controller.value * _contentWidth + scroll;
              dx = -(((travel % _contentWidth) + _contentWidth) %
                  _contentWidth);
            }
            if (_holdsFocus) dx = _frozenDx ??= dx;
            return OverflowBox(
              maxWidth: double.infinity,
              alignment: Alignment.centerLeft,
              child: Transform.translate(
                offset: Offset(dx, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _row(key: _contentKey),
                    _paintingCopy(),
                  ],
                ),
              ),
            );
          },
          ),
        ),
        ),
      ),
    );
  }
}
