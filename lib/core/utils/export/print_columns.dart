/// Print columns chooser (owner, 26 Dec 2026): before a report prints
/// or exports, every column gets a tick — what is ticked shows, what
/// is unticked is left out of the print and the Excel alike. All
/// columns start ticked, so the old output is the default output.
///
/// One shared mechanism for every headers/rows report: the caller
/// hands over the columns this login is allowed to see (a CEO-only
/// column stripped for staff never reaches the chooser, so it cannot
/// be ticked back), the dialog returns the hidden column ids, and
/// [filterPrintColumns] drops those columns from headers and rows.
///
/// The selection is remembered per report on this computer
/// (`mf.printColumns.<reportKey>` in localStorage) as the *hidden*
/// ids, so a column added to a report later arrives ticked.
library;

import 'dart:convert';

import 'package:flutter/material.dart';

import '../../design/console_palette.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../storage/local_store_stub.dart'
    if (dart.library.js_interop) '../../storage/local_store_web.dart';

/// One column a report can show or hide.
class PrintColumn {
  const PrintColumn({
    required this.id,
    required this.label,
    this.locked = false,
  });

  /// Stable id the hidden selection is saved under: the heading
  /// slugified (`Vendor / Shirka` → `vendor-shirka`).
  final String id;

  /// What the chooser calls it. A report whose first heading is blank
  /// (Profit & Loss, Balance Sheet) still gets a name to tick.
  final String label;

  /// Always shown: the passenger, the date, the account — the column
  /// the report is meaningless without. It cannot be unticked.
  final bool locked;
}

/// The columns of a report, from its headings. [lockedIds] locks by
/// id, [lockedIndexes] by position (the first column of a finance
/// report is its label/date/account, whatever it is called).
List<PrintColumn> printColumnsOf(
  List<String> headers, {
  Set<String> lockedIds = const {},
  Set<int> lockedIndexes = const {},
}) {
  final used = <String>{};
  return [
    for (var i = 0; i < headers.length; i++)
      () {
        var id = headers[i]
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
            .replaceAll(RegExp(r'^-+|-+$'), '');
        if (id.isEmpty) id = 'column-${i + 1}';
        // Two headings can slugify the same; the second keeps its own
        // id so hiding one never hides the other.
        if (!used.add(id)) {
          var n = 2;
          while (!used.add('$id-$n')) {
            n++;
          }
          id = '$id-$n';
        }
        return PrintColumn(
          id: id,
          label: headers[i].trim().isEmpty
              ? (i == 0 ? 'Item' : 'Column ${i + 1}')
              : headers[i],
          locked: lockedIds.contains(id) || lockedIndexes.contains(i),
        );
      }(),
  ];
}

/// The positions of the hidden columns, for a caller whose print
/// headings differ from its screen headings (Trial Balance shows
/// Type on screen and Code on paper — unticking the second column
/// must drop it from both).
Set<int> hiddenPrintColumnIndexes(
  List<String> headers,
  Set<String> hiddenIds, {
  Set<String> lockedIds = const {},
  Set<int> lockedIndexes = const {},
}) {
  if (hiddenIds.isEmpty) return const {};
  final columns = printColumnsOf(
    headers,
    lockedIds: lockedIds,
    lockedIndexes: lockedIndexes,
  );
  return {
    for (var i = 0; i < columns.length; i++)
      if (hiddenIds.contains(columns[i].id) && !columns[i].locked) i,
  };
}

/// One row with its hidden cells dropped. A short row is a group or
/// label row (its first cell is the label — "ASSETS", a sub-head):
/// the label always stays, so a total never loses its name.
List<String> filterPrintRow(
  List<String> row,
  int headerCount,
  Set<int> hiddenIndexes,
) {
  if (hiddenIndexes.isEmpty) return row;
  if (row.length < headerCount) {
    return [
      if (row.isNotEmpty) row.first,
      for (var i = 1; i < row.length; i++)
        if (!hiddenIndexes.contains(i)) row[i],
    ];
  }
  return [
    for (var i = 0; i < row.length; i++)
      if (!hiddenIndexes.contains(i)) row[i],
  ];
}

/// Headers and rows with the hidden columns gone. Nothing hidden
/// returns the caller's own lists untouched — all ticked is the old
/// output, byte for byte.
({List<String> headers, List<List<String>> rows}) filterPrintColumns(
  List<String> headers,
  List<List<String>> rows,
  Set<String> hiddenIds, {
  Set<String> lockedIds = const {},
  Set<int> lockedIndexes = const {},
}) {
  // A locked column stays even if an old saved selection hid it.
  final hidden = hiddenPrintColumnIndexes(
    headers,
    hiddenIds,
    lockedIds: lockedIds,
    lockedIndexes: lockedIndexes,
  );
  if (hidden.isEmpty) return (headers: headers, rows: rows);
  return (
    headers: [
      for (var i = 0; i < headers.length; i++)
        if (!hidden.contains(i)) headers[i],
    ],
    rows: [for (final row in rows) filterPrintRow(row, headers.length, hidden)],
  );
}

