import '../../../core/utils/format.dart';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/invoice_costs.dart' show costEntryWords;
import '../../../data/ledger_entry.dart'
    show EntryKind, EntryWords, LedgerEntry, isExchangeLine, takenOff;
import '../../../data/models/cms_models.dart' show Department;
import '../../../data/models/finance_models.dart';
import 'pdf_branding.dart';
import 'pdf_deliver.dart';

final _money = MoneyFormat();
final _rate = NumberFormat('#,##0.00', 'en_PK');
final _dateFmt = DateFormat('d MMM y');

/// The owner-approved voucher proforma — the SAME layout for EVERY
/// voucher type (sale, receipt, bill, payment, expense, transfer,
/// journal). It is the one-off PDF the owner approved for voucher
/// MF-VCH-261116-528992 (2026-11-16): white header with the official
/// navy logo, gold rule, VOUCHER title; meta rows (Voucher No / Date
/// / Type / Amount, plus Party / Department / Foreign only when the
/// record carries them); a Particulars box; a Debit (Dr) / Credit
/// (Cr) table; the amount in words; Received By / Authorised By
/// signature lines; the "MavensFLY Admin - Accounting - Vouchers"
/// footer.
///
/// ── WHICH VOUCHER THIS IS ──────────────────────────────────────────
///
/// This is the ACCOUNTING voucher (`MF-VCH-…` register). It is a
/// different document from the customer-facing service voucher
/// (`lib/features/admin/quotation/document/voucher_pdf.dart`, price-free
/// by construction) — the two must never be merged: one carries money,
/// the other must never carry a price.
///
/// ── WHAT GOES ON IT ────────────────────────────────────────────────
///
/// Only what the voucher record itself carries: ref, date, type,
/// party, department, narration, Dr/Cr accounts, amount in PKR — plus
/// the original currency + rate when the voucher records a conversion
/// ([FinTxn.isForeign]). A field the record does not carry is omitted
/// cleanly: no Party row without a party, no Foreign row for a PKR
/// voucher, a dash where an account name could not be resolved —
/// nothing is invented, and no placeholder value is ever printed.
///
/// Colours are the LIVE brand colours (#0F2547 navy / #C9A961 gold —
/// the same values the one-off uses), not the shared pdf_branding
/// palette, because the proforma IS the live brand.
///
/// The typeface is still the shared [mfDocTheme] (Nunito in
/// production, Helvetica fallback), and the download is still the
/// shared [deliverPdf] — only the layout and colours are the
/// proforma's own.
///
/// A voided voucher still downloads — stamped VOID, with the audit
/// note — because vouchers are never deleted, only voided.

/// Live brand navy #0F2547 (the one-off's NAVY).
const _navy = PdfColor.fromInt(0xFF0F2547);

/// Live brand gold #C9A961 (the one-off's GOLD).
const _gold = PdfColor.fromInt(0xFFC9A961);
const _dark = PdfColor.fromInt(0xFF1F2A36);
const _grey = PdfColor.fromInt(0xFF64748B);
const _light = PdfColor.fromInt(0xFFF1F5F9);
const _white = PdfColor.fromInt(0xFFFFFFFF);

/// The voucher amount in words, Pakistani numbering (Thousand / Lakh
/// / Crore), Title Case like the approved proforma:
/// 23330 -> "Twenty-Three Thousand Three Hundred Thirty Rupees Only".
/// A pure conversion of the record's amount — nothing is hardcoded.
String voucherAmountInWords(num amount) {
  final paisa = ((amount.abs() * 100).round()) % 100;
  final whole = (amount.abs() * 100).round() ~/ 100 * (amount < 0 ? -1 : 1);
  return paisa == 0
      ? '${_words(whole)} Rupees Only'
      : '${_words(whole)} Rupees and ${_words(paisa)} Paisa Only';
}

const _ones = [
  'Zero',
  'One',
  'Two',
  'Three',
  'Four',
  'Five',
  'Six',
  'Seven',
  'Eight',
  'Nine',
  'Ten',
  'Eleven',
  'Twelve',
  'Thirteen',
  'Fourteen',
  'Fifteen',
  'Sixteen',
  'Seventeen',
  'Eighteen',
  'Nineteen',
];
const _tens = [
  '',
  '',
  'Twenty',
  'Thirty',
  'Forty',
  'Fifty',
  'Sixty',
  'Seventy',
  'Eighty',
  'Ninety',
];

