/// The account box of a journal line (owner, 23 Dec: "every account made in the
/// whole console must show, expense, loss, sub-head").
///
/// Opened, it shows every account under its heading; typing narrows that over
/// everything, and nothing is cut. Which accounts there are, their order and
/// what is found is `lib/data/account_choice.dart`; here is how they stand on
/// the screen: under the box, or over it where there is more room, and on a
/// phone above the keyboard.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/account_choice.dart';

/// A heading with how many of its accounts are shown, or one of them.
typedef _Row = ({
  AccountHeading? heading,
  int count,
  int off,
  JournalAccountOption? option,
});

List<_Row> _rowsOf(List<JournalAccountOption> found) {
  final rows = <_Row>[];
  for (final h in AccountHeading.values) {
    final under = [
      for (final o in found)
        if (o.heading == h) o,
    ];
    if (under.isEmpty) continue;
    final off = under.where((o) => o.off.isNotEmpty && !o.opens).length;
    rows.add((
      heading: h,
      count: under.where((o) => !o.opens).length - off,
      off: off,
      option: null,
    ));
    for (final o in under) {
      rows.add((heading: null, count: 0, off: 0, option: o));
    }
  }
  return rows;
}

/// The rows, and how high all of them are: the list ends where it ends, and the
/// bar beside it stands still while it is scrolled. Left to itself it guesses
/// both from the rows on show.
class _Rows extends SliverChildBuilderDelegate {
  const _Rows(super.builder, {super.childCount, required this.height});
  final double height;

  @override
  double? estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => height;
}

class AccountBox extends StatefulWidget {
  const AccountBox({
    super.key,
    required this.fieldKey,
    required this.options,
    required this.chosen,
    required this.detail,
    required this.onChosen,
    required this.onCleared,
    this.next,
  });

  /// The name of the text box.
  final Key fieldKey;

  /// Every account there is ([journalAccountOptions]).
  final List<JournalAccountOption> options;

  /// The name of the account on the line, null for none, and what it is.
  final String? chosen;
  final String detail;

  final ValueChanged<JournalAccountOption> onChosen;
  final VoidCallback onCleared;

  /// The box of the line that comes after this one: its amount.
  final FocusNode? next;

  @override
  State<AccountBox> createState() => _AccountBoxState();
}

class _AccountBoxState extends State<AccountBox> with WidgetsBindingObserver {
  static const _rowHeight = 50.0, _headingHeight = 32.0;

  /// Room kept to the sides of the screen, over the keyboard, and between the
  /// box and its list; and how much under the box is enough for the list to
  /// open there.
  static const _side = 16.0, _margin = 8.0, _gap = 2.0, _enough = 270.0;

  late final _text = TextEditingController(text: widget.chosen ?? '');
  late final _focus = FocusNode()..addListener(_onFocus);
  final _list = OverlayPortalController();
  final _scroll = ScrollController();

  /// The row that Enter takes, among those that can be chosen; -1 for none.
  int _at = -1;

  /// Counts the times room was made for the list: the last one goes on.
  int _turn = 0;

  /// What is looked for. The name of the account that is on the line looks for
  /// nothing: the whole list shows, to choose another.
  String get _query => _text.text == widget.chosen ? '' : _text.text;

  List<_Row> get _rows =>
      _rowsOf(journalSearchAccounts(widget.options, _query));

