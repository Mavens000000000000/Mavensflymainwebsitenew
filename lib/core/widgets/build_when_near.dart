/// Below-the-fold sections that do not tax the first frame.
///
/// The home page is one scroll column of ~28 sections, and Flutter
/// builds every child of a Column on the first frame — including the
/// twenty-odd a visitor cannot see yet. That build work sits directly
/// on time-to-first-frame, which is the number that makes a phone feel
/// slow.
///
/// [StagedSection] defers a section's real build to a frame AFTER the
/// first one. Each frame, the global stage advances and one more batch
/// of sections builds — in practice the whole page is real within a few
/// frames (~100 ms), long before anyone has scrolled to it. Until then
/// the section occupies a fixed-height placeholder, so the scrollbar
/// does not jump and nothing shifts: the reserved height IS the layout
/// contract (the brief's "reserve dimensions" rule).
///
/// Deliberately NOT scroll-position-driven: a scroll listener runs on
/// every scroll event forever, which is precisely the kind of standing
/// cost the performance brief bans. This costs a few frames once, then
/// disappears.
library;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// How many build stages have been released. Advances once per frame
/// after the first, then stops scheduling itself.
final ValueNotifier<int> _stage = ValueNotifier<int>(0);
int _highestRequested = 0;
bool _pumping = false;

void _pump() {
  if (_pumping) return;
  _pumping = true;
  void tick(Duration _) {
    _stage.value++;
    if (_stage.value < _highestRequested) {
      SchedulerBinding.instance.addPostFrameCallback(tick);
    } else {
      _pumping = false;
    }
  }
  SchedulerBinding.instance.addPostFrameCallback(tick);
}

class StagedSection extends StatelessWidget {
  const StagedSection({
    super.key,
    required this.child,
    required this.stage,
    this.reservedHeight = 480,
  });

  /// 1-based batch: stage 1 builds one frame after first paint, stage 2
  /// the frame after that, and so on.
  final int stage;

  /// Height held while pending, so nothing below shifts when the real
  /// section arrives. Estimate generously — a too-tall placeholder
  /// corrects invisibly below the fold; a too-short one shifts.
  final double reservedHeight;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (stage > _highestRequested) _highestRequested = stage;
    return ValueListenableBuilder<int>(
      valueListenable: _stage,
      builder: (context, released, _) {
        // The boundary matters as much as the staging: the page is one
        // Column under one viewport layer, so without it ANY repaint
        // re-records every section's paint — including each card's
        // multi-layer Gaussian shadows. With it, a section rasters once
        // and is merely translated while scrolling.
        if (released >= stage) return RepaintBoundary(child: child);
        _pump();
        return SizedBox(height: reservedHeight);
      },
    );
  }
}
