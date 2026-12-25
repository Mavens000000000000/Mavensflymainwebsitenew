/// The list as a tool, not a report.
///
/// ── WHAT THE AUDIT FOUND ───────────────────────────────────────────────
///
/// 41,000 lines of console, 70 `ListTile`s and 67 `Card`s — and two
/// `DataTable`s. Every list in this application is hand-rolled, which is
/// why not one of them can sort, choose its columns, select many rows,
/// or export what is on screen. Those are not features somebody forgot
/// once; they were impossible to have, because there was nothing to have
/// them in.
///
/// So this is the one table. Search, sort, column visibility, bulk
/// select, pagination, quick view and export live here, are written
/// once, and every section that adopts it gets all of them.
///
/// ── THE PROPERTIES THAT MATTER ─────────────────────────────────────────
///
/// A table that lies about what it is showing is worse than a list.
/// Three rules, each pinned by a test:
///
///   1. **Export exports what you are looking at** — the filtered rows,
///      the visible columns, in the order on screen. An export that
///      quietly dumps the whole collection is how somebody emails a
///      supplier a spreadsheet of every customer they have.
///   2. **Select-all selects the FILTERED set**, never the whole
///      dataset, and the bar says how many that is.
///   3. **A selection that the filter has hidden is still a selection,
///      and it is declared.** Acting on rows you cannot see is
///      legitimate — you selected them — but it must never be silent.
///
/// ── STATE OUTLIVES THE SCREEN ──────────────────────────────────────────
///
/// Give a table a `stateKey` and its search text, sort, hidden columns,
/// page and selection survive leaving the section and coming back. That
/// is the difference between an application and a website: you return to
/// the desk you left, not to the front door.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/export/exporter.dart';
import '../../../core/utils/export/print_columns.dart';

/// One column: how to render it, how to sort it, and what it is worth
/// as plain text (which is what search and export both need).
class AppColumn<T> {
  const AppColumn({
    required this.id,
    required this.label,
    required this.text,
    this.cell,
    this.width,
    this.minWidth = 120,
    this.flex = 1,
    this.numeric = false,
    this.hiddenByDefault = false,
    this.sortKey,
    this.searchable = true,
  });

  /// Stable across builds — column visibility and sort are remembered
  /// by this, so it must not be the label (labels get reworded).
  final String id;
  final String label;

  /// The cell as plain text. Search reads it, sort falls back to it,
  /// and export writes exactly this. One extractor, three consumers, so
  /// they cannot disagree about what a row says.
  final String Function(T) text;

  /// Optional rich cell — a pill, a link, an icon. When absent the
  /// [text] is rendered. Export ALWAYS uses [text]: a CSV cell
  /// containing a status pill is not a thing.
  final Widget Function(BuildContext, T)? cell;

  final double? width;

  /// Narrowest width a flex column is laid out at before the table
  /// scrolls sideways instead of squeezing further. Fixed [width]
  /// columns ignore it. The default keeps every existing table
  /// exactly as it was; a column whose values run long (Leads'
  /// Service) asks for more room here, per column, rather than the
  /// floor rising console-wide.
  final double minWidth;
  final int flex;
  final bool numeric;
  final bool hiddenByDefault;

  /// For columns whose text does not sort the way the value does — a
  /// date rendered `23 Aug` sorts alphabetically into nonsense.
  final Comparable Function(T)? sortKey;

  /// Set false for a column whose text is noise to search (a long note).
  final bool searchable;
}

/// A bulk action offered when rows are selected.
class AppBulkAction<T> {
  const AppBulkAction({
    required this.label,
    required this.icon,
    required this.onRun,
    this.destructive = false,
    this.confirms = true,
  });

  final String label;
  final IconData icon;
  final Future<void> Function(List<T>) onRun;

  /// Destructive actions are visually separated, and confirm by default.
  final bool destructive;

  /// Whether the TABLE puts up the confirmation.
  ///
  /// Set false when the action has its own, better one. The generic
  /// dialog can only say "Delete 4 rows?"; the Leads bulk delete counts
  /// the inquiries and the bookings separately and warns that bookings
  /// carry customer-uploaded passport and CNIC scans. Two dialogs in a
  /// row is worse than either, and the generic one is the one to drop.
  final bool confirms;
}

/// Rows matching [query] — every term must appear somewhere in the row,
/// so "khan hotel" finds the row that is both, not every row that is
/// either.
///
/// Pure and top-level on purpose: "what is on screen" is the definition
/// that export, select-all and the row count all depend on, so it is one
/// function three call sites share rather than three that drift.
List<T> appTableFilter<T>(
    List<T> rows, List<AppColumn<T>> columns, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return rows;
  final terms = q.split(RegExp(r'\s+'));
  return [
    for (final r in rows)
      if (_rowMatches(r, columns, terms)) r,
  ];
}

bool _rowMatches<T>(T row, List<AppColumn<T>> columns, List<String> terms) {
  // Hidden columns are searched too: a column being off the screen is a
  // layout choice, not a claim that the data does not exist.
  final hay = [
    for (final c in columns)
      if (c.searchable) c.text(row).toLowerCase(),
  ].join('   ');
  for (final t in terms) {
    if (!hay.contains(t)) return false;
  }
  return true;
}

/// [rows] sorted by [col]. Returns a new list; the input is untouched.
List<T> appTableSort<T>(List<T> rows, AppColumn<T>? col, bool ascending) {
  if (col == null) return rows;
  final out = [...rows];
  out.sort((a, b) {
    final ka = col.sortKey?.call(a) ?? col.text(a).toLowerCase();
    final kb = col.sortKey?.call(b) ?? col.text(b).toLowerCase();
    final r = Comparable.compare(ka, kb);
    return ascending ? r : -r;
  });
  return out;
}

/// The CSV body for [rows] across [visible] — always the plain text,
/// never a rendered cell, because a status pill is not a spreadsheet
/// value.
List<List<String>> appTableCsvRows<T>(
        List<AppColumn<T>> visible, List<T> rows) =>
    [
      for (final r in rows) [for (final c in visible) c.text(r)],
    ];

/// What a table remembers between visits.
class _Remembered {
  String search = '';
  String? sortId;
  bool ascending = true;
  Set<String> hidden = {};
  int page = 0;
  Set<String> selected = {};
}

/// Per-session, in-memory. Deliberately NOT persisted to disk: a filter
/// somebody set three weeks ago silently hiding rows today is a support
/// call, not a convenience.
final Map<String, _Remembered> _tableMemory = {};

/// Clears remembered table state. For tests, and for a sign-out.
void resetTableMemory() => _tableMemory.clear();

