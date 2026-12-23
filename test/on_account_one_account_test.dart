// One payment goes on ONE account. The share of an invoice follows the
// invoice; what stayed on account went on the account the window had chosen,
// and the window looked among the switched-on accounts of its own kind only.
// With the customer's phone on an agent's account as well, or on a double
// that is switched off, the two halves of one payment stood on two accounts:
// both statements were wrong, and the advance could be applied to none of his
// invoices. And the other half of "whose": an older invoice that is spelled
// another way than his account is owed all the same. The console's real
// repository on the in-memory database.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _name = 'Ahmed Khan';
const _phone = '0301-5550101';
const _first = 'MF-INV-261219-0005';

/// His own account, chosen from the list by hand.
const _his = Party(id: 'CU1', name: _name, phone: _phone);

void _party(Party p) => store.docs['parties/${p.id}'] = {...p.toMap()};

/// An invoice through the console's own save: its sale goes on the account
/// the books find.
Future<String> _raise(
  String number,
  num pkr, {
  String name = _name,
  String phone = _phone,
}) async => (await repo.saveInvoice(
  InvoiceDoc(
    number: number,
    partyType: 'b2c',
    customerName: name,
    phone: phone,
    dept: 'umrah',
    items: [InvoiceItem(title: 'Umrah package', unitPkr: pkr)],
    paymentMethod: 'Bank Transfer',
    createdAt: DateTime.utc(2026, 12, 19, 5),
  ),
)).id;

/// The account the sale of an invoice stands on.
String _saleOn(String number) => txns()
    .firstWhere((t) => t.voucher == VoucherType.sale && t.refNo == number)
    .partyId!;

/// The receipts that stand: how much, on whose account, and `+` for the part
/// on account.
List<String> _receipts() => [
  for (final t in txns())
    if (t.voucher == VoucherType.receipt && !t.voided)
      '${t.amountPkr} ${t.partyId}${t.onAccount ? ' +' : ''}',
]..sort();

