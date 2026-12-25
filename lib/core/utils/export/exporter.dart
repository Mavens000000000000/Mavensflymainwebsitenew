import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../app_messenger.dart';
import 'csv_download_stub.dart'
    if (dart.library.js_interop) 'csv_download_web.dart';
import 'file_ready_sheet.dart';
import 'pdf_branding.dart';
import 'pdf_columns.dart';
import 'pdf_deliver.dart';
import 'print_columns.dart';
import 'xlsx.dart';

export 'pdf_deliver.dart' show runPdfGuarded;

/// One spreadsheet at a time, like [runPdfGuarded] for PDFs: the
/// ~18 export buttons are fire-and-forget tear-offs with no busy
/// flag of their own, so the guard lives in the one helper they all
/// share (audit N-1). A press that arrives while a sheet is being
/// built is told to wait; the running export is never disturbed.
bool _sheetInFlight = false;

/// Owner (26 Dec): EVERY report print/Excel first asks which columns
/// show — ticked shows, unticked is left out, Select all shows all.
/// The chooser lives at this choke point so no report door can miss
/// it; templates/samples opt out with chooseColumns: false because
/// their columns are the system's, not the operator's. Returns null
/// when cancelled (nothing prints). A report already filtered by its
/// own chooser (Visa Tracking, finance reports) passes
/// chooseColumns: false so the owner is never asked twice.
Future<({List<String> headers, List<List<String>> rows})?> _chooseColumns(
  String title,
  List<String> headers,
  List<List<String>> rows, {
  required bool chooseColumns,
  String? reportKey,
  Set<String>? initiallyHidden,
  Set<int> lockedIndexes = const {0},
}) async {
  if (!chooseColumns || headers.length < 2) {
    return (headers: headers, rows: rows);
  }
  final context = rootNavigatorKey.currentContext;
  if (context == null) return (headers: headers, rows: rows);
  final key = reportKey ??
      title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  final hidden = await showPrintColumnsDialog(
    context,
    reportTitle: title,
    reportKey: key,
    headers: headers,
    lockedIndexes: lockedIndexes,
    actionLabel: 'Print / Export',
    initiallyHidden: initiallyHidden,
  );
  if (hidden == null) return null;
  return filterPrintColumns(headers, rows, hidden,
      lockedIndexes: lockedIndexes);
}


/// The Excel download — a real `.xlsx`.
///
/// ── WHY THIS IS NOT A CSV ANY MORE ─────────────────────────────────────
///
/// It was, and on 24 August the owner opened one: a row five hundred
/// pixels tall, every column the same default width, eighteen columns
/// that looked empty because the nineteenth had pushed them off screen.
///
/// None of that is fixable in CSV. A lead's summary is genuinely
/// multi-line, and a CSV cell containing newlines IS a tall row — the
/// format carries no column widths, no wrap setting, no alignment and
/// no cell types, so there is nowhere to say otherwise. Every one of
/// these exports had the same problem waiting in it.
///
/// So the format changed rather than the data. See `xlsx.dart`.
///
/// Column types are INFERRED from the headings and the values, so all
/// eighteen call sites improved without eighteen edits — and a caller
/// that knows better can still pass [types].
Future<void> exportSheet(
    String filename, List<String> headers, List<List<String>> rows,
    {String? sheetName,
    String? title,
    List<XlsxType>? types,
    bool chooseColumns = true,
    String? reportKey,
    Set<String>? initiallyHidden}) async {
  final chosen = await _chooseColumns(
    title ?? _sheetNameFrom(filename),
    headers,
    rows,
    chooseColumns: chooseColumns,
    reportKey: reportKey,
    initiallyHidden: initiallyHidden,
  );
  if (chosen == null) return;
  headers = chosen.headers;
  rows = chosen.rows;
  if (_sheetInFlight) {
    showRootSnack('A spreadsheet is already being prepared. '
        'Please wait for it to finish.');
    return;
  }
  // Callers passed `.csv` names for years; the extension decides what a
  // double-click opens, so it is corrected here once rather than at
  // every call site.
  final base = filename.endsWith('.csv')
      ? filename.substring(0, filename.length - 4)
      : filename;
  final name = base.endsWith('.xlsx') ? base : '$base.xlsx';
  _sheetInFlight = true;
  showRootSnack('Preparing the spreadsheet…',
      duration: const Duration(seconds: 20));
  try {
    // Building the file and handing it to the browser are two steps that
    // fail for different reasons, so each has its own words (the
    // deliverPdf pattern): a download that could not start is never
    // blamed on the build. Plain words only, no raw exception text for
    // the operator. Both rethrow after the message, so a caller that
    // awaits — AppTable shows its own "Download started" line only on
    // success — never claims a failed export worked.
    final Uint8List bytes;
    try {
      bytes = buildXlsx(XlsxSheet(
        name: safeSheetName(sheetName ?? _sheetNameFrom(base)),
        title: title ?? '',
        headers: headers,
        rows: rows,
        types: types ?? inferTypes(headers, rows),
      ));
    } catch (_) {
      showRootSnack('Could not build the spreadsheet. Please try again.',
          error: true);
      rethrow;
    }
    try {
      await downloadBytesFile(name, bytes, _xlsxMime);
    } catch (_) {
      showRootSnack('Could not start the download of $name. Try again.',
          error: true);
      rethrow;
    }
  } finally {
    _sheetInFlight = false;
  }
  // On an iPhone the file waits in the "Your file is ready" sheet. On a
  // computer the page cannot see whether the browser finishes the
  // download, so it says only what is true.
  if (!savesThroughSheet) {
    showRootSnack("Download started: $name. Your browser's downloads list "
        'shows when it is complete.');
  }
}