/// True on a phone-width window: narrower than 600 px.
///
/// One definition, shared by the table and by a screen that prepares
/// its toolbar for [AppTable.phoneToolbarGrid], so the two cannot
/// disagree about which layout is on screen.
bool appTableOnPhone(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 600;

class AppTable<T> extends StatefulWidget {
  const AppTable({
    super.key,
    required this.rows,
    required this.columns,
    required this.rowId,
    this.stateKey,
    this.onOpen,
    this.quickView,
    this.rowActions,
    this.actionsWidth = 76,
    this.bulkActions = const [],
    this.searchHint = 'Search',
    this.showSearch = true,
    this.searchFocus,
    this.initialSortId,
    this.initialAscending = true,
    this.pageSize = 50,
    this.exportName,
    this.exportAllRows,
    this.exportTitle,
    this.emptyTitle = 'Nothing here yet',
    this.emptyHint = '',
    this.toolbarExtras = const [],
    this.phoneToolbarGrid = false,
    this.dense = true,
    this.stickyHeader = true,
    this.bodyMaxHeight = 560,
  });

  final List<T> rows;
  final List<AppColumn<T>> columns;

  /// Stable identity per row — selection and quick view hang off it.
  final String Function(T) rowId;

  /// Remembered search/sort/columns/page/selection when set.
  final String? stateKey;

  /// Primary activation: open the record properly.
  final void Function(T)? onOpen;

  /// The peek. Returns the panel content for a row; shown beside the
  /// table on a wide window, as a sheet on a narrow one. Reading a row
  /// should not cost a navigation.
  final Widget Function(BuildContext, T)? quickView;

  final List<Widget> Function(BuildContext, T)? rowActions;

  /// Width of the trailing action slot, header and rows alike.
  ///
  /// It was a fixed 76px — room for two compact icon buttons — and the
  /// Procurement Desk put five to eight in it. A Row that overflows
  /// lays its children out from the left edge, so the LAST ones (Comms
  /// log, Delete, Open) fell past the table's rounded clip on every
  /// request row at every window width, with the header's matching
  /// 76px keeping the columns aligned so nothing looked missing. A
  /// table that needs more asks for it, once, here.
  final double actionsWidth;
  final List<AppBulkAction<T>> bulkActions;

  final String searchHint;

  /// Screens that already filter above the table (their own search
  /// field driving the row list) pass false, so the operator is not
  /// offered two near-identical search boxes stacked on one screen —
  /// the table's own search would then filter an already-filtered
  /// list and read as broken. The row-count text stays either way.
  final bool showSearch;

  /// The search field's own focus, for a screen that puts the cursor
  /// there itself (the console's Ctrl + K).
  final FocusNode? searchFocus;
  final String? initialSortId;
  final bool initialAscending;
  final int pageSize;

  /// Base filename for the CSV. Null hides the export control.
  final String? exportName;

  /// Owner (26 Dec): export/print is the WHOLE filtered set — every
  /// page, every scroll — never only the rows on screen. When the
  /// screen itself holds a window of a bigger collection (Booking
  /// CRM loads the newest 300), this loads the full set the screen's
  /// own filters apply to, and the table's search/sort then runs
  /// over all of it for the export alone.
  final Future<List<T>> Function()? exportAllRows;

  /// Report name on the print-columns chooser and the print title.
  final String? exportTitle;

  final String emptyTitle;
  final String emptyHint;
  final List<Widget> toolbarExtras;

  /// On a phone-width window, lay the toolbar out for a thumb: the
  /// search across the full width, then the controls two to a row at
  /// equal widths, each 44 px high, then the row count.
  ///
  /// Off by default, because half a phone is narrower than some
  /// controls can be: a `FilterDropdown` is as wide as its longest
  /// option and overflows when it is given less. A screen turns this
  /// on once every one of its [toolbarExtras] can shrink (Leads does).
  /// From 600 px up it changes nothing.
  final bool phoneToolbarGrid;
  final bool dense;

  /// Pin the header (and pager) and scroll the rows between them, so
  /// a long page never loses its column names or its pager
  /// (redesign spec §3). ON by default (layout restructure S-3a):
  /// a table that owns its scroll is the console's standard list
  /// behaviour. Screens that still wrap the table in an outer page
  /// scroll must drop that wrapper for the pin to hold — pass
  /// `stickyHeader: false` only for a table that is deliberately
  /// part of a scrolling page.
  ///
  /// On a phone-width window ([appTableOnPhone]) a table in a slot
  /// with a height pins nothing: its toolbar wraps to fill most of
  /// the slot, so the rows are laid out in the card at their full
  /// height and the table scrolls as a whole inside the slot, one
  /// scroller for every part of it; so it does at any width in a
  /// slot under 120 px. From 600 px up, in a slot too short for the
  /// card, the rows give up room down to 68 px and then the card is
  /// held and the table scrolls as a whole: see `_TableInSlot`.
  final bool stickyHeader;

  /// Height cap of the scrolling row area when [stickyHeader] is
  /// on. A cap, not a promise: in a bounded slot shorter than the
  /// cap plus the table's chrome, the body shrinks to fit the slot
  /// (see `_bodyHeightFor`) rather than overflowing it.
  final double bodyMaxHeight;

  @override
  State<AppTable<T>> createState() => _AppTableState<T>();
}

class _AppTableState<T> extends State<AppTable<T>> {
  late _Remembered _m;
  late final TextEditingController _search;
  T? _peeked;

  /// The sideways scroller's own controller, so the scrollbar under a
  /// table wider than its box has a position to read and to drag.
  final ScrollController _sideways = ScrollController();

  /// ── WHY THE SEARCH IS DEBOUNCED ────────────────────────────────────
  ///
  /// Filtering re-sorts the list and rebuilds every visible row. The
  /// Leads screen learned this the hard way before this table existed:
  /// un-debounced, typing a phone number was "ten full-screen rebuilds
  /// in a second". That fix lived in one screen; moving that screen
  /// onto a shared table without bringing the debounce along would have
  /// quietly reintroduced the defect it was written for — and then
  /// spread it to every other adopter.
  ///
  /// 250ms is the interval that screen already used.
  Timer? _debounce;
  static const _debounceFor = Duration(milliseconds: 250);

  @override
  void initState() {
    super.initState();
    final key = widget.stateKey;
    // Asked before the key is filled in: a remembered table used to
    // open with its oldest row first, whatever the screen had asked for.
    final first = key == null || !_tableMemory.containsKey(key);
    _m = key == null ? _Remembered() : (_tableMemory[key] ??= _Remembered());
    _m.sortId ??= widget.initialSortId;
    if (first) _m.ascending = widget.initialAscending;
    for (final c in widget.columns) {
      // Defaults apply once, on first sight of the column — a column
      // the operator unhid must stay unhidden on the next visit.
      if (c.hiddenByDefault && !_m.hidden.contains(c.id) && _isFirstSight(c)) {
        _m.hidden.add(c.id);
      }
    }
    // The SAME key `_isFirstSight` reads. Storing the bare id here
    // while looking up "$stateKey/$id" made every visit a first sight,
    // which re-hid a column the operator had deliberately unhidden.
    _seen.addAll([for (final c in widget.columns) '${widget.stateKey}/${c.id}']);
    _search = TextEditingController(text: _m.search);
  }

  static final Set<String> _seen = {};
  bool _isFirstSight(AppColumn<T> c) =>
      widget.stateKey == null || !_seen.contains('${widget.stateKey}/${c.id}');

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _sideways.dispose();
    super.dispose();
  }

  /// The text is applied to the controller immediately — the field must
  /// never feel laggy — and to the FILTER after the pause.
  void _onSearchChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(_debounceFor, () {
      if (!mounted) return;
      _set(() {
        _m.search = v;
        _m.page = 0;
      });
    });
  }

  /// The narrowest width the header and rows lay out without
  /// overflowing: every fixed column, the action slot, the selection
  /// checkbox, and each flex column's [AppColumn.minWidth] (120px
  /// unless the column asked for more) so a name or a number stays
  /// legible.
  double get _minTableWidth {
    var w = 0.0;
    for (final c in _visible) {
      w += c.width ?? c.minWidth;
    }
    if (widget.rowActions != null || widget.quickView != null) {
      w += widget.actionsWidth;
    }
    if (widget.bulkActions.isNotEmpty) w += 38;
    return w;
  }

  List<AppColumn<T>> get _visible =>
      [for (final c in widget.columns) if (!_m.hidden.contains(c.id)) c];

  /// The rows the operator is actually looking at: searched, then
  /// sorted. Export, select-all and the count all read THIS — one
  /// definition of "what is on screen", so they cannot drift apart.
  /// Filtered+sorted rows, computed once per (rows, search, sort).
  /// _filtered is read about ten times in one build (page count,
  /// page rows, pager, chrome height...); uncached, a 3,000-line
  /// statement filtered and sorted itself ten times per frame and
  /// the page sat waiting (owner, 20 Dec).
  List<T>? _filteredCache;
  Object? _filteredKey;

  List<T> get _filtered {
    final key = (
      identityHashCode(widget.rows),
      widget.rows.length,
      _m.search,
      _m.sortId,
      _m.ascending,
    );
    if (_filteredCache != null && _filteredKey == key) {
      return _filteredCache!;
    }
    final searched = appTableFilter(widget.rows, widget.columns, _m.search);
    final sortId = _m.sortId;
    final col = sortId == null
        ? null
        : widget.columns.where((c) => c.id == sortId).firstOrNull;
    final result = appTableSort(searched, col, _m.ascending);
    _filteredCache = result;
    _filteredKey = key;
    return result;
  }

  int get _pageCount =>
      widget.pageSize <= 0 ? 1 : (_filtered.length / widget.pageSize).ceil();

  List<T> get _pageRows {
    if (widget.pageSize <= 0) return _filtered;
    final all = _filtered;
    final start = (_m.page * widget.pageSize).clamp(0, all.length);
    final end = (start + widget.pageSize).clamp(0, all.length);
    return all.sublist(start, end);
  }

  void _set(VoidCallback f) => setState(f);

  void _sortBy(AppColumn<T> c) => _set(() {
        if (_m.sortId == c.id) {
          _m.ascending = !_m.ascending;
        } else {
          _m.sortId = c.id;
          _m.ascending = true;
        }
        _m.page = 0;
      });

  /// Every column the login may see, in screen order — the chooser
  /// ticks what prints/exports (owner, 26 Dec). Columns hidden on
  /// screen start unticked, so the default file is the screen's
  /// columns; ticking one adds it, Select all shows everything.
  List<AppColumn<T>> get _exportColumns => [
        for (final c in widget.columns)
          if (c.label.trim().isNotEmpty) c,
      ];

  Set<String> get _initiallyHidden {
    final cols = _exportColumns;
    final printCols = printColumnsOf([for (final c in cols) c.label]);
    return {
      for (var i = 0; i < cols.length; i++)
        if (_m.hidden.contains(cols[i].id)) printCols[i].id,
    };
  }

  /// The full filtered set for export/print: all pages, and — when
  /// the screen loads a window — the whole collection behind the
  /// screen's filters via [AppTable.exportAllRows].
  Future<List<T>> _exportRows() async {
    final loader = widget.exportAllRows;
    if (loader == null) return _filtered;
    final all = await loader();
    final searched = appTableFilter(all, widget.columns, _m.search);
    final col = _m.sortId == null
        ? null
        : widget.columns.where((c) => c.id == _m.sortId).firstOrNull;
    return appTableSort(searched, col, _m.ascending);
  }

  Future<void> _export() async {
    final name = widget.exportName;
    if (name == null) return;
    final cols = _exportColumns;
    final rows = await _exportRows();
    if (!mounted) return;
    await exportSheet(
      '$name-${DateTime.now().toIso8601String().substring(0, 10)}.csv',
      [for (final c in cols) c.label],
      appTableCsvRows(cols, rows),
      title: widget.exportTitle,
      reportKey: widget.stateKey ?? name,
      initiallyHidden: _initiallyHidden,
    );
  }

  Future<void> _print() async {
    final name = widget.exportName;
    if (name == null) return;
    final cols = _exportColumns;
    final rows = await _exportRows();
    if (!mounted) return;
    await exportPdf(
      widget.exportTitle ?? name,
      [for (final c in cols) c.label],
      appTableCsvRows(cols, rows),
      note: '${rows.length} rows — the full filtered list, '
          'not only the page on screen.',
      reportKey: widget.stateKey ?? name,
      initiallyHidden: _initiallyHidden,
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    // A page that no longer exists (the filter shrank the list under
    // it) shows an empty table on a non-empty result — clamp on read
    // rather than trying to catch every mutation.
    if (_m.page >= _pageCount) _m.page = _pageCount == 0 ? 0 : _pageCount - 1;

    final wide = MediaQuery.sizeOf(context).width >= 1180;
    // ── THE BODY HEIGHT RESPECTS THE SLOT IT WAS GIVEN ──────────────
    //
    // `bodyMaxHeight` was applied as a flat 560 whatever the slot:
    // toolbar + header + 560 of rows + pager is ~660px of table,
    // and a screen that puts the table in an `Expanded` under its
    // own header/KPI/search chrome can hand it far less than that
    // on a short window. The Column then overflowed its slot and
    // the last rows painted over whatever sat below the table
    // (Leads' "Load older leads" button, 2026-12-06 audit D5).
    //
    // The cap is now min(bodyMaxHeight, slot minus chrome). On a
    // tall screen nothing changes; on a short one the rows scroll
    // inside a shorter body instead of painting outside the card.
    // An unbounded slot (a table inside a page scroll) keeps the
    // flat cap, exactly as before.
    return LayoutBuilder(builder: (context, constraints) {
      final bodyHeight = _bodyHeightFor(constraints);
      // ── AND IT IS MEASURED, NOT ONLY ESTIMATED ──────────────────────
      //
      // The estimate above allows for a one-line toolbar and a little
      // more. A toolbar that wraps further (the Leads filters between
      // 600 and 1280 px) drew the card 14 to 48 px over the bottom of
      // its slot, and the sideways thumb's strip needs 12 px the
      // estimate never had. In a slot with a height, the card gets
      // what the real toolbar leaves (`_TableInSlot` measures it) and
      // the row area is `Flexible` inside the card: the estimate
      // stays as the cap, so nothing moves where it was right.
      final slotted = constraints.hasBoundedHeight;
      Widget inSlot(Widget child) => slotted
          ? Flexible(child: _ProbedRows(probe: _rowsProbe, child: child))
          : child;
      // ── ON A PHONE, ONE SCROLLER ───────────────────────────────────
      //
      // Pinned rows in a phone's slot are a scroller inside the
      // scroller the table moves in as a whole, and a finger on the
      // rows moves only the rows. Where the slot was shorter than the
      // row area (the Statement and the quotation list at 390 x 664)
      // the window showed nothing but rows once the table had moved,
      // and neither the search nor the pager could be reached again.
      // So on a phone a table in a slot lays its rows out in the card,
      // as `stickyHeader: false` does, and the table is the one thing
      // that scrolls. The header and the pager scroll with the rows.
      // The same in a slot under `_pinnedSlotMin` at any width (the
      // Procurement Desk at 1366 x 650 gives its table 82 px): no
      // table that fits such a slot has rows to pin.
      final pinned = widget.stickyHeader &&
          !(slotted &&
              (appTableOnPhone(context) ||
                  constraints.maxHeight < _pinnedSlotMin));
      final parts = <Widget>[
        _toolbar(filtered),
        if (_m.selected.isNotEmpty) _bulkBar(filtered),
        const SizedBox(height: AppSpace.sm),
        // ── THE TABLE IS AN OBJECT, NOT A REGION OF THE PAGE ──────────
        //
        // The header band, the rows and the pager were laid straight
        // onto the page background with nothing around them. Where the
        // rows ran out, the list simply stopped and a wash of page
        // colour continued to the bottom of the window — which reads as
        // a screen that failed to finish rendering rather than a list
        // that has seven rows in it.
        //
        // A surface, a hairline and a radius are what say "this is the
        // table, and it ends here". Clipped so the header's fill and the
        // last row's border are cut by the same corner instead of
        // squaring off inside a rounded box.
        DecoratedBox(
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
            // e1 — attached. One soft, close shadow: anything heavier
            // turns a data table into a floating card and starts
            // competing with the dialogs, which are the things that
            // genuinely sit above the page. This used to be an inline
            // hex here, which is a token without a name.
            boxShadow: AppShadows.e1,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            // ── THE TABLE SCROLLS SIDEWAYS BEFORE IT OVERFLOWS ──────
            //
            // Header and rows are plain Rows of fixed-width cells, and
            // the invoices set needs 730px of them. On a 1366px laptop
            // with the quick-peek open the table had 690px, so the
            // Status and Outstanding cells drew past the edge and the
            // Number and Customer columns — the ones that say WHICH
            // invoice — collapsed to nothing. On a phone every table
            // did. Below the width the fixed columns need, plus a
            // readable minimum for each flex column, the table takes
            // that width and scrolls horizontally instead.
            child: LayoutBuilder(builder: (context, box) {
              final need = _minTableWidth;
              // A phone gets one card a record. The wide table scrolled
              // sideways inside the page's own scroll, and a finger
              // that was not perfectly vertical moved the table and
              // left the page stuck.
              if (appTableOnPhone(context) && filtered.isNotEmpty) {
                return Column(mainAxisSize: MainAxisSize.min, children: [
                  _phoneSort(),
                  for (final r in _pageRows) _card(r),
                  if (_pageCount > 1) _pager(filtered.length),
                ]);
              }
              final body = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (filtered.isEmpty)
                    _empty()
                  else if (pinned) ...[
                    // Sticky mode: header and pager stay put, rows
                    // scroll between them inside the card.
                    _header(),
                    inSlot(ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: bodyHeight),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [for (final r in _pageRows) _row(r)],
                        ),
                      ),
                    )),
                    if (_pageCount > 1) _pager(filtered.length),
                  ] else ...[
                    _header(),
                    ..._pageRows.map(_row),
                    if (_pageCount > 1) _pager(filtered.length),
                  ],
                ],
              );
              // With no rows there are no columns to reach, so the
              // message is laid out in the box the window shows.
              // Centred in the full table width, a phone showed its
              // last few letters at the right edge and nothing else.
              if (!box.hasBoundedWidth ||
                  box.maxWidth >= need ||
                  filtered.isEmpty) {
                return body;
              }
              return _scrollsSideways(need, body);
            }),
          ),
        ),
      ];
      // ── AND THE ROWS NEVER SHRINK TO NOTHING ────────────────────────
      //
      // Shrinking the card into whatever the toolbar left could give
      // it a column header and no row under it, and a row area with
      // no height cannot be scrolled either. So where the pinned rows
      // would come out under `_rowsKept`, the card is held at
      // `_cardFloor`, which keeps the 80 px of rows the estimate
      // always kept, and the table scrolls as a whole inside the slot
      // (that is where the live table drew over the bottom of its
      // slot). Where it fits, this scroller has nowhere to go and
      // nothing changes. On a phone nothing is pinned, the card stands
      // whole, and this scroller is the only one.
      final Widget table = slotted
          ? SingleChildScrollView(
              primary: false,
              child: _TableInSlot(
                slot: constraints.maxHeight,
                probe: _rowsProbe,
                rowsKept: _rowsKept,
                floor: filtered.isEmpty || !pinned
                    // Nothing in the card scrolls by itself here (a
                    // message, or rows that are not pinned), so the
                    // card stands whole.
                    ? double.infinity
                    : _cardFloor,
                children: parts,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: parts,
            );

      if (!wide || _peeked == null || widget.quickView == null) {
        return table;
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: table),
          const SizedBox(width: AppSpace.md),
          SizedBox(width: 380, child: _peekPanel(_peeked as T)),
        ],
      );
    });
  }

  /// The sideways thumb: its thickness, the gap on each side of it,
  /// and the strip those add up to under the table.
  static const _thumb = 8.0;
  static const _thumbGap = AppSpace.xxs;
  static const _thumbRoom = _thumb + 2 * _thumbGap;

  /// The table at the width its columns [need], scrolling sideways in
  /// the box it was given, with a scrollbar that is always on show.
  ///
  /// Material draws no scrollbar on a horizontal scroller, and in a
  /// browser a mouse cannot drag the content. On a laptop window the
  /// last columns of the Booking CRM (Selling, Outstanding, the row's
  /// Open button) were out of reach for anybody who did not know
  /// shift + wheel. The thumb is there whenever the table is wider
  /// than its box; this method is not reached when it fits.
  ///
  /// The thumb has a strip of its own under the table, so it never
  /// lies over the last row or the pager. Its colours are the
  /// console's: the control edge at rest (3.4:1 on the card by day,
  /// 5:1 at night), secondary text under the pointer.
  Widget _scrollsSideways(double need, Widget body) {
    // The rows' own up-and-down scrollbar keeps the look it has in a
    // table that fits; only the sideways one wears this theme.
    final rowsScrollbar = ScrollbarTheme.of(context);
    return ScrollbarTheme(
      data: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(_thumb),
        crossAxisMargin: _thumbGap,
        // Clear of the card's rounded corners at both ends.
        mainAxisMargin: AppSpace.sm,
        radius: const Radius.circular(AppRadius.pill),
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.dragged)
                ? cc.textSecondary
                : cc.lineStrong),
      ),
      child: Scrollbar(
        controller: _sideways,
        thumbVisibility: true,
        // A phone browser's scrollbar is only for looking at unless
        // told otherwise; this one can be dragged everywhere.
        interactive: true,
        child: SingleChildScrollView(
          controller: _sideways,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: _thumbRoom),
          child: ScrollbarTheme(
            data: rowsScrollbar,
            child: SizedBox(width: need, child: body),
          ),
        ),
      ),
    );
  }

  /// The least room the rows are pinned in: the 80 px the estimate
  /// in [_bodyHeightFor] has always kept.
  ///
  /// Not more. Three rows (132 px) here also changed tables that fit
  /// their slot from 600 px up (the Procurement Desk at 1280 x 720
  /// went from an 80 px row area that fitted to 132 px that scrolled
  /// as a whole, the card's bottom cut off). The short phones that
  /// three rows were for no longer pin their rows at all (`build`).
  static const _rowsFloor = 80.0;

  /// The shortest slot a table pins its rows in, from 600 px up.
  ///
  /// The toolbar (at least 36 px), the gap under it (8) and the 80
  /// px of rows the estimate keeps add up to more than this. So a
  /// table that fits a shorter slot has rows shorter than 80 px,
  /// which lie in the card at the same place and size pinned or not,
  /// and laying them out unpinned there changes nothing on screen.
  /// A table that does not fit used to hold its 80 px of pinned rows
  /// in a window hardly taller than they are, where a finger on the
  /// rows moved only the rows. From this height up, a card held at
  /// `_cardFloor` leaves at least 40 px of the window that is not
  /// rows, and a drag there moves the table.
  static const _pinnedSlotMin = 120.0;

  /// The least height a pinned card is held at: the header band,
  /// [_rowsFloor], the pager when there is one, and the sideways
  /// thumb's strip. A card with fewer rows is shorter by itself; this
  /// only stops the layout taking the rows away.
  ///
  /// It errs tall (the header band is 27 px at the console's text
  /// size), so a slot under it is tried at its own height first, and
  /// the card is held only where the rows come out under
  /// [_rowsKept] there: see `_TableInSlot`.
  double get _cardFloor =>
      40 + _rowsFloor + (_pageCount > 1 ? 60 : 0) + _thumbRoom;

  /// The least a pinned row area is let shrink to before the card is
  /// held: the 80 px floor less the sideways thumb's strip. Where the
  /// card has no room for the strip, it takes its 12 px out of the
  /// rows, as it does wherever the slot is tight, rather than making
  /// the table scroll as a whole with the thumb below the slot (the
  /// Procurement Desk at 1280 x 720, which the live table fitted with
  /// half a pixel to spare).
  static const _rowsKept = _rowsFloor - _thumbRoom;

  /// What the pinned rows were given at their last layout.
  final _rowsProbe = _RowsProbe();

  /// The row-area height for this build: [AppTable.bodyMaxHeight],
  /// shrunk to fit a bounded slot once the table's own chrome
  /// (toolbar, gap, header band, pager, bulk bar, card borders) is
  /// taken out. Chrome heights are the widgets' own: the 38px
  /// control row, the header band's padding + label, the pager's
  /// 44px targets + padding, the bulk bar's margin + padding +
  /// buttons — plus slack for a toolbar that wraps to a second
  /// line on a narrow window. The estimate errs tall on purpose:
  /// a body a few pixels shorter than it could be is invisible,
  /// an overflow paints over the screen below. It is a cap: where
  /// the toolbar needs more than this allows, `build` lets the
  /// layout shrink the row area further, until the card is at
  /// `_cardFloor`.
  double _bodyHeightFor(BoxConstraints constraints) {
    if (!constraints.hasBoundedHeight) return widget.bodyMaxHeight;
    var chrome = 38.0 + AppSpace.sm + 36 + 48;
    if (_pageCount > 1) chrome += 60;
    if (_m.selected.isNotEmpty) chrome += 62;
    final room = constraints.maxHeight - chrome;
    if (room >= widget.bodyMaxHeight) return widget.bodyMaxHeight;
    return room < _rowsFloor ? _rowsFloor : room;
  }

  // ── toolbar ──────────────────────────────────────────────────────────

  /// Every control in the toolbar stands the same height.
  ///
  /// The search field, the Columns chip and the Export button were
  /// three different heights sitting on one line — the field noticeably
  /// the tallest, because a bordered `TextField` with a prefix icon
  /// sizes itself larger than a button does whatever `isDense` says.
  /// Nothing overlapped and nothing was misaligned; it simply looked
  /// like three controls that had never been in a room together.
  ///
  /// A row of controls reads as designed when their heights agree, and
  /// as assembled when they do not. This is the number they agree on.
  static const _control = 38.0;

  /// And on a phone, where a thumb does the pressing, this one.
  static const _touch = 44.0;

  Widget _toolbar(List<T> filtered) {
    final grid = widget.phoneToolbarGrid && appTableOnPhone(context);
    // In this order: the search (when the table shows one), the row
    // count, then the controls. `_toolbarGrid` takes them apart by
    // that order.
    final items = <Widget>[
        if (widget.showSearch)
        SizedBox(
          width: grid ? double.infinity : 260,
          height: grid ? _touch : _control,
          child: TextField(
            controller: _search,
            focusNode: widget.searchFocus,
            style: AppType.bodyDense(color: cc.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              // The field is height-constrained now, so its own vertical
              // padding has to come off or the text is clipped.
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              hintText: widget.searchHint,
              prefixIcon: const Icon(Icons.search, size: 17),
              prefixIconConstraints:
                  const BoxConstraints(minWidth: 34, minHeight: 34),
              suffixIcon: _m.search.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 15),
                      tooltip: 'Clear search',
                      onPressed: () {
                        // A click, not typing: no reason to wait.
                        _debounce?.cancel();
                        _set(() {
                          _m.search = '';
                          _search.clear();
                          _m.page = 0;
                        });
                      },
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
            ),
            onChanged: _onSearchChanged,
          ),
        ),
        Text(
          _m.search.trim().isEmpty
              ? '${widget.rows.length} '
                  'row${widget.rows.length == 1 ? '' : 's'}'
              : '${filtered.length} of ${widget.rows.length}',
          style: AppType.labelSmall(),
        ),
        ...widget.toolbarExtras,
        _columnsMenu(cell: grid),
        if (widget.exportName != null)
          OutlinedButton.icon(
            icon: const Icon(Icons.download_outlined, size: 15),
            label: const Text('Export'),
            // Height through the button's OWN style, not a SizedBox
            // around it. Wrapping it constrained the Row that holds the
            // icon and the label, and the label was the part that lost
            // — the toolbar came back with a lone download glyph and no
            // word next to it. A Material button already knows how to
            // be a given height; it does not know how to be squeezed.
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, _control),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.smd),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
            ),
            onPressed: filtered.isEmpty && widget.exportAllRows == null
                ? null
                : _export,
          ),
        if (widget.exportName != null)
          OutlinedButton.icon(
            key: const ValueKey('app-table-print'),
            icon: const Icon(Icons.print_outlined, size: 15),
            label: const Text('Print'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, _control),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.smd),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
            ),
            onPressed: filtered.isEmpty && widget.exportAllRows == null
                ? null
                : _print,
          ),
      ];
    if (grid) return _toolbarGrid(items);
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: items,
    );
  }

  /// The toolbar on a phone, for a table that asked for it
  /// ([AppTable.phoneToolbarGrid]): the search across the full width,
  /// the controls two to a row at equal widths and 44 px high, and
  /// the row count last, as the caption of the table under it.
  ///
  /// Left to wrap, five filters of five different widths took four
  /// ragged lines at 390 px, each 26 px high: under the 44 px a thumb
  /// needs, and no tidier for it.
  Widget _toolbarGrid(List<Widget> items) {
    final lead = widget.showSearch ? 2 : 1;
    final count = items[lead - 1];
    final controls = items.sublist(lead);
    Widget cell(int i) => Expanded(
          child: i < controls.length
              ? SizedBox(height: _touch, child: controls[i])
              : const SizedBox(),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showSearch) ...[
          items.first,
          const SizedBox(height: AppSpace.sm),
        ],
        for (var i = 0; i < controls.length; i += 2) ...[
          Row(children: [
            cell(i),
            const SizedBox(width: AppSpace.sm),
            cell(i + 1),
          ]),
          const SizedBox(height: AppSpace.sm),
        ],
        count,
      ],
    );
  }

  /// [cell] is the phone grid's version: the same menu behind a
  /// control that fills the cell it is given, framed like the filters
  /// beside it. Words only: with the icon in front, "Columns · 8
  /// hidden" did not fit half of a 390 px screen.
  Widget _columnsMenu({bool cell = false}) {
    final hiddenCount = _m.hidden.length;
    final label =
        hiddenCount == 0 ? 'Columns' : 'Columns · $hiddenCount hidden';
    return PopupMenuButton<String>(
      tooltip: 'Choose columns',
      // The menu stays open while ticking: choosing five columns should
      // not be five trips to the same button.
      onSelected: (id) => _set(() {
        if (!_m.hidden.remove(id)) _m.hidden.add(id);
      }),
      itemBuilder: (context) => [
        for (final c in widget.columns)
          CheckedPopupMenuItem(
            value: c.id,
            checked: !_m.hidden.contains(c.id),
            child: Text(c.label),
          ),
      ],
      child: cell
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm2),
              decoration: BoxDecoration(
                color: cc.surface,
                borderRadius: BorderRadius.circular(AppRadius.xs),
                border: Border.all(color: cc.lineStrong),
              ),
              alignment: Alignment.centerLeft,
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: cc.textPrimary)),
            )
          : Chip(
        avatar: const Icon(Icons.view_column_outlined, size: 15),
        label: Text(label),
        labelStyle: AppType.bodySmall(),
        // A Chip defaults to a pill and to whatever height its content
        // implies. Pinned to the same height and the same corner as the
        // field and the button beside it.
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          side: BorderSide(color: cc.line),
        ),
        backgroundColor: cc.surface,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.xs, vertical: 9),
      ),
    );
  }

  // ── bulk ─────────────────────────────────────────────────────────────

  Widget _bulkBar(List<T> filtered) {
    final visibleIds = {for (final r in filtered) widget.rowId(r)};
    final offscreen =
        _m.selected.where((id) => !visibleIds.contains(id)).length;
    final chosen = [
      for (final r in widget.rows)
        if (_m.selected.contains(widget.rowId(r))) r,
    ];
    // ── FULL WIDTH, AND THE SAME CONTROL HEIGHT AS THE TOOLBAR ────────
    //
    // This bar shrink-wrapped its contents, so it ended two thirds of
    // the way across while the table below ran the full width — a
    // floating tab with nothing beneath its right edge. And its buttons
    // took their default Material size, which is noticeably taller than
    // the 38 the toolbar directly above had just settled on, so the two
    // rows of controls disagreed with each other on the same screen.
    //
    // Full width lines its edges up with the table it acts on, which is
    // also what says the two are the same object.
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: AppSpace.sm),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.smd, vertical: AppSpace.xs),
      decoration: BoxDecoration(
        color: cc.gold100,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.gold700.withValues(alpha: .22)),
      ),
      child: Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            // Never silent about a selection the filter is hiding.
            offscreen == 0
                ? '${_m.selected.length} selected'
                : '${_m.selected.length} selected '
                    '($offscreen not shown by this filter)',
            style: AppType.bodySmall(color: cc.ink900)
                .copyWith(fontWeight: FontWeight.w600),
          ),
          TextButton(
            onPressed: () => _set(_m.selected.clear),
            child: const Text('Clear'),
          ),
          for (final a in widget.bulkActions)
            a.destructive
                ? OutlinedButton.icon(
                    icon: Icon(a.icon, size: 15, color: cc.error),
                    label: Text(a.label,
                        style: TextStyle(color: cc.error)),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, _control),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.smd),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                    ),
                    onPressed: () => _runBulk(a, chosen),
                  )
                : FilledButton.tonalIcon(
                    icon: Icon(a.icon, size: 15),
                    label: Text(a.label),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, _control),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.smd),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                    ),
                    onPressed: () => _runBulk(a, chosen),
                  ),
        ],
      ),
    );
  }

  Future<void> _runBulk(AppBulkAction<T> a, List<T> chosen) async {
    if (a.destructive && a.confirms) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${a.label} ${chosen.length} '
              'row${chosen.length == 1 ? '' : 's'}?'),
          content: const Text('This applies to every selected row, '
              'including any the current filter is not showing.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(a.label)),
          ],
        ),
      );
      if (ok != true) return;
    }
    await a.onRun(chosen);
    if (mounted) _set(_m.selected.clear);
  }

  // ── grid ─────────────────────────────────────────────────────────────

  static const _rowH = 42.0;

  /// A fixed-width column stays fixed; everything else shares what is
  /// left. A status column has no business growing with the window.
  Widget _sized(AppColumn<T> c, Widget child) => c.width != null
      ? SizedBox(width: c.width, child: child)
      : Expanded(flex: c.flex, child: child);

  Widget _header() {
    final filtered = _filtered;
    final allShown = filtered.isNotEmpty &&
        filtered.every((r) => _m.selected.contains(widget.rowId(r)));
    return Container(
      decoration: BoxDecoration(
        // A quiet header (2026-12-08): the page ground with secondary
        // type. It was a solid navy band made to match the navy side
        // menu; the menu is white now, and the band was the one slab
        // of the old look left on every list. The lineStrong rule
        // underneath is what separates header from row.
        color: cc.mist,
        border: Border(bottom: BorderSide(color: cc.lineStrong)),
      ),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs2),
      child: Row(children: [
        if (widget.bulkActions.isNotEmpty)
          SizedBox(
            width: 38,
            child: Checkbox(
              value: allShown,
              // Select-all takes the FILTERED set, never the whole
              // dataset — the checkbox at the top of a search result
              // that quietly selects 4,000 rows is a classic.
              onChanged: (v) => _set(() {
                for (final r in filtered) {
                  final id = widget.rowId(r);
                  if (v == true) {
                    _m.selected.add(id);
                  } else {
                    _m.selected.remove(id);
                  }
                }
              }),
            ),
          ),
        for (final c in _visible) _sized(c, _headCell(c)),
        if (widget.rowActions != null || widget.quickView != null)
          SizedBox(width: widget.actionsWidth),
      ]),
    );
  }

  Widget _headCell(AppColumn<T> c) {
    final sorted = _m.sortId == c.id;
    return InkWell(
      onTap: () => _sortBy(c),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
        child: Row(
          mainAxisAlignment:
              c.numeric ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: [
            Flexible(
              child: Text(c.label,
                  overflow: TextOverflow.ellipsis,
                  // Spec §3: 10.5px letterspaced header labels, in
                  // secondary type on the paper band: 9.7:1 by day,
                  // 10.6:1 at night.
                  style: AppType.labelSmall(color: cc.textPrimary)
                      .copyWith(
                          fontSize: 10.5,
                          letterSpacing: 1.0,
                          fontWeight: FontWeight.w700)),
            ),
            if (sorted)
              Icon(
                  _m.ascending
                      ? Icons.arrow_upward
                      : Icons.arrow_downward,
                  size: 12,
                  // The heading colour: navy by day, near-white at
                  // night, so the arrow is the strongest mark in the
                  // header and says which column orders the list.
                  color: cc.ink800),
          ],
        ),
      ),
    );
  }

  Widget _row(T r) {
    final id = widget.rowId(r);
    final selected = _m.selected.contains(id);
    final peeked = _peeked != null && widget.rowId(_peeked as T) == id;
    return InkWell(
      // ── NO onDoubleTap, DELIBERATELY ──────────────────────────────────
      //
      // Double-click-to-open is a desktop convention and it costs every
      // SINGLE click a ~300ms wait, because the recognizer has to hold
      // the first tap to see whether a second one follows. On a brief
      // whose whole thesis is "reduce clicks, feel instant", making the
      // most common interaction in the application feel laggy to buy a
      // shortcut nobody asked for is a bad trade. Caught by a widget
      // test: with a double-tap handler attached the peek never opened
      // on a single tap at all.
      //
      // One click peeks. The Open control — in the row and in the peek —
      // is the explicit way through, which is also the accessible one.
      onTap: widget.quickView != null
          ? () => _openPeek(r)
          : (widget.onOpen == null ? null : () => widget.onOpen!(r)),
      // A row you can click should say so before you click it. Without
      // a hover state the only feedback is the peek panel appearing,
      // which is after the fact — and on a list of near-identical rows
      // it is also how you lose track of which one you are pointing at.
      hoverColor: cc.mist.withValues(alpha: .55),
      child: Container(
        constraints: BoxConstraints(minHeight: widget.dense ? _rowH : 46),
        decoration: BoxDecoration(
          color: peeked
              ? cc.gold100
              : selected
                  ? cc.mist
                  : null,
          border: Border(
              bottom: BorderSide(color: cc.line, width: .6)),
        ),
        child: Row(children: [
          if (widget.bulkActions.isNotEmpty)
            SizedBox(
              width: 38,
              child: Checkbox(
                value: selected,
                onChanged: (v) => _set(() {
                  if (v == true) {
                    _m.selected.add(id);
                  } else {
                    _m.selected.remove(id);
                  }
                }),
              ),
            ),
          for (final c in _visible)
            _sized(
              c,
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                child: Align(
                  alignment: c.numeric
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: c.cell != null
                      ? c.cell!(context, r)
                      : Text(c.text(r),
                          overflow: TextOverflow.ellipsis,
                          style: c.numeric
                              // Tabular figures, so columns of money
                              // line up on the decimal.
                              ? AppType.bodyDense(
                                      color: cc.textPrimary)
                                  .copyWith(fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ])
                              : AppType.bodyDense(
                                  color: cc.textPrimary)),
                ),
              ),
            ),
          if (widget.rowActions != null || widget.quickView != null)
            SizedBox(
              width: widget.actionsWidth,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ...?widget.rowActions?.call(context, r),
                  if (widget.onOpen != null)
                    IconButton(
                      tooltip: 'Open',
                      // Compact like every row action beside it: on a
                      // touch platform the default 48px tap target
                      // made Delete + Open 88px in a 76px slot.
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                          minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.open_in_new, size: 15),
                      onPressed: () => widget.onOpen!(r),
                    ),
                ],
              ),
            ),
        ]),
      ),
    );
  }

  /// The phone's stand-in for the column header: what the cards are
  /// sorted by, and tick-all when rows can be ticked.
  Widget _phoneSort() {
    final sortable = [for (final c in _visible) if (c.label.isNotEmpty) c];
    final current =
        sortable.where((c) => c.id == _m.sortId).firstOrNull;
    final ids = [for (final r in _pageRows) widget.rowId(r)];
    final all = ids.isNotEmpty && ids.every(_m.selected.contains);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
      decoration: BoxDecoration(
          color: cc.mist,
          border: Border(bottom: BorderSide(color: cc.line))),
      child: Row(children: [
        if (widget.bulkActions.isNotEmpty)
          SizedBox(
            width: 44,
            height: 44,
            child: Checkbox(
              value: all,
              onChanged: (v) => _set(() {
                if (v == true) {
                  _m.selected.addAll(ids);
                } else {
                  _m.selected.removeAll(ids);
                }
              }),
            ),
          ),
        Expanded(
          child: PopupMenuButton<AppColumn<T>>(
            key: const ValueKey('phone-sort'),
            tooltip: 'Sort',
            onSelected: _sortBy,
            itemBuilder: (_) => [
              for (final c in sortable)
                PopupMenuItem(value: c, child: Text(c.label)),
            ],
            child: SizedBox(
              height: 44,
              child: Row(children: [
                Icon(Icons.swap_vert, size: 18, color: cc.textSecondary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                      current == null
                          ? 'Sort'
                          : 'Sorted by ${current.label}',
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: cc.textSecondary)
                          .copyWith(fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  /// One record on a phone: its first column as the title, the rest as
  /// "label · value" lines, its actions along the bottom.
  Widget _card(T r) {
    final id = widget.rowId(r);
    final selected = _m.selected.contains(id);
    // A column with no heading, or the Actions column, holds buttons.
    bool isActions(AppColumn<T> c) =>
        c.label.trim().isEmpty || c.id == 'actions';
    final cols = [for (final c in _visible) if (!isActions(c)) c];
    final acts = [for (final c in _visible) if (isActions(c)) c];
    Widget value(AppColumn<T> c, {bool title = false}) => c.cell != null
        ? c.cell!(context, r)
        : Text(c.text(r).isEmpty ? '—' : c.text(r),
            maxLines: title ? 2 : 3,
            overflow: TextOverflow.ellipsis,
            style: title
                ? AppType.body(color: cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)
                : AppType.bodyDense(color: cc.textPrimary));
    final hasActions = acts.isNotEmpty ||
        widget.rowActions != null ||
        widget.onOpen != null;
    return InkWell(
      key: ValueKey('phone-card-$id'),
      onTap: widget.quickView != null
          ? () => _openPeek(r)
          : (widget.onOpen == null ? null : () => widget.onOpen!(r)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.sm, AppSpace.sm, AppSpace.sm, AppSpace.xs),
        decoration: BoxDecoration(
          color: selected ? cc.mist : null,
          border: Border(bottom: BorderSide(color: cc.line)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.bulkActions.isNotEmpty)
            SizedBox(
              width: 44,
              height: 44,
              child: Checkbox(
                value: selected,
                onChanged: (v) => _set(() {
                  if (v == true) {
                    _m.selected.add(id);
                  } else {
                    _m.selected.remove(id);
                  }
                }),
              ),
            ),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (cols.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Align(
                          alignment: Alignment.centerLeft,
                          child: value(cols.first, title: true)),
                    ),
                  // Two to a line, each under its own small heading: a
                  // booking's twelve columns stay one thumb-scroll tall.
                  LayoutBuilder(builder: (context, box) {
                    final half = (box.maxWidth - AppSpace.sm) / 2;
                    return Wrap(
                        spacing: AppSpace.sm,
                        runSpacing: 6,
                        children: [
                          for (final c in cols.skip(1))
                            if (c.cell != null || c.text(r).trim().isNotEmpty)
                              SizedBox(
                                width: half,
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(c.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppType.bodySmall(
                                                  color: cc.textSecondary)
                                              .copyWith(fontSize: 11)),
                                      Align(
                                          alignment: Alignment.centerLeft,
                                          child: value(c)),
                                    ]),
                              ),
                        ]);
                  }),
                  if (hasActions)
                    Align(
                      alignment: Alignment.centerRight,
                      // Thumb-sized: the table's 32 px icons are for a
                      // mouse.
                      child: IconButtonTheme(
                        data: IconButtonThemeData(
                            style: IconButton.styleFrom(
                                minimumSize: const Size(44, 44),
                                tapTargetSize:
                                    MaterialTapTargetSize.padded)),
                        child: Wrap(
                            alignment: WrapAlignment.end,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              for (final c in acts)
                                if (c.cell != null) c.cell!(context, r),
                              ...?widget.rowActions?.call(context, r),
                              if (widget.onOpen != null)
                                TextButton.icon(
                                  onPressed: () => widget.onOpen!(r),
                                  icon:
                                      const Icon(Icons.open_in_new, size: 16),
                                  label: const Text('Open'),
                                ),
                            ]),
                      ),
                    ),
                ]),
          ),
        ]),
      ),
    );
  }

  /// Spec §3 pager: "Showing X–Y of Z" plus numbered page buttons,
  /// every target 44px so a thumb at 390px lands where it aimed
  /// (S1). The count text is the Row's elastic child — no Spacer
  /// cliff for the toolbar checker to find.
  Widget _pager(int total) {
    final from = _m.page * widget.pageSize + 1;
    final to = ((_m.page + 1) * widget.pageSize).clamp(0, total);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.sm),
      child: Row(children: [
        Expanded(
          child: Text('Showing $from–$to of $total',
              overflow: TextOverflow.ellipsis,
              style: AppType.labelSmall()),
        ),
        IconButton(
          tooltip: 'Previous page',
          constraints:
              const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
          icon: const Icon(Icons.chevron_left, size: 18),
          onPressed: _m.page == 0 ? null : () => _set(() => _m.page--),
        ),
        for (final p in _pageWindow())
          if (p < 0)
            SizedBox(
              width: 44,
              height: 44,
              child: Icon(Icons.more_horiz,
                  size: 16, color: cc.textTertiary),
            )
          else
            _pageButton(p),
        IconButton(
          tooltip: 'Next page',
          constraints:
              const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
          icon: const Icon(Icons.chevron_right, size: 18),
          onPressed:
              _m.page + 1 >= _pageCount ? null : () => _set(() => _m.page++),
        ),
      ]),
    );
  }

  /// Page numbers to show: all of them when there are few, otherwise
  /// first, last and the current page's neighbours, with -1 marking
  /// a gap.
  List<int> _pageWindow() {
    final count = _pageCount;
    final current = _m.page;
    if (count <= 7) return [for (var i = 0; i < count; i++) i];
    final keep = <int>{0, count - 1, current - 1, current, current + 1}
        .where((p) => p >= 0 && p < count)
        .toList()
      ..sort();
    final out = <int>[];
    for (var i = 0; i < keep.length; i++) {
      if (i > 0 && keep[i] - keep[i - 1] > 1) out.add(-1);
      out.add(keep[i]);
    }
    return out;
  }

  Widget _pageButton(int page) {
    final active = page == _m.page;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: active ? cc.ink800 : cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: InkWell(
          onTap: active ? null : () => _set(() => _m.page = page),
          borderRadius: BorderRadius.circular(AppRadius.xs),
          child: Container(
            constraints:
                const BoxConstraints(minWidth: 44, minHeight: 44),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xs),
              border:
                  Border.all(color: active ? cc.ink800 : cc.line),
            ),
            child: Text('${page + 1}',
                style: AppType.labelSmall(
                        // ink800 is the heading navy in light and the
                        // heading white in dark — the digit on it
                        // flips with it.
                        color: active
                            ? (cc.dark ? cc.paper : Colors.white)
                            : cc.textSecondary)
                    .copyWith(fontSize: 12)),
          ),
        ),
      ),
    );
  }

  Widget _empty() {
    final searching = _m.search.trim().isNotEmpty;
    return Padding(
      // Room at the sides too: on a phone the lines wrap, and they
      // should not wrap against the card's edge.
      padding: const EdgeInsets.symmetric(
          vertical: AppSpace.xl, horizontal: AppSpace.md),
      child: Center(
        child: Column(children: [
          Icon(searching ? Icons.search_off : Icons.inbox_outlined,
              size: 28, color: cc.textTertiary),
          const SizedBox(height: AppSpace.sm),
          Text(
              searching
                  ? 'Nothing matches "${_m.search.trim()}"'
                  : widget.emptyTitle,
              textAlign: TextAlign.center,
              style: AppType.h3()),
          if (searching || widget.emptyHint.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
                searching
                    ? '${widget.rows.length} rows are loaded — the search '
                        'is hiding them, nothing is missing.'
                    : widget.emptyHint,
                textAlign: TextAlign.center,
                style: AppType.bodySmall()),
          ],
          if (searching) ...[
            const SizedBox(height: AppSpace.sm),
            TextButton(
              onPressed: () {
                _debounce?.cancel();
                _set(() {
                  _m.search = '';
                  _search.clear();
                  _m.page = 0;
                });
              },
              child: const Text('Clear the search'),
            ),
          ],
        ]),
      ),
    );
  }

  // ── quick view ───────────────────────────────────────────────────────

  void _openPeek(T r) {
    if (MediaQuery.sizeOf(context).width >= 1180) {
      _set(() => _peeked = r);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .82,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: _peekBody(r, sheet: true),
        ),
      ),
    );
  }

  Widget _peekPanel(T r) => Container(
        decoration: BoxDecoration(
          color: cc.surface,
          border: Border.all(color: cc.line),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          // e1, like the table card beside it (S-1): the peek was the
          // one resting surface on the screen with no elevation, so
          // it read as part of the page wash rather than a panel.
          boxShadow: AppShadows.e1,
        ),
        padding: const EdgeInsets.all(AppSpace.smd),
        child: _peekBody(r),
      );

  Widget _peekBody(T r, {bool sheet = false}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Expanded(
                child: Text('Quick view',
                    style: AppType.labelSmall()
                        .copyWith(fontWeight: FontWeight.w700))),
            IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close, size: 16),
              onPressed: () => sheet
                  ? Navigator.pop(context)
                  : _set(() => _peeked = null),
            ),
          ]),
          const Divider(height: AppSpace.smd),
          Flexible(
            child: SingleChildScrollView(
              child: widget.quickView!(context, r),
            ),
          ),
          if (widget.onOpen != null) ...[
            const SizedBox(height: AppSpace.sm),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                icon: const Icon(Icons.open_in_new, size: 15),
                label: const Text('Open'),
                onPressed: () {
                  if (sheet) Navigator.pop(context);
                  widget.onOpen!(r);
                },
              ),
            ),
          ],
        ],
      );
}

