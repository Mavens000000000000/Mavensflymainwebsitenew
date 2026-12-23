// Money on account afterwards, on the screens (owner, 23 Dec 2026): what
// Receive payment posted without an invoice is found, opened, sent,
// corrected and deleted like every other receipt, it is counted once
// wherever money is shown, and an advance reads as money in the account's
// favour. The console's real repository on the in-memory database; what it
// writes is in on_account_payment_test.dart, the window in
// on_account_window_test.dart.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart' show DetailRow;

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';
import 'support/statement_bench.dart'
    show
        footer,
        giveTheBrowserBack,
        loadPaper,
        paper,
        pumpStatement,
        standInForTheBrowser;

const _two = 'MF-INV-261220-0002';

/// Rs 400,000 of Gill Travel: Rs 350,000 on two invoices, the rest stays.
const _mixed = 'MF-CRV-261222-101500';

/// Rs 80,000 of Ahmed Khan, who has no invoice.
const _alone = 'MF-CRV-261222-113000';

const _ahmed = Party(id: 'CU1', name: 'Ahmed Khan', phone: '0301-5550101');

/// Lately, so that the statement's own period holds it whatever the day of
/// the run.
final _day = DateTime.now().subtract(const Duration(days: 3));

final _ceo = AdminRepo(ceo);

/// The company's manager, outside Accounts: he sees every paper, and not the
/// ledger.
const _companyManager = StaffMember(
  email: 'manager@example.test',
  name: 'Sample Manager',
  department: Department.operations,
  role: 'systemAdmin',
  enabled: true,
);

/// What is said of the Rs 50,000 that stayed of Rs 400,000.
const _part =
    'Part of one payment of Rs 400,000 (receipt $_mixed). The other '
    'Rs 350,000 is on $kInv and $_two';

/// The invoices of Gill Travel, by id.
late String _first, _second;

/// What the desk was given to print for the payment of Gill Travel.
late InvoiceDoc _given;

Future<List<InvoiceDoc>> _pay(
  String group, {
  Map<String, num> on = const {},
  required Party from,
  required num onAccount,
}) => repo.recordCombinedPayment(
  [for (final e in on.entries) (invoice: inv(e.key), amountPkr: e.value)],
  group: group,
  method: 'Bank Transfer',
  paidAt: _day,
  reference: 'HBL-9',
  receivedPkr: on.values.fold<num>(0, (a, b) => a + b) + onAccount,
  onAccount: (account: from, amountPkr: onAccount),
);

/// An invoice of [party] raised two days before the payments.
Future<String> _raise(Party party, String number, num amountPkr) async =>
    (await repo.saveInvoice(
      InvoiceDoc(
        number: number,
        partyType: party.isAgent ? 'b2b' : 'b2c',
        agentId: party.isAgent ? party.id : '',
        customerName: party.name,
        agencyName: party.isAgent ? party.name : '',
        phone: party.phone,
        dept: 'umrah',
        items: [InvoiceItem(title: 'Umrah package', unitPkr: amountPkr)],
        paymentMethod: 'Bank Transfer',
        createdAt: _day.subtract(const Duration(days: 2)),
      ),
    )).id;

Future<void> _seed() async {
  seed();
  store.docs['parties/CU1'] = {..._ahmed.toMap()};
  _first = await _raise(gill, kInv, 50000);
  _second = await _raise(gill, _two, 300000);
  _given = combinedReceiptDoc(
    _mixed,
    await _pay(
      _mixed,
      on: {_first: 50000, _second: 300000},
      from: gill,
      onAccount: 50000,
    ),
  );
  await _pay(_alone, from: _ahmed, onAccount: 80000);
}

List<InvoiceDoc> _documents() => [
  for (final e in store.col('invoices')) inv(e.key.split('/').last),
];

