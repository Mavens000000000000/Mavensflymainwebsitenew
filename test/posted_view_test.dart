// What the card after a posting says, worked out from the books: money in
// another currency, a part that was voided meanwhile, an entry that was
// corrected since, what waits, a customer whose name was only typed or whose
// invoice stands on another account, an invoice the ledger refused. Made-up
// names only.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/ledger_entry.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/posted_card.dart';

const _bank = FinAccount(
  id: kBankId,
  name: 'Bank Account',
  type: AccountType.asset,
  isCash: true,
);
const _agent = Party(
  id: 'AG1',
  name: 'Al Noor Travels',
  type: 'agent',
  code: 'AG-0001',
);
const _vendor = Party(id: 'VN1', name: 'Makkah Rooms Co.', type: 'vendor');

const _accounts = {kBankId: _bank};
const _parties = {'AG1': _agent, 'VN1': _vendor};
final _day = DateTime(2026, 12, 23);

InvoiceDoc _receipt({
  String number = 'MF-RCP-20261201-0003-F1',
  num pkr = 75000,
  String currency = 'PKR',
  String fxRate = '',
  num totalFx = 0,
  String rateSource = '',
  String customer = 'Al Noor Travels',
  bool onAccount = false,
}) => InvoiceDoc(
  number: number,
  kind: 'receipt',
  customerName: customer,
  phone: '',
  dept: 'hotels',
  items: [InvoiceItem(title: 'Payment', unitPkr: pkr)],
  paidPkr: pkr,
  status: 'paid',
  paidAt: _day,
  paymentMethod: 'Bank Transfer',
  relatedNumber: onAccount ? null : 'MF-INV-20261201-0003',
  onAccount: onAccount,
  currency: currency,
  fxRate: fxRate,
  totalFx: totalFx,
  rateSource: rateSource,
);

/// One share of a vendor payment: all of them carry the payment's number.
FinTxn _paid(String bill, num pkr) => FinTxn(
  voucher: VoucherType.payment,
  date: _day,
  debitAccountId: kVendorsSubHeadId,
  creditAccountId: kBankId,
  amountPkr: pkr,
  partyId: 'VN1',
  billId: 'id-$bill',
  payGroup: 'PV-261223-1',
  refNo: 'PV-261223-1',
  description:
      'Payment to Makkah Rooms Co. against $bill · settled · via Bank '
      'Transfer · Ref: TT-9001',
);

String _fact(PostedView v, String label) =>
    v.facts.where((f) => f.$1 == label).firstOrNull?.$2 ?? '';

/// [old] of the ledger after a new amount was typed in its editor (Release
/// 3): the old line void, with whom it was corrected by, and the copy that
/// counts now.
List<FinTxn> _corrected(
  FinTxn old,
  num amount, {
  required String as,
  bool approved = true,
}) => [
  FinTxn.fromMap(old.id, {
    ...old.toMap(),
    'voided': true,
    'voidReason': EntryWords.correctedByReason(as),
  }),
  FinTxn.fromMap(
    correctionDocId(old.id),
    buildCorrection(
      old.toMap(),
      oldId: old.id,
      newRef: as,
      date: old.date,
      narration: old.description,
      amountPkr: old.isForeign ? 0 : amount,
      amountFx: old.isForeign ? amount : 0,
      approved: approved,
      by: 'accounts@example.test',
    ),
  ),
];

const _cash = FinAccount(
  id: kCashId,
  name: 'Cash in Hand',
  type: AccountType.asset,
  isCash: true,
);
const _power = FinAccount(
  id: 'utilities',
  name: 'Utilities',
  type: AccountType.expense,
);
final _expense = FinTxn(
  id: 'e1',
  voucher: VoucherType.expense,
  date: _day,
  debitAccountId: 'utilities',
  creditAccountId: kCashId,
  amountPkr: 18450,
  refNo: 'MF-VCH-261223-1',
  description: 'Office power · via Cash · Ref: LESCO-11',
);