String _wordsBelowThousand(int n) {
  if (n < 20) return _ones[n];
  if (n < 100) {
    final t = _tens[n ~/ 10];
    final r = n % 10;
    return r == 0 ? t : '$t-${_ones[r]}';
  }
  final h = _ones[n ~/ 100];
  final r = n % 100;
  return r == 0 ? '$h Hundred' : '$h Hundred ${_wordsBelowThousand(r)}';
}

String _words(int n) {
  if (n < 0) return 'Minus ${_words(-n)}';
  if (n < 1000) return _wordsBelowThousand(n);
  if (n < 100000) {
    final t = _words(n ~/ 1000);
    final r = n % 1000;
    return r == 0 ? '$t Thousand' : '$t Thousand ${_wordsBelowThousand(r)}';
  }
  if (n < 10000000) {
    final l = _words(n ~/ 100000);
    final r = n % 100000;
    return r == 0 ? '$l Lakh' : '$l Lakh ${_words(r)}';
  }
  final c = _words(n ~/ 10000000);
  final r = n % 10000000;
  return r == 0 ? '$c Crore' : '$c Crore ${_words(r)}';
}

/// The department in the words the console uses; an id it does not
/// know prints as stored.
String _deptLabel(String id) {
  for (final d in Department.values) {
    if (d.id == id) return d.label;
  }
  return id;
}

/// An account the register could not resolve arrives as '?' (the
/// tile's fallback) — the PDF shows a dash instead of a question
/// mark; a real account name is never a '?'. A plain hyphen, so it
/// renders under every theme (the fallback Helvetica has no glyph
/// for the em dash).
String _accountName(String name) {
  final n = name.trim();
  return n.isEmpty || n == '?' ? '-' : n;
}

/// One printed row of a voucher of several lines (Release 3, P13). A
/// journal's row carries one side only (the account away from the
/// clearing account, as a journal voucher reads); any other entry's row
/// carries both sides of its line. A voided row prints struck through,
/// marked VOID, and counts in no total. An [exchange] row of a foreign
/// payment or receipt prints, says that it is one, and counts in no total
/// either: the amount of the voucher is what the bank paid or received.
class VoucherPdfLine {
  const VoucherPdfLine({
    this.debitAccount = '',
    this.creditAccount = '',
    this.debitPkr = 0,
    this.creditPkr = 0,
    this.voided = false,
    this.exchange = false,
  });

  final String debitAccount;
  final String creditAccount;
  final num debitPkr;
  final num creditPkr;
  final bool voided;
  final bool exchange;
}

/// The rows [printVoucherPdf] prints for [e]: every line of the number,
/// debit and credit, instead of the pressed row's one half against the
/// clearing account. A line the system took off (a tax reduced to zero,
/// a replaced bill) never prints; a line a person voided prints marked
/// VOID. A vendor's own voucher (a payment of several shares under one
/// number) prints only the pressed vendor's line(s), so a vendor never
/// sees another vendor's share ([ownShareOnly]). [accountName] turns an
/// account id into its name.
List<VoucherPdfLine> voucherPdfLines(
  LedgerEntry e, {
  required String Function(String accountId) accountName,
  bool ownShareOnly = true,
}) {
  var lines = [
    for (final t in e.lines)
      if (!takenOff(t)) t,
  ];
  if (ownShareOnly && e.kind == EntryKind.vendorPayment) {
    final mine = [
      for (final t in lines)
        if (t.partyId == e.pressed.partyId) t,
    ];
    if (mine.isNotEmpty) lines = mine;
  }
  final clearing = e.kind == EntryKind.journalVoucher && lines.length > 1
      ? _sharedAccountOf(lines)
      : null;
  if (clearing == null) {
    return [
      for (final t in lines)
        VoucherPdfLine(
          debitAccount: accountName(t.debitAccountId),
          creditAccount: accountName(t.creditAccountId),
          debitPkr: t.amountPkr,
          creditPkr: t.amountPkr,
          voided: t.voided,
          exchange: isExchangeLine(e, t),
        ),
    ];
  }
  // A journal: the debit rows first, then the credit rows, each the side
  // away from the clearing account.
  return [
    for (final t in lines)
      if (t.creditAccountId == clearing)
        VoucherPdfLine(
          debitAccount: accountName(t.debitAccountId),
          debitPkr: t.amountPkr,
          voided: t.voided,
        ),
    for (final t in lines)
      if (t.creditAccountId != clearing)
        VoucherPdfLine(
          creditAccount: accountName(t.creditAccountId),
          creditPkr: t.amountPkr,
          voided: t.voided,
        ),
  ];
}