/// The words of a paper on one line, or null where pdftotext is missing.
String? _words(List<int> bytes) {
  final f = File(
    '${Directory.systemTemp.createTempSync('mf-onacc').path}/p.pdf',
  )..writeAsBytesSync(bytes);
  try {
    final r = Process.runSync('pdftotext', ['-layout', f.path, '-']);
    return r.exitCode == 0
        ? '${r.stdout}'.replaceAll(RegExp(r'\s+'), ' ')
        : null;
  } catch (_) {
    return null;
  } finally {
    f.parent.deleteSync(recursive: true);
  }
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
    await loadPaper();
  });
  setUp(_seed);

  /// [child] over the books, for the CEO.
  Future<void> onScreen(
    WidgetTester t,
    Size size,
    Widget child,
    Future<void> Function() body, {
    StaffMember me = ceo,
  }) async {
    windowSize(t, size);
    await FakeServer().run(() async {
      await t.pumpWidget(
        consoleWindows(child, me: me, writer: me == ceo ? _ceo : AdminRepo(me)),
      );
      await settle(t);
      await body();
      await t.pump(const Duration(seconds: 11));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  /// A figure of the bar over the list.
  String stat(WidgetTester t, String label) {
    final words = wordsOf(t, find.byType(AdminInvoicesSection)).split(' | ');
    return words[words.indexOf(label.toUpperCase()) + 1];
  }

  /// What the last window, or the page, says beside [label].
  String detail(WidgetTester t, String label) => t
      .widgetList<DetailRow>(find.byType(DetailRow))
      .lastWhere((r) => r.label == label)
      .value;

  /// Opens the window of the receipt [number] from its row in the list.
  Future<void> openReceipt(WidgetTester t, String number) async {
    await press(t, find.text(number).first);
    final open = find.widgetWithText(FilledButton, 'Open');
    if (open.evaluate().isNotEmpty) await press(t, open.last);
    expect(
      wordsOf(t, find.byType(AlertDialog).last),
      startsWith('Official Receipt | RECEIPT'),
    );
    expect(detail(t, 'Number'), number);
  }

  Future<void> apply(String number, String id, num amountPkr) =>
      repo.allocateExcessAmount(
        txn: live(number).single,
        invoice: inv(id),
        amountPkr: amountPkr,
      );

  group('Invoices & Receipts', () {
    for (final (where, size) in [('phone', phone), ('laptop', laptop)]) {
      testWidgets('$where: a row of its own, and On account where the invoice '
          'number stands', (t) async {
        await onScreen(t, size, const AdminInvoicesSection(), () async {
          // The receipts of the invoices sit inside their invoices' rows.
          expect(find.text('MF-RCP-261219-0001-P50000'), findsNothing);
          expect(find.text(_mixed), findsWidgets);
          await openReceipt(t, _alone);
          expect(detail(t, 'Against invoice'), 'On account');
          final window = wordsOf(t, find.byType(AlertDialog).last);
          expect(window, contains('Payment on account (advance)'));
          expect(window, contains('PKR 80,000'));
          expect(t.takeException(), isNull);
        });
      });

      testWidgets('$where: corrected to more than anything owed, and by the '
          'CEO deleted: the window and the question say whose account it is', (
        t,
      ) async {
        await onScreen(t, size, const AdminInvoicesSection(), () async {
          await openReceipt(t, _alone);
          await press(t, key('receipt-detail-edit'));
          expect(
            wordsOf(t, find.byType(AlertDialog).last),
            contains('Money on account of Ahmed Khan, on no invoice.'),
          );
          await t.enterText(key('receipt-edit-amount'), '900000');
          await settle(t);
          await press(t, key('receipt-edit-save'));
          await settle(t, 20);
          expect(key('receipt-edit-save'), findsNothing);
          expect(bar(t), contains('$_alone corrected. The ledger follows.'));
          expect(live(_alone).single.amountPkr, 900000);
          expect(inv(_alone).paidPkr, 900000);

          await press(t, find.widgetWithText(TextButton, 'Delete').last);
          expect(
            wordsOf(t, find.byType(AlertDialog).last),
            contains(
              'The receipt and its entry in the ledger are removed '
              'together, and the money is off the account.',
            ),
          );
          await press(t, find.widgetWithText(FilledButton, 'Delete').last);
          await settle(t, 20);
          expect(live(_alone), isEmpty);
          expect(store.docs.containsKey('invoices/$_alone'), isFalse);
        });
      });
    }

    for (final (where, size) in [('phone', phone), ('laptop', laptop)]) {
      Future<void> search(WidgetTester t, String words) async {
        await t.enterText(
          find.widgetWithText(TextField, 'Search number / name / phone…'),
          words,
        );
        await settle(t);
      }

      testWidgets('$where: the number on the paper finds the whole payment, '
          'and the part on account says that it is a part', (t) async {
        await onScreen(t, size, const AdminInvoicesSection(), () async {
          await search(t, _mixed);
          // Its shares are inside the rows of their invoices.
          expect(find.text(kInv), findsWidgets);
          expect(find.text(_two), findsWidgets);
          expect(find.text(_alone), findsNothing);
          // (The box says the whole number too: a part of it is enough.)
          await search(t, '261222-1015');
          await openReceipt(t, _mixed);
          expect(wordsOf(t, key('receipt-part-of')), '$_part.');
          await press(t, find.text('Close').last);

          // By itself each part is a receipt of its own.
          await press(t, key('invoice-type-filter'));
          await press(t, find.text('Type: Receipts').last);
          // (A phone builds the cards on the screen only.)
          if (size == laptop) {
            for (final n in [
              'MF-RCP-261219-0001-P50000',
              'MF-RCP-261220-0002-P300000',
              _mixed,
            ]) {
              expect(find.text(n), findsWidgets, reason: n);
            }
          }
          await search(t, '0001-P50000');
          await openReceipt(t, 'MF-RCP-261219-0001-P50000');
          expect(
            wordsOf(t, key('receipt-part-of')),
            'Part of one payment of Rs 400,000 (receipt $_mixed). The other '
            'Rs 350,000 is on $_two and on account.',
          );
          await press(t, find.text('Close').last);
          // A payment that is all on account is no part of anything.
          await search(t, '261222-1130');
          await openReceipt(t, _alone);
          expect(find.textContaining('Part of one payment'), findsNothing);
          expect(t.takeException(), isNull);
        });
      });

      testWidgets('$where: the cheque came back: the question says what stays, '
          'and what else to delete', (t) async {
        await onScreen(t, size, const AdminInvoicesSection(), () async {
          expect(bank(), 480000);
          await openReceipt(t, _mixed);
          await press(t, find.widgetWithText(TextButton, 'Delete').last);
          expect(
            t.widget<Text>(key('confirm-note')).data,
            '$_part and stays there. If the whole payment did not come, '
            'delete those receipts too.',
          );
          await press(t, find.widgetWithText(FilledButton, 'Delete').last);
          await settle(t, 20);
          expect(bank(), 430000);
          expect(store.docs.containsKey('invoices/$_mixed'), isFalse);
          // Its shares are the payment that is left.
          final left = [
            for (final d in _documents())
              if (d.receiptGroup == _mixed) d.paidPkr,
          ]..sort();
          expect(left, [50000, 300000]);
        });
      });

      testWidgets('$where: corrected: the box says which amount it is, and the '
          'amount of the whole paper is asked about', (t) async {
        await onScreen(t, size, const AdminInvoicesSection(), () async {
          await openReceipt(t, _mixed);
          await press(t, key('receipt-detail-edit'));
          expect(
            wordsOf(t, key('receipt-edit-part-of')),
            '$_part and is not changed here.',
          );
          expect(
            t
                .widget<TextField>(key('receipt-edit-amount'))
                .decoration!
                .labelText,
            'Amount on account (PKR)',
          );
          await t.enterText(key('receipt-edit-amount'), '400000');
          await settle(t);
          await press(t, key('receipt-edit-save'));
          expect(
            wordsOf(t, find.byType(AlertDialog).last),
            'Save Rs 400,000 on this part? | The whole payment was '
            'Rs 400,000. Rs 350,000 of it is on $kInv and $_two already, so '
            'this part is Rs 50,000. Saved with Rs 400,000, Rs 350,000 more '
            'is booked as received. | Go back | Save Rs 400,000',
          );
          await press(t, find.text('Go back'));
          expect(bank(), 480000);
          expect(live(_mixed).single.amountPkr, 50000);

          // A correction of the part itself asks nothing.
          await t.enterText(key('receipt-edit-amount'), '60000');
          await settle(t);
          await press(t, key('receipt-edit-save'));
          await settle(t, 20);
          expect(key('receipt-edit-save'), findsNothing);
          expect(live(_mixed).single.amountPkr, 60000);
          expect(bank(), 490000);
        });
      });
    }

    testWidgets('the door is called after what it does, for an advance too', (
      t,
    ) async {
      await onScreen(t, laptop, const AdminInvoicesSection(), () async {
        expect(wordsOf(t, key('invoices-combined-receipt')), 'Receive payment');
        await press(t, key('invoices-combined-receipt'));
        expect(find.byType(CombinedReceiptDialog), findsOneWidget);
        await press(t, find.text('Cancel').last);
      });
    });

    testWidgets('its side panel names it On account too', (t) async {
      await onScreen(
        t,
        const Size(1920, 1100),
        const AdminInvoicesSection(),
        () async {
          await press(t, find.text(_alone).first);
          expect(detail(t, 'Related'), 'On account');
        },
      );
      expect(
        invoiceColumns().firstWhere((c) => c.id == 'related').text(inv(_alone)),
        'On account',
      );
    });

    testWidgets('while it is on an invoice, a correction is refused in words '
        'in its window', (t) async {
      await _raise(
        _ahmed,
        'MF-INV-261221-0003',
        100000,
      ).then((id) => apply(_alone, id, 80000));
      await onScreen(t, laptop, const AdminInvoicesSection(), () async {
        await openReceipt(t, _alone);
        await press(t, key('receipt-detail-edit'));
        await t.enterText(key('receipt-edit-amount'), '60000');
        await settle(t);
        await press(t, key('receipt-edit-save'));
        final said = t.widget<Text>(key('receipt-edit-error')).data!;
        expect(said, contains('MF-INV-261221-0003'));
        expect(said, contains('Excess Amount'));
        expect(live(_alone).single.amountPkr, 80000);
      });
    });

    testWidgets('sent by e-mail or WhatsApp it is the whole payment\'s paper: '
        'its amount is the one that was handed over', (t) async {
      await onScreen(t, laptop, const AdminInvoicesSection(), () async {
        await openReceipt(t, _mixed);
        await press(t, find.byTooltip('Send by email'));
        final message = t
            .widget<TextField>(key('send-email-message'))
            .controller!
            .text;
        expect(message, contains('PKR 400,000'));
      });
    });

    testWidgets('Collected counts it once: on the account, on an invoice, and '
        'taken off again', (t) async {
      await onScreen(t, laptop, const AdminInvoicesSection(), () async {
        // Rs 350,000 on the invoices, Rs 50,000 and Rs 80,000 on account.
        expect(stat(t, 'Collected'), 'PKR 480,000');
        late String id;
        await t.runAsync(() async {
          id = await _raise(_ahmed, 'MF-INV-261221-0003', 100000);
          await apply(_alone, id, 80000);
        });
        await settle(t);
        expect(inv(id).paidPkr, 80000);
        expect(stat(t, 'Outstanding'), 'PKR 20,000');
        expect(stat(t, 'Collected'), 'PKR 480,000');
        await t.runAsync(
          () => repo.takeOffExcessAllocation(
            txn: live(_alone).single,
            invoice: inv(id),
          ),
        );
        await settle(t);
        expect(stat(t, 'Outstanding'), 'PKR 100,000');
        expect(stat(t, 'Collected'), 'PKR 480,000');
      });
    });

    testWidgets('voided in Vouchers its money is gone from Collected and the '
        'list says VOID; brought back it counts again', (t) async {
      await onScreen(t, laptop, const AdminInvoicesSection(), () async {
        String pill() => wordsOf(
          t,
          find.ancestor(of: find.text(_alone), matching: find.byType(InkWell)),
        );
        expect(stat(t, 'Collected'), 'PKR 480,000');
        expect(pill(), contains('RECEIPT'));
        final id = live(_alone).single.id;
        await t.runAsync(() => repo.saveDoc('finTxns', id, {'voided': true}));
        await settle(t);
        expect(stat(t, 'Collected'), 'PKR 400,000');
        expect(pill(), allOf(contains('VOID'), isNot(contains('RECEIPT'))));
        // Its window says it too; what is sent of it says VOID RECEIPT.
        await press(t, find.text(_alone).first);
        final open = find.widgetWithText(FilledButton, 'Open');
        if (open.evaluate().isNotEmpty) await press(t, open.last);
        expect(
          wordsOf(t, find.byType(AlertDialog).last),
          startsWith('Official Receipt | VOID'),
        );
        expect(find.byTooltip('Send by email'), findsOneWidget);
        await press(t, find.text('Close').last);
        await t.runAsync(() => repo.saveDoc('finTxns', id, {'voided': false}));
        await settle(t);
        expect(stat(t, 'Collected'), 'PKR 480,000');
        expect(pill(), contains('RECEIPT'));
      });
    });

    testWidgets(
      'the company\'s manager is not shown Outstanding and Collected: '
      'they are Accounts\' figures; what an invoice owes stays on its row',
      (t) async {
        await onScreen(
          t,
          laptop,
          const AdminInvoicesSection(),
          me: _companyManager,
          () async {
            final words = wordsOf(t, find.byType(AdminInvoicesSection));
            expect(words, contains('INVOICES'));
            expect(words, isNot(contains('COLLECTED')));
            expect(words, isNot(contains('OUTSTANDING')));
            expect(words, isNot(contains('without money on account')));
            expect(find.text(_alone), findsWidgets);
          },
        );
      },
    );

    testWidgets('and a receipt on account that was voided says VOID to him', (
      t,
    ) async {
      await onScreen(
        t,
        laptop,
        const AdminInvoicesSection(),
        me: _companyManager,
        () async {
          String pill() => wordsOf(
            t,
            find.ancestor(
              of: find.text(_alone),
              matching: find.byType(InkWell),
            ),
          );
          expect(pill(), contains('RECEIPT'));
          final id = live(_alone).single.id;
          await t.runAsync(() => repo.saveDoc('finTxns', id, {'voided': true}));
          await settle(t);
          expect(inv(_alone).status, 'cancelled');
          expect(pill(), allOf(contains('VOID'), isNot(contains('RECEIPT'))));
          await t.runAsync(
            () => repo.saveDoc('finTxns', id, {'voided': false}),
          );
          await settle(t);
          expect(inv(_alone).status, 'paid');
          expect(pill(), contains('RECEIPT'));
        },
      );
    });

    test('a login that may void and not change papers voids the entry alone, '
        'as before', () async {
      final id = live(_alone).single.id;
      store.denied = (p) => p == 'invoices/$_alone';
      await repo.saveDoc('finTxns', id, {'voided': true});
      store.denied = null;
      expect(live(_alone), isEmpty);
      expect(inv(_alone).status, 'paid');
      // Read by who sees the ledger, it is void all the same.
      expect(
        withVoidedOnAccount(
          _documents(),
          txns(),
        ).firstWhere((d) => d.number == _alone).status,
        'cancelled',
      );
    });

    test('what of Paid has a receipt of its own already', () {
      final docs = [
        inv(_alone),
        InvoiceDoc.fromMap('x', {...inv(_mixed).toMap(), 'number': 'gone'}),
      ];
      FinTxn on(String ref, Map<String, num> invoices) => FinTxn(
        voucher: VoucherType.receipt,
        date: _day,
        debitAccountId: 'bank',
        creditAccountId: 'ar',
        amountPkr: 80000,
        refNo: ref,
        invoiceAllocations: [
          for (final e in invoices.entries)
            (invoiceNumber: e.key, amountPkr: e.value),
        ],
      );
      expect(
        appliedFromReceipts(docs, [
          on(_alone, {'A': 30000, 'B': 20000}),
          on('gone', {'A': 1000}),
          // A receipt voucher typed in Vouchers has no document: what it
          // paid on an invoice is counted there, and only there.
          on('MF-VCH-261220-000077', {'A': 5000}),
        ]),
        {'A': 31000, 'B': 20000},
      );
    });
  });

  // Money received on account with a receipt of its own is put on an invoice,
  // and taken off again, where every other advance is.
  for (final (where, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets('Excess Amount, $where: it is offered on an invoice of the '
        'account, goes there without a new entry, and comes off again', (
      t,
    ) async {
      final id = await _raise(_ahmed, 'MF-INV-261221-0003', 60000);
      final entry = live(_alone).single.id;
      final before = (txns().length, bank(), partyBalance(_ahmed, txns()));
      await onScreen(
        t,
        size,
        Builder(
          builder: (context) => FilledButton(
            onPressed: () => showExcessAllocation(context, inv(id)),
            child: const Text('Open it'),
          ),
        ),
        () async {
          await press(t, find.text('Open it'));
          final offered = wordsOf(t, key('excess-source-$entry'));
          expect(
            offered,
            contains(
              ' · received Rs 80,000 · Payment on account — Ahmed Khan via '
              'Bank Transfer',
            ),
          );
          // Another account's advance is not offered.
          expect(key('excess-source-${live(_mixed).single.id}'), findsNothing);
          await press(t, key('excess-allocate-$entry'));
          await settle(t, 20);
          expect((inv(id).paidPkr, inv(id).status), (60000, 'paid'));
          expect((txns().length, bank(), partyBalance(_ahmed, txns())), before);
          expect(excessTotalPkr(_ahmed, txns()), 20000);

          await press(t, key('excess-takeoff-$entry'));
          await press(t, find.text('Take off').last);
          await settle(t, 20);
          expect((inv(id).paidPkr, inv(id).status), (0, 'unpaid'));
          expect(excessTotalPkr(_ahmed, txns()), 80000);
          expect((txns().length, bank(), partyBalance(_ahmed, txns())), before);
          expect(t.takeException(), isNull);
          await press(t, find.text('Close').last);
        },
      );
    });
  }

  group('the paper', () {
    test('of a payment on invoices and on account: a line for each part, and '
        'the numbers of the invoices only', () {
      expect(_given.number, _mixed);
      expect(
        [for (final i in _given.items) '${i.title} ${i.unitPkr}'],
        [
          'Payment against $kInv 50000',
          'Payment against $_two 300000',
          'Payment on account (advance) 50000',
        ],
      );
      expect(_given.relatedNumber, '$kInv, $_two');
      expect(_given.paidPkr, 400000);
    });

    test('the receipt opened from the list prints the same paper', () async {
      final again = receiptPaper(inv(_mixed), _documents());
      expect(again.toMap(), {..._given.toMap(), 'createdAt': anything});
      // Money of an account alone is its own paper; the receipt of an invoice
      // of the payment has the paper of the payment too.
      expect(
        receiptPaper(inv(_alone), _documents()).toMap(),
        inv(_alone).toMap(),
      );
      final share = _documents().firstWhere((d) => d.relatedNumber == kInv);
      expect(receiptPaper(share, _documents()).toMap(), {
        ..._given.toMap(),
        'createdAt': anything,
      });
    });

    test('a part whose entry was voided is not on it', () {
      final share = _documents().firstWhere((d) => d.relatedNumber == kInv);
      final left = receiptPaper(
        inv(_mixed),
        _documents(),
        voided: {share.number},
      );
      expect(left.paidPkr, 350000);
      expect(left.relatedNumber, _two);
      // Nothing else of the payment stands: the part on account is alone.
      final alone = receiptPaper(
        inv(_mixed),
        _documents(),
        voided: {
          for (final d in _documents())
            if (d.kind == 'receipt' && !d.onAccount) d.number,
        },
      );
      expect(alone.number, _mixed);
      expect(alone.paidPkr, 50000);
      expect(alone.relatedNumber, isNull);
    });

    test('a payment that is on no invoice any more names none', () {
      // Its invoices went to another account and the money stayed.
      final paper = receiptPaper(inv(_mixed), [
        for (final d in _documents())
          d.receiptGroup == _mixed && !d.onAccount
              ? InvoiceDoc.fromMap(d.id, {
                  ...d.toMap(),
                  'relatedNumber': null,
                  'offInvoice': d.relatedNumber,
                })
              : d,
      ]);
      expect(
        [for (final i in paper.items) '${i.title} ${i.unitPkr}'],
        unorderedEquals([
          'Payment on account 50000',
          'Payment on account 300000',
          'Payment on account (advance) 50000',
        ]),
      );
      expect(paper.relatedNumber, isNull);
    });

    test('as it is printed', () async {
      final whole = _words(await buildInvoicePdfBytes(_given));
      final advance = _words(await buildInvoicePdfBytes(inv(_alone)));
      if (whole == null || advance == null) {
        return markTestSkipped('pdftotext is not installed');
      }
      expect(whole, contains(_mixed));
      expect(whole, contains('Payment against $kInv'));
      expect(whole, contains('Payment on account (advance)'));
      expect(whole, contains('Against invoice: $kInv, $_two'));
      expect(whole, contains('400,000'));
      expect(advance, contains(_alone));
      expect(advance, contains('Payment on account (advance)'));
      expect(advance, contains('80,000'));
      expect(advance, isNot(contains('Against invoice')));
      // No department sold anything here.
      expect(advance, isNot(contains('Department')));
    });
  });

  group('the statement', () {
    setUp(standInForTheBrowser);
    tearDown(giveTheBrowserBack);

    for (final (kind, party, number, received, closing) in [
      ('B2B', gill, _mixed, '400,000', '50,000'),
      ('B2C', _ahmed, _alone, '80,000', '80,000'),
    ]) {
      testWidgets('$kind: counted once, and the advance is in the account\'s '
          'favour, on the screen and on paper', (t) async {
        await pumpStatement(t, party, txns(), invoices: _documents());
        expect(footer(t, 'RECEIVED'), 'Rs $received');
        expect(footer(t, 'CLOSING'), 'Rs ($closing)');
        expect(find.text(' · PAID AHEAD'), findsOneWidget);
        final words = await paper(t);
        if (words == null) {
          return markTestSkipped('pdftotext is not installed');
        }
        // The whole payment in one sentence, what of it is on account in its
        // own box (owner, 23 Dec 2026: one payment is one line).
        expect(
          words,
          contains('Rs $received was received by Bank Transfer, reference '),
        );
        expect(words, contains('On account · $closing'));
        expect(words, contains(number));
        expect(words, contains('Rs $closing in favour of ${party.name}'));
        expect(
          words,
          contains('Closing balance in favour of ${party.name}: Rs $closing'),
        );
        expect(words, isNot(contains('payable by')));
      });
    }

    testWidgets('an account that owes reads as it always did', (t) async {
      await pumpStatement(t, gill, [
        for (final x in txns())
          if (x.voucher == VoucherType.sale) x,
      ], invoices: _documents());
      expect(footer(t, 'CLOSING'), 'Rs 350,000');
      expect(find.textContaining('PAID AHEAD'), findsNothing);
      final words = await paper(t);
      if (words == null) return markTestSkipped('pdftotext is not installed');
      expect(words, contains('Rs 350,000 payable by Gill Travel'));
      expect(words, contains('Closing balance payable by Gill Travel: '));
      expect(words, isNot(contains('in favour')));
    });

    testWidgets('the line of a part opens and says that it is one, its number '
        'whole on a phone too', (t) async {
      for (final width in [390.0, 1500.0]) {
        await pumpStatement(
          t,
          gill,
          txns(),
          invoices: _documents(),
          width: width,
        );
        // The line is the whole payment (owner, 23 Dec 2026); its part on
        // account opens from inside it.
        for (final to in [
          find.textContaining('Payment received').first,
          key('payment-part-entry-2'),
        ]) {
          await t.ensureVisible(to);
          await t.pumpAndSettle();
          await t.tap(to);
          await t.pumpAndSettle();
        }
        expect(wordsOf(t, key('statement-entry-part-of')), '$_part.');
        final said = width < 600
            ? find.descendant(
                of: key('statement-entry-number'),
                matching: find.byType(RichText),
              )
            : find.descendant(
                of: find.text('Receipt · $_mixed'),
                matching: find.byType(RichText),
              );
        final title = t.renderObject<RenderParagraph>(said);
        final words = title.text.toPlainText();
        expect(words, endsWith(_mixed));
        expect(
          title
              .getBoxesForSelection(
                TextSelection(
                  baseOffset: words.length - _mixed.length,
                  extentOffset: words.length,
                ),
              )
              .map((b) => b.top)
              .toSet(),
          hasLength(1),
          reason: 'the number stands on one line at $width',
        );
        expect(t.takeException(), isNull);
      }
    });

    testWidgets('its line opens and says On account', (t) async {
      await pumpStatement(t, _ahmed, txns(), invoices: _documents());
      await t.tap(find.textContaining('Payment on account').first);
      await t.pumpAndSettle();
      expect(key('statement-entry-dialog'), findsOneWidget);
      expect(detail(t, 'Reference'), _alone);
      expect(detail(t, 'Against invoice'), 'On account');
    });
  });

  testWidgets('Vouchers: the payment is one line of all its money, its part on '
      'account says that it is a part, and Void takes the whole payment, never '
      'that part alone', (t) async {
    await onScreen(t, laptop, const VouchersScreen(), () async {
      await t.enterText(
        find.widgetWithText(TextField, 'Search ref / party / amount…'),
        _mixed,
      );
      await settle(t);
      final list = wordsOf(t, key('voucher-table'));
      expect(list, contains('$_mixed | CUSTOMER RECEIPT | Gill Travel'));
      expect(list, contains('400,000'));
      expect(list, contains('$kInv · 50,000 | $_two · 300,000'));
      expect(list, contains('On account · 50,000'));
      expect(list, contains('1 voucher |'));
      await press(t, find.byTooltip('View voucher details'));
      expect(
        wordsOf(t, key('payment-entry-dialog')),
        startsWith('Payment | $_mixed | Gill Travel'),
      );
      await press(t, key('payment-part-entry-2'));
      expect(wordsOf(t, key('statement-entry-part-of')), '$_part.');
      await press(t, key('statement-entry-void'));
      expect(key('confirm-note'), findsNothing);
      final asked = wordsOf(t, find.byType(AlertDialog).last);
      expect(
        asked,
        startsWith(
          'Void payment $_mixed? | This payment of Rs 400,000 is on 2 '
          'invoices and on account. All 3 parts are voided together:',
        ),
      );
      expect(asked, contains('$kInv: paid Rs 50,000 › Rs 0'));
      expect(asked, contains('$_two: paid Rs 300,000 › Rs 0'));
      expect(
        asked,
        contains('On account: Rs 50,000 comes off the account of Gill Travel'),
      );
      await press(t, find.widgetWithText(FilledButton, 'Void all 3 parts'));
      await settle(t, 20);
      expect(live(_mixed), isEmpty);
      expect(bank(), 80000);
      expect((inv(_first).paidPkr, inv(_second).paidPkr), (0, 0));
      // The payment's window is still there, and says so.
      expect(key('payment-entry-void-box'), findsOneWidget);
      expect(wordsOf(t, key('voucher-table')), contains('VOID'));
    });
  });

  testWidgets('voided and brought back in Vouchers: off the account and on it '
      'again, once', (t) async {
    await onScreen(
      t,
      laptop,
      Consumer(
        builder: (context, ref, _) {
          final all = ref.watch(finTxnsProvider).value ?? const <FinTxn>[];
          ref.watch(partiesProvider);
          ref.watch(staffSelfProvider);
          final entry = all.where((x) => x.refNo == _alone).firstOrNull;
          return Center(
            child: FilledButton(
              onPressed: entry == null
                  ? null
                  : () => voidVoucherEntry(context, ref, entry),
              child: const Text('Void'),
            ),
          );
        },
      ),
      () async {
        await press(t, find.widgetWithText(FilledButton, 'Void'));
        expect(
          wordsOf(t, find.byType(AlertDialog)),
          startsWith(
            'Void $_alone? | Use this for a returned cheque, or money that '
            'never arrived. Rs 80,000 comes off the account of Ahmed Khan.',
          ),
        );
        await press(t, find.widgetWithText(FilledButton, 'Void receipt'));
        await settle(t, 20);
        expect(live(_alone), isEmpty);
        expect(inv(_alone).status, 'cancelled');
        expect(bank(), 400000);
      },
    );
  });
}