void main() {
  test('a payment in riyals: the amount as it came, the rupees and the rate '
      'the books hold', () {
    final entry = postedPayment(
      [
        _receipt(
          currency: 'SAR',
          fxRate: '75',
          totalFx: 1000,
          rateSource: 'invoice',
        ),
      ],
      number: 'MF-RCP-20261201-0003-F1',
      by: 'accounts@example.test',
      approved: true,
      accountId: kBankId,
      from: (id: 'AG1', name: 'Al Noor Travels'),
    );
    final v = postedView(entry, accounts: _accounts, parties: _parties);
    expect((v.title, v.amount), ('Payment received', 'SAR 1,000'));
    expect(
      v.sentence,
      '= Rs 75,000 at the invoice rate 75, received into Bank Account on '
      'MF-INV-20261201-0003',
    );
    expect(_fact(v, 'Number'), 'MF-RCP-20261201-0003-F1');
    expect(_fact(v, 'Day'), '23 Dec 2026');
    expect(_fact(v, 'From'), 'Al Noor Travels · AG-0001');
    expect(v.waits, isEmpty);
    // One invoice stands in the sentence: no list of one.
    expect(v.partsTitle, isEmpty);
  });

  test('riyals over three invoices: the amount that came in, not the sum of '
      'three rounded shares', () {
    final v = postedView(
      postedPayment(
        [
          for (final (i, (pkr, sar)) in const [
            (12700, 167.11),
            (12700, 167.11),
            (12600, 165.79),
          ].indexed)
            _receipt(
              number: 'MF-RCP-2026120$i-0003-F1',
              pkr: pkr,
              currency: 'SAR',
              fxRate: '76',
              totalFx: sar,
            ),
        ],
        number: 'MF-CRV-261223-10150037',
        by: 'accounts@example.test',
        approved: true,
        accountId: kBankId,
        from: (id: 'AG1', name: 'Al Noor Travels'),
      ),
      accounts: _accounts,
      parties: _parties,
    );
    expect(v.amount, 'SAR 500');
    expect(
      v.sentence,
      '= Rs 38,000 at 76, received into Bank Account and shared over 3 '
      'invoices',
    );
  });

  test('his invoice stands on the account of an agent whose phone he has: who '
      'paid, and whose account it is', () {
    final v = postedView(
      postedPayment(
        [
          _receipt(pkr: 50000, customer: 'Ahmed Test'),
          _receipt(
            number: 'MF-CRV-261223-10150037',
            pkr: 30000,
            customer: 'Ahmed Test',
            onAccount: true,
          ),
        ],
        number: 'MF-CRV-261223-10150037',
        by: 'accounts@example.test',
        approved: true,
        accountId: kBankId,
        from: (id: 'AG1', name: 'Al Noor Travels'),
      ),
      accounts: _accounts,
      parties: _parties,
    );
    expect(
      v.sentence,
      'received into Bank Account: Rs 50,000 on 1 invoice and Rs 30,000 on '
      'account of Al Noor Travels',
    );
    expect(_fact(v, 'From'), 'Ahmed Test');
    expect(_fact(v, 'Account'), 'Al Noor Travels · AG-0001');
    expect(
      [for (final p in v.parts) (p.label, p.amount)],
      [
        ('MF-INV-20261201-0003', 'Rs 50,000'),
        ('On account of Al Noor Travels', 'Rs 30,000'),
      ],
    );
  });

  test('a customer whose name was only typed is named all the same', () {
    final v = postedView(
      postedPayment(
        [_receipt()],
        number: 'MF-RCP-20261201-0003-F1',
        by: 'accounts@example.test',
        approved: false,
        accountId: 'cb_new',
        accountName: 'Meezan Bank · 4471',
        from: (id: '', name: 'Zara Test'),
      ),
    );
    expect(
      v.sentence,
      startsWith('received into Meezan Bank · 4471 on MF-INV'),
    );
    expect(_fact(v, 'From'), 'Al Noor Travels');
    expect(v.waits, startsWith('It waits for approval.'));
  });

  test('one bill of a vendor payment voided since: the card says what is left, '
      'and which part it was', () {
    final rows = [_paid('HTL-77', 120000), _paid('Bill 78 of May', 60500)];
    final entry = PostedEntry(
      kind: PostedKind.vendorPayment,
      number: 'PV-261223-1',
      by: 'accounts@example.test',
      rows: rows,
    );
    PostedView seen(Set<String> voided) => postedView(
      entry,
      ledger: [
        for (final r in rows)
          FinTxn.fromMap('row of ${r.billId}', {
            ...r.toMap(),
            'voided': voided.contains(r.billId),
          }),
      ],
      accounts: _accounts,
      parties: _parties,
    );

    final whole = seen({});
    expect(whole.amount, 'Rs 180,500');
    expect(
      whole.sentence,
      'paid to Makkah Rooms Co. from Bank Account, shared over 2 bills',
    );
    expect(whole.partsTitle, 'Bills it paid');
    expect(
      [for (final p in whole.parts) (p.label, p.amount)],
      [('HTL-77', 'Rs 120,000'), ('Bill 78 of May', 'Rs 60,500')],
    );
    expect(_fact(whole, 'Reference'), 'TT-9001');

    final one = seen({'id-Bill 78 of May'});
    expect((one.title, one.amount), ('Vendor paid', 'Rs 120,000'));
    expect([for (final p in one.parts) p.voided], [false, true]);

    final none = seen({'id-HTL-77', 'id-Bill 78 of May'});
    expect((none.title, none.amount), ('Voided', 'Rs 180,500'));
    expect(none.voided, isTrue);
    expect(none.sentence, 'It counts in no balance, statement or report.');
  });

  group('corrected since (Release 3 voids the old entry and posts another)', () {
    PostedView seen(
      List<FinTxn> ledger, {
      FinTxn? posted,
      PostedKind kind = PostedKind.expense,
    }) {
      final row = posted ?? _expense;
      return postedView(
        PostedEntry(
          kind: kind,
          number: row.refNo,
          by: 'accounts@example.test',
          rows: [row],
        ),
        ledger: ledger,
        accounts: const {..._accounts, kCashId: _cash, 'utilities': _power},
        parties: _parties,
      );
    }

    test('it shows the entry that counts, under its number, and says which '
        'one is void', () {
      final v = seen(_corrected(_expense, 18540, as: 'MF-VCH-261223-1-C1'));
      expect((v.title, v.amount), ('Expense posted', 'Rs 18,540'));
      expect(v.voided, isFalse);
      expect(v.number, 'MF-VCH-261223-1-C1');
      expect(_fact(v, 'Number'), 'MF-VCH-261223-1-C1');
      expect(
        v.replaces,
        'It replaces MF-VCH-261223-1 for Rs 18,450, which is void.',
      );
      expect(v.sentence, 'for Utilities, paid from Cash in Hand');
      // The copy says before its words what it corrects: they are read all
      // the same.
      expect(_fact(v, 'By'), 'Cash');
      expect(_fact(v, 'Reference'), 'LESCO-11');
      expect(_fact(v, 'Details'), 'Office power');
      expect([for (final r in v.rows) r.id], ['corr_e1']);
    });

    test('twice: the last one counts, both of the others are named', () {
      final [old, first] = _corrected(
        _expense,
        18540,
        as: 'MF-VCH-261223-1-C1',
      );
      final v = seen([
        old,
        ..._corrected(first, 18600, as: 'MF-VCH-261223-1-C2'),
      ]);
      expect((v.amount, v.number), ('Rs 18,600', 'MF-VCH-261223-1-C2'));
      expect(
        v.replaces,
        'It replaces MF-VCH-261223-1 for Rs 18,450 and MF-VCH-261223-1-C1 for '
        'Rs 18,540, which are void.',
      );
      expect(_fact(v, 'Reference'), 'LESCO-11');
      expect(_fact(v, 'Details'), 'Office power');
    });

    test('corrected and then voided: void, with the amount it had last', () {
      final [old, copy] = _corrected(_expense, 18540, as: 'MF-VCH-261223-1-C1');
      final v = seen([
        old,
        FinTxn.fromMap(copy.id, {...copy.toMap(), 'voided': true}),
      ]);
      expect((v.title, v.amount), ('Voided', 'Rs 18,540'));
      expect(v.voided, isTrue);
      expect(_fact(v, 'Number'), 'MF-VCH-261223-1-C1');
    });

    test('corrected by somebody who may not approve: it waits', () {
      final v = seen(
        _corrected(_expense, 18540, as: 'MF-VCH-261223-1-C1', approved: false),
      );
      expect((v.title, v.voided), ('Expense posted', false));
      expect(v.waits, startsWith('It waits for approval.'));
    });

    test('a note keeps its reason, riyals their rate', () {
      final note = FinTxn(
        id: 'n1',
        voucher: VoucherType.journal,
        date: _day,
        debitAccountId: 'sales_visa',
        creditAccountId: kAccountsReceivableId,
        amountPkr: 5000,
        partyId: 'AG1',
        dept: 'visas',
        refNo: 'MF-CN-261223-1',
        description:
            'AUTO · Credit note MF-CN-261223-1 — Al Noor Travels: Agreed on '
            'the phone · Ref: MF-INV-20261201-0003',
      );
      final v = seen(
        _corrected(note, 5500, as: 'MF-CN-261223-1-C1'),
        posted: note,
        kind: PostedKind.creditNote,
      );
      expect((v.title, v.amount), ('Credit note posted', 'Rs 5,500'));
      expect(_fact(v, 'Reason'), 'Agreed on the phone');
      expect(_fact(v, 'Reference'), 'MF-INV-20261201-0003');

      final riyals = FinTxn.fromMap('e2', {
        ..._expense.toMap(),
        'amountPkr': 37500,
        'currency': 'SAR',
        'fxRate': 75,
        'amountFx': 500,
      });
      final w = seen(
        _corrected(riyals, 400, as: 'MF-VCH-261223-1-C1'),
        posted: riyals,
      );
      expect(w.amount, 'SAR 400');
      expect(w.sentence, startsWith('= Rs 30,000 at 75, for Utilities'));
      expect(
        w.replaces,
        'It replaces MF-VCH-261223-1 for SAR 500, which is void.',
      );
    });

    test('one that never was says nothing of the kind', () {
      final v = seen([_expense]);
      expect(v.replaces, isEmpty);
      expect((v.amount, v.number), ('Rs 18,450', 'MF-VCH-261223-1'));
    });
  });

  test('a payment on one invoice goes by the number the lists have it under, '
      'and the number of its paper stands beside it', () {
    final v = postedView(
      postedPayment(
        [_receipt()],
        number: 'MF-CRV-261223-10150037',
        by: 'accounts@example.test',
        approved: true,
        accountId: kBankId,
        from: (id: 'AG1', name: 'Al Noor Travels'),
      ),
      accounts: _accounts,
      parties: _parties,
    );
    expect(_fact(v, 'Number'), 'MF-RCP-20261201-0003-F1');
    expect(_fact(v, 'Receipt no.'), 'MF-CRV-261223-10150037');
  });

  test('a journal: a line whose narration was changed says its new words, the '
      'others keep the narration of the entry', () {
    FinTxn line(String id, String description, {required bool debit}) => FinTxn(
      id: id,
      voucher: VoucherType.journal,
      date: _day,
      debitAccountId: debit ? 'utilities' : 'clearing',
      creditAccountId: debit ? 'clearing' : kAccountsReceivableId,
      partyId: debit ? null : 'AG1',
      amountPkr: 3500,
      refNo: 'JV-261223-1',
      description: description,
    );
    final rows = [
      line('l1', 'Ticket cancelled — (compound JV-261223-1)', debit: true),
      line(
        'l2',
        'Ticket cancelled — Al Noor Travels — (compound JV-261223-1)',
        debit: false,
      ),
    ];
    PostedView seen(List<String> words) => postedView(
      PostedEntry(
        kind: PostedKind.journal,
        number: 'JV-261223-1',
        by: 'accounts@example.test',
        rows: rows,
        clearingId: 'clearing',
        narration: 'Ticket cancelled',
      ),
      ledger: [
        for (final (i, r) in rows.indexed)
          FinTxn.fromMap(r.id, {...r.toMap(), 'description': words[i]}),
      ],
      accounts: const {..._accounts, 'utilities': _power},
      parties: _parties,
    );

    final untouched = seen([for (final r in rows) r.description]);
    expect(untouched.lines, [
      'Dr Utilities — PKR 3,500',
      'Cr Al Noor Travels — PKR 3,500',
    ]);
    expect(_fact(untouched, 'Narration'), 'Ticket cancelled');

    final second = seen([
      rows.first.description,
      'Ticket cancelled, half paid back — (compound JV-261223-1)',
    ]);
    expect(second.lines, [
      'Dr Utilities — PKR 3,500',
      'Cr Al Noor Travels — PKR 3,500\nTicket cancelled, half paid back',
    ]);
    expect(_fact(second, 'Narration'), 'Ticket cancelled');

    // Every line has words of its own by now: the old ones are nobody's.
    final both = seen(['Fare lost', 'Fare lost, his part']);
    expect(both.lines.first, 'Dr Utilities — PKR 3,500\nFare lost');
    expect(_fact(both, 'Narration'), isEmpty);
  });

  test('an invoice the ledger refused is not called posted', () {
    const doc = InvoiceDoc(
      number: 'MF-INV-20261223-0001',
      customerName: 'Zara Test',
      phone: '',
      dept: 'visas',
      bookingNumber: 'MF-BKG-261221-0004',
      items: [InvoiceItem(title: 'Umrah visa', unitPkr: 95000)],
    );
    const entry = PostedEntry(
      kind: PostedKind.invoice,
      number: 'MF-INV-20261223-0001',
      by: 'accounts@example.test',
      posted: false,
      invoice: doc,
      warns: ['December 2026 is closed.'],
    );
    final v = postedView(entry);
    expect((v.title, v.posted), ('Invoice saved, not posted', false));
    expect(v.amount, 'Rs 95,000');
    expect(_fact(v, 'Booking'), 'MF-BKG-261221-0004');
    expect(_fact(v, 'Still owed'), 'Rs 95,000');
  });

  test('deleted: seen in the books before and not there any more. One the '
      'lists do not have yet, or only have no room for, is not', () {
    InvoiceDoc doc(String number, int day) => InvoiceDoc(
      number: number,
      customerName: 'Zara Test',
      phone: '',
      dept: 'visas',
      items: const [InvoiceItem(title: 'Umrah visa', unitPkr: 95000)],
      createdAt: DateTime(2026, 12, day),
    );
    final own = doc('MF-INV-20261223-0001', 23);
    final sale = FinTxn(
      voucher: VoucherType.sale,
      date: _day,
      debitAccountId: kAccountsReceivableId,
      creditAccountId: 'sales_visas',
      amountPkr: 95000,
      refNo: own.number,
    );
    final entry = PostedEntry(
      kind: PostedKind.invoice,
      number: own.number,
      by: 'accounts@example.test',
      invoice: own,
      rows: [sale],
    );
    final others = [_paid('HTL-77', 120000)];
    final older = doc('MF-INV-20261201-0003', 1);
    final newer = doc('MF-INV-20261224-0009', 24);
    PostedView shows(List<InvoiceDoc> papers, {bool before = true}) =>
        postedView(
          entry,
          ledger: others,
          papers: papers,
          seen: {
            if (before)
              ...seenInBooks([entry], {}, ledger: [sale], papers: [own]),
          },
        );

    final gone = shows([newer, older]);
    expect((gone.title, gone.deleted, gone.voided), ('Deleted', true, true));
    expect(gone.sentence, 'It is not in the books any more.');
    expect(_fact(gone, 'Number'), own.number);
    expect([
      for (final (label, _) in gone.facts) label,
    ], isNot(contains('Still owed')));

    // On its way into the lists.
    expect(shows([older], before: false).title, 'Invoice posted');
    // The list holds the newest papers: this one is older than all of them.
    expect(shows([newer]).title, 'Invoice posted');
    // The lists are being read again.
    expect(shows([]).title, 'Invoice posted');
    expect(shows([older, own]).title, 'Invoice posted');
  });

  test('the sitting: one place for each number, and each login its own', () {
    PostedEntry e(String number, {String by = 'a@example.test'}) =>
        PostedEntry(kind: PostedKind.expense, number: number, by: by);
    final sitting = [e('1'), e('2', by: 'b@example.test'), e('3')];
    expect(
      [for (final x in postedBy(sitting, 'a@example.test')) x.number],
      ['1', '3'],
    );
    expect(postedBy(sitting, 'c@example.test'), isEmpty);
  });
}