/// The one account every line of a journal touches (the clearing
/// account), or null when the lines share none.
String? _sharedAccountOf(List<FinTxn> lines) {
  for (final a in [lines.first.creditAccountId, lines.first.debitAccountId]) {
    if (lines.every((t) => t.debitAccountId == a || t.creditAccountId == a)) {
      return a;
    }
  }
  return null;
}

/// The totals of the printed rows: the live rows, or every row when no
/// row is live (a wholly void entry still prints its figures). An exchange
/// row is no money and is left out.
({num debit, num credit}) _rowTotals(List<VoucherPdfLine> rows) {
  final money = [
    for (final r in rows)
      if (!r.exchange) r,
  ];
  final all = money.isEmpty ? rows : money;
  final live = [
    for (final r in all)
      if (!r.voided) r,
  ];
  final counted = live.isNotEmpty ? live : all;
  num debit = 0;
  num credit = 0;
  for (final r in counted) {
    debit += r.debitPkr;
    credit += r.creditPkr;
  }
  return (debit: debit, credit: credit);
}

const _voidRed = PdfColor.fromInt(0xFFB3261E);

/// One cell of the several-lines table: the account over its amount, or
/// nothing for the side a journal row does not touch.
pw.Widget _lineCell(
  String account,
  num pkr, {
  required bool voided,
  required bool exchange,
}) =>
    pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: account.isEmpty
            ? pw.SizedBox()
            : pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    voided ? '${_accountName(account)} - VOID' : _accountName(account),
                    style: pw.TextStyle(
                      fontSize: 11,
                      color: voided ? _voidRed : _dark,
                      decoration: voided ? pw.TextDecoration.lineThrough : null,
                    ),
                  ),
                  pw.Text(
                    'Rs ${_money.format(pkr)}'
                    '${exchange ? ', exchange difference, not in the total' : ''}',
                    style: pw.TextStyle(
                      fontSize: 10,
                      color: _grey,
                      decoration: voided ? pw.TextDecoration.lineThrough : null,
                    ),
                  ),
                ],
              ),
      ),
    );

pw.Widget _totalCell(num pkr) => pw.Expanded(
  child: pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: pw.Text(
      'Total  Rs ${_money.format(pkr)}',
      style: pw.TextStyle(
        fontSize: 11,
        color: _dark,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  ),
);

pw.Widget _metaLabel(String label, double width) => pw.SizedBox(
  width: width,
  child: pw.Text(
    label,
    style: pw.TextStyle(
      fontSize: 11,
      color: _dark,
      fontWeight: pw.FontWeight.bold,
    ),
  ),
);

pw.Widget _metaValue(String value, {bool bold = false}) => pw.Text(
  value,
  style: pw.TextStyle(
    fontSize: 11,
    color: _dark,
    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
  ),
);

pw.Widget _metaRow(String label, String value) => pw.Padding(
  padding: const pw.EdgeInsets.only(bottom: 8),
  child: pw.Row(
    children: [
      _metaLabel(label, 85),
      pw.Expanded(child: _metaValue(value)),
    ],
  ),
);

pw.Widget _dcHead(String label) => pw.Expanded(
  child: pw.Container(
    color: _navy,
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: pw.Text(
      label,
      style: pw.TextStyle(
        fontSize: 11,
        color: _white,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  ),
);

pw.Widget _dcCell(String value) => pw.Expanded(
  child: pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: pw.Text(
      value,
      style: const pw.TextStyle(fontSize: 11, color: _dark),
    ),
  ),
);

pw.Widget _dcAmount(String value) => pw.Expanded(
  child: pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    child: pw.Text(
      value,
      style: const pw.TextStyle(fontSize: 10, color: _grey),
    ),
  ),
);

pw.Widget _signature(String label) => pw.Expanded(
  child: pw.Column(
    children: [
      pw.Container(height: 0.7, color: _dark),
      pw.SizedBox(height: 4),
      pw.Center(
        child: pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 11, color: _dark),
        ),
      ),
    ],
  ),
);

