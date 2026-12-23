// The per-voucher PDF download: one accounting voucher (MF-VCH-…)
// rendered in the owner-approved proforma, from the record alone.
//
// The proforma is the one-off PDF the owner approved for voucher
// MF-VCH-261116-528992 (2026-11-16): white header with the official
// navy logo, gold rule, VOUCHER title; meta rows (Voucher No / Date
// / Type / Amount, plus Party / Department / Foreign only when the
// record carries them); a Particulars box; a Debit (Dr) / Credit
// (Cr) table; the amount in words; Received By / Authorised By
// signature lines; the "MavensFLY Admin - Accounting - Vouchers"
// footer. The SAME proforma for every voucher type.
//
// The first voucher here is the one from the owner's screenshot of
// the Vouchers register (2026-11-16 14:47 PKT): the October salary
// expense, MF-VCH-261116-528992, Dr Salaries & Staff /
// Cr Bank Account — with the owner's correction applied (14:53 PKT):
// 8 worked days + 2 bonus days = 10 days at Rs 2,333/day = Rs 23,330.
// The record in the system still carries 18,664 until the voucher is
// edited in admin; the test record carries the corrected 23,330, and
// the renderer prints what the record says either way.
//
// Text assertions run with `compress: false` so the content streams
// are uncompressed and the rendered text is readable in the raw
// bytes. They run against the REAL theme, not the Helvetica fallback:
// the test bundle carries the Nunito assets (pubspec declares
// assets/google_fonts/), so `mfDocTheme()` loads exactly as in
// production — and Nunito text is subsetted hex plus a ToUnicode CMap,
// which is why `_pdfText` decodes through the CMaps instead of
// scanning literal strings (a literal scan only ever found the CMap's
// own `(Adobe)` / `(UCS)`).
//
// The logo tests run FIRST in this file: `mfLogoImageNavy()` caches
// the loaded logo, and every builder call after it renders the header
// with the logo instead of the fallback wordmark. The binding is
// initialised in main() below, so rootBundle resolves in plain
// `test()` too — without it the logo silently falls back.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/pdf_branding.dart';
import 'package:mavensfly/core/utils/export/pdf_deliver.dart';
import 'package:mavensfly/core/utils/export/voucher_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart'
    show kAccountsPayableId, kBankId;
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/ledger_entry.dart'
    show EntryKind, EntryWords, ledgerEntryOf;
import 'package:mavensfly/data/models/cms_models.dart' show InvoiceDoc;
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/vendor_payables.dart';

