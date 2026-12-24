// Where a voided receipt stops counting (Release 3, L-1; brief P15). The
// real AdminRepo and the real entry writer on the in-memory database: an
// invoice of Rs 300,000 with two receipts (100,000 by bank, 60,000 in
// cash), the first voided from the statement window. Then: the books
// (Paid, the document, the mark), the statement's balance, Invoices &
// Receipts (the list's pill, Collected and Outstanding, the peek's VOID
// mark, the receipt's window with Edit off and Send, Share, Print and
// Download still there, the Receipts filter) and the receipt's own paper
// through pdftotext. Made-up books only: Sample Agency.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart'
    show StatementLine;
import 'package:mavensfly/data/finance_providers.dart' show partyBalance;
import 'package:mavensfly/data/ledger_entry.dart' show EntryWords;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/finance_statement.dart'
    show showStatementEntry;
import 'package:mavensfly/features/admin/receipt_void_marks.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart' show installLedger, inv, repo, store, txns;
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart' show FakeServer;

const kInv = 'MF-INV-261201-0007';

const _agency = Party(
  id: 'AG9',
  name: 'Sample Agency',
  type: 'agent',
  code: 'AG-0009',
  phone: '0300-0000000',
);

/// Accounts, with the rights the void of a receipt needs: it lowers Paid
/// on the invoice, so `invoices.edit`; and the documents' Send buttons.
const _accountsManager = StaffMember(
  email: 'accounts@example.test',
  name: 'Accounts Manager',
  department: Department.accounts,
  role: 'deptAdmin',
  enabled: true,
  perms: {
    'invoices.view': true,
    'invoices.create': true,
    'invoices.edit': true,
    'invoices.print': true,
  },
);

const _chart = <Map<String, dynamic>>[
  {'id': 'cash', 'name': 'Cash in Hand', 'type': 'asset', 'isCash': true},
  {'id': 'bank', 'name': 'Bank Account', 'type': 'asset', 'isCash': true},
  {'id': 'ar', 'name': 'Accounts Receivable', 'type': 'asset'},
  {
    'id': 'ar_agents',
    'name': 'Receivable - Travel Agents',
    'type': 'asset',
    'parentId': 'ar',
  },
  {'id': 'taxes_payable', 'name': 'Taxes Payable', 'type': 'liability'},
  {'id': 'sales_umrah', 'name': 'Sales - Umrah', 'type': 'income'},
];

void _seed() {
  store.clear();
  for (final a in _chart) {
    store.docs['finAccounts/${a['id']}'] = {
      ...a,
      'group': '',
      'openingPkr': 0,
      'order': 1,
      'enabled': true,
    };
  }
  store.docs['parties/AG9'] = {..._agency.toMap()};
}

/// The invoice and its two receipts, through the repository. The id.
Future<String> _invoiceWithTwoReceipts() async {
  _seed();
  final id = (await repo.saveInvoice(
    InvoiceDoc(
      number: kInv,
      partyType: 'b2b',
      agentId: 'AG9',
      customerName: 'Sample Agency',
      agencyName: 'Sample Agency',
      phone: '0300-0000000',
      dept: 'umrah',
      items: const [
        InvoiceItem(
          title: 'Umrah package · Test Traveller One',
          unitPkr: 300000,
        ),
      ],
      paymentMethod: 'Bank Transfer',
      createdAt: DateTime.utc(2026, 12, 1, 5),
    ),
  )).id;
  await repo.recordInvoicePayment(
    inv(id),
    amountPkr: 100000,
    method: 'Bank Transfer',
    paidAt: DateTime(2026, 12, 2),
    reference: 'HBL-1',
  );
  await repo.recordInvoicePayment(
    inv(id),
    amountPkr: 60000,
    method: 'Cash',
    paidAt: DateTime(2026, 12, 5),
    reference: 'CASH-1',
  );
  return id;
}

FinTxn _receiptOf(num amountPkr) => txns().singleWhere(
  (t) => t.voucher == VoucherType.receipt && t.amountPkr == amountPkr,
);

/// The receipt document of [line], keyed by its number.
InvoiceDoc _receiptDoc(FinTxn line) => inv(line.refNo);

