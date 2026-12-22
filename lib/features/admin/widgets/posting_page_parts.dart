/// The parts round the Posting Center's list, which is the page: what
/// stands over it and gives way to it, and the notices that fold to one
/// line each.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

/// What stands over a list, as the first sliver of its page. It stays
/// while the list under it keeps [room]; where the window is too low for
/// both, it scrolls away and the list has the page to itself. Decided by
/// the room there is, not by the size of the window: a notice that is
/// opened counts too.
class HeadOverList extends SingleChildRenderObjectWidget {
  const HeadOverList({super.key, required this.room, required super.child});
  final double room;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeadOverList(room);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderHeadOverList).room = room;
}

class _RenderHeadOverList extends RenderSliverSingleBoxAdapter {
  _RenderHeadOverList(this._room);
  double _room;
  set room(double v) {
    if (v == _room) return;
    _room = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      geometry = SliverGeometry.zero;
      return;
    }
    child.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    // The list starts on a whole pixel: its thin lines stay sharp.
    final height = child.size.height.ceilToDouble();
    final stays = constraints.viewportMainAxisExtent - height >= _room;
    final paint = calculatePaintOffset(constraints, from: 0, to: height);
    geometry = SliverGeometry(
      // No way to scroll is no scrolling: the list gets every drag.
      scrollExtent: stays ? 0 : height,
      paintExtent: paint,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: height),
      maxPaintExtent: height,
      hitTestExtent: paint,
      hasVisualOverflow:
          height > constraints.remainingPaintExtent ||
              constraints.scrollOffset > 0,
    );
    setChildParentData(child, constraints, geometry!);
  }
}

/// [child] is never drawn lower than [height]. Under a tall head on a
/// phone a list has next to no room until the head is swiped away: until
/// then what does not fit is cut off below, not squeezed.
class NeverLower extends StatelessWidget {
  const NeverLower({super.key, required this.height, required this.child});
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) {
          final h = math.max(height, box.maxHeight);
          return ClipRect(
            child: OverflowBox(
                alignment: Alignment.topLeft,
                minHeight: h,
                maxHeight: h,
                child: child),
          );
        },
      );
}

/// A button of a [PostingNotice].
typedef NoticeButton = ({String key, String label, VoidCallback? onPressed});

/// A notice over the list. Folded it is one line: its [number], what it is
/// about and, on a laptop, its buttons. A press opens it: every word of
/// it, with the buttons beside it or, on a phone, under it.
class PostingNotice extends StatelessWidget {
  const PostingNotice(
      {super.key,
      this.loud = false,
      this.number = '',
      required this.short,
      required this.says,
      required this.buttons,
      required this.open,
      required this.onFold});

  /// The red alert (owner, 21 Dec): red is only for visas nobody can
  /// track. Any other notice is amber.
  final bool loud;
  final String number, short, says;
  final List<NoticeButton> buttons;
  final bool open;
  final VoidCallback onFold;