bool _isPdf(Uint8List bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0x25 && // %
    bytes[1] == 0x50 && // P
    bytes[2] == 0x44 && // D
    bytes[3] == 0x46; // F

/// Read the rendered text back out of a voucher PDF.
///
/// The `pdf` package does NOT write readable text for a TrueType font.
/// Nunito is subsetted and written as a CID (`/Type0`) font, so every
/// word is a hex string of per-font codes — `<000100020003>` — and the
/// code → character mapping lives in that font's own ToUnicode CMap
/// (`beginbfchar` entries). A literal-string scan therefore finds
/// nothing from the document itself, only the CMap's own
/// `/Registry (Adobe)` / `/Ordering (UCS)` literals — which is exactly
/// what the old extractor returned (the failures' actual value ended
/// "Adobe UCS").
///
/// So: resolve each page's content stream, track the active font
/// (`/F… … Tf`), decode each hex string through that font's CMap, and
/// join the words with spaces — the widgets layer paints one word per
/// `TJ` operation, so joining the runs rebuilds the phrases the tests
/// assert on. A standard (non-TTF) font has no CMap; its text is a
/// literal string, decoded as Latin-1 the way the old code did. Runs
/// of whitespace collapse to one space, so a double space in the
/// source (the footer's `Admin  -  Accounting`) still matches the
/// single-spaced phrase the tests expect.
///
/// Only page content streams are scanned: the embedded font program
/// and the logo image are binary, and reading text operators out of
/// them would be garbage. Unmapped codes are skipped, never rendered
/// as `?`: a stray `?` would fail the "never a question mark"
/// assertion below.
String _pdfText(Uint8List bytes) {
  final raw = latin1.decode(bytes);

  // ── 1. Indirect objects: number → body. ──
  final objects = <int, String>{};
  for (final m in RegExp(r'(\d+)\s+\d+\s+obj(.*?)endobj', dotAll: true)
      .allMatches(raw)) {
    objects[int.parse(m.group(1)!)] = m.group(2)!;
  }

  // ── 2. ToUnicode CMaps: CMap object number → code → character. ──
  // Only the `beginbfchar` block is read: the codespace range above
  // it (`<0000> <FFFF>`) is not a mapping.
  final cmaps = <int, Map<int, String>>{};
  for (final entry in objects.entries) {
    final body = entry.value;
    final begin = body.indexOf('beginbfchar');
    if (begin < 0) continue;
    final end = body.indexOf('endbfchar', begin);
    if (end < 0) continue;
    final map = <int, String>{};
    for (final e in RegExp(r'<([0-9A-Fa-f]{4})>\s*<([0-9A-Fa-f]+)>')
        .allMatches(body.substring(begin, end))) {
      map[int.parse(e.group(1)!, radix: 16)] =
          String.fromCharCode(int.parse(e.group(2)!, radix: 16));
    }
    cmaps[entry.key] = map;
  }

  // ── 3. Font name → CMap, via the page Resources (`/F… <font obj>
  // 0 R`) and each font dict's `/ToUnicode <cmap obj> 0 R`. The codes
  // are per font (first-use order), so fonts must NOT be merged.
  final fontToCmap = <int, int>{};
  for (final entry in objects.entries) {
    final m =
        RegExp(r'/ToUnicode\s+(\d+)\s+\d+\s+R').firstMatch(entry.value);
    if (m != null) fontToCmap[entry.key] = int.parse(m.group(1)!);
  }
  final fontCmaps = <String, Map<int, String>>{};
  for (final m in RegExp(r'/Font\s*<<([^>]*)>>').allMatches(raw)) {
    for (final e in RegExp(r'/([A-Za-z]+\d+)\s+(\d+)\s+\d+\s+R')
        .allMatches(m.group(1)!)) {
      final cmapObj = fontToCmap[int.parse(e.group(2)!)];
      final cmap = cmapObj == null ? null : cmaps[cmapObj];
      if (cmap != null) fontCmaps[e.group(1)!] = cmap;
    }
  }

  // ── 4. Page content streams, in page order. ──
  final contents = <String>[];
  for (final body in objects.values) {
    if (!RegExp(r'/Type\s*/Page\b').hasMatch(body)) continue;
    final single =
        RegExp(r'/Contents\s+(\d+)\s+\d+\s+R').firstMatch(body);
    if (single != null) {
      final stream = _streamText(objects[int.parse(single.group(1)!)]);
      if (stream != null) contents.add(stream);
      continue;
    }
    final list = RegExp(r'/Contents\s*\[([^\]]*)\]').firstMatch(body);
    if (list != null) {
      final refs =
          RegExp(r'(\d+)\s+\d+\s+R').allMatches(list.group(1)!);
      for (final r in refs) {
        final stream = _streamText(objects[int.parse(r.group(1)!)]);
        if (stream != null) contents.add(stream);
      }
    }
  }

  // ── 5. Walk each content stream: font switches, strings, show ops.
  final words = <String>[];
  for (final content in contents) {
    var font = '';
    final pending = StringBuffer();
    void flush() {
      if (pending.isNotEmpty) {
        words.add(pending.toString());
        pending.clear();
      }
    }

    for (final m in _contentToken.allMatches(content)) {
      if (m.group(1) != null) {
        font = m.group(1)!;
      } else if (m.group(2) != null) {
        pending.write(_decodeHex(m.group(2)!, fontCmaps[font]));
      } else if (m.group(3) != null) {
        pending.write(_decodeLiteral(m.group(3)!));
      } else if (m.group(4) != null) {
        flush();
      } else {
        // BT / ET: a text object ends; drop any unshown string.
        pending.clear();
      }
    }
    flush();
  }
  return words.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// One content-stream token, in stream order: a font switch, a hex
/// string, a literal string, a show operator, or a text-object bound.
/// Strings are only ever consumed when a show operator follows them.
final _contentToken = RegExp(
  r'/([A-Za-z]+\d+)\s+[0-9.]+\s+Tf'
  r'|(<[0-9A-Fa-f\s]*>)'
  r'|(\((?:[^()\\]|\\.)*\))'
  r'|\b(Tj|TJ)\b'
  r'|\b(BT|ET)\b',
);

/// The raw bytes of a stream object (`stream` … `endstream`), or null
/// if [body] is not a stream object.
String? _streamText(String? body) {
  if (body == null) return null;
  final start = body.indexOf('stream');
  if (start < 0) return null;
  var i = start + 'stream'.length;
  // The EOL after `stream` is part of the keyword, not the data.
  if (body.startsWith('\r\n', i)) {
    i += 2;
  } else if (i < body.length && (body[i] == '\n' || body[i] == '\r')) {
    i += 1;
  }
  final end = body.indexOf('endstream', i);
  if (end < 0) return null;
  return body.substring(i, end);
}

/// Decode one hex string from a content stream. With a ToUnicode CMap
/// the bytes are two-byte codes, looked up in that font's map; without
/// one there is nothing reliable to decode to, so the string is
/// skipped rather than guessed.
String _decodeHex(String hex, Map<int, String>? cmap) {
  if (cmap == null) return '';
  final digits = hex
      .substring(1, hex.length - 1)
      .replaceAll(RegExp(r'\s'), '');
  final padded = digits.length.isOdd ? '${digits}0' : digits;
  final out = StringBuffer();
  for (var i = 0; i + 3 < padded.length; i += 4) {
    final ch = cmap[int.parse(padded.substring(i, i + 4), radix: 16)];
    if (ch != null) out.write(ch);
  }
  return out.toString();
}

/// Decode one literal string `(…)`: unescape `\(`, `\)`, `\\`, the
/// whitespace escapes and octal `\ddd`, then read the bytes as
/// Latin-1 — the encoding a standard font's text is written in.
String _decodeLiteral(String literal) {
  final inner = literal.substring(1, literal.length - 1);
  final bytes = <int>[];
  for (var i = 0; i < inner.length; i++) {
    final c = inner[i];
    if (c != '\\') {
      bytes.add(c.codeUnitAt(0));
      continue;
    }
    if (++i >= inner.length) break;
    final e = inner[i];
    switch (e) {
      case 'n':
        bytes.add(0x0A);
      case 'r':
        bytes.add(0x0D);
      case 't':
        bytes.add(0x09);
      case 'b':
        bytes.add(0x08);
      case 'f':
        bytes.add(0x0C);
      case '(':
      case ')':
      case '\\':
        bytes.add(e.codeUnitAt(0));
      case '\n':
      case '\r':
        break;
      default:
        if (e.codeUnitAt(0) >= 0x30 && e.codeUnitAt(0) <= 0x37) {
          var octal = e;
          while (octal.length < 3 &&
              i + 1 < inner.length &&
              inner[i + 1].codeUnitAt(0) >= 0x30 &&
              inner[i + 1].codeUnitAt(0) <= 0x37) {
            octal += inner[++i];
          }
          bytes.add(int.parse(octal, radix: 8));
        } else {
          bytes.add(e.codeUnitAt(0));
        }
    }
  }
  return latin1.decode(bytes);
}

/// The salary expense voucher from the owner's screenshot of the
/// Vouchers register (2026-11-16 14:47 PKT), with the owner's
/// correction applied (14:53 PKT): 8 worked days + 2 bonus days = 10
/// days at Rs 2,333/day = Rs 23,330 (2,333 x 8 = 18,664 worked +
/// 2,333 x 2 = 4,666 bonus). The test record carries the CORRECTED
/// figure — the renderer prints whatever the record says, so if the
/// voucher in the system still shows 18,664 until it is edited in
/// admin, its PDF will show 18,664; after the edit it will show
/// 23,330. Nothing is hardcoded: the amount here is the record's.
FinTxn salaryVoucher({bool voided = false, bool approved = true}) =>
    FinTxn(
      id: 'fin-salary-oct-2026',
      voucher: VoucherType.expense,
      date: DateTime(2026, 11, 16),
      debitAccountId: 'salaries_staff',
      creditAccountId: 'bank',
      amountPkr: 23330,
      description: 'Salary Month of Oct 2026 (14th Oct To 21st Oct) '
          '10 Days (joining Date 14th Sep) Total Salary 70,000/- '
          'Per Day Wages 2333 x 8 = 18664 (worked days) + 2333 x 2 = '
          '4666 (Bonus By Boss 2 Days) = 23330',
      refNo: 'MF-VCH-261116-528992',
      createdBy: 'CEO',
      voided: voided,
      approved: approved,
    );

FinTxn receiptVoucher() => FinTxn(
      id: 'fin-receipt-1',
      voucher: VoucherType.receipt,
      date: DateTime(2026, 11, 15),
      debitAccountId: 'bank',
      creditAccountId: 'customer_recv',
      amountPkr: 250000,
      partyId: 'party-ahmed',
      description: 'Advance received for Umrah package',
      refNo: 'MF-VCH-261115-000123',
    );

/// A minimal voucher of any type, for the every-type proforma test.
FinTxn anyVoucher(VoucherType type, String ref) => FinTxn(
      id: 'fin-$ref',
      voucher: type,
      date: DateTime(2026, 11, 16),
      debitAccountId: 'debit_acct',
      creditAccountId: 'credit_acct',
      amountPkr: 1000,
      description: 'Test voucher',
      refNo: ref,
    );

void main() {
  // The renderer loads the logo and the theme through rootBundle,
  // which needs the Flutter binding — plain `test()` does not
  // initialise it ("Binding has not yet been initialized"), so the
  // logo silently falls back to the wordmark. Initialise it once
  // here; every test in this file then resolves assets the way the
  // running admin does.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the proper MavensFLY logo', () {
    test('the official navy logo asset loads through the repo loader',
        () async {
      // assets/images/logo.png — the admin's own brand logo
      // (BrandLogo). The proforma header is WHITE, so the navy logo
      // is the one that shows; the white variant (logo_white.png)
      // belongs on navy bands and would be invisible here.
      final logo = await mfLogoImageNavy();
      expect(logo, isNotNull);
    });

    test('the PDF embeds the logo in its header', () async {
      final logo = await mfLogoImageNavy();
      final bytes = await buildVoucherPdfBytes(
          txn: salaryVoucher(),
          debitAccount: 'Salaries & Staff',
          creditAccount: 'Bank Account',
          logo: logo,
          compress: false);
      expect(_isPdf(bytes), isTrue);
      // The image XObject dictionary is raw PDF structure, not a text
      // literal — assert on the raw bytes, not the joined words.
      // (The pdf package writes the dictionary as `/Subtype/Image`
      // with no space, so the two halves are asserted separately.)
      final raw = latin1.decode(bytes);
      expect(raw, contains('/Subtype'));
      expect(raw, contains('/Image'));
      expect(raw, contains('/XObject'));
    });
  });

  group('the amount in words', () {
    test('converts the record amount in Pakistani numbering', () {
      expect(voucherAmountInWords(0), 'Zero Rupees Only');
      expect(voucherAmountInWords(19), 'Nineteen Rupees Only');
      expect(voucherAmountInWords(101), 'One Hundred One Rupees Only');
      expect(voucherAmountInWords(500), 'Five Hundred Rupees Only');
      expect(voucherAmountInWords(18664),
          'Eighteen Thousand Six Hundred Sixty-Four Rupees Only');
      expect(voucherAmountInWords(23330),
          'Twenty-Three Thousand Three Hundred Thirty Rupees Only');
      expect(voucherAmountInWords(70000), 'Seventy Thousand Rupees Only');
      expect(voucherAmountInWords(250000),
          'Two Lakh Fifty Thousand Rupees Only');
      expect(voucherAmountInWords(900000), 'Nine Lakh Rupees Only');
      expect(
          voucherAmountInWords(10000000), 'One Crore Rupees Only');
    });
  });

  group('the salary expense voucher from the screenshot', () {
    test('renders a valid PDF', () async {
      final bytes = await buildVoucherPdfBytes(
          txn: salaryVoucher(),
          debitAccount: 'Salaries & Staff',
          creditAccount: 'Bank Account');
      expect(_isPdf(bytes), isTrue);
      expect(bytes.length, greaterThan(1000));
    });

    test('carries the ref, the amount and both accounts', () async {
      final bytes = await buildVoucherPdfBytes(
          txn: salaryVoucher(),
          debitAccount: 'Salaries & Staff',
          creditAccount: 'Bank Account',
          compress: false);
      final text = _pdfText(bytes);
      expect(text, contains('MF-VCH-261116-528992'));
      expect(text, contains('23,330'));
      expect(text, contains('10 Days'));
      expect(text, contains('Salaries & Staff'));
      expect(text, contains('Bank Account'));
      expect(text, contains('Salary Month of Oct 2026'));
      expect(text, contains('EXPENSE'));
      expect(text, contains('16 Nov 2026'));
    });

    test('prints what it is for, line by line, when told', () async {
      final text = _pdfText(await buildVoucherPdfBytes(
          txn: salaryVoucher(),
          debitAccount: 'Salaries & Staff',
          creditAccount: 'Bank Account',
          details: const [
            'Customer: Bilal Hussain',
            'Air ticket - Passenger: Bilal Hussain',
          ],
          compress: false));
      expect(text, contains('Details'));
      expect(text, contains('Customer: Bilal Hussain'));
      expect(text, contains('Air ticket - Passenger: Bilal Hussain'));
      // Without details the section is not printed at all.
      final plain = _pdfText(await buildVoucherPdfBytes(
          txn: salaryVoucher(),
          debitAccount: 'Salaries & Staff',
          creditAccount: 'Bank Account',
          compress: false));
      expect(plain, isNot(contains('Details')));
    });

    test('follows the approved proforma', () async {
      final bytes = await buildVoucherPdfBytes(
          txn: salaryVoucher(),
          debitAccount: 'Salaries & Staff',
          creditAccount: 'Bank Account',
          compress: false);
      final text = _pdfText(bytes);
      expect(text, contains('V O U C H E R'));
      expect(text, contains('Voucher No:'));
      expect(text, contains('Date:'));
      expect(text, contains('Type:'));
      expect(text, contains('Amount:'));
      expect(text, contains('Particulars'));
      expect(text, contains('Debit (Dr)'));
      expect(text, contains('Credit (Cr)'));
      expect(text, contains('Amount in words:'));
      expect(text,
          contains('Twenty-Three Thousand Three Hundred Thirty'));
      expect(text, contains('Received By'));
      expect(text, contains('Authorised By'));
      expect(text,
          contains('MavensFLY Admin - Accounting - Vouchers'));
    });

    test('is titled by its ref, so the download is named after it',
        () async {
      final txn = salaryVoucher();
      expect(voucherPdfTitle(txn), 'MF-VCH-261116-528992');
      expect(pdfFileName(voucherPdfTitle(txn)),
          'MF-VCH-261116-528992.pdf');
    });
  });

  group('every voucher type renders the same proforma', () {
    for (final type in VoucherType.values) {
      test('${type.name} renders with its own type label', () async {
        final bytes = await buildVoucherPdfBytes(
            txn: anyVoucher(type, 'MF-VCH-261116-${type.name}'),
            debitAccount: 'Debit Account',
            creditAccount: 'Credit Account',
            compress: false);
        expect(_isPdf(bytes), isTrue);
        final text = _pdfText(bytes);
        expect(text, contains(type.label.toUpperCase()));
        expect(text, contains('V O U C H E R'));
        expect(text, contains('Voucher No:'));
        expect(text, contains('Particulars'));
        expect(text, contains('Debit (Dr)'));
        expect(text, contains('Credit (Cr)'));
        expect(text, contains('Amount in words:'));
        expect(text, contains('One Thousand Rupees Only'));
        expect(text, contains('Received By'));
        expect(text, contains('Authorised By'));
      });
    }
  });

  group('a customer receipt voucher', () {
    test('shows the party name and its type', () async {
      final bytes = await buildVoucherPdfBytes(
          txn: receiptVoucher(),
          debitAccount: 'Bank Account',
          creditAccount: 'Customer Receivable',
          partyName: 'Ahmed Raza',
          compress: false);
      final text = _pdfText(bytes);
      expect(text, contains('Ahmed Raza'));
      expect(text, contains('Party:'));
      expect(text, contains('CUSTOMER RECEIPT'));
      expect(text, contains('250,000'));
      expect(text, contains('Two Lakh Fifty Thousand Rupees Only'));
      expect(text, contains('MF-VCH-261115-000123'));
    });

    test('omits the Party row when the voucher has no party', () async {
      final bytes = await buildVoucherPdfBytes(
          txn: receiptVoucher(),
          debitAccount: 'Bank Account',
          creditAccount: 'Customer Receivable',
          compress: false);
      expect(_pdfText(bytes), isNot(contains('Party:')));
    });
  });

  group('a voided voucher', () {
    test('is stamped VOID and keeps the audit note', () async {
      final bytes = await buildVoucherPdfBytes(
          txn: salaryVoucher(voided: true),
          debitAccount: 'Salaries & Staff',
          creditAccount: 'Bank Account',
          compress: false);
      final text = _pdfText(bytes);
      expect(text, contains('VOID'));
      expect(text, contains('excluded from all balances'));
    });
  });

  group('a pending voucher', () {
    test('is marked PENDING until an approver confirms it', () async {
      final bytes = await buildVoucherPdfBytes(
          txn: salaryVoucher(approved: false),
          debitAccount: 'Salaries & Staff',
          creditAccount: 'Bank Account',
          compress: false);
      final text = _pdfText(bytes);
      expect(text, contains('PENDING'));
      expect(text, contains('Pending approval'));
    });
  });

  group('a foreign-currency bill', () {
    test('records the original currency and the rate used', () async {
      final bill = FinTxn(
        voucher: VoucherType.bill,
        date: DateTime(2026, 8, 21),
        debitAccountId: 'cos_hotels',
        creditAccountId: 'ap',
        amountPkr: 900000,
        currency: 'SAR',
        fxRate: 75,
        amountFx: 12000,
        refNo: 'MF-VCH-260821-000777',
      );
      final bytes = await buildVoucherPdfBytes(
          txn: bill,
          debitAccount: 'Cost of Hotels',
          creditAccount: 'Accounts Payable',
          compress: false);
      final text = _pdfText(bytes);
      expect(text, contains('SAR 12,000'));
      expect(text, contains('75.00'));
      expect(text, contains('900,000'));
      expect(text, contains('Foreign:'));
      expect(text, contains('Nine Lakh Rupees Only'));
    });
  });

  // A line made from a quotation says what WE charge in its title, and a
  // cost entry carries that title (review of 22 December, PP-8).
  group('the Particulars of a vendor cost', () {
    Future<String> paper(FinTxn txn) async => _pdfText(
        await buildVoucherPdfBytes(
            txn: txn,
            debitAccount: 'Cost of Sales',
            creditAccount: 'Accounts Payable',
            compress: false));
    FinTxn cost(String title, String then) => buildCostBill(
        invoice: const InvoiceDoc(
            id: 'inv-1',
            number: 'MF-INV-1',
            customerName: 'Sample Agency',
            phone: '',
            dept: 'umrah',
            createdBy: 'acc@example.test',
            items: []),
        n: 1,
        vendorId: 'VE-1',
        vendorName: 'ZZ Test Desk',
        service: 'visas',
        amountPkr: 72380,
        by: 'acc@example.test',
        approved: true,
        now: DateTime(2026, 12, 22),
        note: '${costLineTag(0, title)} — $then');
    const words = 'Cost of invoice MF-INV-1 — Visa — ZZ Test Desk — Line 1: ';

    test('never say the rate we sell at, on the bill or its reversal',
        () async {
      const working = 'SAR 470 per person × 2 persons = SAR 940 at 77 '
          '= PKR 72,380';
      for (final (title, clean) in [
        (
          'Visa: Umrah visa - Adult x 2 @ SAR 555 (15 days)',
          'Visa: Umrah visa - Adult x 2 (15 days)'
        ),
        (
          'Hotel: Sample Hotel - 5 nights x 2 rooms @ PKR 66600.50 '
              '+ 1 extra beds @ PKR 5100/night',
          'Hotel: Sample Hotel - 5 nights x 2 rooms + 1 extra beds'
        ),
        // The route was typed with the dash that parts the entry.
        (
          'Transport: Transfer - JED — Makkah - GMC x 1 @ SAR 444',
          'Transport: Transfer - JED — Makkah - GMC x 1'
        ),
      ]) {
        // What staff wrote after the working is theirs, a rate too.
        final bill = cost(title, '$working — Two urgent @ SAR 20');
        final back = buildCostReversal(bill,
            by: 'acc@example.test',
            approved: true,
            now: DateTime(2026, 12, 23),
            reason: 'Entered twice');
        for (final txn in [bill, back]) {
          expect(await paper(txn),
              contains('$words$clean — $working — Two urgent @ SAR 20'),
              reason: txn.refNo);
        }
      }
    });

    test('of a bill from before the working was written', () async {
      expect(
          await paper(cost('Visa: Umrah visa - Adult x 2 @ SAR 555',
              'Paid in cash @ SAR 470')),
          contains('${words}Visa: Umrah visa - Adult x 2 '
              '— Paid in cash @ SAR 470'));
    });

    test('and every other entry as it was written', () async {
      for (final (type, ref, written) in [
        (VoucherType.bill, 'MF-VCH-1', 'Three rooms @ SAR 200, room 12'),
        (VoucherType.sale, 'MF-INV-1', 'Visa: Umrah visa x 2 @ SAR 555'),
        // A cost whose narration staff wrote again themselves.
        (VoucherType.bill, 'MF-INV-1-COST-1', 'Two visas @ SAR 470'),
      ]) {
        expect(
            await paper(FinTxn(
                voucher: type,
                date: DateTime(2026, 12, 22),
                debitAccountId: 'a',
                creditAccountId: 'b',
                amountPkr: 5000,
                description: written,
                refNo: ref)),
            contains('Particulars $written Debit'));
      }
    });
  });

  group('missing fields are omitted cleanly', () {
    test('an unresolvable account shows a dash, never a question mark',
        () async {
      final bytes = await buildVoucherPdfBytes(
          txn: anyVoucher(VoucherType.expense, 'MF-VCH-261116-dash'),
          debitAccount: '?',
          creditAccount: 'Bank Account',
          compress: false);
      final text = _pdfText(bytes);
      expect(text, contains('Credit (Cr) - Bank Account'));
      expect(text, isNot(contains('?')));
    });

    test('an empty narration leaves a dash in the Particulars box',
        () async {
      final txn = FinTxn(
        voucher: VoucherType.journal,
        date: DateTime(2026, 11, 16),
        debitAccountId: 'a',
        creditAccountId: 'b',
        amountPkr: 5000,
        refNo: 'MF-VCH-261116-nonarr',
      );
      final bytes = await buildVoucherPdfBytes(
          txn: txn,
          debitAccount: 'Debit Account',
          creditAccount: 'Credit Account',
          compress: false);
      final text = _pdfText(bytes);
      expect(text, contains('Particulars'));
      expect(text, contains('Particulars - Debit (Dr)'));
    });
  });

  // Release 3 (P13): one printed voucher with both sides. The words are
  // read back from the rendered paper with pdftotext (skipped where it is
  // not installed), as a person would read them.
  group('one printed voucher with both sides (Release 3, P13)', () {
    String? paper(Uint8List bytes) {
      final f = File('${Directory.systemTemp.path}/mf-voucher-'
          '${DateTime.now().microsecondsSinceEpoch}.pdf')
        ..writeAsBytesSync(bytes);
      try {
        final r = Process.runSync('pdftotext', ['-raw', f.path, '-']);
        return r.exitCode == 0
            ? '${r.stdout}'.replaceAll(RegExp(r'\s+'), ' ')
            : null;
      } catch (_) {
        return null;
      } finally {
        f.deleteSync();
      }
    }

    String name(String id) =>
        const {
          'rent': 'Office Rent',
          'clearing': 'Journal Clearing',
          'bank': 'Sample Bank',
          'ar': 'Accounts Receivable',
          'sales': 'Visa Sales',
          'tax': 'Sales Tax Payable',
          'ap': 'Accounts Payable',
        }[id] ??
        id;

    FinTxn line(String id, VoucherType v, String ref, String dr, String cr,
            num pkr,
            {String party = '', String group = '', bool voided = false}) =>
        FinTxn(
          id: id,
          voucher: v,
          date: DateTime(2026, 12, 20),
          debitAccountId: dr,
          creditAccountId: cr,
          amountPkr: pkr,
          partyId: party.isEmpty ? null : party,
          refNo: ref,
          description: 'Line $id',
          createdAt: DateTime(2026, 12, 20, 10),
          payGroup: group,
          voided: voided,
        );

    test('a journal of two lines prints both sides, never the clearing '
        'account, with the total under each side', () async {
      final a = line('jv-a', VoucherType.journal, 'JV-7', 'rent', 'clearing',
          50000);
      final b = line('jv-b', VoucherType.journal, 'JV-7', 'clearing', 'bank',
          50000);
      final e = ledgerEntryOf(a, [a, b], const []);
      expect(e.kind, EntryKind.journalVoucher);
      final rows = voucherPdfLines(e, accountName: name);
      expect(
          rows.map((r) =>
              (r.debitAccount, r.debitPkr, r.creditAccount, r.creditPkr)),
          [('Office Rent', 50000, '', 0), ('', 0, 'Sample Bank', 50000)]);
      final bytes = await buildVoucherPdfBytes(
          txn: a,
          debitAccount: name(a.debitAccountId),
          creditAccount: name(a.creditAccountId),
          lines: rows,
          compress: false);
      final text = paper(bytes);
      if (text == null) return markTestSkipped('pdftotext is not installed');
      expect(text, contains('Office Rent'));
      expect(text, contains('Sample Bank'));
      expect(text, isNot(contains('Journal Clearing')),
          reason: 'the pressed row\'s other half was the clearing account');
      expect(RegExp(r'Total Rs 50,000').allMatches(text).length, 2);
      expect(text, contains('Fifty Thousand Rupees Only'));
      // The in-test decoder agrees with pdftotext.
      expect(_pdfText(bytes), isNot(contains('Journal Clearing')));
    });

    test('a sale with its tax line prints both lines and their total',
        () async {
      final sale = line(
          's', VoucherType.sale, 'MF-INV-261220-0007', 'ar', 'sales', 100000,
          party: 'c1');
      final tax = line('t', VoucherType.journal, 'MF-INV-261220-0007-TAX',
          'ar', 'tax', 13000,
          party: 'c1');
      final e = ledgerEntryOf(sale, [sale, tax], const []);
      expect(e.lines, hasLength(2));
      final rows = voucherPdfLines(e, accountName: name);
      expect(rows.map((r) => r.debitPkr), [100000, 13000]);
      final text = paper(await buildVoucherPdfBytes(
          txn: sale,
          debitAccount: name('ar'),
          creditAccount: name('sales'),
          lines: rows,
          compress: false));
      if (text == null) return markTestSkipped('pdftotext is not installed');
      expect(text, contains('Visa Sales'));
      expect(text, contains('Sales Tax Payable'));
      expect(RegExp(r'Total Rs 113,000').allMatches(text).length, 2);
      expect(text, contains('Amount: Rs 113,000'));
      expect(text, contains('One Lakh Thirteen Thousand Rupees Only'));
    });

    test('a line a person voided prints struck through, marked VOID, and '
        'counts in no total', () async {
      final sale = line(
          's', VoucherType.sale, 'MF-INV-261220-0008', 'ar', 'sales', 100000,
          party: 'c1');
      final tax = line('t', VoucherType.journal, 'MF-INV-261220-0008-TAX',
          'ar', 'tax', 13000,
          party: 'c1', voided: true);
      final e = ledgerEntryOf(sale, [sale, tax], const []);
      final rows = voucherPdfLines(e, accountName: name);
      expect(rows.map((r) => r.voided), [false, true]);
      final text = paper(await buildVoucherPdfBytes(
          txn: sale,
          debitAccount: name('ar'),
          creditAccount: name('sales'),
          lines: rows,
          compress: false));
      if (text == null) return markTestSkipped('pdftotext is not installed');
      expect(text, contains('Sales Tax Payable - VOID'));
      expect(RegExp(r'Total Rs 100,000').allMatches(text).length, 2);
      expect(text, contains('Amount: Rs 100,000'));
    });

    test('a vendor\'s own voucher prints only the vendor\'s share of a '
        'payment of two', () async {
      final p1 = line('p1', VoucherType.payment, 'PAY-9', 'ap', 'bank', 30000,
          party: 'v1', group: 'PAY-9');
      final p2 = line('p2', VoucherType.payment, 'PAY-9', 'ap', 'bank', 20000,
          party: 'v2', group: 'PAY-9');
      final e = ledgerEntryOf(p1, [p1, p2], const []);
      expect(e.kind, EntryKind.vendorPayment);
      expect(voucherPdfLines(e, accountName: name).map((r) => r.debitPkr),
          [30000]);
      expect(
          voucherPdfLines(e, accountName: name, ownShareOnly: false)
              .map((r) => r.debitPkr),
          [30000, 20000],
          reason: 'the whole payment, when asked for');
      final text = paper(await buildVoucherPdfBytes(
          txn: p1,
          debitAccount: name('ap'),
          creditAccount: name('bank'),
          lines: voucherPdfLines(e, accountName: name),
          compress: false));
      if (text == null) return markTestSkipped('pdftotext is not installed');
      expect(text, contains('30,000'));
      expect(text, isNot(contains('20,000')));
      expect(text, isNot(contains('50,000')));
    });

    // A riyal payment at another rate than the bill's has an exchange line,
    // and so has a riyal receipt at another rate than the invoice's. The
    // bank neither paid nor received it: counted in, SAR 7,500 paid at 77.5
    // (Rs 581,250) read "Rs 600,000 - Six Lakh Rupees Only", and at 73
    // (Rs 547,500) "Rs 562,500".
    group('an exchange line is printed and not counted', () {
      const group = 'MF-VCH-261223-0900';
      List<FinTxn> pay(double rate, List<num> sars, {bool voided = false}) {
        final bills = [
          for (final (i, sar) in sars.indexed)
            FinTxn(
                id: 'b$i',
                voucher: VoucherType.bill,
                date: DateTime(2026, 12, 20 + i),
                debitAccountId: 'cos_hotels',
                creditAccountId: kAccountsPayableId,
                amountPkr: sar * 75,
                partyId: 'v1',
                dept: 'hotels',
                refNo: 'MF-INV-261220-000$i-COST-1',
                currency: 'SAR',
                fxRate: 75,
                amountFx: sar),
        ];
        final paid = buildVendorPayment(
            group: group,
            vendorId: 'v1',
            vendorName: 'Sample Hotel Desk',
            shares: [
              for (final b in vendorPayables(bills, 'v1'))
                (bill: b, amount: b.outstanding),
            ],
            cashAccountId: kBankId,
            date: DateTime(2026, 12, 23),
            method: 'Bank Transfer',
            by: 'acc@example.test',
            approved: true,
            payRate: rate);
        return [
          for (final t in paid)
            FinTxn.fromMap(t.id, {...t.toMap(), if (voided) 'voided': true}),
        ];
      }

      Future<String?> voucherOf(FinTxn pressed, List<FinTxn> all) async =>
          paper(await buildVoucherPdfBytes(
              txn: pressed,
              debitAccount: name(pressed.debitAccountId),
              creditAccount: name(pressed.creditAccountId),
              lines: voucherPdfLines(ledgerEntryOf(pressed, all, const []),
                  accountName: name),
              compress: false));

      for (final (rate, sars, amount, words, exchange, counted) in const [
        (
          77.5,
          [7500],
          '581,250',
          'Five Lakh Eighty-One Thousand Two Hundred Fifty Rupees Only',
          '18,750',
          '600,000'
        ),
        (
          73.0,
          [7500],
          '547,500',
          'Five Lakh Forty-Seven Thousand Five Hundred Rupees Only',
          '15,000',
          '562,500'
        ),
        (
          77.5,
          [1000, 1000, 1000],
          '232,500',
          'Two Lakh Thirty-Two Thousand Five Hundred Rupees Only',
          '2,500',
          '240,000'
        ),
      ]) {
        test('SAR ${sars.join(' + ')} of bills at 75, paid at $rate: '
            'Rs $amount', () async {
          final lines = pay(rate, sars);
          expect(lines, hasLength(sars.length * 2));
          for (final pressed in lines) {
            final text = await voucherOf(pressed, lines);
            if (text == null) {
              return markTestSkipped('pdftotext is not installed');
            }
            expect(text, contains('Amount: Rs $amount'));
            expect(text, contains(words));
            expect(RegExp('Total Rs $amount').allMatches(text).length, 2);
            expect(text, contains('Rs $exchange, exchange'));
            expect(text, isNot(contains(counted)));
          }
        });
      }

      test('a payment voided as a whole says what was paid too', () async {
        final lines = pay(77.5, [7500], voided: true);
        final text = await voucherOf(lines.first, lines);
        if (text == null) return markTestSkipped('pdftotext is not installed');
        expect(text, contains('Amount: Rs 581,250'));
      });

      test('SAR 1,000 of an invoice at 75, received at 74 and at 76', () async {
        for (final (dr, cr) in [('fx_loss', 'bank'), ('bank', 'fx_gain')]) {
          final receipt = line('r', VoucherType.receipt,
              'MF-RCP-261220-0001-F1', 'bank', 'ar', 75000,
              party: 'c1');
          final fx = line('f', VoucherType.journal,
              'FXD-MF-RCP-261220-0001-F1', dr, cr, 1000,
              party: 'c1');
          final text = await voucherOf(receipt, [receipt, fx]);
          if (text == null) {
            return markTestSkipped('pdftotext is not installed');
          }
          expect(text, contains('Amount: Rs 75,000'));
          expect(text, contains('Seventy-Five Thousand Rupees Only'));
          expect(text, contains('Rs 1,000, exchange'));
          expect(text, isNot(contains('76,000')));
        }
      });
    });

    test('a voided receipt\'s voucher says VOID RECEIPT in the receipt\'s '
        'words; a voided expense keeps today\'s sentence', () async {
      final receipt = FinTxn(
        id: 'rcp-void',
        voucher: VoucherType.receipt,
        date: DateTime(2026, 12, 20),
        debitAccountId: 'bank',
        creditAccountId: 'ar',
        amountPkr: 75000,
        partyId: 'c1',
        refNo: 'MF-RCP-261220-0009',
        description: 'Bank transfer',
        voided: true,
        voidedBy: 'accounts@example.test',
        voidedAt: DateTime(2026, 12, 21),
      );
      final text = paper(await buildVoucherPdfBytes(
          txn: receipt,
          debitAccount: name('bank'),
          creditAccount: name('ar'),
          partyName: 'Test Traveller One',
          compress: false));
      if (text == null) return markTestSkipped('pdftotext is not installed');
      expect(text, contains(EntryWords.voidReceiptHeading));
      expect(text, contains(EntryWords.voidReceiptNote));
      expect(text, isNot(contains('excluded from all balances')));
      final expense = _pdfText(await buildVoucherPdfBytes(
          txn: salaryVoucher(voided: true),
          debitAccount: 'Salaries & Staff',
          creditAccount: 'Bank Account',
          compress: false));
      expect(expense, contains('VOID - this voucher is excluded'));
      expect(expense, isNot(contains(EntryWords.voidReceiptHeading)));
    });

    test('one line, or no lines given, prints as it always did', () async {
      final a = line('one', VoucherType.expense, 'MF-VCH-1', 'rent', 'bank',
          60000);
      final e = ledgerEntryOf(a, [a], const []);
      final rows = voucherPdfLines(e, accountName: name);
      expect(rows, hasLength(1));
      final withRows = _pdfText(await buildVoucherPdfBytes(
          txn: a,
          debitAccount: name('rent'),
          creditAccount: name('bank'),
          lines: rows,
          compress: false));
      final plain = _pdfText(await buildVoucherPdfBytes(
          txn: a,
          debitAccount: name('rent'),
          creditAccount: name('bank'),
          compress: false));
      expect(withRows, plain);
      expect(plain, isNot(contains('Total')));
    });
  });
}