// ── Remembered selection ─────────────────────────────────────────────

/// Session memory beside localStorage: off the web there is no
/// localStorage, and a selection that forgets itself between two
/// prints in one sitting is still a broken setting.
final _remembered = <String, Set<String>>{};

String _storeKey(String reportKey) => 'mf.printColumns.$reportKey';

/// The hidden column ids saved for this report on this computer.
/// Nothing saved (or unreadable) means nothing hidden: all ticked.
Set<String> loadHiddenPrintColumns(String reportKey) {
  final memory = _remembered[reportKey];
  if (memory != null) return {...memory};
  try {
    final raw = readLocal(_storeKey(reportKey));
    if (raw == null || raw.isEmpty) return {};
    final decoded = json.decode(raw);
    if (decoded is! List) return {};
    return {
      for (final v in decoded)
        if (v is String) v,
    };
  } catch (_) {
    // A browser blocking site data throws on access; the chooser
    // still opens, with everything ticked.
    return {};
  }
}

void saveHiddenPrintColumns(String reportKey, Set<String> hiddenIds) {
  _remembered[reportKey] = {...hiddenIds};
  try {
    writeLocal(_storeKey(reportKey), json.encode(hiddenIds.toList()..sort()));
  } catch (_) {
    // Blocked site data: the session memory above still holds it.
  }
}

@visibleForTesting
void resetPrintColumnMemory() => _remembered.clear();

/// The saved hidden ids that still apply to this report: an id for a
/// column the report no longer has (or one now locked) is dropped,
/// so the shown count never lies.
Set<String> savedHiddenPrintColumns(
  String reportKey,
  List<String> headers, {
  Set<String> lockedIds = const {},
  Set<int> lockedIndexes = const {},
}) {
  final columns = printColumnsOf(
    headers,
    lockedIds: lockedIds,
    lockedIndexes: lockedIndexes,
  );
  return loadHiddenPrintColumns(reportKey)
    ..removeWhere((id) => !columns.any((c) => c.id == id && !c.locked));
}

// ── The dialog ───────────────────────────────────────────────────────

/// Opens the chooser for one report. Returns the hidden column ids
/// (and remembers them for next time), or null when cancelled —
/// cancel prints and saves nothing.
Future<Set<String>?> showPrintColumnsDialog(
  BuildContext context, {
  required String reportTitle,
  required String reportKey,
  required List<String> headers,
  Set<String> lockedIds = const {},
  Set<int> lockedIndexes = const {},
  String actionLabel = 'Apply',
  String outputsNote = 'print and Excel',
  Set<String>? initiallyHidden,
}) {
  final columns = printColumnsOf(
    headers,
    lockedIds: lockedIds,
    lockedIndexes: lockedIndexes,
  );
  final saved = initiallyHidden ?? savedHiddenPrintColumns(
    reportKey,
    headers,
    lockedIds: lockedIds,
    lockedIndexes: lockedIndexes,
  );
  return showDialog<Set<String>>(
    context: context,
    builder: (_) => PrintColumnsDialog(
      reportTitle: reportTitle,
      columns: columns,
      initialHidden: saved,
      actionLabel: actionLabel,
      outputsNote: outputsNote,
      onConfirm: (hidden) => saveHiddenPrintColumns(reportKey, hidden),
    ),
  );
}

class PrintColumnsDialog extends StatefulWidget {
  const PrintColumnsDialog({
    super.key,
    required this.reportTitle,
    required this.columns,
    required this.initialHidden,
    required this.actionLabel,
    required this.outputsNote,
    required this.onConfirm,
  });

  final String reportTitle;
  final List<PrintColumn> columns;
  final Set<String> initialHidden;
  final String actionLabel;

  /// Which outputs share this one selection, in words: "print and
  /// Excel", "print, Excel and CSV".
  final String outputsNote;

  /// Called with the hidden ids when the owner confirms; saving the
  /// selection is the caller's job. Cancel calls nothing.
  final void Function(Set<String> hiddenIds) onConfirm;

  @override
  State<PrintColumnsDialog> createState() => _PrintColumnsDialogState();
}

class _PrintColumnsDialogState extends State<PrintColumnsDialog> {
  late final Set<String> _hidden = {...widget.initialHidden};

  int get _shown => widget.columns.length - _hidden.length;

  void _toggle(PrintColumn column, bool? ticked) {
    if (column.locked) return;
    setState(() {
      if (ticked ?? true) {
        _hidden.remove(column.id);
      } else {
        _hidden.add(column.id);
      }
    });
  }

