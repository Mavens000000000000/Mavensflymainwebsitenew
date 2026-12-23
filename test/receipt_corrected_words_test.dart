// A corrected receipt keeps what it said (22 December 2026).
//
// Its words in the ledger and on the paper used to be written afresh from the
// method and the reference: the combined receipt, who paid and the remarks
// were gone, and with them the riyals a payment came in. A payment in riyals
// could not be corrected in its amount at all: the database refuses rupees
// that do not agree with the riyals beside them.
//
// The real AdminRepo on the in-memory Firestore.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

const _group = 'MF-CRV-261220-0001';
const _kInv2 = 'MF-INV-261219-0002';

Future<String> _invoice({String number = kInv, num total = 300000}) async =>
    (await repo.saveInvoice(InvoiceDoc(
      number: number,
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: 'Gill Travel',
      agencyName: 'Gill Travel',
      phone: '0300-7777777',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: total)],
      createdAt: DateTime.utc(2026, 12, 19, 5),
    )))
        .id;

final _day = DateTime(2026, 12, 20);

/// The one entry of receipt [number].
FinTxn _entry(String number) => live(number).single;

InvoiceDoc _paper(String number) => inv(number);

void main() {
  setUpAll(installLedger);
  setUp(() => store.clear());

  group('The words of a corrected payment', () {
    const said = 'AUTO · Payment $kInv — Gill Travel via Bank Transfer';

    String to(String words, {String method = 'Cash', String ref = 'B-2'}) =>
        correctedPaymentWords(words, method: method, reference: ref);

    test('the method and the reference change, the rest stays', () {
      expect(to(said), 'Payment $kInv — Gill Travel via Cash · Ref: B-2');
      expect(to('$said · Ref: TT-9'),
          'Payment $kInv — Gill Travel via Cash · Ref: B-2');
      expect(to('$said · Receipt $_group · Ref: TT-9 · Paid by Nadia Gill'),
          'Payment $kInv — Gill Travel via Cash · Receipt $_group · Ref: B-2 '
          '· Paid by Nadia Gill');
      expect(to('$said · Receipt $_group · Paid by Nadia Gill', ref: ''),
          'Payment $kInv — Gill Travel via Cash · Receipt $_group · Paid by '
          'Nadia Gill');
    });

    test('money left on an account goes on saying where it was', () {
      expect(to('$said · Ref: TT-9 · was on $kInv'),
          'Payment $kInv — Gill Travel via Cash · Ref: B-2 · was on $kInv');
      expect(to('$said · was on $kInv'),
          'Payment $kInv — Gill Travel via Cash · Ref: B-2 · was on $kInv');
    });

    test('a name may hold "via" or a dot', () {
      expect(to('AUTO · Payment $kInv — Umrah via Lahore via Bank Transfer'),
          'Payment $kInv — Umrah via Lahore via Cash · Ref: B-2');
      expect(to('AUTO · Payment $kInv — Ali · Sons via Bank Transfer · Ref: 1'),
          'Payment $kInv — Ali · Sons via Cash · Ref: B-2');
    });

    test('what the server wrote about the riyals stays', () {
      expect(
          to('Payment $kInv — Gill Travel via Bank Transfer: SAR 400 received '
              'at 76, cleared at the invoice rate 75'),
          'Payment $kInv — Gill Travel via Cash: SAR 400 received at 76, '
          'cleared at the invoice rate 75 · Ref: B-2');
    });

    test('words somebody typed are kept too', () {
      expect(to('Advance for March', ref: ''), 'Advance for March via Cash');
    });

    test('the riyals follow the amount', () {
      expect(
          correctedPaymentWords('$said · SAR 200 at 75.5 · Ref: TT-9',
              method: 'Cash', reference: 'TT-9', amountFx: 185.43),
          'Payment $kInv — Gill Travel via Cash · SAR 185.43 at 75.5 '
          '· Ref: TT-9');
      expect(withAmountFx('Payment against $kInv: SAR 1,200 at 75.5', 1100),
          'Payment against $kInv: SAR 1100 at 75.5');
      expect(withAmountFx('Payment against $kInv', 1100),
          'Payment against $kInv');
    });
  });

  group('The notes on the paper', () {
    const all = 'Combined receipt $_group · Ref: TT-9 · Paid by: Nadia Gill '
        '· Umrah group of 4';

    test('the reference is read wherever it stands', () {
      expect(referenceInNotes(all), 'TT-9');
      expect(referenceInNotes('Ref: TT-9'), 'TT-9');
      expect(referenceInNotes('Combined receipt $_group'), '');
      expect(referenceInNotes(''), '');
    });

    test('and changed, added or taken away in its place', () {
      expect(
          notesWithReference(all, 'B-2'),
          'Combined receipt $_group · Ref: B-2 · Paid by: Nadia Gill '
          '· Umrah group of 4');
      expect(notesWithReference(all, ''),
          'Combined receipt $_group · Paid by: Nadia Gill · Umrah group of 4');
      expect(notesWithReference('Combined receipt $_group · Paid by: N', 'B-2'),
          'Combined receipt $_group · Ref: B-2 · Paid by: N');
      expect(notesWithReference('Paid by: N', 'B-2'), 'Ref: B-2 · Paid by: N');
      expect(notesWithReference('', 'B-2'), 'Ref: B-2');
      expect(notesWithReference('Ref: TT-9', ''), '');
      expect(notesWithReference(all, 'TT-9'), all);
    });
  });

  test('the riyals of a rupee amount always agree with it to a rupee', () {
    expect(amountInCurrency(15100, 75.5), 200);
    expect(amountInCurrency(14000, 75.5), 185.43);
    // Half a cent of a dollar at 281 is more than a rupee.
    for (final rate in [75.5, 74.92, 281.35, 1023.4]) {
      for (var pkr = 1000; pkr < 1400; pkr += 7) {
        final fx = amountInCurrency(pkr, rate);
        expect((fx * rate - pkr).abs(), lessThan(1),
            reason: '$pkr at $rate is $fx');
      }
    }
  });

  group('Correcting a receipt', () {
    test('one share of a combined receipt keeps its group, the payer and the '
        'remarks', () async {
      seed();
      final one = await _invoice();
      final two = await _invoice(number: _kInv2, total: 50000);
      await repo.recordCombinedPayment([
        (invoice: inv(one), amountPkr: 100000),
        (invoice: inv(two), amountPkr: 20000),
      ],
          group: _group,
          method: 'Bank Transfer',
          paidAt: _day,
          reference: 'TT-9',
          payerName: 'Nadia Gill',
          remarks: 'Umrah group of 4');
      const number = '$kRcp-P100000';
      await repo.editReceipt(_paper(number),
          amountPkr: 90000, method: 'Cash', paidAt: _day, reference: 'B-2');
      expect(_entry(number).description,
          'AUTO · Payment $kInv — Gill Travel via Cash · Receipt $_group '
          '· Ref: B-2 · Paid by Nadia Gill');
      final paper = _paper(number);
      expect(paper.notes,
          'Combined receipt $_group · Ref: B-2 · Paid by: Nadia Gill '
          '· Umrah group of 4');
      expect(paper.receiptGroup, _group);
      expect((paper.paidPkr, paper.paymentMethod), (90000, 'Cash'));
      expect((inv(one).paidPkr, inv(two).paidPkr), (90000, 20000));
      expect(statement(), 350000 - 110000);
      // The other share is another paper and was not touched.
      expect(_entry('MF-RCP-261219-0002-P20000').description,
          endsWith('Receipt $_group · Ref: TT-9 · Paid by Nadia Gill'));
    });

    Future<(String, String)> inRiyals() async {
      seed();
      final id = await _invoice();
      // SAR 200 at 75.5 = Rs 15,100, on an invoice in rupees.
      await repo.recordInvoicePayment(inv(id),
          amountPkr: 15100,
          method: 'Cash',
          paidAt: _day,
          reference: 'TT-9',
          currency: 'SAR',
          fxRate: 75.5,
          amountFx: 200);
      return (id, '$kRcp-P15100');
    }

    test('a payment in riyals: the riyals follow the rupees at its rate',
        () async {
      final (id, number) = await inRiyals();
      await repo.editReceipt(_paper(number),
          amountPkr: 14000, method: 'Cash', paidAt: _day, reference: 'TT-9');
      final e = _entry(number);
      expect((e.amountPkr, e.currency, e.fxRate, e.amountFx),
          (14000, 'SAR', 75.5, 185.43));
      expect(e.agreesWithItsRate, isTrue,
          reason: 'the database refuses it otherwise');
      expect(e.description,
          'AUTO · Payment $kInv — Gill Travel via Cash · SAR 185.43 at 75.5 '
          '· Ref: TT-9');
      final paper = _paper(number);
      expect(paper.items.single.title,
          'Payment against $kInv: SAR 185.43 at 75.5');
      expect((paper.totalFx, paper.currency, paper.totalPkr),
          (185.43, 'SAR', 14000));
      expect(inv(id).paidPkr, 14000);
    });

    test('its method alone changes nothing about the riyals', () async {
      final (id, number) = await inRiyals();
      await repo.editReceipt(_paper(number),
          amountPkr: 15100,
          method: 'Bank Transfer',
          paidAt: _day,
          reference: 'TT-9');
      final e = _entry(number);
      expect((e.amountPkr, e.fxRate, e.amountFx, e.debitAccountId),
          (15100, 75.5, 200, 'bank'));
      expect(e.description, contains('via Bank Transfer · SAR 200 at 75.5'));
      expect(_paper(number).items.single.title, endsWith('SAR 200 at 75.5'));
      expect(inv(id).paidPkr, 15100);
    });

    test('a riyal payment somebody else corrects in that moment is refused: '
        'its riyals were worked out from what it stood at', () async {
      final (id, number) = await inRiyals();
      final entryId = _entry(number).id;
      // The other desk's correction, between the look and the write.
      store.onRead = (path) {
        if (!path.startsWith('finAccounts')) return;
        store.onRead = null;
        store.docs['finTxns/$entryId']!
          ..['amountPkr'] = 7550
          ..['amountFx'] = 100;
        store.docs['invoices/$id']!['paidPkr'] = 7550;
      };
      addTearDown(() => store.onRead = null);
      await expectLater(
          repo.editReceipt(_paper(number),
              amountPkr: 14000, method: 'Cash', paidAt: _day),
          refusal('$number changed just now. Nothing was corrected.'));
      expect((_entry(number).amountPkr, _entry(number).amountFx), (7550, 100));
      expect(inv(id).paidPkr, 7550);
      expect(_paper(number).items.single.title, endsWith('SAR 200 at 75.5'));
    });
  });

  group('A riyal receipt cleared at the rate of its invoice', () {
    test('its amount is refused in words: the exchange difference was worked '
        'out from it', () async {
      raisedBySales();
      receivedInRiyals(1, 400);
      const number = '$kRcp-F1';
      final before = '${store.docs}';
      const why = '$number was received in SAR and cleared at the rate of the '
          'invoice, with an exchange difference posted beside it, so its '
          'amount cannot be corrected.';
      await expectLater(
          repo.editReceipt(_paper(number),
              amountPkr: 29000, method: 'Bank Transfer', paidAt: _day),
          refusal(why));
      await expectLater(
          repo.checkApproved('receipt', _paper(number), amountPkr: 29000),
          refusal(why));
      expect('${store.docs}', before);
    });

    test('its method and date take the exchange difference with them',
        () async {
      raisedBySales();
      receivedInRiyals(1, 400);
      const number = '$kRcp-F1';
      // The invoice went to another department since: the database holds
      // every entry of it against that.
      store.docs['invoices/inv1']!['dept'] = 'ticketing';
      expect(bank(), 30400);
      await repo.editReceipt(_paper(number),
          amountPkr: 30000,
          method: 'Cash',
          paidAt: DateTime.utc(2026, 12, 21, 5),
          reference: 'TT-9');
      expect(bank(), 0, reason: 'all of it went into the till');
      for (final ref in [number, 'FXD-$number']) {
        final e = _entry(ref);
        expect(e.debitAccountId, 'cash', reason: ref);
        expect(e.date.toUtc(), DateTime.utc(2026, 12, 21, 5), reason: ref);
        expect(e.dept, 'ticketing', reason: ref);
      }
      expect(_entry('FXD-$number').creditAccountId, 'fx_gain');
      expect(_entry(number).description,
          'AUTO · Payment $kInv — Gill Travel via Cash: SAR 400 received at '
          '76, cleared at the invoice rate 75 · Ref: TT-9');
      expect((_entry(number).amountFx, _entry(number).fxRate), (400, 75));
      expect(inv('inv1').paidPkr, 30000);
    });
  });

  test('the history says every change, the day too', () async {
    seed();
    final id = await _invoice();
    await repo.recordInvoicePayment(inv(id),
        amountPkr: 50000,
        method: 'Bank Transfer',
        paidAt: _day,
        reference: 'TT-9');
    final server = FakeServer();
    await server.run(() => repo.editReceipt(_paper('$kRcp-P50000'),
        amountPkr: 45000,
        method: 'Cash',
        paidAt: DateTime(2026, 12, 22),
        reference: 'TT-10'));
    await pumpEventQueue();
    expect([for (final h in server.history) h['number']],
        ['$kRcp-P50000', kInv]);
    for (final h in server.history) {
      expect([
        for (final c in h['changes'] as List)
          (c['field'], c['from'], c['to']),
      ], [
        ('Amount', 'Rs 50,000', 'Rs 45,000'),
        ('Method', 'Bank Transfer', 'Cash'),
        ('Paid on', '20 Dec 2026', '22 Dec 2026'),
        ('Reference', 'TT-9', 'TT-10'),
      ]);
    }
  });

  group('A closed month', () {
    Future<InvoiceDoc> received() async {
      seed();
      final id = await _invoice();
      final r = await repo.recordInvoicePayment(inv(id),
          amountPkr: 50000, method: 'Bank Transfer', paidAt: _day);
      return _paper(r.number);
    }

    void close(String untilIso) =>
        store.docs['settings/books'] = {'closedUntilIso': untilIso};

    test('a receipt is not corrected out of one', () async {
      final paper = await received();
      close('2026-12-31T19:00:00.000Z');
      final before = '${store.docs}';
      final why = '${paper.number} was not corrected: December 2026 is '
          'closed. Ask the CEO to reopen the month.';
      await expectLater(
          repo.editReceipt(paper,
              amountPkr: 40000,
              method: 'Bank Transfer',
              paidAt: DateTime(2027, 1, 4)),
          refusal(why));
      await expectLater(
          repo.checkApproved('receipt', paper, amountPkr: 40000),
          refusal(why));
      expect('${store.docs}', before);
    });

    test('nor into one: the approval is not used up for it', () async {
      final paper = await received();
      close('2026-11-30T19:00:00.000Z');
      final before = '${store.docs}';
      final why = '${paper.number} was not corrected: November 2026 is '
          'closed.';
      final day = DateTime(2026, 11, 28);
      await expectLater(
          repo.editReceipt(paper,
              amountPkr: 40000, method: 'Bank Transfer', paidAt: day),
          refusal(why));
      await expectLater(
          repo.checkApproved('receipt', paper, amountPkr: 40000, paidAt: day),
          refusal(why));
      expect('${store.docs}', before);
      // On its own day it can be corrected.
      await repo.checkApproved('receipt', paper,
          amountPkr: 40000, paidAt: _day);
      await repo.editReceipt(paper,
          amountPkr: 40000, method: 'Bank Transfer', paidAt: _day);
      expect(_entry(paper.number).amountPkr, 40000);
    });
  });

  group('The paper as it stands, not as the list showed it', () {
    test('notes written since are kept', () async {
      seed();
      final id = await _invoice();
      await repo.recordInvoicePayment(inv(id),
          amountPkr: 50000,
          method: 'Bank Transfer',
          paidAt: _day,
          reference: 'TT-9');
      final paper = _paper('$kRcp-P50000');
      store.docs['invoices/${paper.number}']!['notes'] =
          'Ref: TT-9 · Paid by: Nadia Gill';
      await repo.editReceipt(paper,
          amountPkr: 50000,
          method: 'Bank Transfer',
          paidAt: _day,
          reference: 'TT-10');
      expect(_paper(paper.number).notes, 'Ref: TT-10 · Paid by: Nadia Gill');
    });

    test('a receipt deleted in the meantime is not written again', () async {
      seed();
      final id = await _invoice();
      await repo.recordInvoicePayment(inv(id),
          amountPkr: 50000, method: 'Bank Transfer', paidAt: _day);
      final paper = _paper('$kRcp-P50000');
      store.docs.remove('invoices/${paper.number}');
      final before = '${store.docs}';
      await expectLater(
          repo.editReceipt(paper,
              amountPkr: 40000, method: 'Bank Transfer', paidAt: _day),
          refusal('${paper.number} was deleted in the meantime.'));
      expect('${store.docs}', before);
    });
  });
}