/// Voids [receipt] from the statement window, as Accounts does, and reads
/// the confirm's words on the way.
Future<void> _voidFromTheStatement(WidgetTester t, FinTxn receipt) async {
  await t.pumpWidget(
    consoleWindows(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showStatementEntry(
            context,
            party: _agency,
            txn: receipt,
            line: StatementLine(
              date: receipt.date,
              voucherLabel: 'Customer Receipt',
              ref: receipt.refNo,
              details: receipt.description,
              debit: 0,
              credit: receipt.amountPkr,
              balance: 200000,
              invoiceNo: kInv,
            ),
            canEdit: true,
          ),
          child: const Text('open'),
        ),
      ),
      me: _accountsManager,
    ),
  );
  await settle(t);
  await press(t, find.text('open'));
  expect(key('statement-entry-dialog'), findsOneWidget);
  expect(find.text('Receipt · ${receipt.refNo}'), findsOneWidget);
  expect(find.text('Edit receipt'), findsOneWidget);
  await press(t, key('statement-entry-void'));
  final asked = wordsOf(t, find.byType(AlertDialog).last);
  expect(asked, contains('Void ${receipt.refNo}?'));
  expect(
    asked,
    contains(
      '$kInv goes back from Rs 160,000 to Rs 60,000 paid, with Rs 240,000 '
      'to pay',
    ),
  );
  await press(t, find.text('Void receipt'));
  expect(key('statement-entry-dialog'), findsNothing);
  await t.pumpWidget(const SizedBox());
}

