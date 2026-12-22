// Cancelling and deleting take exactly what belongs to the document: every
// entry of the invoice or the receipt, whoever posted it, and nothing else
// (audit LINK-05 and LINK-07, 21 December 2026).
//
// The real AdminRepo on the in-memory Firestore. The server's own entries
// are put in as functions/invoice-ledger.js and functions/fx-ledger.js write
// them: without the console's "AUTO ·", which is what the console used to
// look for.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

const _rcp = 'MF-RCP-261219-0001';

/// An invoice of Rs 312,000 (Rs 12,000 of it tax) for Gill Travel that Sales
/// raised: the server posted its sale and its tax.
String _raisedBySales({num taxPkr = 12000, num paidPkr = 0}) {
  seed();
  store.docs['invoices/inv1'] = InvoiceDoc(
    number: kInv,
    partyType: 'b2b',
    agentId: 'AG1',
    customerName: 'Gill Travel',
    agencyName: 'Gill Travel',
    phone: '0300-7777777',
    dept: 'umrah',
    items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 300000)],
    taxPkr: taxPkr,
    paidPkr: paidPkr,
    status: paidPkr > 0 ? 'partial' : 'unpaid',
    paymentMethod: 'Bank Transfer',
    createdAt: DateTime.utc(2026, 12, 19, 5),
  ).toMap();
  store.docs['finTxns/sale_inv1'] = _byServer('sale', kInv, 300000,
      'sales_umrah', 'Invoice $kInv — Gill Travel');
  if (taxPkr > 0) {
    store.docs['finTxns/tax_inv1'] = _byServer('journal', '$kInv-TAX', taxPkr,
        'taxes_payable', 'Tax on $kInv — Gill Travel');
  }
  return 'inv1';
}

Map<String, dynamic> _byServer(String voucher, String refNo, num amountPkr,
        String credit, String description) =>
    {
      'voucher': voucher,
      'refNo': refNo,
      'date': '2026-12-19T05:00:00.000Z',
      'partyId': 'AG1',
      'dept': 'umrah',
      'invoiceId': 'inv1',
      'debitAccountId': 'ar_agents',
      'creditAccountId': credit,
      'amountPkr': amountPkr,
      'description': description,
      'createdBy': 'umrah@example.test',
      'createdAt': '2026-12-19T05:00:00.000Z',
      'voided': false,
      'approved': true,
      'reconciled': false,
    };

Future<void> _receive(String id, num amountPkr, {String ref = ''}) =>
    repo.recordInvoicePayment(inv(id),
        amountPkr: amountPkr,
        method: 'Bank Transfer',
        paidAt: DateTime(2026, 12, 20),
        reference: ref);

/// SAR [units] received on a riyal invoice billed at 75, on a day of 76.
void _receivedInRiyals(int n, num units) {
  final rcp = '$_rcp-F$n';
  store.docs['finTxns/rcp_inv1_$n'] = {
    ..._byServer('receipt', rcp, units * 75, 'ar_agents',
        'Payment $kInv — Gill Travel via Bank Transfer: SAR $units received '
        'at 76, cleared at the invoice rate 75'),
    'debitAccountId': 'bank',
    'currency': 'SAR',
    'fxRate': 75,
    'amountFx': units,
    'rateSource': 'invoice',
  };
  store.docs['finTxns/fxd_inv1_$n'] = {
    ..._byServer('journal', 'FXD-$rcp', units, 'fx_gain',
        'Exchange gain on $kInv: SAR $units billed at 75, received at 76'),
    'debitAccountId': 'bank',
    'partyId': null,
  };
  store.docs['invoices/$rcp'] = {
    ...InvoiceDoc(
      number: rcp,
      kind: 'receipt',
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: 'Gill Travel',
      phone: '0300-7777777',
      dept: 'umrah',
      items: [
        InvoiceItem(
            title: 'Payment against $kInv: SAR $units', unitPkr: units * 75),
      ],
      paidPkr: units * 75,
      status: 'paid',
      paymentMethod: 'Bank Transfer',
      relatedNumber: kInv,
    ).toMap(),
    'currency': 'SAR',
  };
  final paid = (store.docs['invoices/inv1']!['paidPkr'] as num) + units * 75;
  store.docs['invoices/inv1']!.addAll({'paidPkr': paid, 'status': 'partial'});
}