const String _xlsxMime =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// `mavensfly-leads-2026-08-24` → `Leads`. A tab called
/// `mavensfly-leads-2026-08-24` is 26 characters of noise on a tab that
/// has room for 31.
String _sheetNameFrom(String filename) {
  var s = filename.split('/').last;
  s = s.replaceFirst(RegExp(r'^mavensfly[-_]'), '');
  s = s.replaceFirst(RegExp(r'[-_]\d{4}-\d{2}-\d{2}$'), '');
  s = s.replaceAll(RegExp(r'[-_]+'), ' ').trim();
  if (s.isEmpty) return 'Data';
  return s[0].toUpperCase() + s.substring(1);
}

/// Branded PDF table → opens the browser print/save dialog.
/// Every report carries the company logo, name, contact line, report
/// number and date; [note] adds a highlighted summary line and
/// [signature] appends an authorized-signature area (for statements).
///
/// A table too wide to read on one landscape page is never squeezed
/// into ribbons (owner, 26 Dec: Travellers Ticket, 25 columns, every
/// cell breaking word by word over 32 pages). It prints in column
/// panels — each panel fits the page at a readable size and repeats
/// the first columns (row, status, name) so a row can be followed
/// across panels. The columns ticked in the print chooser are the
/// only ones that reach the paper; unticking columns can bring a
/// report back to a single panel.
Future<void> exportPdf(
    String title, List<String> headers, List<List<String>> rows,
    {String? note,
    bool signature = false,
    Map<String, dynamic>? docSettings,
    bool chooseColumns = true,
    String? reportKey,
    Set<String>? initiallyHidden}) async {
  final chosen = await _chooseColumns(title, headers, rows,
      chooseColumns: chooseColumns,
      reportKey: reportKey,
      initiallyHidden: initiallyHidden);
  if (chosen == null) return;
  final bytes = await buildExportPdfBytes(title, chosen.headers, chosen.rows,
      note: note, signature: signature, docSettings: docSettings);
  await deliverPdf(bytes, title);
}

