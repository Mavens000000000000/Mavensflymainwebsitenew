// One payment is one line (owner, 23 Dec 2026: "Rs 200,000 came in and was
// shared over three invoices; why does the statement show three amounts and
// not one entry of 200,000?").
//
// The rule by itself (lib/data/payment_rows.dart), on the entries that the
// console's real repository writes on the in-memory database.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_payment.dart'
    show invoiceNumberFromReceipt;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/payment_rows.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'support/gill_ledger.dart';

const _crv = 'MF-CRV-261223-201546';
const _a = 'MF-INV-261220-0001';
const _b = 'MF-INV-261220-0002';
const _c = 'MF-INV-261221-0001';
final _day = DateTime(2026, 12, 23);

final _nida = AdminRepo(
  const StaffMember(
    email: 'nida@example.test',
    name: 'Nida Akram',
    department: Department.accounts,
  ),
);

/// The document of each invoice, by its number.
final _ids = <String, String>{};

InvoiceDoc _invoice(String number) => inv(_ids[number]!);

Future<void> _raise(String number, num amountPkr) async =>
    _ids[number] = (await repo.saveInvoice(
      InvoiceDoc(
        number: number,
        partyType: 'b2b',
        agentId: 'AG1',
        customerName: 'Gill Travel',
        agencyName: 'Gill Travel',
        phone: '0300-7777777',
        dept: 'umrah',
        items: [InvoiceItem(title: 'Umrah package', unitPkr: amountPkr)],
        createdAt: DateTime.utc(2026, 12, 20, 5),
      ),
    )).id;

/// The owner's own example: Rs 200,000 over three invoices.
Future<void> _pay({
  Map<String, num> on = const {_a: 15250, _b: 110880, _c: 73870},
  num onAccount = 0,
  String group = _crv,
  AdminRepo? by,
  String currency = 'PKR',
  double fxRate = 0,
}) => (by ?? repo).recordCombinedPayment(
  [for (final e in on.entries) (invoice: _invoice(e.key), amountPkr: e.value)],
  group: group,
  method: 'Bank Transfer',
  paidAt: _day,
  reference: '554821',
  payerName: 'Kamran',
  currency: currency,
  fxRate: fxRate,
  receivedPkr: on.values.fold<num>(0, (a, b) => a + b) + onAccount,
  onAccount: onAccount > 0 ? (account: gill, amountPkr: onAccount) : null,
);

List<FinTxn> _receipts() => [
  for (final t in txns())
    if (t.voucher == VoucherType.receipt) t,
];

String _invoiceOf(FinTxn t) => invoiceNumberFromReceipt(t.refNo);