/// Builds the voucher PDF bytes in the approved proforma. Pure apart
/// from the shared branding loaders ([mfLogoImageNavy]/[mfDocTheme]),
/// which both degrade gracefully (no logo, Helvetica) when their
/// asset is unreachable — so this stays callable from tests with no
/// Firebase and no bundled fonts.
///
/// [compress] exists for tests only: with `false` the content streams
/// are uncompressed and the rendered text is readable in the raw
/// bytes. Production callers leave it at the default.
///
/// [lines] (Release 3, P13): the rows of an entry of several lines from
/// [voucherPdfLines]. With two or more, the Debit / Credit table prints
/// every row with a total under each side, and the amount (in figures
/// and in words) is the entry's total; with none or one the voucher
/// prints as it always did, from [txn] and the two account names.
Future<Uint8List> buildVoucherPdfBytes({
  required FinTxn txn,
  required String debitAccount,
  required String creditAccount,
  String? partyName,
  List<String> details = const [],
  List<VoucherPdfLine>? lines,
  bool compress = true,
  pw.ImageProvider? logo,
}) async {
  // The NAVY logo: the proforma header is white, and the navy logo is
  // the admin's own brand logo (BrandLogo, assets/images/logo.png).
  // The white variant (logo_white.png) is only for navy bands — it
  // would be invisible on this white header.
  final resolvedLogo = logo ?? await mfLogoImageNavy();
  final dateLabel = _dateFmt.format(txn.date);
  final rows = lines != null && lines.length > 1 ? lines : null;
  final totals = rows == null ? null : _rowTotals(rows);
  final amountPkr = totals?.debit ?? txn.amountPkr;
  final amount = _money.format(amountPkr);
  // A voided receipt says so in the receipt's own words (P15): no money
  // is counted for it.
  final voidReceipt = txn.voided && txn.voucher == VoucherType.receipt;
  final doc = pw.Document(theme: await mfDocTheme(), compress: compress);
  doc.addPage(
    pw.MultiPage(
      maxPages:
          10000, // owner: unlimited — a long statement/ledger must never die at page 20
      pageFormat: PdfPageFormat.a4,
      // 15 mm margins, like the proforma.
      margin: const pw.EdgeInsets.all(42.52),
      footer: (context) => pw.Center(
        child: pw.Text(
          'MavensFLY Admin  -  Accounting  -  Vouchers',
          style: const pw.TextStyle(fontSize: 8, color: _grey),
        ),
      ),
      build: (context) => [
        // ── Header: official logo on white, gold rule, VOUCHER ──
        if (resolvedLogo != null)
          pw.Center(child: pw.Image(resolvedLogo, height: 74))
        else
          pw.Center(
            child: pw.Text(
              'MavensFLY Travel & Tours',
              style: pw.TextStyle(
                fontSize: 20,
                color: _navy,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
        pw.SizedBox(height: 10),
        pw.Center(
          child: pw.Text(
            'V O U C H E R',
            style: pw.TextStyle(
              fontSize: 14,
              color: _navy,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Container(height: 2.8, color: _gold),
        pw.SizedBox(height: 12),
        // ── Meta rows ──
        pw.Row(
          children: [
            _metaLabel('Voucher No:', 85),
            pw.Expanded(child: _metaValue(txn.refNo)),
            _metaLabel('Date:', 40),
            _metaValue(dateLabel),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          children: [
            _metaLabel('Type:', 85),
            pw.Expanded(child: _metaValue(txn.voucher.label.toUpperCase())),
            _metaLabel('Amount:', 48),
            _metaValue('Rs $amount', bold: true),
          ],
        ),
        if (partyName != null && partyName.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          _metaRow('Party:', partyName),
        ],
        if (txn.dept != null && txn.dept!.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          _metaRow('Department:', _deptLabel(txn.dept!)),
        ],
        if (txn.isForeign) ...[
          pw.SizedBox(height: 8),
          _metaRow(
            'Foreign:',
            '${txn.currency} ${_money.format(txn.amountFx)}'
                ' @ ${_rate.format(txn.fxRate)}',
          ),
        ],
        if (voidReceipt) ...[
          pw.SizedBox(height: 8),
          pw.Text(
            EntryWords.voidReceiptHeading,
            style: pw.TextStyle(
              fontSize: 12,
              color: _voidRed,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            EntryWords.voidReceiptNote,
            style: pw.TextStyle(
              fontSize: 11,
              color: _voidRed,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ] else if (txn.voided) ...[
          pw.SizedBox(height: 8),
          pw.Text(
            'VOID - this voucher is excluded from all balances and '
            'kept for the audit trail.',
            style: pw.TextStyle(
              fontSize: 11,
              color: _voidRed,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
        if (!txn.voided && !txn.approved) ...[
          pw.SizedBox(height: 8),
          pw.Text(
            'PENDING - Pending approval. This entry does not count '
            'until an approver confirms it.',
            style: pw.TextStyle(
              fontSize: 11,
              color: const PdfColor.fromInt(0xFFB07D2B),
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
        pw.SizedBox(height: 10),
        // ── Particulars ──
        pw.Container(
          width: double.infinity,
          color: _navy,
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: pw.Text(
            'Particulars',
            style: pw.TextStyle(
              fontSize: 11,
              color: _white,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.Container(
          width: double.infinity,
          color: _light,
          padding: const pw.EdgeInsets.all(10),
          child: pw.Text(
            // A vendor's cost never says here what we charge.
            txn.description.isNotEmpty ? costEntryWords(txn) : '-',
            style: const pw.TextStyle(fontSize: 11, color: _dark),
          ),
        ),
        // ── What it is for: every service of the invoice it names,
        // who entered it and when. Only what the records carry. ──
        if (details.isNotEmpty) ...[
          pw.SizedBox(height: 10),
          pw.Container(
            width: double.infinity,
            color: _navy,
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: pw.Text(
              'Details',
              style: pw.TextStyle(
                fontSize: 11,
                color: _white,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          for (final (i, d) in details.indexed)
            pw.Container(
              width: double.infinity,
              color: i.isEven ? _light : _white,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              child: pw.Text(
                d,
                style: const pw.TextStyle(fontSize: 9.5, color: _dark),
              ),
            ),
        ],
        pw.SizedBox(height: 10),
        // ── Debit / Credit ──
        pw.Row(children: [_dcHead('Debit (Dr)'), _dcHead('Credit (Cr)')]),
        if (rows == null) ...[
          pw.Row(
            children: [
              _dcCell(_accountName(debitAccount)),
              _dcCell(_accountName(creditAccount)),
            ],
          ),
          pw.Row(children: [_dcAmount('Rs $amount'), _dcAmount('Rs $amount')]),
        ] else ...[
          // Every line of the entry, debit and credit (P13), then a
          // total under each side.
          for (final (i, r) in rows.indexed)
            pw.Container(
              color: i.isEven ? _light : _white,
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _lineCell(
                    r.debitAccount,
                    r.debitPkr,
                    voided: r.voided,
                    exchange: r.exchange,
                  ),
                  _lineCell(
                    r.creditAccount,
                    r.creditPkr,
                    voided: r.voided,
                    exchange: r.exchange,
                  ),
                ],
              ),
            ),
          pw.Container(
            decoration: const pw.BoxDecoration(
              border: pw.Border(top: pw.BorderSide(color: _navy, width: 0.8)),
            ),
            child: pw.Row(
              children: [_totalCell(totals!.debit), _totalCell(totals.credit)],
            ),
          ),
        ],
        pw.SizedBox(height: 10),
        // ── Amount in words ──
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 110,
              child: pw.Text(
                'Amount in words:',
                style: pw.TextStyle(
                  fontSize: 11,
                  color: _dark,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.Expanded(
              child: pw.Text(
                voucherAmountInWords(amountPkr),
                style: const pw.TextStyle(fontSize: 11, color: _dark),
              ),
            ),
          ],
        ),
        // ── Signature lines ──
        pw.SizedBox(height: 28),
        pw.Row(
          children: [
            _signature('Received By'),
            pw.SizedBox(width: 40),
            _signature('Authorised By'),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}

/// The download filename is the voucher's own ref — `MF-VCH-…pdf`.
/// A voucher without a ref yet (never posted) falls back to its id.
String voucherPdfTitle(FinTxn txn) => txn.refNo.isNotEmpty
    ? txn.refNo
    : (txn.id.isNotEmpty ? 'Voucher ${txn.id}' : 'Voucher');

/// Builds the voucher PDF and downloads it — one click, one file.
/// Called from the Vouchers register's per-row download button.
Future<void> printVoucherPdf({
  required FinTxn txn,
  required String debitAccount,
  required String creditAccount,
  String? partyName,
  List<String> details = const [],
  List<VoucherPdfLine>? lines,
}) async {
  final bytes = await buildVoucherPdfBytes(
    txn: txn,
    debitAccount: debitAccount,
    creditAccount: creditAccount,
    partyName: partyName,
    details: details,
    lines: lines,
  );
  await deliverPdf(bytes, voucherPdfTitle(txn));
}
