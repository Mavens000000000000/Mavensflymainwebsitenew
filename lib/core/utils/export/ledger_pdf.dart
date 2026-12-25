/// The General Ledger on paper: the same lines, filters and totals as
/// the screen, on branded A4 landscape with a repeating column header.
library;

import '../../../core/utils/format.dart';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_branding.dart';

/// One printed line; already filtered, signed and totalled by the screen.
class LedgerPdfLine {
  const LedgerPdfLine({
    required this.date,
    required this.type,
    required this.ref,
    required this.account,
    required this.party,
    required this.description,
    required this.debit,
    required this.credit,
    required this.balance,
    required this.status,
    this.tags = const [],
  });
  final DateTime date;
  final String type, ref, account, party, description, status;

  /// The invoices a payment went on, each with its part of the money.
  final List<String> tags;
  final num debit, credit;

  /// Running balance; null when several accounts are printed together.
  final num? balance;
}

const _band = PdfColor.fromInt(0xFFE8F2FC);
const _panel = PdfColor.fromInt(0xFFF2F6FC);
const _grey = PdfColor.fromInt(0xFF69809D);
const _zebra = PdfColor.fromInt(0xFFF8FAFD);
const _red = PdfColor.fromInt(0xFFB42318);
const _green = PdfColor.fromInt(0xFF067647);

final _n = MoneyFormat();
String _rs(num v) => v < 0 ? '(${_n.format(-v)})' : _n.format(v);
String _d(DateTime d) => DateFormat('dd MMM yyyy').format(d);