/// A table in a slot with a height: the toolbar (every child but the
/// last) at the height it turns out to need, then the card (the last
/// child) in what the slot has left, but never in less than [floor].
///
/// A `Column` cannot do this: it can shrink a `Flexible` card to what
/// is left, but it cannot stop at a floor, and the toolbar's height is
/// not known until it is laid out (it wraps on a narrow window).
/// This sits inside a scroller, so a card kept at its floor makes the
/// table taller than the slot and the whole table scrolls there.
class _TableInSlot extends MultiChildRenderObjectWidget {
  const _TableInSlot({
    required this.slot,
    required this.floor,
    required this.probe,
    required this.rowsKept,
    required super.children,
  });

  /// The height of the slot the table was given.
  final double slot;

  /// The least height the card may be held to; infinite for a card
  /// that must stand at its full height.
  final double floor;

  /// Where the card's pinned rows say what they were given.
  final _RowsProbe probe;

  /// The least row area that does not make a card under [floor]
  /// held: tried in the slot first, a card is held only where its
  /// rows come out shorter than this.
  final double rowsKept;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTableInSlot(slot, floor, probe, rowsKept);

  @override
  void updateRenderObject(
      BuildContext context, _RenderTableInSlot renderObject) {
    renderObject
      ..slot = slot
      ..floor = floor
      ..probe = probe
      ..rowsKept = rowsKept;
  }
}

