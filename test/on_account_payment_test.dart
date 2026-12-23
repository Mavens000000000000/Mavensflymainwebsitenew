// Money on account (owner, 23 Dec 2026: "an advance payment cannot be posted
// into any agent's account; a payment must post without allocation too").
//
// The one writer of a payment, the console's real repository on the
// in-memory database: a payment with no invoice, with every invoice at
// zero, with invoices open that the money is not for, and with more than
// the invoices owe. After each, the bank, the receivable and the account's
// balance moved by exactly the amount, once. The window is in
// on_account_window_test.dart.
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/import_dedupe.dart' show autoVoucherDocId;
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

const _crv = 'MF-CRV-261222-101500';
const _two = 'MF-INV-261220-0002';
final _day = DateTime(2026, 12, 22);

/// Another login of Accounts, at another desk.
final _nida = AdminRepo(
  const StaffMember(
    email: 'nida@example.test',
    name: 'Nida Akram',
    department: Department.accounts,
  ),
);
final _bilal = AdminRepo(
  const StaffMember(
    email: 'bilal@example.test',
    name: 'Bilal Ahmed',
    department: Department.accounts,
  ),
);

/// Accounts without the approve right: what it posts waits.
final _posting = AdminRepo(accountsMember, canApprovePostings: false);

final _ceo = AdminRepo(
  const StaffMember(
    email: 'ceo@example.test',
    name: 'CEO',
    department: Department.superAdmin,
  ),
);

/// A customer of the Customer Master.
const _ahmed = Party(
  id: 'CU1',
  name: 'Ahmed Khan',
  phone: '0301-5550101',
  email: 'ahmed.khan@example.test',
);

/// Gill Travel owes nothing and has no invoice; Ahmed Khan is a customer.
void _seed() {
  seed();
  store.docs['parties/CU1'] = {..._ahmed.toMap()};
}

/// An invoice of [amountPkr] for Gill Travel. Its id.
Future<String> _raise(num amountPkr, {String number = kInv}) async =>
    (await repo.saveInvoice(
      InvoiceDoc(
        number: number,
        partyType: 'b2b',
        agentId: 'AG1',
        customerName: 'Gill Travel',
        agencyName: 'Gill Travel',
        phone: '0300-7777777',
        dept: 'umrah',
        items: [InvoiceItem(title: 'Umrah package x 2', unitPkr: amountPkr)],
        paymentMethod: 'Bank Transfer',
        createdAt: DateTime.utc(2026, 12, 19, 5),
      ),
    )).id;

/// One payment: [on] is each invoice and its share, [onAccount] what stays
/// on the account. [copies] are the invoices as the window had them, when
/// they have changed since.
Future<List<InvoiceDoc>> _pay({
  Map<String, num> on = const {},
  Map<String, InvoiceDoc> copies = const {},
  num onAccount = 0,
  Party account = gill,
  String group = _crv,
  String method = 'Bank Transfer',
  String? into,
  DateTime? paidAt,
  String reference = 'HBL-9',
  String payer = '',
  String remarks = '',
  String currency = 'PKR',
  double fxRate = 0,
  num? received,
  AdminRepo? by,
}) => (by ?? repo).recordCombinedPayment(
  [
    for (final e in on.entries)
      (invoice: copies[e.key] ?? inv(e.key), amountPkr: e.value),
  ],
  group: group,
  method: method,
  accountId: into,
  paidAt: paidAt ?? _day,
  reference: reference,
  payerName: payer,
  remarks: remarks,
  currency: currency,
  fxRate: fxRate,
  receivedPkr: received ?? on.values.fold<num>(0, (a, b) => a + b) + onAccount,
  onAccount: onAccount > 0 ? (account: account, amountPkr: onAccount) : null,
);

/// What a payment moves: the bank, the till, the receivable, and what the
/// account owes.
typedef _Books = ({num bank, num till, num receivable, num owes});

_Books _books([Party party = gill]) {
  num side(bool Function(String id) of) => txns()
      .where(isLiveTxn)
      .fold<num>(
        0,
        (s, t) =>
            s +
            (of(t.debitAccountId) ? t.amountPkr : 0) -
            (of(t.creditAccountId) ? t.amountPkr : 0),
      );
  return (
    bank: side((id) => id == 'bank'),
    till: side((id) => id == 'cash'),
    receivable: side(isReceivableControl),
    owes: partyBalance(party, txns()),
  );
}

/// The money invariant: since [was], the money accounts took in exactly
/// [bank] and [till], and the receivable and the account's balance went down
/// by the same money.
void _moved(_Books was, {num bank = 0, num till = 0, Party party = gill}) {
  final now = _books(party);
  expect(
    (
      bank: now.bank - was.bank,
      till: now.till - was.till,
      receivable: was.receivable - now.receivable,
      owes: was.owes - now.owes,
    ),
    (bank: bank, till: till, receivable: bank + till, owes: bank + till),
  );
  final sides = trial();
  expect(sides.debit, sides.credit, reason: 'the books balance');
}

/// The receipt documents, by number.
Map<String, InvoiceDoc> _papers() => {
  for (final e in store.col('invoices'))
    if (e.value['kind'] == 'receipt')
      '${e.value['number']}': inv(e.key.split('/').last),
};

/// The money on account in the ledger: number and amount.
List<String> _onAccount() => [
  for (final t in txns())
    if (t.onAccount && !t.voided) '${t.refNo} ${t.amountPkr}',
]..sort();

