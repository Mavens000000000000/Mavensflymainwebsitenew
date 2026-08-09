import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Draws a visible keyboard-focus ring around a control that cannot draw
/// its own.
///
/// The recurring shape on this site is an `InkWell` wrapping an opaque
/// `Container` — a chip, a pill, a card. The ink highlight paints on the
/// ancestor `Material`, which is BEHIND the fill, so it never shows. The
/// same is true of `PopupMenuButton` in a header that is transparent
/// over the hero: there is nothing behind it to paint on.
///
/// The result, measured across fifteen routes by holding the page still
/// under prefers-reduced-motion and diffing frames between Tab presses,
/// was dozens of tab stops that changed nothing on screen at all. This
/// widget was written after the same fix had been hand-rolled in four
/// separate files.
///
/// ── Why an overlay and not a border ──────────────────────────────────
/// A border participates in layout. An unfocused-but-present transparent
/// border still reserves its width on every side and shifts the
/// surrounding spacing; making the border appear only on focus makes the
/// control jump the moment it is focused. Painting into a [Stack]
/// instead costs nothing when unfocused — the stack has a single child
/// and paints nothing of its own — and moves nothing when focused.
///
/// Wrap ONE control. Wrapping a group rings the whole group.
class FocusRing extends StatefulWidget {
  const FocusRing({
    super.key,
    required this.child,
    this.radius = AppRadius.pill,
  });

  final Widget child;

  /// Corner radius of the ring. Match the control underneath.
  final double radius;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      // Adds no tab stop of its own: this only listens for focus
      // arriving on the control inside it.
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (v) {
        if (v != _focused) setState(() => _focused = v);
      },
      child: Stack(
        children: [
          widget.child,
          if (_focused)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(widget.radius),
                    border:
                        Border.all(color: AppColors.gold400, width: 2),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