/// What a pinned row area was given at its last layout, written by
/// `_ProbedRows` while the card is laid out and read by
/// `_RenderTableInSlot` straight after.
class _RowsProbe {
  double height = 0;

  /// True when the rows took all the height they were offered: they
  /// were shortened by the room, not by their own cap or length.
  bool squeezed = false;
}

/// The pinned row area, unchanged, reporting its height to a probe.
class _ProbedRows extends SingleChildRenderObjectWidget {
  const _ProbedRows({required this.probe, required super.child});

  final _RowsProbe probe;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderProbedRows(probe);

  @override
  void updateRenderObject(
      BuildContext context, _RenderProbedRows renderObject) {
    renderObject.probe = probe;
  }
}

class _RenderProbedRows extends RenderProxyBox {
  _RenderProbedRows(this.probe);

  _RowsProbe probe;

  @override
  void performLayout() {
    super.performLayout();
    probe
      ..height = size.height
      ..squeezed = size.height >= constraints.maxHeight;
  }
}

class _InSlotParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderTableInSlot extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _InSlotParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _InSlotParentData> {
  _RenderTableInSlot(this._slot, this._floor, this._probe, this._rowsKept);

  double _slot;
  set slot(double value) {
    if (value == _slot) return;
    _slot = value;
    markNeedsLayout();
  }

