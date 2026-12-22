/// "Download this view": the entries on the screen, as they are filtered,
/// as an Excel file. Every fact of the service, the agent, the sale and
/// how it was priced, why an entry is not posted yet, its posting, and
/// who imported it when. Vendor, cost and vendor bill stand beside the
/// sale, and that is profit: they are in the file only for a login that
/// is shown profit.
library;

import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/xlsx.dart' show XlsxType;
import '../../data/service_posting.dart';
import '../../data/visa_travel.dart' show ymdOf;
import 'widgets/admin_ui.dart' show dayOf;

typedef PostingSheetFile = ({
  List<String> headers,
  List<List<String>> rows,
  List<XlsxType> types,
});

typedef _Column = (String label, XlsxType type, String Function(PostingRow) of);

/// "SAR 3760 at ROE 77" for a price typed in another currency.
String _atRoe(PostingFx? fx) =>
    fx == null ? '' : '${fx.currency} ${fx.amount} at ROE ${fx.rate}';

String _amount(num v) => v > 0 ? '$v' : '';

/// The file of [rows]. [showCost]: this login is shown profit.
PostingSheetFile postingSheetFile(PostingBoard board, List<PostingRow> rows,
    {required bool showCost}) {
  String fact(PostingRow r, PostingField f) {
    final v = r.shown(f.key);
    // A count nobody wrote is stored as 0: that is a blank, not a fact.
    return f.type == 'int' && v == '0' ? '' : v;
  }

  final columns = <_Column>[
    ('Sheet row', XlsxType.number, (r) => '${r.line}'),
    for (final f in board.fields)
      if (f.key != 'agent' && f.key != 'salePkr') ...[
        (
          f.label,
          switch (f.type) {
            'date' => XlsxType.date,
            'int' || 'money' => XlsxType.number,
            _ => XlsxType.text,
          },
          (r) => fact(r, f)
        ),
        if (f.key == 'checkOut')
          ('Nights', XlsxType.number, (r) => r.shown('nights')),
      ],
    ('Agent', XlsxType.text, (r) => r.agentName),
    ('Sale amount (PKR)', XlsxType.number, (r) => _amount(r.salePkr)),
    (
      'Priced at',
      XlsxType.text,
      (r) => r.saleWords.isEmpty ? _atRoe(r.pricedAt) : r.saleWords
    ),
    if (showCost) ...[
      ('Vendor', XlsxType.text, (r) => r.costVendor),
      ('Cost (PKR)', XlsxType.number, (r) => _amount(r.costPkr)),
      (
        'Cost priced at',
        XlsxType.text,
        (r) => r.costWords.isEmpty ? _atRoe(r.costFx) : r.costWords
      ),
      ('Vendor bill', XlsxType.text, (r) => r.costBill),
    ],
    ('Reason for not posting', XlsxType.text, _reason),
    (
      'To fill in later',
      XlsxType.text,
      (r) => r.posted ? '' : r.missing.join(', ')
    ),
    ('Not read from the sheet', XlsxType.text, (r) => r.notes.join(' ')),
    ('Status', XlsxType.text, _status),
    ('Posting reference', XlsxType.text, (r) => r.postingRef),
    ('Invoice', XlsxType.text, (r) => r.invoice),
    ('Imported by', XlsxType.text, (r) => r.importedBy),
    ('Imported on', XlsxType.date, (r) => r.importedAt),
    ('Imported from', XlsxType.text, (r) => r.source),
  ];
  final cells = [
    for (final r in rows) [for (final c in columns) c.$3(r)],
  ];
  return (
    headers: [for (final c in columns) c.$1],
    types: [
      for (final (i, c) in columns.indexed)
        // A sentence is read whole: it gets the wide column.
        c.$2 == XlsxType.text && cells.any((r) => r[i].length > 32)
            ? XlsxType.notes
            : c.$2,
    ],
    rows: cells,
  );
}

/// Why [r] is not posted, as its badges and their tooltip say it.
String _reason(PostingRow r) => r.posted
    ? ''
    : [
        if (r.linkCheck.isNotEmpty) r.linkCheck,
        if (r.postError.isNotEmpty) 'Posting failed: ${r.postError}',
        ...r.reasons,
        ...r.errors,
        if (r.reasons.isEmpty && r.errors.isEmpty) 'Ready for posting',
      ].join('; ');

String _status(PostingRow r) => [
      if (r.failed)
        r.importStatus
      else ...[
        if (!r.posted) r.allocation,
        r.posting,
        r.payment,
      ],
    ].where((s) => s.isNotEmpty).join(' · ');

/// Makes the file of [rows] and hands it over, as the other Excel buttons
/// do. [view] and [filters] say in its first line what was on the screen.
Future<void> downloadPostingView(PostingBoard board, List<PostingRow> rows,
    {required String view,
    List<String> filters = const [],
    required bool showCost}) async {
  final label = kPostingServices[board.service] ?? board.service;
  final file = postingSheetFile(board, rows, showCost: showCost);
  final now = DateTime.now();
  final slug = view.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  try {
    await exportSheet(
        'mavensfly-${board.service}-$slug-${ymdOf(now)}.xlsx',
        file.headers, file.rows,
        sheetName: label,
        title: [
          label,
          view,
          ...filters,
          '${rows.length} entr${rows.length == 1 ? 'y' : 'ies'}',
          dayOf(now),
        ].join(' · '),
        types: file.types);
  } catch (_) {
    // exportSheet has said what went wrong.
  }
}
