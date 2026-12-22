/// The card both account popups are made of, the one of customers, agents
/// and vendors and the one of the chart of accounts: what is being chosen
/// on top, a search under it, then the list. Up and Down move the marked
/// row, Enter takes it. On a low screen — a phone with its keyboard open,
/// or turned sideways — the head is one thin line, so that the list keeps
/// the room.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

/// The closed box of a chooser. A tap, Enter or Space opens it, and it
/// is drawn like any other box in use when the Tab key has reached it.
class PickerBox extends StatefulWidget {
  const PickerBox(
      {super.key,
      required this.decoration,
      required this.onTap,
      required this.child});
  final InputDecoration decoration;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<PickerBox> createState() => _PickerBoxState();
}

class _PickerBoxState extends State<PickerBox> {
  bool _reached = false;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: widget.onTap,
        onFocusChange: (on) => setState(() => _reached = on),
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: InputDecorator(
            isFocused: _reached,
            decoration: widget.decoration,
            child: widget.child),
      );
}

/// How much height the screen leaves the card.
enum PickerRoom {
  /// A computer, or a phone with its keyboard away.
  tall,

  /// A phone with its keyboard open: a thin head, no hints.
  low,

  /// The same turned sideways: the search stands in the head, and the
  /// rows are as low as a finger allows.
  flat;

  static PickerRoom of(double height) => height < 260
      ? flat
      : height < 520
          ? low
          : tall;
}