/// The words of [f] itself when it is a Text, else of the Texts under it.
String _words(WidgetTester t, Finder f) => [
  for (final e
      in find
          .descendant(of: f, matching: find.byType(Text), matchRoot: true)
          .evaluate())
    (e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText() ?? '',
].join(' | ');

/// The figure under a headline label of the Invoices screen ("COLLECTED").
String _stat(WidgetTester t, String label) {
  final column = find
      .ancestor(of: find.text(label), matching: find.byType(Column))
      .first;
  final texts = find.descendant(of: column, matching: find.byType(Text));
  return (texts.evaluate().elementAt(1).widget as Text).data!;
}

/// What pdftotext reads from [bytes], its white space squashed; null where
/// it is not installed (GitHub's runner), as in the other tests of a paper.
Future<String?> _pdfText(Uint8List bytes) async {
  final dir = await Directory.systemTemp.createTemp('mf-receipt-');
  try {
    final file = File('${dir.path}/receipt.pdf')..writeAsBytesSync(bytes);
    final ProcessResult out;
    try {
      out = await Process.run('pdftotext', ['-layout', file.path, '-']);
    } on ProcessException {
      return null;
    }
    expect(out.exitCode, 0, reason: '${out.stderr}');
    return (out.stdout as String).replaceAll(RegExp(r'\s+'), ' ');
  } finally {
    dir.deleteSync(recursive: true);
  }
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  test('the helpers: a cancelled receipt is void, counted nowhere', () {
    final live = InvoiceDoc(
      number: 'R-1',
      kind: 'receipt',
      status: 'paid',
      customerName: 'Sample Agency',
      phone: '',
      dept: 'umrah',
      items: const [InvoiceItem(title: 'Payment', unitPkr: 100)],
    );
    final voided = InvoiceDoc.fromMap('R-2', {
      ...live.toMap(),
      'number': 'R-2',
      'status': 'cancelled',
    });
    final invoice = InvoiceDoc.fromMap('I-1', {
      ...live.toMap(),
      'kind': 'invoice',
      'status': 'cancelled',
    });
    expect(isVoidReceipt(live), isFalse);
    expect(isVoidReceipt(voided), isTrue);
    expect(isVoidReceipt(invoice), isFalse);
    expect(docStatusLabel(live), 'RECEIPT');
    expect(docStatusLabel(voided), 'VOID');
    expect(docStatusLabel(invoice), 'CANCELLED');
    expect(liveReceipts([live, voided]), [live]);
    expect(receiptCountLabel(const []), 'No receipt');
    expect(receiptCountLabel([voided]), 'No live receipt');
    expect(receiptCountLabel([live, voided]), '1 receipt');
    expect(receiptCountLabel([live, live, voided]), '2 receipts');
  });

  testWidgets('voided from the statement window: Paid 160,000 › 60,000 in '
      'the confirm and in the books, the document cancelled, the mark '
      'written; the statement balance leaves the receipt out', (t) async {
    windowSize(t, laptop);
    late String id;
    late FinTxn first;
    await t.runAsync(() async {
      id = await _invoiceWithTwoReceipts();
      first = _receiptOf(100000);
    });
    expect(inv(id).paidPkr, 160000);
    expect(partyBalance(_agency, txns()), 140000);
    await _voidFromTheStatement(t, first);

    final voided = txns().singleWhere((x) => x.id == first.id);
    expect(voided.voided, isTrue);
    expect(voided.voidedBy, _accountsManager.email);
    expect(voided.paidLoweredPkr, 100000);
    expect(_receiptDoc(first).status, 'cancelled');
    expect(isVoidReceipt(_receiptDoc(first)), isTrue);
    expect(_receiptDoc(_receiptOf(60000)).status, 'paid');
    expect(inv(id).paidPkr, 60000);
    expect(inv(id).status, 'partial');
    // Agent statements read the ledger's voided lines already: the
    // account owes the Rs 100,000 again, nothing else changed.
    expect(partyBalance(_agency, txns()), 240000);
    expect(
      store.col('activity').map((e) => e.value['summary']),
      contains(
        'Voucher ${first.refNo} voided (1 line, Rs 100,000) from the '
        'statement of Sample Agency',
      ),
    );
  });

  testWidgets('Invoices & Receipts after the void: the pill counts the live '
      'receipt, Collected and Outstanding leave the voided one out, the '
      'peek lists it as VOID, its window has Edit off and Send, Share, '
      'Print and Download on, and the Receipts filter shows VOID beside '
      'RECEIPT', (t) async {
    windowSize(t, laptop);
    late FinTxn first;
    await t.runAsync(() async {
      await _invoiceWithTwoReceipts();
      first = _receiptOf(100000);
    });
    await _voidFromTheStatement(t, first);
    final second = _receiptOf(60000);

    await FakeServer({
      '/admin/books': {'approvalLimitPkr': 100000000, 'canApprove': true},
    }).run(() async {
      await t.pumpWidget(
        consoleWindows(const AdminInvoicesSection(), me: _accountsManager),
      );
      await settle(t);
      // The headline figures: Rs 60,000 collected, Rs 240,000 to come.
      expect(_stat(t, 'COLLECTED'), 'PKR 60,000');
      expect(_stat(t, 'OUTSTANDING'), 'PKR 240,000');
      // The invoice's row counts one live receipt (the pill's capitals).
      expect(
        wordsOf(t, key('invoice-receipts-$kInv')),
        '1 RECEIPT',
        reason: 'the voided receipt is not counted',
      );
      // Its peek lists both, the voided one marked VOID.
      await press(t, find.text('Sample Agency').first);
      expect(_words(t, key('invoice-peek-receipts')), '1 receipt');
      expect(
        wordsOf(t, key('invoice-peek-receipt-${first.refNo}')),
        contains('${first.refNo} · VOID'),
      );
      expect(
        wordsOf(t, key('invoice-peek-receipt-${second.refNo}')),
        isNot(contains('VOID')),
      );
      // The voided receipt's window: the pill says VOID; Edit is there but
      // off (its entry is void, nothing on it can change); Send, Share,
      // Print and Download stay.
      await press(t, key('invoice-peek-receipt-${first.refNo}'));
      final window = find.byType(AlertDialog).last;
      expect(wordsOf(t, window), startsWith('Official Receipt | VOID'));
      final edit = key('receipt-detail-edit');
      expect(edit, findsOneWidget);
      expect(t.widget<OutlinedButton>(edit).onPressed, isNull);
      expect(key('invoice-send-email'), findsOneWidget);
      expect(key('invoice-send-whatsapp'), findsOneWidget);
      expect(key('invoice-preview-pdf'), findsOneWidget);
      expect(find.byTooltip('Print / download PDF'), findsOneWidget);
      await press(t, find.text('Close').last);
      // The Receipts filter shows both receipts, VOID beside RECEIPT.
      await press(t, key('invoice-type-filter'));
      await press(t, find.text('Type: Receipts').last);
      expect(find.text('VOID'), findsOneWidget);
      expect(find.text('RECEIPT'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });

  test("the receipt's paper: VOID RECEIPT and the note once voided, OFFICIAL "
      'RECEIPT while live', () async {
    InvoiceDoc receipt(String status) => InvoiceDoc(
      id: 'MF-RCP-261201-0007-P100000',
      number: 'MF-RCP-261201-0007-P100000',
      kind: 'receipt',
      status: status,
      customerName: 'Sample Agency',
      phone: '0300-0000000',
      dept: 'umrah',
      items: const [
        InvoiceItem(
          title: 'Payment against MF-INV-261201-0007',
          unitPkr: 100000,
        ),
      ],
      paidPkr: 100000,
      relatedNumber: kInv,
      paymentMethod: 'Bank Transfer',
      createdAt: DateTime(2026, 12, 2),
    );
    final voided = await _pdfText(
      await buildInvoicePdfBytes(receipt('cancelled'), docSettings: const {}),
    );
    if (voided == null) return markTestSkipped('pdftotext is not installed');
    expect(voided, contains(EntryWords.voidReceiptHeading));
    expect(voided, contains(EntryWords.voidReceiptNote));
    expect(voided, isNot(contains('OFFICIAL RECEIPT')));
    expect(voided, isNot(contains('JazakAllah')));
    expect(voided, contains('MF-RCP-261201-0007-P100000'));
    final live = await _pdfText(
      await buildInvoicePdfBytes(receipt('paid'), docSettings: const {}),
    );
    expect(live, contains('OFFICIAL RECEIPT'));
    expect(live, isNot(contains('VOID')));
    expect(live, contains('JazakAllah for your payment.'));
  });
}