  static List<JournalAccountOption> _choices(List<_Row> rows) => [
    for (final r in rows)
      if (r.option case final o? when o.off.isEmpty) o,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(AccountBox old) {
    super.didUpdateWidget(old);
    // Chosen elsewhere: in the big card, or made new.
    final name = widget.chosen;
    if (name != old.chosen && name != null && name != _text.text) {
      _text.text = name;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The keyboard of a phone came or went: what is left of the screen changed,
  /// which a window over the page does not hear of by itself.
  @override
  void didChangeMetrics() {
    if (!mounted || !_list.isShowing) return;
    setState(() {});
    _makeRoom();
  }

  void _onFocus() {
    if (!_focus.hasFocus) {
      _takeWhole();
      return setState(_list.hide);
    }
    _text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _text.text.length,
    );
    _open();
  }

  void _open() {
    if (_list.isShowing) return;
    setState(() => _at = _query.trim().isEmpty ? -1 : 0);
    _list.show();
    _makeRoom();
  }

  /// On a phone the keyboard takes half of the screen: a box with too little
  /// room under it goes to the top of the form. More than once, because the
  /// window gives way to the keyboard little by little.
  Future<void> _makeRoom() async {
    if (MediaQuery.sizeOf(context).width >= 600) return;
    final turn = ++_turn;
    for (var i = 0; i < 4; i++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_focus.hasFocus || turn != _turn) return;
      final box = context.findRenderObject()! as RenderBox;
      final under = box.localToGlobal(Offset(0, box.size.height)).dy;
      final screen = MediaQueryData.fromView(View.of(context));
      if (screen.size.height - screen.viewInsets.bottom - under >= _enough) {
        continue;
      }
      await Scrollable.ensureVisible(
        context,
        alignment: 0,
        duration: const Duration(milliseconds: 100),
      );
    }
  }

  /// Left with the whole name of an account typed, it is that account, as if
  /// it had been chosen. Two of one name are told apart in the list alone.
  void _takeWhole() {
    if (widget.chosen != null) return;
    final name = _text.text.trim().toLowerCase();
    final named = [
      for (final o in widget.options)
        if (o.off.isEmpty && !o.opens && o.name.toLowerCase() == name) o,
    ];
    if (named.length != 1) return;
    _text.text = named.single.name;
    widget.onChosen(named.single);
  }

  /// The account is there: on a phone the keyboard closes, and where there is
  /// none typing goes on in the amount. With the focus on nothing, Tab began
  /// again at the top of the window, fourteen presses away from it.
  void _goOn() {
    final next = widget.next;
    next == null || MediaQuery.sizeOf(context).width < 600
        ? _focus.unfocus()
        : next.requestFocus();
  }

  void _onTyped(String text) {
    if (widget.chosen != null && text != widget.chosen) widget.onCleared();
    setState(() => _at = text.trim().isEmpty ? -1 : 0);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (!_list.isShowing) _list.show();
  }

  void _take(JournalAccountOption o) {
    if (o.off.isNotEmpty) return;
    if (o.opens) {
      // A sub-head that holds people shows them: one of them is meant.
      final words = accountsOf(o);
      _text.value = TextEditingValue(
        text: words,
        selection: TextSelection.collapsed(offset: words.length),
      );
      return _onTyped(words);
    }
    _text.text = o.name;
    widget.onChosen(o);
    _goOn();
  }

  void _enter() {
    final choices = _choices(_rows);
    if (!_list.isShowing || _at < 0 || _at >= choices.length) return _goOn();
    _take(choices[_at]);
  }

  void _move(int by) {
    if (!_list.isShowing) return _open();
    final rows = _rows;
    final choices = _choices(rows);
    if (choices.isEmpty) return;
    setState(() => _at = (_at + by).clamp(0, choices.length - 1));
    if (!_scroll.hasClients) return;
    var top = 0.0;
    for (final r in rows) {
      if (r.option == choices[_at]) break;
      top += _heightOf(r);
    }
    final at = _scroll.position;
    // The row, and the heading over it when it is the first one.
    final from = math.max(0.0, top - _heightOf(rows.first));
    if (from < at.pixels) {
      _scroll.jumpTo(from);
    } else if (top + _rowHeight > at.pixels + at.viewportDimension) {
      _scroll.jumpTo(
        math.min(top + _rowHeight - at.viewportDimension, at.maxScrollExtent),
      );
    }
  }

  double _heightOf(_Row r) => MediaQuery.textScalerOf(
    context,
  ).scale(r.heading == null ? _rowHeight : _headingHeight);

  Widget _overlay(BuildContext context, OverlayChildLayoutInfo info) {
    if (info.childPaintTransform.determinant() == 0) {
      return const SizedBox.shrink();
    }
    // The keyboard as the screen has it: a window takes it out of what it
    // tells its children.
    final screen = MediaQueryData.fromView(View.of(context));
    final box = MatrixUtils.transformRect(
      info.childPaintTransform,
      Offset.zero & info.childSize,
    );
    final whole = info.overlaySize;
    final floor =
        whole.height -
        math.max(screen.viewInsets.bottom, screen.viewPadding.bottom) -
        _margin;
    final below = floor - box.bottom - _gap;
    final above = box.top - screen.viewPadding.top - _margin - _gap;
    final up = below < _enough - _margin && above > below;
    return Stack(
      children: [
        Positioned(
          left: box.left,
          width: math.max(
            box.width,
            math.min(520, whole.width - box.left - _side),
          ),
          top: up ? null : box.bottom + _gap,
          bottom: up ? whole.height - box.top + _gap : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(
                _rowHeight * 2,
                math.min(440, up ? above : below),
              ),
            ),
            // Part of the box: a tap in the list does not close it.
            child: TextFieldTapRegion(child: ExcludeFocus(child: _shown())),
          ),
        ),
      ],
    );
  }

  Widget _shown() {
    final rows = _rows;
    final choices = _choices(rows);
    final marked = _at >= 0 && _at < choices.length ? choices[_at] : null;
    return Material(
      key: const ValueKey('account-list'),
      elevation: 6,
      color: cc.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        side: BorderSide(color: cc.line),
      ),
      child: rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'Nothing matches "${_query.trim()}".',
                key: const ValueKey('account-none'),
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
            )
          : Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: ListView.custom(
                controller: _scroll,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemExtentBuilder: (i, _) =>
                    i < rows.length ? _heightOf(rows[i]) : null,
                childrenDelegate: _Rows(
                  (context, i) => rows[i].heading == null
                      ? _account(rows[i].option!, marked)
                      : _heading(rows[i]),
                  childCount: rows.length,
                  height: rows.fold(0, (sum, r) => sum + _heightOf(r)),
                ),
              ),
            ),
    );
  }

  Widget _heading(_Row r) => Container(
    key: ValueKey('account-heading-${r.heading!.name}'),
    color: cc.mist,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    alignment: Alignment.centerLeft,
    child: Row(
      children: [
        Expanded(
          child: Text(
            r.heading!.label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.eyebrow(
              color: cc.textSecondary,
            ).copyWith(fontSize: 11, letterSpacing: .8),
          ),
        ),
        Text(
          '${r.count}${r.off == 0 ? '' : ' · ${r.off} switched off'}',
          maxLines: 1,
          style: AppType.bodySmall(
            color: cc.textTertiary,
          ).copyWith(fontSize: 11.5),
        ),
      ],
    ),
  );

  Widget _account(JournalAccountOption o, JournalAccountOption? marked) {
    final off = o.off.isNotEmpty;
    final person = o.partyId != null;
    final here = !off && widget.chosen != null && o.name == widget.chosen;
    return Material(
      color: o == marked ? cc.gold100 : Colors.transparent,
      child: InkWell(
        key: ValueKey('journal-option-${o.id}'),
        onTap: off ? null : () => _take(o),
        child: Padding(
          // People stand a step in, under the sub-head they are filed in.
          padding: EdgeInsets.only(left: person ? 26 : 14, right: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(
                        color: off ? cc.textTertiary : cc.textPrimary,
                      ).copyWith(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    if (off || o.detail.isNotEmpty)
                      Text(
                        off ? o.off : o.detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(
                          color: off ? cc.textTertiary : cc.textSecondary,
                        ).copyWith(fontSize: 11.5),
                      ),
                  ],
                ),
              ),
              if (o.opens && !off)
                Icon(Icons.chevron_right, size: 18, color: cc.textSecondary),
              if (here) Icon(Icons.check, size: 17, color: cc.success),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => OverlayPortal.overlayChildLayoutBuilder(
    controller: _list,
    overlayChildBuilder: _overlay,
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
        if (_list.isShowing)
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              setState(_list.hide),
      },
      child: TextField(
        key: widget.fieldKey,
        controller: _text,
        focusNode: _focus,
        onTap: _open,
        onChanged: _onTyped,
        onEditingComplete: _enter,
        decoration: InputDecoration(
          labelText: 'Account',
          hintText: 'Search any account',
          helperText: widget.chosen == null
              ? 'Any account: open the list, or type a name.'
              : widget.detail,
          helperMaxLines: 2,
          isDense: true,
          prefixIcon: const Icon(Icons.search, size: 18),
          suffixIcon: widget.chosen == null
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: () {
                    _text.clear();
                    widget.onCleared();
                  },
                ),
        ),
      ),
    ),
  );
}
