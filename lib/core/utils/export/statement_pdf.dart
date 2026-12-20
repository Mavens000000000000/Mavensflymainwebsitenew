import '../../../core/utils/format.dart';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/models/finance_models.dart';
import 'pdf_branding.dart';
import 'pdf_deliver.dart';

/// One line of a party account statement (already signed/aggregated by
/// the caller; this file only renders).
class StatementLine {
  const StatementLine({
    required this.date,
    required this.voucherLabel,
    required this.ref,
    required this.details,
    required this.debit,
    required this.credit,
    required this.balance,
    this.fx,
    this.fxBalance,
    this.fxRate = 0,
    this.fxDiff,
    this.fxPosting = false,
    this.invoiceNo = '',
    this.passenger = '',
    this.service = '',
    this.payRef = '',
  });

  /// The invoice the entry belongs to; '' when it has none.
  final String invoiceNo;

  /// The travellers of an invoice, named once on its own line.
  final String passenger;

  /// The service sold (Visa, Air ticket, Hotel …).
  final String service;

  /// A payment's bank reference or receipt number.
  final String payRef;

  /// An exchange gain or loss posted to the ledger: rupees only by
  /// nature, so it is not counted as an entry missing its riyals.
  final bool fxPosting;

  final DateTime date;
  final String voucherLabel;
  final String ref;
  final String details;
  final num debit; // charges (owed to us / by us) — 0 when credit line
  final num credit; // receipts/payments — 0 when debit line
  final num balance; // running balance after this line

  /// A vendor's statement in the currency they bill in (Saudi riyals):
  /// this entry in that currency, signed like debit/credit (a bill adds,
  /// a payment takes away). Null when the entry was recorded in rupees
  /// only; it is then in no riyal figure.
  final num? fx;

  /// The running riyal balance after this line; null when no riyal
  /// column is shown.
  final num? fxBalance;

  /// Rupees per one riyal on this entry, 0 when [fx] is null.
  final double fxRate;

  /// Rupees gained (+) or lost (−) because this entry settled riyals at
  /// a different rate than they were billed at; null when it settled
  /// none. For our own reading: never printed on the vendor's PDF.
  final num? fxDiff;
}

/// Works out the exchange gain or loss on a vendor account, entry by
/// entry, at the average rate of what is outstanding.
///
/// Riyals billed and not yet paid are carried at the rupees they were
/// billed for. A payment settles them at their average billed rate; if
/// it cost fewer rupees than that, the difference is a gain, if more, a
/// loss. A payment made before the bill is carried the same way and
/// settled when the bill arrives. Nothing here is posted to the ledger.
class FxCarry {
  num _owedFx = 0, _advFx = 0;
  double _owedPkr = 0, _advPkr = 0;

  /// [fx] signed as on the statement (bill +, payment −), [pkr] the
  /// rupees of the same entry. Returns the gain (+) or loss (−).
  num? apply(num fx, num pkr) {
    if (fx == 0) return null;
    final billed = fx > 0;
    var units = fx.abs();
    final perUnit = pkr / units;
    double? diff;
    // First against what stands on the other side.
    final poolFx = billed ? _advFx : _owedFx;
    if (poolFx > 0) {
      final part = units < poolFx ? units : poolFx;
      final poolPkr = billed ? _advPkr : _owedPkr;
      final carried = poolPkr * part / poolFx;
      // Billed value less what was paid for those riyals.
      diff = billed ? perUnit * part - carried : carried - perUnit * part;
      if (billed) {
        _advFx -= part;
        _advPkr -= carried;
      } else {
        _owedFx -= part;
        _owedPkr -= carried;
      }
      units -= part;
    }
    if (units > 0) {
      if (billed) {
        _owedFx += units;
        _owedPkr += perUnit * units;
      } else {
        _advFx += units;
        _advPkr += perUnit * units;
      }
    }
    return diff == null ? null : money2(diff);
  }
}

/// The riyal side of a vendor statement: what the vendor billed and
/// what was paid, as recorded in that currency on each entry.
class FxStatement {
  FxStatement(this.currency, this.opening, List<StatementLine> lines) {
    for (final l in lines) {
      final v = l.fx;
      if (l.fxPosting) continue;
      if (v == null) {
        pkrOnly++;
        pkrOnlyPkr += l.debit + l.credit;
      } else if (v > 0) {
        billed += v;
      } else {
        paid += -v;
      }
      gain += l.fxDiff ?? 0;
    }
  }