  TextStyle get _words => AppType.bodySmall(color: cc.textPrimary)
      .copyWith(fontWeight: loud ? FontWeight.w700 : FontWeight.w600);
  TextStyle _big(double size) =>
      AppType.h3(color: loud ? cc.error : cc.warning).copyWith(
          fontSize: size,
          height: 1,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()]);

  /// What is free at the sides of a button's words in the one line.
  static const _side = 10.0;

  /// How wide it has to be to be read whole in its one line on a laptop.
  double get lineWidth =>
      _widthOf(short, _words) +
      (number.isEmpty ? 0 : _widthOf(number, _big(17)) + AppSpace.sm) +
      buttons.fold(
          0.0,
          (a, b) =>
              a + _widthOf(b.label, AppType.button()) + 2 * _side + 4) +
      82;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 700;
    final color = loud ? cc.error : cc.warning;
    Widget button(NoticeButton b) {
      final style = ButtonStyle(
        minimumSize: WidgetStatePropertyAll(
            phone ? const Size(44, 44) : Size(0, open ? 36 : 28)),
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(
            horizontal: open || phone ? AppSpace.smd : _side)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      );
      return loud
          ? FilledButton(
              key: ValueKey(b.key),
              onPressed: b.onPressed,
              style: FilledButton.styleFrom(backgroundColor: cc.error)
                  .merge(style),
              child: Text(b.label))
          : TextButton(
              key: ValueKey(b.key),
              onPressed: b.onPressed,
              style: style,
              child: Text(b.label));
    }

    final line = Row(children: [
      loud
          ? Container(
              width: open ? 30 : 22,
              height: open ? 30 : 22,
              decoration:
                  BoxDecoration(color: cc.error, shape: BoxShape.circle),
              child: Icon(Icons.warning_amber_rounded,
                  size: open ? 19 : 14, color: Colors.white))
          : Icon(Icons.notifications_active_outlined,
              size: 20, color: cc.warning),
      const SizedBox(width: 10),
      if (number.isNotEmpty) ...[
        Text(number, style: _big(open ? 20 : 17)),
        const SizedBox(width: AppSpace.sm),
      ],
      Expanded(
        child: Text(open ? says : short,
            maxLines: open ? null : 1,
            overflow: open ? null : TextOverflow.ellipsis,
            style: _words),
      ),
      if (!phone)
        for (final b in buttons) ...[const SizedBox(width: 4), button(b)],
      const SizedBox(width: 4),
      Icon(open ? Icons.expand_less : Icons.expand_more,
          size: 20, color: cc.textSecondary),
    ]);
    return Material(
      color: Colors.transparent,
      child: Semantics(
        expanded: open,
        child: Tooltip(
          message: open ? '' : says,
          child: InkWell(
            onTap: onFold,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Ink(
              decoration: BoxDecoration(
                color: loud
                    ? cc.error.withValues(alpha: cc.dark ? 0.16 : 0.08)
                    : cc.mist,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: color, width: loud ? 2 : 1),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: phone ? 44 : 34),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      12, open ? 7 : 0, AppSpace.sm, open ? 7 : 0),
                  child: open && phone
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            line,
                            Wrap(
                                spacing: AppSpace.sm,
                                children: [for (final b in buttons) button(b)]),
                          ])
                      : line,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Things in one line that is swiped where it is too narrow for them, on
/// a phone. What is [selected] is brought into sight.
class SwipedLine extends StatefulWidget {
  const SwipedLine(
      {super.key, required this.selected, required this.children});

  /// The place of the chosen one among [children], -1 for none.
  final int selected;
  final List<Widget> children;

  @override
  State<SwipedLine> createState() => _SwipedLineState();
}

class _SwipedLineState extends State<SwipedLine> {
  final _at = GlobalKey();

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(SwipedLine old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _show();
  }

  /// Sideways only: the page stays where it is.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final box = _at.currentContext?.findRenderObject();
        final line = mounted ? Scrollable.maybeOf(_at.currentContext ?? context) : null;
        if (box == null || line == null || line.position.axis != Axis.horizontal) {
          return;
        }
        final at = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0.5);
        line.position.jumpTo(at.offset.clamp(
            line.position.minScrollExtent, line.position.maxScrollExtent));
      });

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final (i, c) in widget.children.indexed) ...[
            if (i > 0) const SizedBox(width: AppSpace.sm),
            i == widget.selected ? KeyedSubtree(key: _at, child: c) : c,
          ],
        ]),
      );
}

/// The words of a small step.
TextStyle stepWords([Color? color]) => AppType.bodySmall(color: color)
    .copyWith(fontSize: 13, fontWeight: FontWeight.w600);

/// How wide a small step that says [words] is: the text, its number circle
/// and what is free at its sides.
double stepWidth(String words) => _widthOf(words, stepWords()) + 46;

double _widthOf(String words, TextStyle style) {
  final p = TextPainter(
      text: TextSpan(text: words, style: style),
      textDirection: TextDirection.ltr)
    ..layout();
  final w = p.width.ceilToDouble();
  p.dispose();
  return w;
}