  Widget _tile(PrintColumn column) {
    final ticked = !_hidden.contains(column.id);
    return InkWell(
      key: ValueKey('print-col-${column.id}'),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: column.locked ? null : () => _toggle(column, !ticked),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.xs2,
        ),
        decoration: BoxDecoration(
          color: ticked ? cc.mist : cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: ticked ? cc.ink500 : cc.line),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: Checkbox(
                value: ticked,
                activeColor: cc.ink500,
                onChanged: column.locked ? null : (v) => _toggle(column, v),
              ),
            ),
            const SizedBox(width: AppSpace.xs2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    column.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body(
                      color: ticked ? cc.textPrimary : cc.textTertiary,
                    ).copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  if (column.locked)
                    Text(
                      'Always shown',
                      style: AppType.bodySmall(
                        color: cc.textTertiary,
                      ).copyWith(fontSize: 10.5),
                    ),
                ],
              ),
            ),
            if (column.locked)
              Icon(Icons.lock_outline, size: 14, color: cc.textTertiary),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final width = 620.0.clamp(0, (screenW - 48).clamp(280, 620)).toDouble();
    final twoAcross = width >= 520;
    return Dialog(
      key: const ValueKey('print-columns-dialog'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Navy header band: the brand gradient, report name and the
            // shown count where the eye lands first.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.md,
                AppSpace.lg,
                AppSpace.md,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [cc.ink800, cc.ink500]),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadius.md),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.view_column_outlined,
                    size: 22,
                    color: cc.onAccent,
                  ),
                  const SizedBox(width: AppSpace.smd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Print columns',
                          style: AppType.h3(
                            color: cc.onAccent,
                          ).copyWith(fontSize: 17),
                        ),
                        Text(
                          widget.reportTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodySmall(
                            color: cc.onAccent,
                          ).copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.sm2,
                      vertical: AppSpace.xs,
                    ),
                    decoration: BoxDecoration(
                      color: cc.onAccent.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      '$_shown of ${widget.columns.length} shown',
                      key: const ValueKey('print-columns-count'),
                      style: AppType.bodySmall(
                        color: cc.onAccent,
                      ).copyWith(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.md,
                  AppSpace.lg,
                  AppSpace.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Tick the columns to show. The same selection is '
                      'used for ${widget.outputsNote}, and it is '
                      'remembered on this computer for next time.',
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Row(
                      children: [
                        TextButton.icon(
                          key: const ValueKey('print-columns-select-all'),
                          onPressed: _hidden.isEmpty
                              ? null
                              : () => setState(_hidden.clear),
                          icon: const Icon(Icons.done_all, size: 16),
                          label: const Text('Select all'),
                        ),
                        TextButton.icon(
                          key: const ValueKey('print-columns-reset'),
                          onPressed: _hidden.isEmpty
                              ? null
                              : () => setState(_hidden.clear),
                          icon: const Icon(Icons.restart_alt, size: 16),
                          label: const Text('Reset'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    if (twoAcross)
                      Wrap(
                        spacing: AppSpace.sm,
                        runSpacing: AppSpace.sm,
                        children: [
                          for (final column in widget.columns)
                            SizedBox(
                              width:
                                  (width - AppSpace.lg * 2 - AppSpace.sm) / 2,
                              child: _tile(column),
                            ),
                        ],
                      )
                    else
                      Column(
                        children: [
                          for (final column in widget.columns) ...[
                            _tile(column),
                            const SizedBox(height: AppSpace.sm),
                          ],
                        ],
                      ),
                    if (_shown == 0) ...[
                      const SizedBox(height: AppSpace.sm),
                      Text(
                        'Tick at least one column to continue.',
                        style: AppType.bodySmall(
                          color: cc.error,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.sm,
                AppSpace.lg,
                AppSpace.md,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    key: const ValueKey('print-columns-cancel'),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  FilledButton.icon(
                    key: const ValueKey('print-columns-confirm'),
                    style: FilledButton.styleFrom(
                      backgroundColor: cc.ink800,
                      foregroundColor: cc.onAccent,
                    ),
                    onPressed: _shown == 0
                        ? null
                        : () {
                            widget.onConfirm({..._hidden});
                            Navigator.pop(context, {..._hidden});
                          },
                    icon: const Icon(Icons.check, size: 16),
                    label: Text(widget.actionLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Statement print columns: the Sample 4 paper is flowing blocks,
/// not a table, so its tickable parts are named here once and every
/// statement door (download, new tab, agent statement) asks the
/// same question with the same saved selection.
Future<Set<String>?> chooseStatementPrintColumns(BuildContext context) =>
    showPrintColumnsDialog(
      context,
      reportTitle: 'Account Statement',
      reportKey: 'party-statement',
      headers: const ['Date', 'Details', 'Debit', 'Credit', 'Balance', 'Summary'],
      lockedIndexes: const {0},
      actionLabel: 'Print / Download',
      outputsNote: 'the statement PDF',
    );