  /// Exchange gain (+) or loss (−) on what was settled in the period.
  num gain = 0;
  final String currency;
  final num opening;
  num billed = 0, paid = 0, pkrOnlyPkr = 0;
  int pkrOnly = 0;
  num get closing => money2(opening + billed - paid);
}

// Statement-only extras on top of the shared mf* palette.
const _band = PdfColor.fromInt(0xFFE8F2FC);
const _panel = PdfColor.fromInt(0xFFF2F6FC);
const _grey = PdfColor.fromInt(0xFF69809D);

final _n = MoneyFormat();
String _rs(num v) => v < 0 ? '(${_n.format(-v)})' : _n.format(v);
String _d(DateTime d) => DateFormat('dd MMM yyyy').format(d);

/// Renders a professional party account statement (agent or customer),
/// typically scoped to Visa services per the owner's directive, and saves it
/// straight to disk.
Future<void> downloadPartyStatementPdf({
  required Party party,
  required DateTime from,
  required DateTime to,
  required String scopeLabel,
  required num opening,
  required List<StatementLine> lines,
  required List<num> aging,
  Map<String, dynamic>? docSettings,
  FxStatement? fx,
  String subHead = '',
  String printCurrency = 'PKR',
  double printRate = 0,
}) async {
  final bytes = await buildPartyStatementPdfBytes(
    party: party,
    from: from,
    to: to,
    scopeLabel: scopeLabel,
    opening: opening,
    lines: lines,
    aging: aging,
    fx: fx,
    subHead: subHead,
    printCurrency: printCurrency,
    printRate: printRate,
    docSettings: docSettings,
  );
  await deliverPdf(bytes, 'statement-${party.name}');
}

/// Opens the statement in a SEPARATE browser tab (browser PDF viewer)
/// instead of the print dialog — owner-requested option.
Future<void> openPartyStatementPdfInTab({
  required Party party,
  required DateTime from,
  required DateTime to,
  required String scopeLabel,
  required num opening,
  required List<StatementLine> lines,
  required List<num> aging,
  Map<String, dynamic>? docSettings,
  FxStatement? fx,
  String subHead = '',
  String printCurrency = 'PKR',
  double printRate = 0,
}) async {
  final bytes = await buildPartyStatementPdfBytes(
    party: party,
    from: from,
    to: to,
    scopeLabel: scopeLabel,
    opening: opening,
    lines: lines,
    aging: aging,
    fx: fx,
    subHead: subHead,
    printCurrency: printCurrency,
    printRate: printRate,
    docSettings: docSettings,
  );
  await previewPdf(bytes, 'statement-${party.name}');
}

/// Splits one entry's detail into page-safe chunks (see the table
/// below): at most 6 detail lines a chunk (the detail column is narrow,
/// each line wraps several times), and a single very long
/// line is hard-wrapped so no row can exceed a page.
List<String> _detailChunks(String details) {
  final rows = <String>[];
  for (final raw in details.split('\n')) {
    var line = raw;
    while (line.length > 220) {
      rows.add(line.substring(0, 220));
      line = '   ${line.substring(220)}';
    }
    rows.add(line);
  }
  if (rows.length <= 6) return [details];
  return [
    for (var i = 0; i < rows.length; i += 24) rows.skip(i).take(24).join('\n'),
  ];
}