Future<Uint8List> buildLedgerPdfBytes({
  /// The one account printed, or null for all accounts.
  String? accountName,
  String accountType = '',
  String accountCode = '',

  /// In words: "All ledgers", "Asset ledger".
  String scope = 'All accounts',
  DateTime? from,
  DateTime? to,
  String status = 'Posted',
  String entryType = 'All entries',
  String search = '',
  required num opening,
  required num totalDebit,
  required num totalCredit,
  num? closing,
  required List<LedgerPdfLine> lines,
  String printedBy = '',
  Map<String, dynamic>? docSettings,
  Set<String> hiddenColumns = const {},
}) async {
  final logo = await mfLogoImage();
  docSettings ??= await mfDocSettings();
  final single = accountName != null;
  final doc = pw.Document(
      title: 'General Ledger${single ? ' - $accountName' : ''}',
      author: 'MavensFly Travel And Tours Pvt Ltd',
      theme: await mfDocTheme());
  final now = DateTime.now();
  final period = from == null && to == null
      ? 'All dates'
      : '${from == null ? 'Start' : _d(from)} to '
          '${to == null ? _d(now) : _d(to)}';
  final balanced = totalDebit == totalCredit;

  pw.Widget label(String s) => pw.Text(s.toUpperCase(),
      style: pw.TextStyle(
          fontSize: 6.5,
          color: _grey,
          letterSpacing: 1.1,
          fontWeight: pw.FontWeight.bold));

  pw.Widget box(String l, String v, {bool strong = false, PdfColor? color}) =>
      pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.only(right: 8),
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: pw.BoxDecoration(
            color: strong ? _band : _panel,
            borderRadius: pw.BorderRadius.circular(5),
            border: pw.Border.all(
                color: strong ? mfAccent : mfAccentSoft,
                width: strong ? 1 : 0.5),
          ),
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                label(l),
                pw.SizedBox(height: 3),
                pw.Text(v,
                    style: pw.TextStyle(
                        fontSize: strong ? 12 : 10.5,
                        color: color ?? (strong ? mfBlue : mfNavy),
                        fontWeight: pw.FontWeight.bold)),
              ]),
        ),
      );

  pw.Widget fact(String l, String v) => pw.Padding(
        padding: const pw.EdgeInsets.only(right: 22),
        child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              label(l),
              pw.SizedBox(height: 2),
              pw.Text(v,
                  style: pw.TextStyle(
                      fontSize: 8.5,
                      color: mfInk,
                      fontWeight: pw.FontWeight.bold)),
            ]),
      );

  // Column widths in points; landscape A4 leaves about 780 inside the
  // margins. The balance column is dropped when there is no balance.
  final widths = <int, pw.TableColumnWidth>{
    0: const pw.FixedColumnWidth(54),
    1: const pw.FixedColumnWidth(84),
    2: const pw.FixedColumnWidth(96),
    3: const pw.FlexColumnWidth(3),
    4: const pw.FlexColumnWidth(4),
    5: const pw.FixedColumnWidth(66),
    6: const pw.FixedColumnWidth(66),
    if (single) 7: const pw.FixedColumnWidth(72),
    (single ? 8 : 7): const pw.FixedColumnWidth(48),
  };
  final heads = [
    'Date',
    'Type',
    'Reference',
    'Account',
    'Party / description',
    'Debit',
    'Credit',
    if (single) 'Balance',
    'Status',
  ];
  bool numeric(int i) => i >= 5 && i <= (single ? 7 : 6);
  // Print columns (owner, 26 Dec): unticked columns leave the paper.
  // Date (0) always shows.
  final show = [
    for (var i = 0; i < heads.length; i++)
      if (i == 0 ||
          !hiddenColumns.contains(heads[i]
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
              .replaceAll(RegExp(r'^-+|-+$'), '')))
        i,
  ];
  List<pw.Widget> pick(List<pw.Widget> cells) =>
      [for (final i in show) cells[i]];

  pw.Widget cell(String s, int i,
          {bool bold = false, PdfColor color = mfInk, double size = 7.5}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        child: pw.Text(s,
            maxLines: 2,
            textAlign: numeric(i) ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(
                fontSize: size,
                color: color,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
      );

  // A number stands in one piece, in smaller letters where it is long.
  pw.Widget whole(String s) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        child: pw.FittedBox(
          fit: pw.BoxFit.scaleDown,
          alignment: pw.Alignment.centerLeft,
          child: pw.Text(s,
              softWrap: false,
              style: const pw.TextStyle(fontSize: 7.5, color: mfInk)),
        ),
      );

  // The invoices of a payment, as small boxes under its words. A few to a row
  // of the table: a row never breaks over a page, and a payment over a
  // hundred invoices would find no page to stand on.
  const tagsInRow = 6;
  pw.Widget tagBox(String s) => pw.Container(
        margin: const pw.EdgeInsets.only(right: 3, bottom: 2),
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
        decoration: pw.BoxDecoration(
          color: _panel,
          borderRadius: pw.BorderRadius.circular(2.5),
          border: pw.Border.all(color: mfAccentSoft, width: 0.5),
        ),
        child: pw.Text(s, style: const pw.TextStyle(fontSize: 6.3)),
      );
  pw.Widget tagBoxes(Iterable<String> tags) => pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(4, 0, 4, 2),
        child: pw.Wrap(children: [for (final t in tags) tagBox(t)]),
      );
  final last = single ? 8 : 7;

  pw.TableRow strongRow(String title, List<String> money,
          {PdfColor fill = _band}) =>
      pw.TableRow(decoration: pw.BoxDecoration(color: fill), children: pick([
        cell('', 0),
        cell('', 1),
        cell('', 2),
        cell(title, 3, bold: true, color: mfNavy, size: 8),
        cell('', 4),
        for (final (j, m) in money.indexed)
          cell(m, 5 + j, bold: true, color: mfNavy, size: 8),
        cell('', single ? 8 : 7),
      ]));

  final table = pw.Table(
    columnWidths: {for (var j = 0; j < show.length; j++) j: widths[show[j]]!},
    border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: mfLine, width: 0.4),
        bottom: pw.BorderSide(color: mfLine, width: 0.4)),
    children: [
      // reduced-motion-exempt: a table header repeated on each printed
      // page, not an animation.
      pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: mfNavy),
          children: pick([
            for (final (i, h) in heads.indexed)
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                child: pw.Text(h.toUpperCase(),
                    textAlign:
                        numeric(i) ? pw.TextAlign.right : pw.TextAlign.left,
                    style: pw.TextStyle(
                        fontSize: 6.8,
                        color: PdfColors.white,
                        letterSpacing: 0.8,
                        fontWeight: pw.FontWeight.bold)),
              ),
          ])),
      if (single) strongRow('Opening balance', ['', '', _rs(opening)]),
      for (final (i, l) in lines.indexed) ...[
        pw.TableRow(
            decoration: pw.BoxDecoration(color: i.isOdd ? _zebra : null),
            children: pick([
              cell(_d(l.date), 0),
              cell(l.type, 1, color: mfMuted),
              whole(l.ref),
              cell(l.account, 3, bold: true),
              pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    cell(
                        [l.party, l.description]
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                        4,
                        color: mfMuted),
                    if (l.tags.isNotEmpty) tagBoxes(l.tags.take(tagsInRow)),
                  ]),
              cell(l.debit == 0 ? '' : _rs(l.debit), 5),
              cell(l.credit == 0 ? '' : _rs(l.credit), 6),
              if (single)
                cell(l.balance == null ? '' : _rs(l.balance!), 7,
                    bold: true,
                    color: (l.balance ?? 0) < 0 ? _red : mfNavy),
              cell(
                  l.status == 'Posted'
                      ? 'Posted'
                      : l.status == 'Voided'
                          ? 'Void'
                          : 'Pending',
                  single ? 8 : 7,
                  color: l.status == 'Posted'
                      ? _green
                      : l.status == 'Voided'
                          ? _red
                          : mfMuted,
                  size: 6.8),
            ])),
        for (var n = tagsInRow; n < l.tags.length; n += tagsInRow)
          pw.TableRow(
              decoration: pw.BoxDecoration(color: i.isOdd ? _zebra : null),
              children: pick([
                for (var c = 0; c <= last; c++)
                  c == 4
                      ? tagBoxes(l.tags.skip(n).take(tagsInRow))
                      : pw.SizedBox(),
              ])),
      ],
      strongRow(single ? 'Totals and closing balance' : 'Totals', [
        _rs(totalDebit),
        _rs(totalCredit),
        if (single) _rs(closing ?? 0),
      ]),
    ],
  );

  doc.addPage(pw.MultiPage(
    maxPages: 10000, // owner: unlimited — a long statement/ledger must never die at page 20
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 30),
    header: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          mfDocHeader(
              docType: 'GENERAL LEDGER',
              number: single ? accountName : scope,
              date: 'printed ${_d(now)}',
              tag: period.toUpperCase(),
              logo: logo),
          pw.SizedBox(height: 10),
        ]),
    footer: (ctx) => pw.Column(children: [
      mfDocFooter(docSettings: docSettings),
      pw.SizedBox(height: 2),
      pw.Row(children: [
        pw.Expanded(
          child: pw.Text(
              'Printed ${DateFormat('dd MMM yyyy, HH:mm').format(now)}'
              '${printedBy.isEmpty ? '' : ' by $printedBy'}. '
              'Figures are from the posted ledger; voided and unapproved '
              'entries never move a balance.',
              style: const pw.TextStyle(fontSize: 6.5, color: mfMuted)),
        ),
        pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 7, color: mfMuted)),
      ]),
    ]),
    build: (ctx) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(single ? 'LEDGER OF ACCOUNT' : 'LEDGER SCOPE',
                    style: pw.TextStyle(
                        fontSize: 7,
                        color: mfAccent,
                        letterSpacing: 1.5,
                        fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Text(single ? accountName : scope,
                    style: pw.TextStyle(
                        fontSize: 14,
                        color: mfNavy,
                        fontWeight: pw.FontWeight.bold)),
                if (single)
                  pw.Text(
                      [
                        if (accountType.isNotEmpty) '$accountType account',
                        if (accountCode.isNotEmpty) 'code $accountCode',
                      ].join(' · '),
                      style: const pw.TextStyle(fontSize: 8, color: _grey)),
              ]),
        ),
        fact('Period', period),
        fact('Status', status == 'All' ? 'All entries' : status),
        fact('Entry type', entryType),
        if (search.trim().isNotEmpty) fact('Search', '"${search.trim()}"'),
        fact('Lines', '${lines.length}'),
      ]),
      pw.SizedBox(height: 10),
      pw.Row(children: [
        if (single) box('Opening balance', 'PKR ${_rs(opening)}'),
        box('Total debits', 'PKR ${_rs(totalDebit)}'),
        box('Total credits', 'PKR ${_rs(totalCredit)}'),
        if (single)
          box('Closing balance', 'PKR ${_rs(closing ?? 0)}',
              strong: true, color: (closing ?? 0) < 0 ? _red : null)
        else
          box('Difference', 'PKR ${_rs(totalDebit - totalCredit)}',
              strong: true, color: balanced ? _green : _red),
      ]),
      pw.SizedBox(height: 10),
      if (lines.isEmpty)
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(18),
          decoration: pw.BoxDecoration(
              color: _panel, borderRadius: pw.BorderRadius.circular(5)),
          child: pw.Text('No entries for this filter.',
              style: const pw.TextStyle(fontSize: 9, color: mfMuted)),
        )
      else
        table,
      pw.SizedBox(height: 14),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(
          child: pw.Text(
              single
                  ? 'Balance is shown in the normal direction of the '
                      'account: debit for assets and expenses, credit for '
                      'liabilities, equity and income. Brackets mean the '
                      'opposite side.'
                  : 'Each entry prints twice, once on its debit account and '
                      'once on its credit account, so total debits equal '
                      'total credits when no filter hides one side.',
              style: const pw.TextStyle(fontSize: 7, color: mfMuted)),
        ),
        pw.SizedBox(width: 30),
        for (final who in const ['Prepared by', 'Checked by'])
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 24),
            child: pw.Column(children: [
              pw.Container(width: 130, height: 0.6, color: mfMuted),
              pw.SizedBox(height: 3),
              pw.Text(who,
                  style: const pw.TextStyle(fontSize: 7, color: mfMuted)),
            ]),
          ),
      ]),
    ],
  ));
  return doc.save();
}