FinTxn _costBill() => FinTxn(
      voucher: VoucherType.bill,
      date: DateTime.utc(2026, 12, 19, 5),
      debitAccountId: 'cos_umrah',
      creditAccountId: 'ap',
      amountPkr: 200000,
      partyId: 'V1',
      dept: 'umrah',
      invoiceId: 'inv1',
      refNo: '$kInv-COST-1',
      description: 'Cost of invoice $kInv — Umrah — ZZ Hotel Supplies',
      createdBy: 'accounts@example.test',
    );

/// The database's own word on a changed entry (firestore.rules, fxAgrees).
void _databaseTakesIt(String id) =>
    expect(txn(id).agreesWithItsRate, isTrue, reason: id);

void main() {
  setUpAll(installLedger);
  setUp(() => store.clear());

  group('Cancelling an invoice the server posted', () {
    test('its sale and its tax go: the customer owes nothing', () async {
      final id = _raisedBySales();
      expect(statement(), 312000);
      await repo.cancelInvoiceDoc(inv(id));
      expect(inv(id).status, 'cancelled');
      expect((statement(), bank()), (0, 0),
          reason: 'the sale used to stay, and Gill owed Rs 312,000');
      expect(live(kInv), isEmpty);
      expect(live('$kInv-TAX'), isEmpty);
      expect(txn('sale_inv1').voided, isTrue, reason: 'voided, not deleted');
    });

    test('paid back: nothing is owed on either side', () async {
      final id = _raisedBySales();
      await _receive(id, 100000);
      expect((statement(), bank()), (212000, 100000));
      await repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 100000);
      expect((statement(), bank()), (0, 0));
      expect(live('$kInv-REFUND').single.amountPkr, 100000);
      expect(live('$_rcp-P100000'), hasLength(1), reason: 'it was received');
    });

    test('one from the Posting Center, whose id is its number', () async {
      _raisedBySales(taxPkr: 0);
      store.docs['invoices/$kInv'] = store.docs.remove('invoices/inv1')!;
      final sale = store.docs.remove('finTxns/sale_inv1')!;
      store.docs['finTxns/sale_$kInv'] = {...sale, 'invoiceId': kInv};
      await repo.cancelInvoiceDoc(inv(kInv));
      expect(statement(), 0);
      expect(live(kInv), isEmpty);
    });

    test('the vendor\'s bill and what somebody typed against the number stay',
        () async {
      final id = _raisedBySales();
      put('bill', _costBill());
      put('typed', FinTxn(
        voucher: VoucherType.journal,
        date: DateTime.utc(2026, 12, 20),
        debitAccountId: 'sales_umrah',
        creditAccountId: 'ar_agents',
        amountPkr: 5000,
        partyId: 'AG1',
        refNo: kInv,
        description: 'Agreed with the agent on the phone',
        createdBy: 'accounts@example.test',
      ));
      await repo.cancelInvoiceDoc(inv(id));
      expect(txn('bill').voided, isFalse, reason: 'the vendor is still owed');
      expect(txn('typed').voided, isFalse);
      expect(statement(), -5000);
    });

    test('another invoice under the same number keeps its entries', () async {
      final id = _raisedBySales();
      put('twin', FinTxn.fromMap('', {
        ..._byServer('sale', kInv, 90000, 'sales_umrah',
            'AUTO · Invoice $kInv — Gill Travel'),
        'invoiceId': 'inv2',
      }));
      await repo.cancelInvoiceDoc(inv(id));
      expect(txn('twin').voided, isFalse);
    });

    test('in riyals with tax, or filed under another department since: the '
        'void carries what the database asks for', () async {
      final id = _raisedBySales();
      // SAR 4,160 at 75 is the whole invoice; the sale is without the tax.
      store.docs['finTxns/sale_inv1']!.addAll({
        'currency': 'SAR', 'fxRate': 75, 'amountFx': 4160,
      });
      expect(txn('sale_inv1').agreesWithItsRate, isFalse);
      store.docs['invoices/$id']!['dept'] = 'visas';
      await repo.cancelInvoiceDoc(inv(id));
      expect(statement(), 0);
      _databaseTakesIt('sale_inv1');
      expect(txn('sale_inv1').amountPkr, 300000, reason: 'the rupees stay');
      expect(txn('sale_inv1').amountFx, 4000);
      expect((txn('sale_inv1').dept, txn('tax_inv1').dept),
          ('visas', 'visas'));
    });

    test('of a closed month: refused in words, and nothing has changed',
        () async {
      final id = _raisedBySales();
      await _receive(id, 100000);
      store.docs['settings/books'] = {
        'closedUntilIso': '2026-12-31T19:00:00.000Z',
      };
      final before = Map.of(store.docs);
      const why = '$kInv was not cancelled: December 2026 is closed, and its '
          'entries there cannot change. Ask the CEO to reopen the month.';
      await expectLater(repo.cancelInvoiceDoc(inv(id)), refusal(why));
      await expectLater(
          repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 100000),
          refusal(why));
      // A refund sent for approval hears it before the approval is used up.
      await expectLater(repo.checkApproved('refund', inv(id)), refusal(why));
      expect(store.docs, before);
      store.docs.remove('settings/books');
      await repo.checkApproved('refund', inv(id));
    });
  });

  group('Deleting an invoice', () {
    test('the server\'s sale and tax go with it; the vendor\'s bill stays',
        () async {
      final id = _raisedBySales();
      put('bill', _costBill());
      expect(await repo.deleteInvoiceDoc(inv(id)), 2);
      expect(store.docs, isNot(contains('invoices/$id')));
      expect(statement(), 0,
          reason: 'the sale used to stay with no invoice to it');
      expect(txn('bill').voided, isFalse);
    });

    test('one cancelled earlier, whose sale was left standing: the sale goes, '
        'the money that moved stays', () async {
      final id = _raisedBySales();
      await _receive(id, 100000);
      await repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 100000);
      // As the earlier cancellation left it.
      voucher('sale_inv1')['voided'] = false;
      voucher('tax_inv1')['voided'] = false;
      expect(statement(), 312000);
      expect(await repo.deleteInvoiceDoc(inv(id)), 2);
      expect((statement(), bank()), (0, 0));
      expect(live('$kInv-REFUND'), hasLength(1));
    });
  });

  group('Deleting a receipt', () {
    test('its amount comes off the invoice, and no later save posts it as an '
        'advance', () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 40000);
      await _receive(id, 60000);
      expect((bank(), inv(id).paidPkr, statement()), (100000, 100000, 200000));
      final server = FakeServer();
      await server.run(() async {
        expect(await repo.deleteInvoiceDoc(inv('$_rcp-P100000')), 1);
      });
      void check() {
        expect(bank(), 40000);
        expect(inv(id).paidPkr, 40000, reason: 'it stayed at 100,000');
        expect(inv(id).status, 'partial');
        expect(statement(), 260000);
        expect(inv(id).balancePkr, 260000);
      }

      check();
      await resave(id);
      check();
      expect(txns().where((t) => t.refNo == kAdv), isEmpty,
          reason: 'the Rs 60,000 used to go into the bank as an advance');
      final line =
          server.history.singleWhere((h) => h['action'] == 'receipt deleted');
      expect((line['recordId'], line['kind']), (id, 'invoice'));
      expect(line['changes'], [
        {'field': 'Paid', 'from': 'Rs 100,000', 'to': 'Rs 40,000'},
      ]);
      expect([
        for (final a in store.col('activity')) a.value['summary'],
      ], contains('Receipt $_rcp-P100000 deleted with 1 auto ledger entry. '
          'Paid on $kInv: Rs 100,000 before, Rs 40,000 now'));
    });

    test('the only one: the invoice is unpaid again', () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 300000);
      expect(inv(id).status, 'paid');
      await repo.deleteInvoiceDoc(
          inv(store.col('invoices').last.key.split('/').last));
      expect((inv(id).paidPkr, inv(id).status), (0, 'unpaid'));
      expect((inv(id).paidAt, inv(id).paymentMethod), (null, null));
      expect((bank(), statement()), (0, 300000));
    });

    test('in riyals: its entry and the exchange difference beside it',
        () async {
      final id = _raisedBySales(taxPkr: 0);
      _receivedInRiyals(1, 1000);
      _receivedInRiyals(2, 400);
      expect((bank(), statement()), (106400, 195000));
      expect(inv(id).paidPkr, 105000);
      expect(await repo.deleteInvoiceDoc(inv('$_rcp-F2')), 2);
      expect((bank(), statement()), (76000, 225000),
          reason: 'only the paper used to go');
      expect(inv(id).paidPkr, 75000);
      expect(live('FXD-$_rcp-F1'), hasLength(1));
      expect(live('FXD-$_rcp-F2'), isEmpty);
    });

    test('an advance typed by Sales and not in the ledger yet stays paid',
        () async {
      final id = _raisedBySales(taxPkr: 0, paidPkr: 50000);
      await _receive(id, 30000);
      expect(inv(id).paidPkr, 80000);
      await repo.deleteInvoiceDoc(inv('$_rcp-P80000'));
      expect(inv(id).paidPkr, 50000);
    });

    test('money applied with Excess Amount stays paid', () async {
      final id = await stepsOneToFour();
      await repo.deleteInvoiceDoc(inv('$_rcp-P100000'));
      expect((inv(id).paidPkr, bank()), (150000, 150000));
      expect((await resave(id)).reason, isEmpty);
      expect((inv(id).paidPkr, bank(), statement()), (150000, 150000, 150000));
    });

    test('one voided earlier: what Paid was typed down to stays', () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 40000);
      await _receive(id, 60000);
      final bounced = live('$_rcp-P100000').single.id;
      voucher(bounced)['voided'] = true;
      store.docs['invoices/$id']!['paidPkr'] = 40000;
      await repo.deleteInvoiceDoc(inv('$_rcp-P100000'));
      expect(inv(id).paidPkr, 40000);
      expect(store.docs, isNot(contains('finTxns/$bounced')));
    });

    test('one voided earlier and still counted: its amount comes off',
        () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 40000);
      await _receive(id, 60000);
      voucher(live('$_rcp-P100000').single.id)['voided'] = true;
      await repo.deleteInvoiceDoc(inv('$_rcp-P100000'));
      expect((inv(id).paidPkr, bank()), (40000, 40000));
    });

    test('without an entry in the ledger: only the paper goes, and its amount',
        () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 40000);
      store.docs.remove('finTxns/${live('$_rcp-P40000').single.id}');
      expect(await repo.deleteInvoiceDoc(inv('$_rcp-P40000')), 0);
      expect((inv(id).paidPkr, inv(id).status), (0, 'unpaid'));
    });

    test('of a cancelled invoice: what had been paid on it is its history',
        () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 40000);
      await repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 40000);
      await repo.deleteInvoiceDoc(inv('$_rcp-P40000'));
      expect((inv(id).status, inv(id).paidPkr), ('cancelled', 40000));
    });

    test('of an invoice that is deleted already', () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 40000);
      await repo.deleteInvoiceDoc(inv(id));
      expect(await repo.deleteInvoiceDoc(inv('$_rcp-P40000')), 1);
      expect((bank(), statement()), (0, 0));
    });

    test('left on the account of another agent: no invoice is touched, and it '
        'waits while its money is on another invoice', () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 40000);
      // The invoice went to another account and the money stayed.
      final entry = live('$_rcp-P40000').single.id;
      voucher(entry).addAll({'invoiceId': '', 'offInvoice': kInv});
      store.docs['invoices/$_rcp-P40000']!.addAll({
        'relatedNumber': null, 'offInvoice': kInv,
      });
      store.docs['invoices/$id']!.addAll({
        'agentId': 'AG2', 'paidPkr': 10000, 'status': 'partial',
      });
      store.docs['invoices/inv2'] = {
        ...inv(id).toMap(),
        'number': 'MF-INV-261220-0002',
        'agentId': 'AG1',
        'paidPkr': 0,
      };
      await repo.allocateExcessAmount(
          txn: txn(entry), invoice: inv('inv2'), amountPkr: 40000);
      final before = Map.of(store.docs);
      await expectLater(
          repo.deleteInvoiceDoc(inv('$_rcp-P40000')),
          refusal('$_rcp-P40000 cannot be deleted yet: Rs 40,000 of it is '
              'applied to invoice MF-INV-261220-0002 with Excess Amount. Take '
              'it off that invoice first, then delete it.'));
      expect(store.docs, before);
      await repo.takeOffExcessAllocation(
          txn: txn(entry), invoice: inv('inv2'));
      expect(await repo.deleteInvoiceDoc(inv('$_rcp-P40000')), 1);
      expect((inv(id).paidPkr, inv('inv2').paidPkr, bank()), (10000, 0, 0));
    });

    test('corrected on another desk in that very moment: nothing is deleted',
        () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 40000);
      final paper = inv('$_rcp-P40000');
      // While the parties are read, before the step that deletes.
      store.onRead = (path) {
        if (path != 'parties') return;
        store.onRead = null;
        voucher(live('$_rcp-P40000').single.id)['amountPkr'] = 45000;
        store.docs['invoices/$id']!['paidPkr'] = 45000;
      };
      await expectLater(
          repo.deleteInvoiceDoc(paper),
          refusal('$_rcp-P40000 changed just now. Nothing was deleted. Try '
              'again.'));
      expect((inv(id).paidPkr, bank()), (45000, 45000));
      expect(await repo.deleteInvoiceDoc(paper), 1);
      expect((inv(id).paidPkr, bank()), (0, 0));
      await expectLater(repo.deleteInvoiceDoc(paper),
          refusal('$_rcp-P40000 is deleted already.'));
    });

    test('pressed on two desks: it comes off once', () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 40000);
      await _receive(id, 60000);
      final paper = inv('$_rcp-P100000');
      final both = await Future.wait([
        for (var i = 0; i < 2; i++)
          repo.deleteInvoiceDoc(paper).then<Object>((n) => n,
              onError: (Object e) => (e as StateError).message),
      ]);
      expect(both, containsAll([1]));
      expect(both.whereType<String>().single,
          contains('$_rcp-P100000'));
      expect((inv(id).paidPkr, bank()), (40000, 40000));
    });

    test('the rest of the invoice\'s money cannot be read: nothing is deleted',
        () async {
      final id = _raisedBySales(taxPkr: 0);
      await _receive(id, 40000);
      final before = Map.of(store.docs);
      for (final path in ['parties', 'finTxns']) {
        var asked = 0;
        // The receipt's own entry is found; the question after it is not
        // answered.
        store.readFails = (p) => p == path && (path == 'parties' || ++asked > 1);
        await expectLater(
            repo.deleteInvoiceDoc(inv('$_rcp-P40000')),
            refusal('Not deleted: what else was received on $kInv could not '
                'be read just now. Try again in a minute.'));
      }
      store.readFails = null;
      expect(store.docs, before);
      expect(inv(id).paidPkr, 40000);
    });
  });

  test('the question before a receipt is deleted names its invoice', () {
    String said({String? on, String offInvoice = ''}) =>
        receiptDeleteWords(InvoiceDoc(
            number: '$_rcp-P40000',
            kind: 'receipt',
            customerName: 'Gill Travel',
            phone: '',
            dept: 'umrah',
            items: const [],
            relatedNumber: on,
            offInvoice: offInvoice));
    expect(
        said(on: kInv),
        'This is permanent. The receipt and its entry in the ledger are '
        'removed together, and its amount comes off what $kInv shows as '
        'paid.');
    expect(said(), endsWith('comes off what its invoice shows as paid.'));
    expect(said(offInvoice: kInv),
        endsWith('removed together, and the money is off the account.'));
  });
}