  double _floor;
  set floor(double value) {
    if (value == _floor) return;
    _floor = value;
    markNeedsLayout();
  }

  _RowsProbe _probe;
  set probe(_RowsProbe value) {
    if (identical(value, _probe)) return;
    _probe = value;
    markNeedsLayout();
  }

  double _rowsKept;
  set rowsKept(double value) {
    if (value == _rowsKept) return;
    _rowsKept = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _InSlotParentData) {
      child.parentData = _InSlotParentData();
    }
  }

  @override
  void performLayout() {
    // As the `Column` this stands in for: children from the left
    // edge, each as wide as it asks to be within the slot's width.
    final loose = BoxConstraints(maxWidth: constraints.maxWidth);
    var width = 0.0;
    var height = 0.0;
    var held = false;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      var box = loose;
      if (child == lastChild) {
        final room = _slot - height;
        held = room < _floor;
        if (held && _floor.isFinite && room > 0) {
          // The floor errs tall. Try the card in the room there is,
          // and hold it only where its rows come out short there. A
          // card that fits is laid out once, at this same size.
          child.layout(loose.copyWith(maxHeight: room), parentUsesSize: true);
          held = _probe.squeezed && _probe.height < _rowsKept;
        }
        box = loose.copyWith(maxHeight: held ? _floor : room);
      }
      child.layout(box, parentUsesSize: true);
      (child.parentData! as _InSlotParentData).offset = Offset(0, height);
      if (child.size.width > width) width = child.size.width;
      height += child.size.height;
    }
    // A card that fitted cannot have made the table taller than the
    // slot; the sum can still come out a hair over, and a hair is
    // enough to make the scroller around this take hold of a drag.
    if (!held && height > _slot) height = _slot;
    size = constraints.constrain(Size(width, height));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