num _owes(String party) => partyBalance(Party(id: party, name: 'x'), txns());

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  /// The window Receive payment, on the customers' side.
  Future<void> onBooks(
    WidgetTester t,
    Future<void> Function() body, {
    required Future<void> Function() prepare,
    bool Function(InvoiceDoc d)? recent,
  }) async {
    windowSize(t, laptop);
    await FakeServer().run(() async {
      await t.runAsync(() async {
        seed();
        await prepare();
      });
      await t.pumpWidget(
        consoleWindows(
          Consumer(
            builder: (context, ref, _) {
              ref.watch(invoicesProvider);
              ref.watch(finTxnsProvider);
              return Center(
                child: FilledButton(
                  onPressed: () => showCombinedReceipt(context),
                  child: const Text('Receive payment'),
                ),
              );
            },
          ),
          recent: recent,
        ),
      );
      await settle(t);
      await press(t, find.widgetWithText(FilledButton, 'Receive payment'));
      await press(t, find.textContaining('Customer').first);
      await body();
      await t.pump(const Duration(seconds: 13));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  Future<void> type(WidgetTester t, String pkr) async {
    await t.enterText(key('combined-amount'), pkr);
    await t.enterText(key('combined-reference'), 'HBL-9');
    await settle(t);
  }

  Future<void> post(WidgetTester t) async {
    await press(t, key('combined-post'));
    await press(t, key('combined-confirm'));
    await settle(t, 20);
    expect(key('combined-post'), findsNothing, reason: 'posted and closed');
  }

  const agent = Party(
    id: 'AG0',
    name: 'Khan Travels',
    type: 'agent',
    phone: _phone,
  );
  const off = Party(id: 'CU0', name: _name, phone: _phone, enabled: false);
  const double = Party(id: 'CU0', name: _name, phone: _phone);

  for (final (what, other) in [
    ('an agent of the same phone', agent),
    ('a switched-off account of the same phone', off),
    ('a second account of the same name and phone', double),
  ]) {
    testWidgets('$what: the invoice, and what stays, are on one account, and '
        'the advance goes on his next invoice', (t) async {
      await onBooks(
        t,
        prepare: () async {
          _party(other);
          _party(_his);
          await _raise(_first, 50000);
        },
        () async {
          expect(_saleOn(_first), other.id, reason: 'the first of that phone');
          final row = find.textContaining('1 unpaid invoice');
          expect(row, findsOneWidget);
          // An agent among the customers is named; a double is not.
          expect(
            find.textContaining('on the account of Khan Travels'),
            other == agent ? findsOneWidget : findsNothing,
          );
          await press(t, row);
          await type(t, '80000');
          await post(t);
          expect(_receipts(), ['30000 ${other.id} +', '50000 ${other.id}']);
        },
      );

      // Excess Amount takes it to his next invoice, and the statements are
      // right: 90,000 sold, 30,000 of it in.
      final next = (await t.runAsync(
        () => _raise('MF-INV-261220-0006', 90000),
      ))!;
      await t.runAsync(
        () => repo.allocateExcessAmount(
          txn: txns().firstWhere((x) => x.onAccount),
          invoice: inv(next),
          amountPkr: 30000,
        ),
      );
      expect(inv(next).paidPkr, 30000);
      expect((_owes(other.id), _owes(_his.id)), (60000, 0));
    });

    testWidgets('$what: kept on account, all of it is where his invoice is', (
      t,
    ) async {
      await onBooks(
        t,
        prepare: () async {
          _party(other);
          _party(_his);
          await _raise(_first, 50000);
        },
        () async {
          await press(t, find.textContaining('1 unpaid invoice'));
          await type(t, '20000');
          await press(t, key('combined-keep-on-account'));
          await post(t);
          expect(_receipts(), ['20000 ${other.id} +']);
        },
      );
    });
  }

  testWidgets('two customers with the phone of one agent: each has his own '
      'line, and his payment is shared over his own invoice', (t) async {
    await onBooks(
      t,
      prepare: () async {
        _party(agent);
        await _raise('MF-INV-261219-0004', 70000, name: 'Bilal Ahmed');
        await _raise(_first, 50000);
      },
      () async {
        expect(_saleOn('MF-INV-261219-0004'), 'AG0');
        expect(_saleOn(_first), 'AG0');
        expect(find.textContaining('1 unpaid invoice'), findsNWidgets(2));
        await press(t, find.text(_name).first);
        // Asked for by the phone, both invoices are found; his alone is his.
        expect(find.byType(Checkbox), findsOneWidget);
        await type(t, '80000');
        await post(t);
        expect(_receipts(), ['30000 AG0 +', '50000 AG0']);
        final paid = {
          for (final e in store.col('invoices'))
            if (e.value['kind'] == 'invoice')
              '${e.value['number']}': e.value['paidPkr'],
        };
        expect(paid, {'MF-INV-261219-0004': 0, _first: 50000});
      },
    );
  });

  testWidgets('his own account, which owes nothing: it is said where the '
      'invoice with his phone stands', (t) async {
    await onBooks(
      t,
      prepare: () async {
        _party(agent);
        _party(_his);
        await _raise(_first, 50000);
      },
      () async {
        await press(t, key('combined-account-p:CU1'));
        expect(
          wordsOf(t),
          contains(
            '$_first with this phone is on the account of Khan Travels. To '
            'pay it, press Change account and choose the line with the '
            'unpaid invoice.',
          ),
        );
      },
    );
  });

  testWidgets('an older invoice spelled another way than his account is '
      'found by its sale, paid first, and the rest stays', (t) async {
    await onBooks(
      t,
      prepare: () async {
        _party(_his);
        await _raise(
          'MF-INV-260901-0007',
          50000,
          name: 'ahmed khan',
          phone: '+92 301 5550101',
        );
      },
      // It is older than the papers on the screens.
      recent: (d) => d.number != 'MF-INV-260901-0007',
      () async {
        expect(_owes(_his.id), 50000);
        await press(t, find.textContaining(_name).first);
        final said = wordsOf(t);
        expect(said, isNot(contains('no unpaid invoice')));
        expect(said, contains('1 unpaid invoice'));
        await type(t, '80000');
        await post(t);
        expect(_receipts(), ['30000 CU1 +', '50000 CU1']);
        expect(_owes(_his.id), -30000);
      },
    );
  });

  group('the repository, whatever account it is given', () {
    const group = 'MF-CRV-261223-10150037';

    Future<List<InvoiceDoc>> pay(
      List<(String, num)> on,
      num rest, {
      Party account = _his,
    }) => repo.recordCombinedPayment(
      [for (final (id, pkr) in on) (invoice: inv(id), amountPkr: pkr)],
      group: group,
      method: 'Bank Transfer',
      paidAt: DateTime(2026, 12, 22),
      reference: 'HBL-9',
      receivedPkr: on.fold<num>(rest, (a, s) => a + s.$2),
      onAccount: rest > 0 ? (account: account, amountPkr: rest) : null,
    );

    test('what stays goes where the shares are', () async {
      seed();
      _party(agent);
      _party(_his);
      final id = await _raise(_first, 50000);
      final made = await pay([(id, 50000)], 30000);
      expect(_receipts(), ['30000 AG0 +', '50000 AG0']);
      expect(made.last.onAccount, isTrue);
    });

    test('invoices of two accounts: refused in words, nothing is posted; '
        'without a rest each share follows its own invoice', () async {
      seed();
      _party(_his);
      _party(noorTours);
      final his = await _raise(_first, 50000);
      final theirs = await secondInvoice();
      final before = Map.of(store.docs);
      await expectLater(
        pay([(his, 50000), (theirs, 10000)], 20000),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(
              startsWith('These invoices are on different accounts: $_first '),
              contains(_name),
              contains('Gill Travel'),
              contains('Nothing was posted.'),
            ),
          ),
        ),
      );
      expect(store.docs, before);
      await pay([(his, 50000), (theirs, 10000)], 0);
      expect(_receipts(), ['10000 AG1', '50000 CU1']);
    });

    test(
      'an agent\'s invoice whose sale was left on the agent before: both '
      'halves are on the agent the invoice names, as its own payments are',
      () async {
        seed();
        _party(noorTours);
        final id = await secondInvoice();
        expect(_saleOn('MF-INV-261220-0002'), 'AG1');
        // A selling desk changed the agent; the server kept the sale.
        store.docs['invoices/$id']!.addAll({
          'agentId': 'AG2',
          'customerName': 'Noor Tours',
          'agencyName': 'Noor Tours',
          'phone': noorTours.phone,
        });
        await pay([(id, 300000)], 20000, account: noorTours);
        expect(_receipts(), ['20000 AG2 +', '300000 AG2']);
      },
    );

    test(
      'a customer nobody has an account for yet gets one, not two',
      () async {
        seed();
        final before = store.col('parties').length;
        // Written by the server or an older console: no sale in the ledger yet.
        store.docs['invoices/late'] = InvoiceDoc(
          number: 'MF-INV-261221-0009',
          partyType: 'b2c',
          customerName: 'Bilal Ahmed',
          phone: '0333-1111111',
          dept: 'umrah',
          items: const [InvoiceItem(title: 'Visa', unitPkr: 50000)],
          createdAt: DateTime.utc(2026, 12, 21),
        ).toMap();
        await pay(
          [('late', 50000)],
          30000,
          account: const Party(
            id: '',
            name: 'Bilal Ahmed',
            phone: '0333-1111111',
          ),
        );
        expect(store.col('parties'), hasLength(before + 1));
        final id = store
            .col('parties')
            .firstWhere((e) => e.value['name'] == 'Bilal Ahmed')
            .key
            .split('/')
            .last;
        expect(_receipts(), ['30000 $id +', '50000 $id']);
      },
    );
  });
}