/// The paper itself, split from [exportPdf] so a test can build the
/// exact bytes the owner prints and read the pages back.
Future<Uint8List> buildExportPdfBytes(
    String title, List<String> headers, List<List<String>> rows,
    {String? note,
    bool signature = false,
    Map<String, dynamic>? docSettings}) async {
  final theme = await mfDocTheme();
  final doc = pw.Document(theme: theme);
  final pageWidth = PdfPageFormat.a4.landscape.width - 40;
  final panels = pdfColumnPanels(headers, rows,
      page: pageWidth, wide: paperLetters(doc, theme));
  final logo = await mfLogoImage();
  final now = DateTime.now();
  final refNo = 'MF-RPT-${now.year % 100}'
      '${now.month.toString().padLeft(2, '0')}'
      '${now.day.toString().padLeft(2, '0')}-'
      '${(now.millisecondsSinceEpoch % 10000).toString().padLeft(4, '0')}';
  for (final (p, panel) in panels.indexed) {
    final pHeaders = [for (final i in panel) headers[i]];
    final pRows = [
      for (final r in rows)
        [for (final i in panel) i < r.length ? r[i] : ''],
    ];
    final columns = pdfColumns(pHeaders, pRows,
        page: pageWidth, wide: paperLetters(doc, theme));
    final partNote = panels.length < 2
        ? note
        : [
            if (note != null && note.isNotEmpty) note,
            'Part ${p + 1} of ${panels.length} — columns '
                '${(p == 0 ? panel.first : panel[headers.length > 12 ? 3 : 2]) + 1}'
                '–${panel.last + 1} of ${headers.length}'
                '${p == 0 ? '' : ' (first columns repeated)'}',
          ].join(' · ');
    doc.addPage(
      pw.MultiPage(
        maxPages: 10000, // owner: unlimited — a long statement/ledger must never die at page 20
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.fromLTRB(20, 16, 20, 14),
        // Compact report header: the full document header ate a fifth
        // of every landscape page, so a long report ran to twice the
        // pages. Logo, title and reference on one line instead.
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                if (logo != null) pw.Image(logo, height: 34),
                pw.Spacer(),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(title.toUpperCase(),
                        style: pw.TextStyle(
                            color: mfNavy,
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 1.2)),
                    pw.Text('$refNo · ${now.toString().substring(0, 16)}',
                        style: const pw.TextStyle(
                            fontSize: 7.5, color: mfMuted)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 5),
            pw.Container(height: 1.6, color: mfNavy),
            pw.SizedBox(height: 7),
          ],
        ),
        build: (context) => [
          if (partNote != null) ...[
            pw.Text(partNote,
                style: pw.TextStyle(
                    fontSize: 9.5,
                    color: mfNavy,
                    fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
          ],
          // Light premium table: pale blue header band with navy text —
          // no heavy dark fills anywhere on the page.
          pw.TableHelper.fromTextArray(
            headers: pHeaders,
            data: pRows,
            columnWidths: {
              for (final (i, w) in columns.widths.indexed)
                i: pw.FixedColumnWidth(w),
            },
            cellAlignments: {
              for (final i in columns.figures) i: pw.Alignment.topRight,
            },
            headerAlignments: {
              for (final i in columns.figures) i: pw.Alignment.centerRight,
            },
            headerStyle: pw.TextStyle(
                color: mfNavy,
                fontSize: 9 * columns.scale,
                fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFE8F2FC),
              border: pw.Border(
                  bottom: pw.BorderSide(color: mfAccent, width: 0.8)),
            ),
            cellStyle: pw.TextStyle(fontSize: 8.5 * columns.scale),
            oddRowDecoration: const pw.BoxDecoration(color: mfPaper),
            border: null,
            cellPadding: pw.EdgeInsets.symmetric(
                horizontal: 6 * columns.scale, vertical: 3.5),
          ),
          if (signature && p == panels.length - 1) ...[
            pw.SizedBox(height: 34),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                pw.Column(children: [
                  pw.Container(
                      width: 170,
                      decoration: const pw.BoxDecoration(
                          border: pw.Border(
                              top: pw.BorderSide(width: 0.7)))),
                  pw.SizedBox(height: 3),
                  pw.Text('Authorized Signature',
                      style: const pw.TextStyle(
                          fontSize: 8.5, color: PdfColors.grey700)),
                ]),
              ],
            ),
          ],
        ],
        footer: (context) => pw.Column(
          children: [
            pw.Container(height: 0.6, color: mfLine),
            pw.SizedBox(height: 4),
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                      'MavensFly Travel & Tours (Pvt) Ltd · 3rd Floor, '
                      'City Star Centre, 51-B, Main Maulana Shaukat Ali '
                      'Road, Lahore · ticketing@mavensflytravel.com',
                      style:
                          const pw.TextStyle(fontSize: 7, color: mfMuted)),
                ),
                pw.Text(
                    'Page ${context.pageNumber} of ${context.pagesCount}',
                    style: const pw.TextStyle(fontSize: 7, color: mfMuted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
  return doc.save();
}
