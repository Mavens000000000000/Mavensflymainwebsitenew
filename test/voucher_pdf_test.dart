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
// bytes. They also run against the FALLBACK theme (Helvetica): the
// scratch project carries no Nunito font assets, so `mfDocTheme()`
// degrades exactly as it does in production when the bundle cannot
// load them. The field-to-widget mapping is identical either way.
//
// The logo tests run FIRST in this file: `mfLogoImageNavy()` caches
// the loaded logo, and every builder call after it renders the header
// with the logo instead of the fallback wordmark. The binding is
// initialised in main() below, so rootBundle resolves in plain
// `test()` too — without it the logo silently falls back.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/pdf_branding.dart';
import 'package:mavensfly/core/utils/export/pdf_deliver.dart';
import 'package:mavensfly/core/utils/export/voucher_pdf.dart';
import 'package:mavensfly/data/models/finance_models.dart';

bool _isPdf(Uint8List bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0x25 && // %
    bytes[1] == 0x50 && // P
    bytes[2] == 0x44 && // D
    bytes[3] == 0x46; // F

/// The pdf package writes each word as its own `[(word)]TJ` operation,
/// so the raw bytes never contain a multi-word phrase contiguously
/// ("Salaries & Staff" is three separate operations). Rebuild the
/// readable text by collecting every parenthesised literal in the
/// content stream, in order, and joining with spaces.
///
/// The embedded logo's compressed image data is binary: it contains
/// '(' and ')' bytes by chance, which would pollute the text with
/// garbage (and stray '?' characters). Skip the image XObject and the
/// cross-reference stream — only the page content stream carries
/// text. (A block is skipped when its dictionary names an image
/// XObject or the xref stream; the content stream has neither.)
String _pdfText(Uint8List bytes) {
  final raw = latin1.decode(bytes);
  final words = <String>[];
  for (final block in raw.split('endobj')) {
    if (block.contains('/Subtype') || block.contains('/Type/XRef')) {
      continue;
    }
    for (final m in RegExp(r'\((?:[^()\\]|\\.)*\)').allMatches(block)) {
      final s = m.group(0)!;
      words.add(s
          .substring(1, s.length - 1)
          .replaceAll(r'\(', '(')
          .replaceAll(r'\)', ')')
          .replaceAll(r'\\', r'\'));
    }
  }
  return words.join(' ');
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
}