Future<Uint8List> buildPartyStatementPdfBytes({
  required Party party,
  required DateTime from,
  required DateTime to,
  required String scopeLabel, // e.g. 'Visa services' / 'All departments'
  required num opening,
  required List<StatementLine> lines,
  required List<num> aging, // 0-30 / 31-60 / 61-90 / 90+
  Map<String, dynamic>? docSettings,
  FxStatement? fx,
  String subHead = '',
  String printCurrency = 'PKR',
  double printRate = 0,
}) async {
  // Printed in another currency: every rupee figure is divided by the
  // rate the operator gave. The ledger is untouched; this is a print.
  final converted = printCurrency != 'PKR' && printRate > 0;
  final cur = converted ? printCurrency : 'Rs';
  if (converted) {
    num c(num v) => money2(v / printRate);
    opening = c(opening);
    aging = [for (final a in aging) c(a)];
    lines = [
      for (final l in lines)
        StatementLine(
          date: l.date,
          voucherLabel: l.voucherLabel,
          ref: l.ref,
          details: l.details,
          debit: c(l.debit),
          credit: c(l.credit),
          balance: c(l.balance),
          invoiceNo: l.invoiceNo,
          passenger: l.passenger,
          service: l.service,
          payRef: l.payRef,
        ),
    ];
    fx = null;
  }
  final logo = await mfLogoImage();
  docSettings ??= await mfDocSettings();
  final doc = pw.Document(
    title: 'Account Statement — ${party.name}',
    author: 'MavensFly Travel And Tours Pvt Ltd',
    theme: await mfDocTheme(),
  );

  final totalDebit = lines.fold<num>(0, (acc, l) => acc + l.debit);
  final totalCredit = lines.fold<num>(0, (acc, l) => acc + l.credit);
  final closing = lines.isEmpty ? opening : lines.last.balance;
  final isAgent = party.isAgent;
  final stmtNo =
      'MF-STM-${DateFormat('yyMMdd').format(DateTime.now())}-'
      '${DateTime.now().millisecondsSinceEpoch % 10000}';
  String setting(String key, String fallback) {
    final v = (docSettings?[key] as String?)?.trim();
    return (v == null || v.isEmpty) ? fallback : v;
  }

  pw.Widget money(String s, {bool bold = false, PdfColor color = mfNavy}) =>
      pw.Text(
        s,
        textAlign: pw.TextAlign.right,
        style: pw.TextStyle(
          fontSize: 8.5,
          color: color,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      );

  pw.Widget summaryBox(String label, String value, {bool highlight = false}) {
    return pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.only(right: 8),
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: pw.BoxDecoration(
          color: highlight ? _band : _panel,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(
            color: highlight ? mfAccent : mfAccentSoft,
            width: highlight ? 1 : 0.5,
          ),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label.toUpperCase(),
              style: pw.TextStyle(
                fontSize: 6.5,
                color: _grey,
                letterSpacing: 1.2,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: highlight ? 12 : 10.5,
                color: highlight ? mfBlue : mfNavy,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // What the entry is, then each service of it on a line of its own:
  // the service in bold, its facts in grey under it.
  pw.Widget detailsCell(String details) {
    final rows = details.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (rows.length < 2) {
      return pw.Text(details, style: pw.TextStyle(fontSize: 9, color: mfInk));
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          rows.first,
          style: pw.TextStyle(
            fontSize: 9,
            color: mfNavy,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 3),
        for (final r in rows.skip(1))
          if (r.startsWith('   '))
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 8, bottom: 2),
              child: pw.Text(
                r.trim(),
                style: pw.TextStyle(fontSize: 8.5, color: mfInk),
              ),
            )
          else
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 1.5),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(
                    width: 8,
                    child: pw.Text(
                      '•',
                      style: pw.TextStyle(fontSize: 7.5, color: mfAccent),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.RichText(
                      text: pw.TextSpan(
                        children: [
                          pw.TextSpan(
                            text: r.split(' · ').first,
                            style: pw.TextStyle(
                              fontSize: 9,
                              color: mfNavy,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          if (r.contains(' · '))
                            pw.TextSpan(
                              text: '   ${r.split(' · ').skip(1).join('   ')}',
                              style: pw.TextStyle(fontSize: 8.5, color: mfInk),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  doc.addPage(
    pw.MultiPage(
      maxPages:
          10000, // owner: unlimited — a long statement/ledger must never die at page 20
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 30, 32, 34),
      header: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          mfDocHeader(
            docType: isAgent
                ? 'AGENT ACCOUNT STATEMENT'
                : 'CUSTOMER ACCOUNT STATEMENT',
            number: stmtNo,
            date: 'printed ${_d(DateTime.now())}',
            tag: scopeLabel.toUpperCase(),
            logo: logo,
          ),
          pw.SizedBox(height: 10),
        ],
      ),
      footer: (ctx) => pw.Column(
        children: [
          mfDocFooter(docSettings: docSettings),
          pw.SizedBox(height: 2),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 7, color: mfMuted),
            ),
          ),
        ],
      ),
      build: (ctx) => [
        // Statement-for + period band.
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 3,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'STATEMENT FOR',
                    style: pw.TextStyle(
                      fontSize: 7,
                      color: mfAccent,
                      letterSpacing: 1.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    party.name,
                    style: pw.TextStyle(
                      fontSize: 13,
                      color: mfNavy,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    '${Party.labelFor(party.type)}'
                    '${party.phone.isEmpty ? '' : ' · ${party.phone}'}'
                    '${party.email.isEmpty ? '' : ' · ${party.email}'}',
                    style: pw.TextStyle(fontSize: 8, color: _grey),
                  ),
                  if (subHead.isNotEmpty)
                    pw.Text(
                      'Chart of Accounts: $subHead',
                      style: pw.TextStyle(fontSize: 8, color: _grey),
                    ),
                ],
              ),
            ),
            pw.Expanded(
              flex: 2,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'PERIOD',
                    style: pw.TextStyle(
                      fontSize: 7,
                      color: mfAccent,
                      letterSpacing: 1.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    '${_d(from)}  —  ${_d(to)}',
                    style: pw.TextStyle(
                      fontSize: 10,
                      color: mfNavy,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (converted) ...[
          pw.SizedBox(height: 6),
          pw.Text(
            'All amounts are shown in $printCurrency, converted from '
            'Pakistani rupees at Rs ${printRate == printRate.roundToDouble() ? printRate.toStringAsFixed(0) : printRate} per $printCurrency 1.',
            style: pw.TextStyle(fontSize: 8, color: _grey),
          ),
        ],
        pw.SizedBox(height: 12),
        // Summary chips.
        pw.Row(
          children: [
            summaryBox('Opening balance', '$cur ${_rs(opening)}'),
            summaryBox(
              isAgent || party.isCustomer ? 'Invoiced' : 'Billed',
              '$cur ${_rs(totalDebit)}',
            ),
            summaryBox(
              party.isReceivable ? 'Received' : 'Paid',
              '$cur ${_rs(totalCredit)}',
            ),
            summaryBox(
              'Closing balance',
              '$cur ${_rs(closing)}',
              highlight: true,
            ),
          ],
        ),
        if (fx != null) ...[
          pw.SizedBox(height: 6),
          pw.Row(
            children: [
              summaryBox(
                'Opening in ${fx.currency}',
                '${fx.currency} ${_rs(fx.opening)}',
              ),
              summaryBox(
                'Billed in ${fx.currency}',
                '${fx.currency} ${_rs(fx.billed)}',
              ),
              summaryBox(
                'Paid in ${fx.currency}',
                '${fx.currency} ${_rs(fx.paid)}',
              ),
              summaryBox(
                'Closing in ${fx.currency}',
                '${fx.currency} ${_rs(fx.closing)}',
                highlight: true,
              ),
            ],
          ),
          if (fx.pkrOnly > 0) ...[
            pw.SizedBox(height: 4),
            pw.Text(
              '${fx.pkrOnly} ${fx.pkrOnly == 1 ? 'entry was' : 'entries were'} '
              'recorded in rupees only (Rs ${_rs(fx.pkrOnlyPkr)}) and '
              '${fx.pkrOnly == 1 ? 'is' : 'are'} not in the '
              '${fx.currency} figures.',
              style: pw.TextStyle(fontSize: 7.5, color: _grey),
            ),
          ],
        ],
        pw.SizedBox(height: 14),
        // Lines table.
        pw.TableHelper.fromTextArray(
          headers: [
            '#',
            'Date',
            'Voucher',
            'Ref',
            'Details',
            'Debit ($cur)',
            'Credit ($cur)',
            'Balance ($cur)',
            if (fx != null) fx.currency,
            if (fx != null) 'Balance (${fx.currency})',
          ],
          data: [
            [
              '',
              _d(from),
              'Opening',
              '',
              'Balance brought forward',
              '',
              '',
              _rs(opening),
              if (fx != null) '',
              if (fx != null) _rs(fx.opening),
            ],
            // A table row cannot split across pages: one invoice with
            // many services/travellers made a row taller than the page,
            // MultiPage then spun to its page cap and the statement PDF
            // died (owner, 20 Dec — travel-agent statement would not
            // download or open). Long detail continues on following
            // rows; amounts stay on the first.
            for (final (i, l) in lines.indexed)
              for (final (chunk, part) in _detailChunks(l.details).indexed)
                [
                  chunk == 0 ? '${i + 1}' : '',
                  chunk == 0 ? _d(l.date) : '',
                  chunk == 0 ? l.voucherLabel : '',
                  chunk == 0 ? l.ref : '',
                  detailsCell(part),
                  chunk == 0 && l.debit != 0 ? _rs(l.debit) : '',
                  chunk == 0 && l.credit != 0 ? _rs(l.credit) : '',
                  chunk == 0 ? _rs(l.balance) : '',
                  if (fx != null)
                    chunk == 0 ? (l.fx == null ? 'Rs only' : _rs(l.fx!)) : '',
                  if (fx != null)
                    chunk == 0
                        ? (l.fxBalance == null ? '' : _rs(l.fxBalance!))
                        : '',
                ],
          ],
          headerStyle: pw.TextStyle(
            color: mfNavy,
            fontSize: 8,
            fontWeight: pw.FontWeight.bold,
          ),
          headerDecoration: const pw.BoxDecoration(
            color: _band,
            border: pw.Border(
              bottom: pw.BorderSide(color: mfAccent, width: 0.8),
            ),
          ),
          cellStyle: pw.TextStyle(fontSize: 8.5, color: mfInk),
          oddRowDecoration: const pw.BoxDecoration(color: mfPaper),
          border: null,
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 5,
            vertical: 4,
          ),
          columnWidths: {
            0: const pw.FixedColumnWidth(16),
            1: pw.FixedColumnWidth(fx == null ? 62 : 48),
            2: const pw.FixedColumnWidth(44),
            3: pw.FixedColumnWidth(fx == null ? 72 : 56),
            4: const pw.FlexColumnWidth(),
            5: const pw.FixedColumnWidth(52),
            6: const pw.FixedColumnWidth(52),
            7: const pw.FixedColumnWidth(56),
            if (fx != null) 8: const pw.FixedColumnWidth(44),
            if (fx != null) 9: const pw.FixedColumnWidth(50),
          },
          cellAlignments: {
            5: pw.Alignment.centerRight,
            6: pw.Alignment.centerRight,
            7: pw.Alignment.centerRight,
            8: pw.Alignment.centerRight,
            9: pw.Alignment.centerRight,
          },
        ),
        // Totals strip.
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: mfAccent, width: 0.8)),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  'Totals for period (${lines.length} vouchers)',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    color: mfNavy,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.SizedBox(width: 52, child: money(_rs(totalDebit), bold: true)),
              pw.SizedBox(
                width: 52,
                child: money(_rs(totalCredit), bold: true),
              ),
              pw.SizedBox(
                width: 58,
                child: money(_rs(closing), bold: true, color: mfBlue),
              ),
              if (fx != null) ...[
                pw.SizedBox(
                  width: 44,
                  child: money(_rs(fx.billed - fx.paid), bold: true),
                ),
                pw.SizedBox(
                  width: 50,
                  child: money(_rs(fx.closing), bold: true, color: mfBlue),
                ),
              ],
            ],
          ),
        ),
        pw.SizedBox(height: 14),
        // Aging strip (receivables view of the closing balance).
        pw.Text(
          'OUTSTANDING BY AGE',
          style: pw.TextStyle(
            fontSize: 7,
            color: mfAccent,
            letterSpacing: 1.5,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 5),
        pw.Row(
          children: [
            for (final (label, v) in [
              ('0–30 days', aging[0]),
              ('31–60 days', aging[1]),
              ('61–90 days', aging[2]),
              ('90+ days', aging[3]),
            ])
              pw.Expanded(
                child: pw.Container(
                  margin: const pw.EdgeInsets.only(right: 8),
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: pw.BoxDecoration(
                    color: _panel,
                    borderRadius: pw.BorderRadius.circular(5),
                    border: pw.Border.all(color: mfAccentSoft, width: 0.5),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        label,
                        style: pw.TextStyle(fontSize: 6.5, color: _grey),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '$cur ${_rs(v)}',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          color: mfNavy,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        pw.SizedBox(height: 16),
        // Terms + signature.
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'TERMS',
                    style: pw.TextStyle(
                      fontSize: 7,
                      color: mfAccent,
                      letterSpacing: 1.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    setting('terms', kDefaultTerms),
                    style: pw.TextStyle(
                      fontSize: 7,
                      color: _grey,
                      lineSpacing: 2,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(width: 24),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Container(width: 130, height: 0.8, color: mfNavy),
                pw.SizedBox(height: 3),
                pw.Text(
                  setting('signatureLabel', 'Authorized Signature'),
                  style: pw.TextStyle(fontSize: 7.5, color: _grey),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  return doc.save();
}