void main() {
  setUpAll(installLedger);
  setUp(() async {
    store.clear();
    seed();
    await _raise(_a, 15250);
    await _raise(_b, 110880);
    await _raise(_c, 90000);
  });

  test('Rs 200,000 over three invoices is one line of Rs 200,000', () async {
    await _pay();
    expect(_receipts(), hasLength(3), reason: 'the books keep three entries');
    final row = ledgerRows(_receipts()).single;
    expect(row.isShared, isTrue);
    expect(row.number, _crv);
    expect(row.amountPkr, 200000);
    expect(paymentTags(row, invoiceOf: _invoiceOf), [
      (number: _a, amountPkr: 15250),
      (number: _b, amountPkr: 110880),
      (number: _c, amountPkr: 73870),
    ]);
    expect(
      paymentWords(row),
      'Payment received — Gill Travel via Bank Transfer · Ref: 554821 · '
      'Paid by Kamran',
    );
  });

  test('what is over stays in the same line, as money on account', () async {
    await _pay(on: {_a: 15250, _b: 110880}, onAccount: 73870);
    final row = ledgerRows(_receipts()).single;
    expect(row.amountPkr, 200000);
    expect(paymentTags(row, invoiceOf: _invoiceOf), [
      (number: _a, amountPkr: 15250),
      (number: _b, amountPkr: 110880),
      (number: '', amountPkr: 73870),
    ]);
  });

  test('money on account that went on an invoice since says so', () async {
    await _pay(on: const {}, onAccount: 200000);
    await repo.allocateExcessAmount(
      txn: _receipts().single,
      invoice: _invoice(_c),
      amountPkr: 90000,
    );
    final row = ledgerRows(_receipts()).single;
    expect(row.isShared, isFalse);
    expect(row.amountPkr, 200000);
    expect(paymentTags(row, invoiceOf: _invoiceOf), [
      (number: _c, amountPkr: 90000),
      (number: '', amountPkr: 110000),
    ]);
  });

  test('the parts stand in the order they were posted, whatever the order the '
      'database gives', () async {
    await _pay();
    final [a, b, c] = _receipts();
    final row = ledgerRows([c, a, b]).single;
    expect([for (final t in row.txns) t.id], [a.id, b.id, c.id]);
    expect(paymentTags(row, invoiceOf: _invoiceOf).first.number, _a);
  });

  test(
    'riyals: each tag says its own, and they come to what was received',
    () async {
      await _pay(
        on: {_a: 15200, _b: 76000},
        onAccount: 60800,
        currency: 'SAR',
        fxRate: 76,
      );
      var row = ledgerRows(_receipts()).single;
      expect(row.amountFx, 2000);
      expect(paymentTagsFx(row, invoiceOf: _invoiceOf), [200, 1000, 800]);
      // Half of what was left goes on an invoice since: 400 riyals of the 800.
      await repo.allocateExcessAmount(
        txn: _receipts().last,
        invoice: _invoice(_c),
        amountPkr: 30400,
      );
      row = ledgerRows(_receipts()).single;
      expect(paymentTags(row, invoiceOf: _invoiceOf), [
        (number: _a, amountPkr: 15200),
        (number: _b, amountPkr: 76000),
        (number: _c, amountPkr: 30400),
        (number: '', amountPkr: 30400),
      ]);
      expect(paymentTagsFx(row, invoiceOf: _invoiceOf), [200, 1000, 400, 400]);
      expect(paymentWords(row), contains('SAR 2,000 at 76 · '));
    },
  );

  test('a part corrected to another rate: the line says what the riyals come '
      'to together', () async {
    await _pay(on: const {_a: 15200, _b: 76000}, currency: 'SAR', fxRate: 76);
    store.docs['finTxns/${_receipts().first.id}']!
      ..['fxRate'] = 77
      ..['amountPkr'] = 200 * 77;
    final row = ledgerRows(_receipts()).single;
    expect((row.amountPkr, row.amountFx, row.fxRate), (91400, 1200, 76.1667));
    expect(paymentWords(row), contains('SAR 1,200 at 76.1667 · '));
  });

  test('where one number has its place: the number, or how many', () {
    PaymentTag on(String n) => (number: n, amountPkr: 1);
    expect(paymentTagsInShort([on(_a)]), _a);
    expect(paymentTagsInShort([on(_a), on(_b), on(_c)]), '3 invoices');
    expect(paymentTagsInShort([on('')]), 'On account');
    expect(paymentTagsInShort([on(_a), on('')]), '1 invoice + on account');
    expect(
      paymentTagsInShort([on(_a), on(_b), on('')]),
      '2 invoices + on account',
    );
    expect(paymentTagsInShort([on(_a), on(_b)], what: 'bill'), '2 bills');
    expect(paymentTagsInShort(const []), '');
  });

  test('a list that names an account says it of the whole line: a part that is '
      'on another one since is a line of its own', () async {
    await _pay();
    final [a, b, c] = _receipts();
    final moved = FinTxn.fromMap(b.id, {
      ...b.toMap(),
      'creditAccountId': 'ar_agents',
    });
    List<num> lines({String Function(FinTxn)? side}) => [
      for (final r in ledgerRows([a, moved, c], side: side)) r.amountPkr,
    ];
    expect(lines(), [200000]);
    expect(lines(side: (t) => t.debitAccountId), [200000]);
    expect(lines(side: (t) => t.creditAccountId), [89120, 110880]);
  });

  test('the words of a payment say how it came', () async {
    await _pay();
    const said = (
      method: 'Bank Transfer',
      reference: '554821',
      payer: 'Kamran',
      inCurrency: '',
      more: '',
    );
    expect(paymentFacts(paymentWords(ledgerRows(_receipts()).single)), said);
    expect(paymentFacts(_receipts().first.narration), said);
    for (final (words, method, reference, inCurrency, more) in [
      (
        'Payment $_a — Umrah via Lahore via Cash: SAR 400 received at 76, '
            'cleared at the invoice rate 75',
        'Cash',
        '',
        'SAR 400 at 75',
        '',
      ),
      // The same on a paper that shows no rupees, and what no rule knows.
      (
        'Payment $_a — Umrah via Cash: SAR 400 received, cleared at the '
            'invoice rate',
        'Cash',
        '',
        'SAR 400',
        '',
      ),
      (
        'Payment $_a — Umrah via Cash: in two notes',
        'Cash',
        '',
        '',
        'in two notes',
      ),
      // What somebody typed on a payment to a vendor stays.
      (
        'Payment to Makkah Rooms · SAR 40 at ROE 76 · via Cash · Ref: 9 · for '
            'Ramadan',
        'Cash',
        '9',
        'SAR 40 at 76',
        'for Ramadan',
      ),
      ('Umrah\nAgainst invoice $_a\nMethod: Cheque', 'Cheque', '', '', ''),
    ]) {
      expect(paymentFacts(words), (
        method: method,
        reference: reference,
        payer: '',
        inCurrency: inCurrency,
        more: more,
      ));
    }
  });

  test('where one part was corrected to another reference the line names both: '
      'either may be the one on the bank\'s paper', () async {
    await _pay();
    final [a, b, c] = _receipts();
    FinTxn ref(FinTxn t, String reference) => FinTxn.fromMap(t.id, {
      ...t.toMap(),
      'description': t.description.replaceFirst(
        ' · Ref: 554821',
        reference.isEmpty ? '' : ' · Ref: $reference',
      ),
    });
    String words(List<FinTxn> parts) => paymentWords(ledgerRows(parts).single);
    const rest = 'Payment received — Gill Travel via Bank Transfer';
    expect(
      words([a, ref(b, 'HBL-9'), c]),
      '$rest · Ref: 554821, HBL-9 · Paid by Kamran',
    );
    expect(
      words([ref(a, 'HBL-9'), b, c]),
      '$rest · Ref: HBL-9, 554821 · Paid by Kamran',
    );
    expect(paymentFacts(words([a, ref(b, 'HBL-9'), c])), (
      method: 'Bank Transfer',
      reference: '554821, HBL-9',
      payer: 'Kamran',
      inCurrency: '',
      more: '',
    ));
    // One that says none of its own adds nothing, and one that alone says it
    // speaks for the payment.
    expect(words([a, ref(b, ''), c]), '$rest · Ref: 554821 · Paid by Kamran');
    expect(
      words([ref(a, ''), ref(b, ''), c]),
      '$rest · Paid by Kamran · Ref: 554821',
    );
  });

  test('what of a payment waits for approval, beside the line of what does '
      'not', () async {
    await _pay();
    final [a, b, c] = _receipts();
    FinTxn waits(FinTxn t) =>
        FinTxn.fromMap(t.id, {...t.toMap(), 'approved': false});
    num beside(List<FinTxn> ledger, int i) =>
        waitingWith(ledgerRows(ledger)[i], paymentsWaiting(ledger));
    expect(beside([a, waits(b), waits(c)], 0), 184750);
    expect(beside([a, waits(b), waits(c)], 1), 0, reason: 'it waits itself');
    expect(beside([a, b, c], 0), 0);
    final voided = FinTxn.fromMap(c.id, {...waits(c).toMap(), 'voided': true});
    expect(beside([a, waits(b), voided], 0), 110880);
  });

  test('a part whose invoice went to another account does not speak for all of '
      'the payment', () async {
    await _pay();
    final [a, b, c] = _receipts();
    final left = FinTxn.fromMap(a.id, {
      ...a.toMap(),
      'offInvoice': _a,
      'description': '${a.description} · was on $_a',
    });
    final row = ledgerRows([left, b, c]).single;
    expect(paymentWords(row), isNot(contains('was on')));
    expect(paymentTags(row, invoiceOf: _invoiceOf).last, (
      number: '',
      amountPkr: 15250,
    ));
  });

  test('two payments of one day are two lines, each its own amount', () async {
    await _pay(on: {_a: 15250, _b: 20000});
    await _pay(on: {_b: 90880, _c: 9120}, group: 'MF-CRV-261223-201612');
    expect([
      for (final r in ledgerRows(_receipts())) (r.number, r.amountPkr),
    ], unorderedEquals([(_crv, 35250), ('MF-CRV-261223-201612', 100000)]));
  });

  test('a voided part stands apart, and the line says what is left', () async {
    await _pay();
    final hit = _receipts().firstWhere((t) => t.amountPkr == 73870);
    store.docs['finTxns/${hit.id}']!['voided'] = true;
    final live = _receipts().where((t) => !t.voided);
    expect(ledgerRows(live).single.amountPkr, 126130);
    expect(ledgerRows(_receipts()), hasLength(2));
  });

  test('two desks with one number in one second are two payments', () async {
    await _pay(on: {_a: 15250});
    // As the console wrote it before 23 December: the same number again.
    final there = _receipts().single;
    final twin = FinTxn.fromMap('twin', {
      ...there.toMap(),
      'createdBy': 'nida@example.test',
      'amountPkr': 5000,
    });
    expect(ledgerRows([there, twin], byParty: false), hasLength(2));
  });

  test('a part that went to another account: each account its own part, the '
      'bank the one deposit', () async {
    await _pay();
    final [a, b, c] = _receipts();
    final moved = FinTxn.fromMap(c.id, {...c.toMap(), 'partyId': 'AG2'});
    expect(
      [
        for (final r in ledgerRows([a, b, moved])) r.txns.length,
      ],
      [2, 1],
    );
    final deposit = ledgerRows([a, b, moved], byParty: false).single;
    expect(deposit.amountPkr, 200000);
  });

  test('of a payment whose parts came apart every line can say what the whole '
      'came to: on another account, on another day, in another bank', () async {
    await _pay();
    final [a, b, c] = _receipts();
    FinTxn now(FinTxn t, Map<String, dynamic> change) =>
        FinTxn.fromMap(t.id, {...t.toMap(), ...change});
    ({num whole, int parts})? partOf(List<FinTxn> ledger, int i) {
      final row = ledgerRows(ledger)[i];
      final whole = wholeOf(row, wholePayments(ledger));
      return whole == null
          ? null
          : (whole: whole.amountPkr, parts: whole.txns.length);
    }

    expect(partOf([a, b, c], 0), isNull, reason: 'the line is all of it');
    for (final change in <Map<String, dynamic>>[
      {'partyId': 'AG2'},
      {'date': _day.subtract(const Duration(days: 1)).toIso8601String()},
      {'debitAccountId': 'meezan'},
    ]) {
      final ledger = [a, b, now(c, change)];
      expect(ledgerRows(ledger), hasLength(2), reason: '$change');
      expect(partOf(ledger, 0), (whole: 200000, parts: 3), reason: '$change');
      expect(partOf(ledger, 1), (whole: 200000, parts: 3), reason: '$change');
    }
    // What does not count is no part of what came.
    for (final change in <Map<String, dynamic>>[
      {'voided': true},
      {'approved': false},
    ]) {
      final ledger = [a, b, now(c, change)];
      expect(partOf(ledger, 0), isNull, reason: '$change');
      expect(partOf(ledger, 1), isNull, reason: '$change');
    }
    // Another desk's payment of the same second is not a part of this one.
    expect(
      partOf([
        a,
        b,
        now(c, {'createdBy': 'nida@example.test'}),
      ], 0),
      isNull,
    );
  });

  test('the rows of any list come to what its entries come to', () async {
    await _pay();
    await _pay(
      on: {_c: 16130},
      onAccount: 500,
      group: 'MF-CRV-261223-201700',
      by: _nida,
    );
    final all = txns();
    final rows = ledgerRows(all);
    expect(
      rows.expand((r) => r.txns).map((t) => t.id).toSet(),
      all.map((t) => t.id).toSet(),
    );
    expect(
      rows.fold<num>(0, (s, r) => s + r.amountPkr),
      all.fold<num>(0, (s, t) => s + t.amountPkr),
    );
    expect(rows.fold<num>(0, (s, r) => s + r.txns.length), all.length);
    expect(
      rows
          .where((r) => r.first.partyId == 'AG1')
          .fold<num>(
            0,
            (s, r) =>
                s +
                r.txns.fold<num>(0, (v, t) => v + partySignedAmount(gill, t)),
          ),
      partyBalance(gill, all),
    );
  });

  // The server gathers the same entries for the selling desks' statement
  // (functions/payment-rows.js), and is held to the same cases.
  final shared =
      jsonDecode(
            File('tool/rules/paymentrows.fixtures.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  for (final c in (shared['cases'] as List).cast<Map<String, dynamic>>()) {
    test('shared case: ${c['name']}', () {
      final rows = ledgerRows(
        [
          for (final (i, e) in (c['entries'] as List).indexed)
            FinTxn.fromMap('$i', {
              ...shared['usual'] as Map<String, dynamic>,
              ...e as Map<String, dynamic>,
            }),
        ],
        onPaper: paymentNumbersOnPaper([
          for (final MapEntry(key: number, value: payment)
              in (c['papers'] as Map<String, dynamic>? ?? const {}).entries)
            InvoiceDoc(
              number: number,
              kind: 'receipt',
              customerName: 'Al Noor Travels',
              phone: '',
              dept: 'umrah',
              items: const [],
              receiptGroup: '$payment',
            ),
        ]),
      );
      final wanted = (c['rows'] as List).cast<Map<String, dynamic>>();
      expect(
        [for (final r in rows) (r.number, r.amountPkr)],
        [for (final w in wanted) (w['number'], w['amount'])],
      );
      for (final (i, w) in wanted.indexed) {
        if (w['parts'] == null) continue;
        expect(
          paymentTags(
            rows[i],
            invoiceOf: (t) =>
                RegExp(r'MF-INV-[\d-]*\d').firstMatch(t.description)?[0] ?? '',
          ),
          [
            for (final p in w['parts'] as List)
              (number: p['invoice'], amountPkr: p['amount']),
          ],
          reason: '${w['number']}',
        );
      }
    });
  }
}