/// The words of a refusal; fails when nothing was refused.
Future<String> _said(Future<void> Function() act) async {
  try {
    await act();
  } on StateError catch (e) {
    return e.message;
  }
  fail('nothing was refused');
}

void main() {
  setUpAll(installLedger);
  setUp(_seed);

  group('money that is on no invoice', () {
    test('an account with no invoice at all: one entry and one receipt, both '
        'under the number of the payment', () async {
      final was = _books();
      final made = await _pay(
        onAccount: 80000,
        payer: 'Bilal Ahmed',
        remarks: 'advance for Ramadan',
      );
      _moved(was, bank: 80000);

      final entry = live(_crv).single;
      expect(
        (
          entry.voucher,
          entry.debitAccountId,
          entry.creditAccountId,
          entry.partyId,
          entry.amountPkr,
        ),
        (VoucherType.receipt, 'bank', 'ar', 'AG1', 80000),
      );
      expect((entry.onAccount, entry.moneyOnAccount), (true, true));
      expect((entry.offInvoice, entry.approved), ('', true));
      expect(entry.date.isAtSameMomentAs(_day), isTrue);
      expect(
        entry.description,
        'AUTO · Payment on account — Gill Travel via Bank Transfer · '
        'Receipt $_crv · Ref: HBL-9 · Paid by Bilal Ahmed',
      );
      final stored = store.docs['finTxns/${entry.id}']!;
      expect(stored['onAccount'], isTrue);
      expect(stored.containsKey('invoiceId'), isFalse);
      expect(stored.containsKey('currency'), isFalse);

      final paper = _papers().values.single;
      expect(store.docs.containsKey('invoices/$_crv'), isTrue);
      expect(
        (paper.number, paper.kind, paper.onAccount, paper.relatedNumber),
        (_crv, 'receipt', true, null),
      );
      expect(
        (paper.receiptGroup, paper.partyType, paper.agentId),
        (_crv, 'b2b', 'AG1'),
      );
      expect(
        (paper.customerName, paper.agencyName, paper.phone),
        ('Gill Travel', 'Gill Travel', '0300-7777777'),
      );
      expect(paper.items.single.title, 'Payment on account (advance)');
      expect(
        (paper.totalPkr, paper.paidPkr, paper.status),
        (80000, 80000, 'paid'),
      );
      expect(
        paper.notes,
        'Ref: HBL-9 · Paid by: Bilal Ahmed · advance for '
        'Ramadan',
      );
      expect(
        (paper.payerName, paper.paymentMethod, paper.createdBy),
        ('Bilal Ahmed', 'Bank Transfer', accountsMember.email),
      );
      expect(paper.paidAt!.isAtSameMomentAs(_day), isTrue);
      expect([for (final r in made) r.number], [_crv]);
    });

    test('what is not known is left out of the words', () async {
      await _pay(onAccount: 5000, method: 'Cash', reference: '');
      final entry = live(_crv).single;
      expect(entry.debitAccountId, 'cash');
      expect(
        entry.description,
        'AUTO · Payment on account — Gill Travel via Cash · Receipt $_crv',
      );
      expect(_papers()[_crv]!.notes, '');
    });

    test('into the money account that was chosen', () async {
      final was = _books();
      await _pay(onAccount: 5000, into: 'cash');
      _moved(was, till: 5000);
      expect(live(_crv).single.debitAccountId, 'cash');
    });

    test('every invoice is at zero', () async {
      final id = await _raise(300000);
      await repo.recordInvoicePayment(
        inv(id),
        amountPkr: 300000,
        method: 'Bank Transfer',
        paidAt: _day,
        reference: 'HBL-1',
      );
      final was = _books();
      expect(was.owes, 0);
      await _pay(onAccount: 40000);
      _moved(was, bank: 40000);
      expect(statement(), -40000, reason: 'an advance');
      expect(inv(id).paidPkr, 300000);
    });

    test('an invoice is open and the money is not for it', () async {
      final id = await _raise(300000);
      final was = _books();
      await _pay(onAccount: 40000);
      _moved(was, bank: 40000);
      expect((inv(id).paidPkr, inv(id).status), (0, 'unpaid'));
      expect(statement(), 260000);
    });

    test('nothing is received: nothing to post', () async {
      final before = Map.of(store.docs);
      expect(await _said(() => _pay()), 'Nothing to post.');
      expect(store.docs, before);
    });
  });

  group('one payment on invoices and on account', () {
    late String first, second;
    setUp(() async {
      _seed();
      first = await _raise(50000);
      second = await _raise(300000, number: _two);
    });

    test('more than the invoice owes: the invoice is paid, the rest stays on '
        'the account, one number for both', () async {
      final was = _books();
      final made = await _pay(on: {first: 50000}, onAccount: 30000);
      _moved(was, bank: 80000);
      expect((inv(first).paidPkr, inv(first).status), (50000, 'paid'));
      expect(inv(second).paidPkr, 0);
      expect(_onAccount(), ['$_crv 30000']);
      expect(
        [for (final r in made) (r.relatedNumber, r.paidPkr)],
        [(kInv, 50000), (null, 30000)],
      );
      expect({for (final r in made) r.receiptGroup}, {_crv});
      expect(
        live(_crv).single.description,
        'AUTO · Payment on account — Gill Travel via Bank Transfer · '
        'Receipt $_crv · Ref: HBL-9',
      );
      // Its paper says it is one of the parts, as the shares' papers do.
      expect(_papers()[_crv]!.notes, 'Combined receipt $_crv · Ref: HBL-9');
    });

    test('one invoice of two', () async {
      final was = _books();
      await _pay(on: {second: 20000}, onAccount: 15000);
      _moved(was, bank: 35000);
      expect((inv(first).paidPkr, inv(second).paidPkr), (0, 20000));
      expect(_onAccount(), ['$_crv 15000']);
    });

    test('a payment with nothing on account is as it always was', () async {
      final was = _books();
      await _pay(on: {first: 50000, second: 60000});
      _moved(was, bank: 110000);
      expect(_onAccount(), isEmpty);
      expect(live(_crv), isEmpty);
      expect(_papers().containsKey(_crv), isFalse);
      for (final r in _papers().values) {
        expect(store.docs['invoices/${r.id}']!.containsKey('onAccount'), false);
      }
    });

    test('told once, in the history and the log, with "on account" where '
        'there is no invoice', () async {
      final server = FakeServer();
      final copies = {first: inv(first)};
      for (var press = 1; press <= 2; press++) {
        await server.run(
          () => _pay(
            on: {first: 50000},
            copies: copies,
            onAccount: 30000,
            payer: 'Bilal',
          ),
        );
      }
      await pumpEventQueue();
      expect(
        [
          for (final h in server.history)
            (h['number'], h['kind'], h['action'], h['note']),
        ],
        [
          (
            kInv,
            'invoice',
            'payment',
            'Rs 50,000 received via Bank Transfer, receipt '
                '${_papers().keys.firstWhere((n) => n != _crv)}',
          ),
          (
            _crv,
            'receipt',
            'payment',
            'Rs 30,000 received on account via Bank Transfer, receipt $_crv',
          ),
        ],
      );
      final log = [
        for (final e in store.col('activity'))
          if (e.value['action'] == 'payment') '${e.value['summary']}',
      ];
      expect(
        log.last,
        'Combined receipt $_crv: PKR 80000 (Bank Transfer) over 1 invoice '
        'and on account — $kInv PKR 50000, on account PKR 30000',
      );
    });

    test('where a payment went, in the bell\'s words', () {
      expect(paymentWentText(2), 'over 2 invoices');
      expect(
        paymentWentText(1, onAccount: true),
        'over 1 invoice and on account',
      );
      expect(paymentWentText(0, onAccount: true), 'on account');
      expect(
        paymentBellText('Gill Travel', 80000, 'Cash', went: 'on account'),
        'Gill Travel · PKR 80000 via Cash on account',
      );
      expect(
        paymentBellText('Gill Travel', 80000, 'Cash', waits: true),
        'Gill Travel · PKR 80000 via Cash · waits for approval',
      );
    });

    test('told when all of it is on account', () async {
      final server = FakeServer();
      await server.run(() => _pay(onAccount: 30000));
      await pumpEventQueue();
      expect(
        server.history.single['note'],
        'Rs 30,000 received on account via Bank Transfer, receipt $_crv',
      );
      expect(
        store.col('activity').last.value['summary'],
        'Payment on account $_crv: PKR 30000 (Bank Transfer) — Gill Travel',
      );
    });
  });

  group('whose account', () {
    test('a customer of the master (B2C)', () async {
      final was = _books(_ahmed);
      await _pay(onAccount: 25000, account: _ahmed);
      _moved(was, bank: 25000, party: _ahmed);
      final paper = _papers()[_crv]!;
      expect(
        (paper.partyType, paper.agentId, paper.agencyName),
        ('b2c', '', ''),
      );
      expect(
        (paper.customerName, paper.phone, paper.email),
        ('Ahmed Khan', '0301-5550101', 'ahmed.khan@example.test'),
      );
      expect(live(_crv).single.partyId, 'CU1');
    });

    test('a customer without a saved account is found by phone, however it '
        'is written, then by name', () async {
      final was = _books(_ahmed);
      await _pay(
        onAccount: 25000,
        account: const Party(name: 'A. Khan', phone: '+92 301 555 0101'),
      );
      _moved(was, bank: 25000, party: _ahmed);
      await _pay(
        onAccount: 5000,
        group: '$_crv-b',
        account: const Party(name: ' ahmed  khan '),
      );
      _moved(was, bank: 30000, party: _ahmed);
      expect(store.col('parties'), hasLength(2), reason: 'none was opened');
    });

    test('one nobody has saved yet is opened in the same step, once', () async {
      const sara = Party(name: 'Sara Malik', phone: '0333-1234567');
      // The step fails: no account is left behind with nothing on it.
      store.writeFails = (p) => p.startsWith('invoices/');
      await expectLater(
        _pay(onAccount: 25000, account: sara),
        throwsA(isA<CombinedPaymentStopped>()),
      );
      store.writeFails = null;
      expect(store.col('parties'), hasLength(2));
      expect(txns(), isEmpty);

      await _pay(onAccount: 25000, account: sara);
      await _pay(onAccount: 25000, account: sara);
      final opened = [
        for (final e in store.col('parties'))
          if (e.value['name'] == 'Sara Malik') e,
      ].single;
      expect(
        (opened.value['type'], opened.value['phoneKey']),
        ('customer', '3331234567'),
      );
      final entry = live(_crv).single;
      expect(entry.partyId, opened.key.split('/').last);
      expect((entry.amountPkr, bank()), (25000, 25000));
    });

    test('an account that was deleted takes nothing, and no share of the '
        'payment is posted first', () async {
      final id = await _raise(50000);
      final before = Map.of(store.docs);
      expect(
        await _said(
          () => _pay(
            on: {id: 50000},
            onAccount: 30000,
            account: const Party(id: 'AG9', name: 'Noor Tours', type: 'agent'),
          ),
        ),
        'The account of Noor Tours was deleted. Nothing was posted. Close '
        'this window, open it again and choose the account.',
      );
      expect(store.docs, before);
    });

    test('deleted in the very moment of posting: nothing is written', () async {
      final doc = 'finTxns/${autoVoucherDocId(_crv, VoucherType.receipt)}';
      store.onRead = (p) {
        if (p == doc) store.docs.remove('parties/AG1');
      };
      expect(
        await _said(() => _pay(onAccount: 30000)),
        contains('The account of Gill Travel was deleted'),
      );
      store.onRead = null;
      expect(txns(), isEmpty);
      expect(_papers(), isEmpty);
    });
  });

  test('riyals received: the entry and the receipt keep the riyals and the '
      'rate, the books take the rupees', () async {
    final id = await _raise(30000);
    final was = _books();
    expect(
      await _said(
        () =>
            _pay(on: {id: 30400}, onAccount: 7600, currency: 'SAR', fxRate: 76),
      ),
      contains('more than the amount outstanding'),
    );
    expect(_onAccount(), isEmpty, reason: 'one part refused stops them all');
    await _pay(on: {id: 22800}, onAccount: 15200, currency: 'SAR', fxRate: 76);
    _moved(was, bank: 38000);
    final entry = live(_crv).single;
    expect((entry.currency, entry.fxRate, entry.amountFx), ('SAR', 76, 200));
    expect(entry.agreesWithItsRate, isTrue);
    expect(
      entry.description,
      startsWith(
        'AUTO · Payment on account — Gill Travel via Bank Transfer · SAR 200 '
        'at 76',
      ),
    );
    final paper = _papers()[_crv]!;
    expect(
      (paper.currency, paper.totalFx, paper.fxRateValue, paper.rateSource),
      ('SAR', 200, 76, 'daily'),
    );
    expect(
      paper.items.single.title,
      startsWith('Payment on account (advance): SAR 200 at 76'),
    );
  });

  test('a login without the approve right: it waits, and counts once it is '
      'approved', () async {
    final was = _books();
    await _pay(onAccount: 80000, by: _posting);
    final entry = live(_crv).single;
    expect(entry.approved, isFalse);
    _moved(was);
    expect(excessSources(gill, txns()), isEmpty);
    expect(waitingApprovalOf(gill, txns()).single.refNo, _crv);
    // Pressed again it is still the same payment.
    await _pay(onAccount: 80000, by: _posting);
    expect(live(_crv), hasLength(1));
    await repo.saveDoc('finTxns', entry.id, {'approved': true});
    _moved(was, bank: 80000);
    expect(excessTotalPkr(gill, txns()), 80000);
  });

  group('pressing again never posts twice (R11)', () {
    test('the same payment sent twice, one after the other', () async {
      final id = await _raise(50000);
      final was = _books();
      final copies = {id: inv(id)};
      final one = await _pay(on: {id: 50000}, onAccount: 30000);
      final again = await _pay(
        on: {id: 50000},
        copies: copies,
        onAccount: 30000,
      );
      _moved(was, bank: 80000);
      expect(_onAccount(), ['$_crv 30000']);
      expect(
        [for (final r in again) r.number],
        [for (final r in one) r.number],
      );
    });

    test('and at the same moment', () async {
      final was = _books();
      final both = await Future.wait([
        _pay(onAccount: 80000),
        _pay(onAccount: 80000),
      ]);
      _moved(was, bank: 80000);
      expect(_onAccount(), ['$_crv 80000']);
      expect(_papers().keys, [_crv]);
      expect([for (final r in both) r.single.number], [_crv, _crv]);
    });

    test('another amount, account, day or reference under the number the same '
        'login has posted is no second payment: refused in words', () async {
      await _pay(onAccount: 30000);
      final before = Map.of(store.docs);
      for (final act in [
        () => _pay(onAccount: 40000, received: 90000),
        () => _pay(onAccount: 30000, account: _ahmed, received: 90000),
        () => _pay(onAccount: 30000, reference: 'HBL-10', received: 90000),
        () => _pay(onAccount: 30000, into: 'cash', received: 90000),
        () => _pay(
          onAccount: 30000,
          paidAt: DateTime(2026, 12, 21),
          received: 90000,
        ),
      ]) {
        expect(
          await _said(act),
          'Rs 30,000 is already posted on account of Gill Travel (receipt '
          '$_crv) from the last time Post was pressed, and what is typed now '
          'differs from it. Nothing was posted this time. Close this window, '
          'open it again and post only what is still missing.',
        );
      }
      expect(store.docs, before);
    });

    test('what the number holds on account counts: the same money is not '
        'posted on an invoice as well', () async {
      final id = await _raise(50000);
      await _pay(onAccount: 30000);
      final before = Map.of(store.docs);
      expect(
        await _said(() => _pay(on: {id: 30000}, received: 30000)),
        'Rs 30,000 of receipt $_crv is already posted on account. With the '
        'Rs 30,000 sent now it would be more than the Rs 30,000 received, so '
        'nothing was posted this time. Close this window, open it again and '
        'post only what is not posted yet.',
      );
      expect(store.docs, before);
    });

    test('nor the money of an invoice on account as well', () async {
      final id = await _raise(50000);
      await _pay(on: {id: 50000});
      final before = Map.of(store.docs);
      expect(
        await _said(() => _pay(onAccount: 50000)),
        startsWith(
          'Rs 50,000 of receipt $_crv is already posted on $kInv. With the '
          'Rs 50,000 sent now it would be more than the Rs 50,000 received',
        ),
      );
      expect(store.docs, before);
    });
  });

  group('the connection fails', () {
    late String id;
    setUp(() async {
      _seed();
      id = await _raise(50000);
    });

    test('before anything is posted: nothing is, and the same payment sent '
        'again posts all of it', () async {
      final was = _books();
      store.writeFails = (p) => p.startsWith('finTxns/');
      await expectLater(
        _pay(on: {id: 50000}, onAccount: 30000),
        throwsA(
          isA<CombinedPaymentStopped>()
              .having((e) => e.posted, 'posted', isEmpty)
              .having(
                (e) => e.message,
                'message',
                startsWith(
                  'Rs 80,000 is not posted yet: the connection '
                  'failed at $kInv.',
                ),
              ),
        ),
      );
      _moved(was);
      expect(_papers(), isEmpty);
      store.writeFails = null;
      await _pay(on: {id: 50000}, onAccount: 30000);
      _moved(was, bank: 80000);
    });

    for (final where in ['the entry', 'the receipt']) {
      test('between the parts, at $where of the money on account: the share '
          'stands, the rest is not posted at all, and sent again only the '
          'rest is', () async {
        final was = _books();
        final copies = {id: inv(id)};
        final doc = autoVoucherDocId(_crv, VoucherType.receipt);
        store.writeFails = (p) =>
            p == (where == 'the entry' ? 'finTxns/$doc' : 'invoices/$_crv');
        await expectLater(
          _pay(on: {id: 50000}, onAccount: 30000),
          throwsA(
            isA<CombinedPaymentStopped>()
                .having((e) => e.posted.single.relatedNumber, 'posted', kInv)
                .having(
                  (e) => e.message,
                  'message',
                  'Rs 50,000 is posted on $kInv. Rs 30,000 on account is not '
                      'posted yet: the connection failed. Press Post payment '
                      'again; what is posted is not posted twice.',
                ),
          ),
        );
        _moved(was, bank: 50000);
        expect(live(_crv), isEmpty);
        expect(_papers().containsKey(_crv), isFalse);
        store.writeFails = null;
        final server = FakeServer();
        await server.run(
          () => _pay(on: {id: 50000}, copies: copies, onAccount: 30000),
        );
        await pumpEventQueue();
        _moved(was, bank: 80000);
        expect(_onAccount(), ['$_crv 30000']);
        expect(server.history.single['number'], _crv);
      });
    }

    test(
      'after the last part, its answer lost: it is not posted again',
      () async {
        final was = _books();
        var lost = 0;
        store.answerLost = (paths, transaction) =>
            paths.contains('invoices/$_crv') && lost++ == 0;
        await _pay(on: {id: 50000}, onAccount: 30000);
        expect(lost, greaterThan(0));
        _moved(was, bank: 80000);
        expect(_onAccount(), ['$_crv 30000']);
      },
    );

    test(
      'and the answer never comes: sent again it is found, posted once',
      () async {
        final was = _books();
        store.answerLost = (paths, transaction) =>
            paths.contains('invoices/$_crv');
        // The step ran, was run again and found its own work.
        await _pay(onAccount: 30000).catchError((Object e) {
          expect(e, isA<CombinedPaymentStopped>());
          return const <InvoiceDoc>[];
        });
        store.answerLost = null;
        _moved(was, bank: 30000);
        await _pay(onAccount: 30000);
        _moved(was, bank: 30000);
        expect(_papers().keys, [_crv]);
      },
    );

    test('the books cannot be read: nothing is posted', () async {
      final before = Map.of(store.docs);
      store.readFails = (p) => p == 'finTxns';
      await expectLater(
        _pay(onAccount: 30000),
        throwsA(isA<FirebaseException>()),
      );
      store.readFails = null;
      expect(store.docs, before);
    });
  });

  group('two desks in one second', () {
    /// The number of each payment, and the parts under it: what an entry's
    /// words, its paper and the number of money on account say, all the same.
    Map<String, List<num>> payments() {
      final out = <String, List<num>>{};
      for (final paper in _papers().values) {
        final entry = live(paper.number).single;
        expect(
          entry.description,
          contains(' · Receipt ${paper.receiptGroup} '),
        );
        if (paper.onAccount) expect(paper.number, paper.receiptGroup);
        (out[paper.receiptGroup] ??= []).add(entry.amountPkr);
      }
      return {for (final e in out.entries) e.key: e.value..sort()};
    }

    test('somebody else holds the number: the next free one, and each desk '
        'pressed again posts nothing more', () async {
      final was = _books();
      await _pay(onAccount: 30000, by: _nida);
      final mine = await _pay(onAccount: 40000);
      final third = await _pay(onAccount: 50000, by: _bilal);
      _moved(was, bank: 120000);
      expect(_onAccount(), ['$_crv 30000', '$_crv-2 40000', '$_crv-3 50000']);
      expect((mine.single.number, third.single.number), ('$_crv-2', '$_crv-3'));
      expect(payments(), {
        _crv: [30000],
        '$_crv-2': [40000],
        '$_crv-3': [50000],
      });
      expect(store.docs.containsKey('invoices/$_crv-2'), isTrue);

      await _pay(onAccount: 30000, by: _nida);
      await _pay(onAccount: 40000);
      await _pay(onAccount: 50000, by: _bilal);
      _moved(was, bank: 120000);
    });

    test('the whole payment has one number of its own, its shares too: what '
        'the ledger gathers by it is never two payments', () async {
      final one = await _raise(50000);
      final two = await _raise(300000, number: _two);
      final copies = {two: inv(two)};
      final was = _books();
      await _pay(on: {one: 50000}, onAccount: 10000, by: _nida);
      // Shares alone, and shares with money on account.
      await _pay(on: {two: 60000});
      await _pay(on: {two: 70000}, onAccount: 20000, by: _bilal);
      _moved(was, bank: 210000);
      expect(payments(), {
        _crv: [10000, 50000],
        '$_crv-2': [60000],
        '$_crv-3': [20000, 70000],
      });
      expect(
        _papers()['$_crv-3']!.notes,
        startsWith('Combined receipt $_crv-3'),
      );
      // The same press again is found under the number it was given.
      await _pay(on: {two: 60000}, copies: copies);
      _moved(was, bank: 210000);
    });

    test(
      'a payment that stopped half-way goes on under its own number',
      () async {
        final one = await _raise(50000);
        final copies = {one: inv(one)};
        final was = _books();
        await _pay(onAccount: 30000, by: _nida);
        store.writeFails = (p) => p == 'invoices/$_crv-2';
        await expectLater(
          _pay(on: {one: 50000}, onAccount: 20000),
          throwsA(isA<CombinedPaymentStopped>()),
        );
        store.writeFails = null;
        await _pay(on: {one: 50000}, copies: copies, onAccount: 20000);
        _moved(was, bank: 100000);
        expect(payments(), {
          _crv: [30000],
          '$_crv-2': [20000, 50000],
        });
      },
    );

    test('the same words and the same amount, at the same moment: two '
        'payments', () async {
      final was = _books();
      await Future.wait([
        _pay(onAccount: 30000, by: _nida),
        _pay(onAccount: 30000),
        _pay(onAccount: 30000, by: _bilal),
      ]);
      _moved(was, bank: 90000);
      expect(_onAccount(), ['$_crv 30000', '$_crv-2 30000', '$_crv-3 30000']);
      expect(payments().keys, unorderedEquals([_crv, '$_crv-2', '$_crv-3']));
      expect(
        {for (final t in txns()) t.createdBy},
        {accountsMember.email, 'nida@example.test', 'bilal@example.test'},
      );
    });

    test('taken between the look-up and the step', () async {
      final was = _books();
      final doc = 'finTxns/${autoVoucherDocId(_crv, VoucherType.receipt)}';
      var done = false;
      store.onRead = (p) {
        if (p != doc || done) return;
        done = true;
        store.docs[doc] = FinTxn(
          voucher: VoucherType.receipt,
          date: _day,
          debitAccountId: 'bank',
          creditAccountId: 'ar',
          amountPkr: 1000,
          partyId: 'CU1',
          onAccount: true,
          description: 'AUTO · Payment on account — Ahmed Khan via Cash',
          refNo: _crv,
          createdBy: 'nida@example.test',
        ).toMap();
      };
      await _pay(onAccount: 40000);
      expect(done, isTrue);
      final now = _books();
      expect(
        (now.bank - was.bank, was.owes - now.owes),
        (41000, 40000),
        reason: 'the other desk took Rs 1,000 of its own',
      );
      expect(_onAccount(), ['$_crv 1000', '$_crv-2 40000']);
      expect(_papers()['$_crv-2']!.receiptGroup, '$_crv-2');
    });

    test('a number somebody voided is not used again', () async {
      await _pay(onAccount: 30000, by: _nida);
      await repo.saveDoc('finTxns', live(_crv).single.id, {'voided': true});
      final was = _books();
      await _pay(onAccount: 40000);
      _moved(was, bank: 40000);
      expect(_onAccount(), ['$_crv-2 40000']);
    });
  });

  group('refused in words before anything is written', () {
    test('a day of a closed month, for the CEO too', () async {
      final id = await _raise(50000);
      store.docs['settings/books'] = {
        'closedUntilIso': DateTime(2026, 12).toUtc().toIso8601String(),
      };
      final before = Map.of(store.docs);
      for (final by in [repo, _ceo]) {
        expect(
          await _said(
            () => _pay(
              on: {id: 50000},
              onAccount: 30000,
              paidAt: DateTime(2026, 11, 20),
              by: by,
            ),
          ),
          'Not recorded: November 2026 is closed. Ask the CEO to reopen the '
          'month.',
        );
      }
      expect(store.docs, before);
    });

    test('a login that posts to the ledger but may not make receipts, or not '
        'see them', () async {
      final before = Map.of(store.docs);
      for (final (ticks, lacks) in [
        (
          {'accounts.desk': true, 'transport.view': true},
          'Create invoices & receipts',
        ),
        (
          {'accounts.view': true, 'invoices.view': true},
          'Create invoices & receipts',
        ),
        ({'accounts.view': true, 'invoices.create': true}, 'View documents'),
      ]) {
        final desk = AdminRepo(
          StaffMember(
            email: 'desk@example.test',
            name: 'Omar Farooq',
            department: ticks.containsKey('accounts.desk')
                ? Department.transport
                : Department.accounts,
            perms: ticks,
          ),
        );
        expect(
          await _said(() => _pay(onAccount: 30000, by: desk)),
          'A payment here makes a receipt, and your login has no tick for '
          '"$lacks". Post the money under Vouchers › New Voucher › Customer '
          'Receipt, or ask the CEO for the tick.',
        );
      }
      expect(store.docs, before);
      // The ticks of the desk are enough.
      final desk = AdminRepo(
        const StaffMember(
          email: 'desk@example.test',
          name: 'Omar Farooq',
          department: Department.transport,
          perms: {
            'accounts.desk': true,
            'invoices.view': true,
            'invoices.create': true,
          },
        ),
      );
      await _pay(onAccount: 30000, by: desk);
      expect(_onAccount(), ['$_crv 30000']);
    });

    test('its own entry under the number was voided', () async {
      final id = await _raise(50000);
      await _pay(onAccount: 30000);
      await repo.saveDoc('finTxns', live(_crv).single.id, {'voided': true});
      final before = Map.of(store.docs);
      expect(
        await _said(() => _pay(on: {id: 50000}, onAccount: 30000)),
        '$_crv is a voided receipt. Nothing was posted. Close this '
        'window, open it again and record the payment once more.',
      );
      expect(store.docs, before);
    });

    test(
      'one of the invoices was cancelled: nothing on account either',
      () async {
        final id = await _raise(50000);
        final copy = inv(id);
        store.docs['invoices/$id']!['status'] = 'cancelled';
        final before = Map.of(store.docs);
        expect(
          await _said(
            () => repo.recordCombinedPayment(
              [(invoice: copy, amountPkr: 20000)],
              group: _crv,
              method: 'Bank Transfer',
              paidAt: _day,
              reference: 'HBL-9',
              receivedPkr: 50000,
              onAccount: (account: gill, amountPkr: 30000),
            ),
          ),
          contains('This invoice is cancelled'),
        );
        expect(store.docs, before);
      },
    );
  });

  group('afterwards', () {
    late String id;

    /// Rs 80,000 on account of Gill Travel, and an open invoice of
    /// Rs 300,000.
    setUp(() async {
      _seed();
      id = await _raise(300000);
      await _pay(onAccount: 80000);
    });
    FinTxn entry() => txns().firstWhere((t) => t.refNo == _crv);
    InvoiceDoc paper() => _papers()[_crv]!;

    test('Excess Amount offers it, applies it and takes it off; nothing is '
        'posted by either', () async {
      final was = _books();
      expect(
        [
          for (final s in excessSources(gill, txns()))
            (s.txn.refNo, s.remainingPkr),
        ],
        [(_crv, 80000)],
      );
      expect(excessLabel(entry()), 'Customer Receipt');
      await repo.allocateExcessAmount(
        txn: entry(),
        invoice: inv(id),
        amountPkr: 50000,
      );
      _moved(was);
      expect((inv(id).paidPkr, inv(id).status), (50000, 'partial'));
      expect(excessTotalPkr(gill, txns()), 30000);
      // The rest is offered, and no more than that.
      await expectLater(
        repo.allocateExcessAmount(
          txn: entry(),
          invoice: inv(id),
          amountPkr: 40000,
        ),
        throwsA(isA<StateError>()),
      );
      await repo.takeOffExcessAllocation(txn: entry(), invoice: inv(id));
      _moved(was);
      expect((inv(id).paidPkr, inv(id).status), (0, 'unpaid'));
      expect(excessTotalPkr(gill, txns()), 80000);
    });

    test('a save of the invoice it is applied to posts no advance', () async {
      await repo.allocateExcessAmount(
        txn: entry(),
        invoice: inv(id),
        amountPkr: 80000,
      );
      final was = _books();
      await resave(id);
      _moved(was);
      expect(inv(id).paidPkr, 80000);
      expect(live(kAdv), isEmpty);
    });

    test('voided and brought back in Vouchers', () async {
      final was = _books();
      await repo.saveDoc('finTxns', entry().id, {'voided': true});
      _moved(was, bank: -80000);
      expect(excessSources(gill, txns()), isEmpty);
      await repo.saveDoc('finTxns', entry().id, {'voided': false});
      _moved(was);
      expect(excessTotalPkr(gill, txns()), 80000);
    });

    test('neither voided nor deleted, nor another amount, while it is on an '
        'invoice', () async {
      await repo.allocateExcessAmount(
        txn: entry(),
        invoice: inv(id),
        amountPkr: 50000,
      );
      final before = Map.of(store.docs);
      expect(
        await _said(
          () => repo.saveDoc('finTxns', entry().id, {'voided': true}),
        ),
        startsWith(
          '$_crv cannot be voided yet: Rs 50,000 of it is applied to '
          'invoice $kInv with Excess Amount.',
        ),
      );
      expect(
        await _said(() => _ceo.deleteInvoiceDoc(paper())),
        startsWith('$_crv cannot be deleted yet: Rs 50,000 of it is applied'),
      );
      expect(
        await _said(
          () => repo.editReceipt(
            paper(),
            amountPkr: 90000,
            method: 'Bank Transfer',
            paidAt: _day,
            reference: 'HBL-9',
          ),
        ),
        allOf(
          startsWith('The amount cannot change yet: Rs 50,000 of $_crv'),
          contains(
            'The method, the date and the reference can still be '
            'changed.',
          ),
        ),
      );
      expect(store.docs, before);
      await repo.editReceipt(
        paper(),
        amountPkr: 80000,
        method: 'Bank Transfer',
        paidAt: DateTime(2026, 12, 21),
        reference: 'HBL-90',
      );
      expect(entry().allocatedToInvoicesPkr, 50000);
      expect(entry().description, contains(' · Ref: HBL-90'));
    });

    test('corrected: any amount, another method and account, day and '
        'reference; the entry and the receipt together', () async {
      final was = _books();
      final server = FakeServer();
      await server.run(
        () => repo.editReceipt(
          paper(),
          amountPkr: 1000000,
          method: 'Cash',
          paidAt: DateTime(2026, 12, 21),
          reference: 'SLIP-4',
        ),
      );
      _moved(was, bank: -80000, till: 1000000);
      expect(entry().onAccount, isTrue);
      expect(entry().partyId, 'AG1');
      expect(
        entry().description,
        'AUTO · Payment on account — Gill Travel via Cash · Receipt $_crv · '
        'Ref: SLIP-4',
      );
      expect(paper().onAccount, isTrue);
      expect(paper().items.single.title, 'Payment on account (advance)');
      expect(
        (paper().paidPkr, paper().totalPkr, paper().paymentMethod),
        (1000000, 1000000, 'Cash'),
      );
      expect(paper().notes, 'Ref: SLIP-4');
      expect(inv(id).paidPkr, 0, reason: 'no invoice is touched');
      await pumpEventQueue();
      expect(
        [for (final h in server.history) (h['recordId'], h['kind'])],
        [(_crv, 'receipt')],
      );
    });

    test('corrected riyals follow the rate they were taken at', () async {
      _seed();
      await _pay(onAccount: 38000, currency: 'SAR', fxRate: 76);
      await repo.editReceipt(
        paper(),
        amountPkr: 45600,
        method: 'Bank Transfer',
        paidAt: _day,
        reference: 'HBL-9',
      );
      expect((entry().amountPkr, entry().amountFx), (45600, 600));
      expect(entry().agreesWithItsRate, isTrue);
      expect(entry().description, contains(' · SAR 600 at 76'));
      expect(
        paper().items.single.title,
        startsWith('Payment on account (advance): SAR 600 at 76'),
      );
      expect((paper().paidPkr, paper().totalFx), (45600, 600));
    });

    test('deleted by the CEO: the entry and the receipt go together, off the '
        'account', () async {
      expect(
        receiptDeleteWords(paper()),
        'This is permanent. The receipt and its entry in the ledger are '
        'removed together, and the money is off the account.',
      );
      final was = _books();
      expect(await _ceo.deleteInvoiceDoc(paper()), 1);
      _moved(was, bank: -80000);
      expect(live(_crv), isEmpty);
      expect(_papers(), isEmpty);
      expect(inv(id).paidPkr, 0);
    });

    test('an invoice it paid is cancelled with a refund: it goes back from '
        'the account it came into, and is not offered twice', () async {
      await repo.allocateExcessAmount(
        txn: entry(),
        invoice: inv(id),
        amountPkr: 80000,
      );
      await repo.cancelInvoiceDoc(inv(id), refund: true, refundPkr: 80000);
      expect((bank(), statement()), (0, 0));
      expect(excessTotalPkr(gill, txns()), 0);
      expect(
        await _said(() => _ceo.deleteInvoiceDoc(paper())),
        contains('was paid back'),
      );
    });

    test('the statement, the ledger and the ageing count it once, on no '
        'invoice', () async {
      final byNumber = {kInv: inv(id)};
      expect(statementInvoiceNo(entry(), byNumber), '');
      expect(statementPayRef(entry()), '$_crv · HBL-9');
      expect(ledgerInvoiceOf(entry()), isNull);
      expect(statement(), 220000);
      final party = buildPartyLedger(txns: txns(), party: gill);
      expect(party.closing, 220000);
      expect(party.credit, 80000);
      expect(partyAging(gill, txns(), DateTime(2026, 12, 31)), [
        220000,
        0,
        0,
        0,
      ]);
    });

    test(
      'an advance alone ages nothing and stands in the account\'s favour',
      () async {
        _seed();
        await _pay(onAccount: 80000);
        expect(statement(), -80000);
        expect(partyAging(gill, txns(), DateTime(2026, 12, 31)), [0, 0, 0, 0]);
      },
    );

    test('it is not taken for money of an invoice by anything that sorts '
        'receipts under invoices', () async {
      expect(isOnAccount(store.docs['finTxns/${entry().id}']!), isTrue);
      expect(
        entryBelongsToAnotherInvoice(store.docs['finTxns/${entry().id}']!, id),
        isTrue,
      );
      final own = ownMoneyOf(kInv, txns());
      expect((own.receiptsPkr, own.advancePkr), (0, 0));
      expect(
        alreadyPostedText([paper()], reference: 'HBL-9', method: ''),
        contains('is already on the account of Gill Travel (receipt $_crv)'),
      );
    });

    test('nor when what the clerk wrote names an invoice', () async {
      const other = 'MF-CRV-261222-101501';
      await _pay(
        onAccount: 25000,
        group: other,
        reference: 'advance against $kInv',
        remarks: 'Payment against $kInv',
      );
      final entry = txns().firstWhere((t) => t.refNo == other);
      expect(entry.description, contains('advance against $kInv'));
      expect(excessTotalPkr(gill, txns()), 105000);
      expect(ledgerInvoiceOf(entry), isNull);
      expect(statementInvoiceNo(entry, {kInv: inv(id)}), '');
      expect(isOnAccount(store.docs['finTxns/${entry.id}']!), isTrue);
      final own = ownMoneyOf(kInv, txns());
      expect((own.receiptsPkr, own.advancePkr), (0, 0));
      // The invoice is raised and saved as if nothing had come in for it.
      await repo.saveInvoice(
        edited(inv(id), {'phone': '0300-7777778'}),
        existingId: id,
      );
      expect((inv(id).paidPkr, statement()), (0, 195000));
    });
  });
}