/// What the two popups share: the search, the marked row, the card.
mixin PickerCard<T extends StatefulWidget> on State<T> {
  TextEditingController get query;

  final focus = FocusNode();
  final scroll = ScrollController();

  /// The search box and the list keep their state — the cursor, the open
  /// keyboard, the place in the list — when the card changes its shape.
  final _box = GlobalKey(), _list = GlobalKey();

  /// The marked row, which Enter takes; -1 for none.
  late int at = first();

  PickerRoom room = PickerRoom.tall;

  /// How high a row is. It is known before the row is built, so that the
  /// marked one can be brought in sight in a list of thousands.
  double rowHeight = 60;

  /// The marked row is kept in sight until the list is scrolled by hand.
  bool _follow = true;
  double _high = 0;

  /// How high a row is where there is room for it.
  double fullRow(TextScaler scale);

  /// The row to mark when the card opens and after every letter.
  int first();

  /// Enter, or Done on a phone, on row [n].
  void take(int n);

  /// The height of what stands above row [n] and moves with it: the
  /// heading of its part of the list. Null for a list without any.
  double Function(int n)? get headingOf => null;

  @override
  void initState() {
    super.initState();
    _showSoon();
  }

  @override
  void dispose() {
    query.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  /// The list changed: another row is marked, and it is in sight.
  void searched() {
    setState(() => at = first());
    _showSoon();
  }

  void _showSoon() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _show());

  /// Where the middle of the marked row is in the list.
  double get _middle {
    var y = (at + .5) * rowHeight;
    if (headingOf case final heading?) {
      for (var n = 0; n <= at; n++) {
        y += heading(n);
      }
    }
    return y;
  }

  /// Brings the marked row to the middle of the list.
  void _show({bool glide = false}) {
    if (!mounted || !scroll.hasClients) return;
    _follow = true;
    final to = (_middle - scroll.position.viewportDimension / 2)
        .clamp(0.0, scroll.position.maxScrollExtent);
    if (glide) {
      scroll.animateTo(to,
          duration: const Duration(milliseconds: 90), curve: Curves.easeOut);
    } else {
      scroll.jumpTo(to);
    }
  }

  /// The keyboard came or went, or the phone was turned.
  bool _resized(ScrollMetricsNotification n) {
    if (n.metrics.viewportDimension != _high) {
      _high = n.metrics.viewportDimension;
      if (_follow && at >= 0) _show();
    }
    return false;
  }

  bool _scrolled(UserScrollNotification n) {
    if (n.direction != ScrollDirection.idle) _follow = false;
    return false;
  }

  void _move(int by, int rows) {
    if (rows == 0) return;
    setState(() => at = (at + by).clamp(0, rows - 1));
    _show(glide: true);
  }

  void _enter(int rows) {
    if (at >= 0 && at < rows) {
      final y = _middle - scroll.offset;
      if (y >= 0 && y <= scroll.position.viewportDimension) return take(at);
      // The list was moved on by hand, and Done was meant for the
      // keyboard: an account out of sight is shown, not taken.
      _show();
    }
    // No row, no choice. On a computer the cursor stays in the search;
    // on a phone Done has put the keyboard away.
    if (MediaQuery.viewInsetsOf(context).bottom == 0) focus.requestFocus();
  }

  /// One row of the list. It is marked by the keys, or by a mouse that
  /// moves: not by one that lies where the list happens to change.
  Widget row(int n,
          {required Key key,
          required VoidCallback onTap,
          required Widget child}) =>
      Material(
        color: n == at ? cc.gold100 : Colors.transparent,
        child: MouseRegion(
          onHover: (e) {
            if (e.delta != Offset.zero && at != n) setState(() => at = n);
          },
          child: InkWell(key: key, onTap: onTap, child: child),
        ),
      );

  /// The card. [rows] are in the list now, [found] of them accounts, of
  /// [accounts] in all. [kinds] narrows the list: chips under the search,
  /// or [kindsButton] beside it where the screen is low. [none] is said
  /// in the place of an empty list.
  Widget card({
    required String title,
    required IconData icon,
    required Key searchKey,
    required String searchHint,
    required int accounts,
    required int found,
    required int rows,
    required IndexedWidgetBuilder builder,
    required Widget none,
    Widget? kinds,
    Widget Function(Color ink)? kindsButton,
  }) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final scale = MediaQuery.textScalerOf(context);
    final typed = query.text.trim().isNotEmpty;
    // "Type a name, code or phone": the head says the same.
    final by = searchHint.replaceFirst(RegExp('^Type an? '), '');
    final all = '$accounts account${accounts == 1 ? '' : 's'}';
    return LayoutBuilder(builder: (context, screen) {
      final free = screen.maxHeight - keyboard;
      room = PickerRoom.of(free);
      final tall = room == PickerRoom.tall, flat = room == PickerRoom.flat;
      // 44 is as low as a finger allows.
      rowHeight = flat ? 12 + scale.scale(32) : fullRow(scale);
      final heading = headingOf;
      final cross = IconButton(
        tooltip: 'Close',
        icon: Icon(Icons.close, size: 20, color: cc.onAccent),
        onPressed: () => Navigator.pop(context),
      );
      final search = KeyedSubtree(
        key: _box,
        child: TextField(
          key: searchKey,
          controller: query,
          focusNode: focus,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onChanged: (_) => searched(),
          onSubmitted: (_) => _enter(rows),
          decoration: InputDecoration(
            hintText: searchHint,
            hintMaxLines: 1,
            prefixIcon: const Icon(Icons.search, size: 20),
            prefixIconConstraints:
                flat ? const BoxConstraints(minWidth: 40, minHeight: 44) : null,
            suffixIconConstraints:
                flat ? const BoxConstraints(minWidth: 44, minHeight: 44) : null,
            suffixIcon: query.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    style: flat
                        ? IconButton.styleFrom(
                            fixedSize: const Size.square(44),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap)
                        : null,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      query.clear();
                      searched();
                    }),
          ),
        ),
      );
      Text said(String text, {Color? color, double size = 12}) => Text(text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.bodySmall(color: color ?? cc.ink200)
              .copyWith(fontSize: size));
      final name = AppType.body(color: cc.onAccent)
          .copyWith(fontSize: tall ? 16.5 : 14.5, fontWeight: FontWeight.w800);

      // What is being chosen, and how many accounts there are.
      final head = Container(
        color: cc.ink800,
        height: tall ? null : (flat ? 48 : 44),
        padding: tall
            ? const EdgeInsets.fromLTRB(20, 16, 12, 16)
            : const EdgeInsets.only(left: 16),
        child: Row(children: [
          if (tall) ...[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: cc.gold500.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 20, color: cc.gold300),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: name),
                    said('$all'
                        '${screen.maxWidth < 480 ? '' : ' · search by $by'}'),
                  ]),
            ),
          ] else if (flat) ...[
            if (screen.maxWidth >= 560) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: name.copyWith(fontSize: 13, height: 1.2)),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(child: search),
            ?kindsButton?.call(cc.onAccent),
          ] else
            Expanded(
              child: Text.rich(
                  TextSpan(style: name, children: [
                    TextSpan(text: title),
                    TextSpan(
                        text: typed ? '  $found found' : '  $all',
                        style: TextStyle(
                            color: cc.ink200,
                            fontSize: 12,
                            fontWeight: FontWeight.w400)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
          cross,
        ]),
      );

      return Dialog(
        insetPadding: EdgeInsets.symmetric(
            horizontal: tall ? 16 : 8,
            vertical: tall
                ? 24
                : flat
                    ? (free < 170 ? 0 : 4)
                    : 8),
        // The card has its new shape at once: it must fit while the
        // keyboard comes up or the phone is turned.
        insetAnimationDuration: Duration.zero,
        // On a low screen the search stays where it is while the list
        // under it grows and shrinks.
        alignment: tall ? null : Alignment.topCenter,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxWidth: 640,
              maxHeight: tall
                  ? math.min(760, screen.maxHeight * 0.88)
                  : double.infinity),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                  _move(1, rows),
              const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                  _move(-1, rows),
            },
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              head,
              if (!flat)
                Padding(
                  padding: tall
                      ? EdgeInsets.fromLTRB(16, 14, 16, kinds == null ? 12 : 10)
                      : const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Row(children: [
                    Expanded(child: search),
                    if (!tall) ?kindsButton?.call(cc.textPrimary),
                  ]),
                ),
              if (tall && kinds != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Align(alignment: Alignment.centerLeft, child: kinds),
                ),
              Divider(height: 1, color: cc.line),
              Flexible(
                key: _list,
                child: rows == 0
                    ? Padding(
                        padding: const EdgeInsets.all(AppSpace.md), child: none)
                    : NotificationListener<ScrollMetricsNotification>(
                        onNotification: _resized,
                        child: NotificationListener<UserScrollNotification>(
                          onNotification: _scrolled,
                          child: ListView.builder(
                              controller: scroll,
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              itemExtent: heading == null ? rowHeight : null,
                              itemExtentBuilder: heading == null
                                  ? null
                                  : (n, _) => rowHeight + heading(n),
                              itemCount: rows,
                              itemBuilder: builder),
                        ),
                      ),
              ),
              if (tall) ...[
                Divider(height: 1, color: cc.line),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  child: Row(children: [
                    Expanded(
                      // Keys, for whoever has them.
                      child: screen.maxWidth < 600
                          ? const SizedBox()
                          : said(
                              'Up and Down to move · Enter to choose · Esc to '
                              'close',
                              color: cc.textTertiary,
                              size: 11.5),
                    ),
                    said('$found found', color: cc.textTertiary, size: 11.5),
                  ]),
                ),
              ],
            ]),
          ),
        ),
      );
    });
  }
}
