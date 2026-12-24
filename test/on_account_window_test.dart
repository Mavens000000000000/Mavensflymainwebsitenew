// Money on account through the window "Receive payment" (owner, 23 Dec
// 2026), over the console's real repository on the in-memory database, at
// the two sizes the staff work at: every account opens the same form, what
// is not shared over the invoices stays on the account, and the money is
// posted once whatever happens. The writer alone is in
// on_account_payment_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _two = 'MF-INV-261220-0002';

/// Two customers of one name, the second with a phone of his own.
const _ahmed = Party(id: 'CU1', name: 'Ahmed Khan', phone: '0301-5550101');
const _ahmed2 = Party(id: 'CU2', name: 'Ahmed Khan', phone: '0302-5550202');

/// The first invoice of Gill Travel, of [amountPkr].
Future<String> _raise(num amountPkr) =>
    secondInvoice(number: kInv, unitPkr: amountPkr);

/// An invoice of Rs [amountPkr] of a customer.
Future<String> _customerInvoice(Party c, num amountPkr) async =>
    (await repo.saveInvoice(
      InvoiceDoc(
        number: 'MF-INV-261220-0101',
        customerName: c.name,
        phone: c.phone,
        dept: 'umrah',
        items: [InvoiceItem(title: 'Umrah package', unitPkr: amountPkr)],
        paymentMethod: 'Bank Transfer',
        createdAt: DateTime.utc(2026, 12, 20, 5),
      ),
    )).id;

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  /// The books as [prepare] makes them, and the button that opens the
  /// window over them.
  Future<void> onBooks(
    WidgetTester t,
    Size size,
    Future<void> Function() body, {
    Future<void> Function()? prepare,
    AdminRepo? writer,
    Books books = const Books(),
  }) async {
    windowSize(t, size);
    await FakeServer().run(() async {
      await t.runAsync(() async {
        seed();
        await prepare?.call();
      });
      await t.pumpWidget(
        consoleWindows(
          Consumer(
            builder: (context, ref, _) {
              // The Invoices screen under the window keeps both loaded.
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
          writer: writer,
          books: books,
        ),
      );
      await settle(t);
      await body();
      store.writeFails = null;
      store.onRead = null;
      store.answerLost = null;
      await t.pump(const Duration(seconds: 11));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  /// Opens the window on the account of [row].
  Future<void> open(WidgetTester t, {String row = 'a:AG1'}) async {
    await press(t, find.widgetWithText(FilledButton, 'Receive payment'));
    if (row.startsWith('p:CU') || row.startsWith('c:')) {
      await press(t, find.text('B2C · Customer payment'));
    }
    await press(t, key('combined-account-$row'));
  }

  Future<void> type(
    WidgetTester t,
    String amount, {
    String reference = 'HBL-22',
  }) async {
    await t.enterText(key('combined-amount'), amount);
    await settle(t);
    await t.enterText(key('combined-reference'), reference);
    await settle(t);
  }

  Future<void> post(WidgetTester t) async {
    await press(t, key('combined-post'));
    await press(t, key('combined-confirm'));
  }

  String words(WidgetTester t, String k) => t.widget<Text>(key(k)).data ?? '';
  String error(WidgetTester t) => words(t, 'entry-shell-error');
  String typed(WidgetTester t, String k) =>
      t.widget<TextField>(key(k)).controller!.text;
  String onAccount(WidgetTester t) => words(t, 'combined-on-account-amount');
  Iterable<InvoiceDoc> papers() => [
    for (final e in store.col('invoices'))
      if (e.value['kind'] == 'receipt') inv(e.key.split('/').last),
  ];
  String group() => {for (final p in papers()) p.receiptGroup}.single;
  List<(num, String)> onAccountEntries() => [
    for (final t in txns())
      if (t.onAccount && !t.voided) (t.amountPkr, t.partyId ?? ''),
  ];

  const stays =
      'What is not shared over the invoices stays on the account. It can be '
      'applied to an invoice later with Excess Amount.';

  for (final (where, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets('$where: an account with no invoice at all opens the same '
        'form, and the whole payment stays on the account', (t) async {
      await onBooks(t, size, () async {
        await press(t, find.widgetWithText(FilledButton, 'Receive payment'));
        final row = key('combined-account-p:AG1');
        expect(
          wordsOf(t, row),
          contains(
            'No unpaid invoice in the recent list · the payment stays on the account · '
            '0300-7777777 | Advance',
          ),
        );
        await press(t, row);
        // Not the general voucher window: the same form.
        expect(find.byType(CombinedReceiptDialog), findsOneWidget);
        expect(key('combined-amount'), findsOneWidget);
        expect(find.text('INVOICES THIS PAYMENT IS FOR'), findsNothing);
        expect(find.text('Share again'), findsNothing);
        expect(key('combined-full'), findsNothing);
        expect(
          wordsOf(t, key('combined-on-account')),
          contains(
            'Gill Travel has no unpaid invoice. The whole payment stays on '
            'the account and can be applied to an invoice later with Excess '
            'Amount.',
          ),
        );
        expect(key('combined-keep-on-account'), findsNothing);

        await type(t, '80000');
        await t.enterText(key('combined-payer'), 'Bilal Ahmed');
        await settle(t);
        expect(onAccount(t), 'Rs 80,000');
        expect(
          words(t, 'combined-allocated'),
          'On invoices Rs 0 · On account Rs 80,000',
        );
        expect(find.textContaining('Still owed'), findsNothing);

        await press(t, key('combined-post'));
        expect(
          wordsOf(t, key('combined-share-on-account')),
          'On account (advance) | Rs 80,000',
        );
        await press(t, key('combined-confirm'));
        expect(find.byType(CombinedReceiptDialog), findsNothing);
        expect((bank(), statement()), (80000, -80000));
        expect(onAccountEntries(), [(80000, 'AG1')]);
        expect(papers().single.paidPkr, 80000);
        expect(
          posted(t),
          allOf(
            startsWith(
              'Payment received | Rs 80,000 | received into Bank Account and '
              'kept on account of Gill Travel | Number | ${group()} | Day | ',
            ),
            contains('| Print receipt |'),
          ),
        );
      });
    });

    testWidgets('$where: more than the invoices owe: they are paid, the rest '
        'stays on the account, and every place says both', (t) async {
      late String one, two;
      await onBooks(
        t,
        size,
        prepare: () async {
          one = await _raise(50000);
          two = await secondInvoice();
        },
        () async {
          await open(t);
          await type(t, '400000');
          expect(wordsOf(t, key('combined-on-account')), contains(stays));
          expect(onAccount(t), 'Rs 50,000');
          expect(
            words(t, 'combined-allocated'),
            'On invoices Rs 350,000 · On account Rs 50,000',
          );
          expect(find.text('Still owed after this: Rs 0'), findsOneWidget);
          await press(t, key('combined-post'));
          expect(
            [
              for (final k in [one, two, 'on-account'])
                wordsOf(
                  t,
                  key(
                    k == 'on-account'
                        ? 'combined-share-on-account'
                        : 'combined-share-of-$k',
                  ),
                ),
            ],
            [
              '$kInv | Rs 50,000',
              '$_two | Rs 300,000',
              'On account (advance) | Rs 50,000',
            ],
          );
          await press(t, key('combined-confirm'));
          expect((bank(), statement()), (400000, -50000));
          expect((inv(one).status, inv(two).status), ('paid', 'paid'));
          expect(onAccountEntries(), [(50000, 'AG1')]);
          expect(
            posted(t),
            allOf(
              startsWith(
                'Payment received | Rs 400,000 | received into Bank Account: '
                'Rs 350,000 on 2 invoices and Rs 50,000 on account | Number | '
                '${group()} | ',
              ),
              contains(
                '| $kInv | Rs 50,000 | $_two | Rs 300,000 | On account | '
                'Rs 50,000 |',
              ),
              contains('| Print receipt |'),
            ),
          );
        },
      );
    });

    testWidgets('$where: invoices are open and the money is not for them: '
        'keep all on account, or share it again', (t) async {
      late String one, two;
      await onBooks(
        t,
        size,
        prepare: () async {
          one = await _raise(50000);
          two = await secondInvoice();
        },
        () async {
          await open(t);
          await type(t, '60000');
          expect(onAccount(t), 'Rs 0');
          expect(typed(t, 'combined-share-$one'), '50,000');
          expect(typed(t, 'combined-share-$two'), '10,000');
          expect(
            words(t, 'combined-allocated'),
            'On invoices Rs 60,000 · On account Rs 0',
          );
          expect(find.textContaining('Shared oldest invoice'), findsOneWidget);
          expect(
            find.text('Still owed after this: Rs 290,000'),
            findsOneWidget,
          );

          await press(t, find.text('Keep all on account'));
          expect(onAccount(t), 'Rs 60,000');
          expect(typed(t, 'combined-share-$one'), '');
          expect(
            [
              for (final id in [one, two])
                t.widget<Checkbox>(key('combined-tick-$id')).value,
            ],
            [false, false],
          );
          expect(find.text('Keep all on account'), findsNothing);
          // Nothing is shared, so nothing says that it is, and no button
          // shares it "again".
          expect(find.textContaining('Shared oldest invoice'), findsNothing);
          expect(find.text('Share again'), findsNothing);
          expect(
            find.text('Still owed after this: Rs 350,000'),
            findsOneWidget,
          );

          // The same place offers the way back.
          await press(t, find.text('Share over the invoices'));
          expect(typed(t, 'combined-share-$one'), '50,000');
          expect(typed(t, 'combined-share-$two'), '10,000');
          expect(onAccount(t), 'Rs 0');

          await press(t, find.text('Keep all on account'));
          await post(t);
          expect((bank(), statement()), (60000, 290000));
          expect((inv(one).paidPkr, inv(two).paidPkr), (0, 0));
          expect(onAccountEntries(), [(60000, 'AG1')]);
          expect(posted(t), contains('kept on account of Gill Travel'));
        },
      );
    });

    testWidgets('$where: it stops at the part on account: the window holds '
        'the payment, says what is posted, and posts only the rest', (t) async {
      late String one;
      await onBooks(
        t,
        size,
        prepare: () async => one = await _raise(50000),
        () async {
          await open(t);
          await type(t, '80000');
          store.writeFails = (p) => p.contains('MF-CRV-') ? offline(p) : false;
          await post(t);
          expect(
            error(t),
            'Rs 50,000 is posted on $kInv. The connection failed, so it is '
            'not known whether the other Rs 30,000 on account was posted. '
            'Press Post payment again; what is posted is not posted twice.',
          );
          expect(
            find.text('Gill Travel  ·  1 of 2 parts posted'),
            findsOneWidget,
          );
          expect(
            wordsOf(t, key('combined-share-of-$one')),
            '$kInv | Posted | Rs 50,000',
          );
          expect(
            wordsOf(t, key('combined-share-on-account')),
            'On account (advance) | No answer yet | Rs 30,000',
          );
          expect(key('combined-amount'), findsNothing);
          expect(bank(), 50000);

          // Leaving says what is left, and where it belongs.
          await press(t, find.text('Cancel'));
          expect(
            find.text(
              'Rs 50,000 is posted on $kInv (receipt ${group()}) and stays '
              'there. It is not known whether Rs 30,000 on account was '
              'posted: the connection failed. Look on the account first, and '
              'record it later only when it is not there.',
            ),
            findsOneWidget,
          );
          await press(t, find.text('Stay here'));

          store.writeFails = null;
          await press(t, key('combined-post'));
          expect(find.byType(CombinedReceiptDialog), findsNothing);
          expect((bank(), statement()), (80000, -30000));
          expect(inv(one).paidPkr, 50000);
          expect(onAccountEntries(), [(30000, 'AG1')]);
          expect(papers(), hasLength(2));
        },
      );
    });
  }

  testWidgets('one invoice of two: the unticked one owes as before, the rest '
      'stays on the account', (t) async {
    late String one, two;
    await onBooks(
      t,
      phone,
      prepare: () async {
        one = await _raise(50000);
        two = await secondInvoice();
      },
      () async {
        await open(t);
        await type(t, '70000');
        await press(t, key('combined-tick-$two'));
        expect(typed(t, 'combined-share-$one'), '50,000');
        expect(onAccount(t), 'Rs 20,000');
        await post(t);
        expect((inv(one).paidPkr, inv(two).paidPkr), (50000, 0));
        expect((bank(), statement()), (70000, 280000));
        expect(
          posted(t),
          startsWith(
            'Payment received | Rs 70,000 | received into Bank Account: '
            'Rs 50,000 on 1 invoice and Rs 20,000 on account | Number | ',
          ),
        );
      },
    );
  });

  testWidgets('shares changed by hand: below the amount the rest stays on '
      'the account; above it, or above what an invoice owes, refused', (
    t,
  ) async {
    late String one, two;
    await onBooks(
      t,
      laptop,
      prepare: () async {
        one = await _raise(50000);
        two = await secondInvoice();
      },
      () async {
        await open(t);
        await type(t, '100000');
        await t.enterText(key('combined-share-$two'), '90000');
        await settle(t);
        await press(t, key('combined-post'));
        expect(
          error(t),
          'The shares add up to Rs 140,000 but only Rs 100,000 was received. '
          'Change the shares or press Share again.',
        );
        expect(onAccount(t), 'Rs 0');
        await t.enterText(key('combined-share-$one'), '60000');
        await settle(t);
        await t.enterText(key('combined-share-$two'), '20000');
        await settle(t);
        await press(t, key('combined-post'));
        expect(
          error(t),
          '$kInv: the share is more than the invoice still owes.',
        );
        await t.enterText(key('combined-share-$one'), '30000');
        await settle(t);
        expect(onAccount(t), 'Rs 50,000');
        expect(
          words(t, 'combined-allocated'),
          'On invoices Rs 50,000 · On account Rs 50,000',
        );
        await post(t);
        expect((inv(one).paidPkr, inv(two).paidPkr), (30000, 20000));
        expect(bank(), 100000);
        expect(onAccountEntries(), [(50000, 'AG1')]);
      },
    );
  });

  testWidgets('what stays refused: no amount, no reference', (t) async {
    await onBooks(t, phone, () async {
      await open(t, row: 'p:AG1');
      await press(t, key('combined-post'));
      expect(error(t), 'Write the amount received.');
      await t.enterText(key('combined-amount'), '5000');
      await settle(t);
      await press(t, key('combined-post'));
      expect(error(t), startsWith('Write the reference number'));
      expect(txns(), isEmpty);
    });
  });

  testWidgets('the last open invoice is paid by somebody else while the '
      'window is open: the account stays chosen and everything typed stays', (
    t,
  ) async {
    late String one;
    await onBooks(
      t,
      phone,
      prepare: () async => one = await _raise(50000),
      () async {
        await open(t);
        await type(t, '50000');
        await t.runAsync(
          () => repo.recordInvoicePayment(
            inv(one),
            amountPkr: 50000,
            method: 'Cash',
            paidAt: DateTime(2026, 12, 21),
          ),
        );
        await settle(t);
        expect(key('combined-search'), findsNothing, reason: 'not the list');
        expect(typed(t, 'combined-amount'), '50000');
        expect(typed(t, 'combined-reference'), 'HBL-22');
        expect(
          wordsOf(t, key('combined-on-account')),
          contains('Gill Travel has no unpaid invoice.'),
        );
        expect(onAccount(t), 'Rs 50,000');
        await post(t);
        expect(onAccountEntries(), [(50000, 'AG1')]);
        expect((bank(), statement()), (50000, -50000));
        expect(inv(one).paidPkr, 50000);
      },
    );
  });

  testWidgets('an account with riyal invoices only: they are named, and the '
      'payment can stay on the account', (t) async {
    await onBooks(
      t,
      phone,
      prepare: () async {
        store.docs['invoices/sar1'] = const InvoiceDoc(
          number: 'MF-INV-261220-0009',
          partyType: 'b2b',
          agentId: 'AG1',
          customerName: 'Gill Travel',
          phone: '0300-7777777',
          dept: 'umrah',
          items: [InvoiceItem(title: 'Umrah package', unitPkr: 76000)],
          currency: 'SAR',
          fxRate: '76',
          totalFx: 1000,
        ).toMap();
      },
      () async {
        await press(t, find.widgetWithText(FilledButton, 'Receive payment'));
        expect(
          wordsOf(t, key('combined-account-p:AG1')),
          contains(
            'No unpaid rupee invoice in the recent list · the payment stays on the account',
          ),
        );
        await press(t, key('combined-account-p:AG1'));
        expect(
          wordsOf(t, key('combined-fx-note')),
          '1 SAR invoice is not listed here. SAR invoices are paid with '
          'Receive payment (SAR) on the invoice.',
        );
        expect(
          wordsOf(t, key('combined-on-account')),
          contains('Gill Travel has no unpaid invoice in rupees.'),
        );
        await type(t, '30000');
        await post(t);
        expect(onAccountEntries(), [(30000, 'AG1')]);
      },
    );
  });

  testWidgets('a login whose postings wait for approval is told that it '
      'counts after that', (t) async {
    await onBooks(
      t,
      laptop,
      writer: AdminRepo(accountsMember, canApprovePostings: false),
      () async {
        await open(t, row: 'p:AG1');
        await type(t, '30000');
        await post(t);
        expect(
          posted(t),
          contains(
            '| It waits for approval. It counts in the balance once it is '
            'approved. | Number | ${group()} | ',
          ),
        );
        expect((bank(), statement()), (0, 0));
        expect(txns().single.approved, isFalse);
      },
    );
  });

  testWidgets('the answer never came and the invoice has left the list: the '
      'same money is not posted on account as well', (t) async {
    late String one;
    await onBooks(
      t,
      phone,
      prepare: () async => one = await _raise(50000),
      () async {
        await open(t);
        await type(t, '50000');
        // The share is posted; the console never hears of it.
        store.answerLost = (paths, transaction) =>
            transaction && paths.contains('invoices/$one');
        await post(t);
        store.answerLost = null;
        await settle(t);
        expect(bank(), 50000);
        if (find.byType(CombinedReceiptDialog).evaluate().isEmpty) return;
        // The invoice is paid and gone from the form: the whole amount
        // would now go on the account.
        await press(t, key('combined-post'));
        expect(
          words(t, 'combined-already-posted'),
          contains('is already posted on $kInv'),
        );
        await press(t, key('combined-confirm'));
        expect(
          error(t),
          allOf(
            contains(
              'Rs 50,000 of receipt ${group()} is already posted on '
              '$kInv',
            ),
            contains('nothing was posted this time'),
          ),
        );
        expect(bank(), 50000);
        expect(onAccountEntries(), isEmpty);
      },
    );
  });

  testWidgets('money on account whose answer never came: pressed again it is '
      'found, and posted once', (t) async {
    await onBooks(t, phone, () async {
      await open(t, row: 'p:AG1');
      await type(t, '30000');
      store.answerLost = (paths, transaction) =>
          transaction && paths.any((p) => p.contains('MF-CRV-'));
      await post(t);
      store.answerLost = null;
      if (find.byType(CombinedReceiptDialog).evaluate().isNotEmpty) {
        expect(typed(t, 'combined-amount'), '30000');
        await post(t);
      }
      expect(find.byType(CombinedReceiptDialog), findsNothing);
      expect(onAccountEntries(), [(30000, 'AG1')]);
      expect(papers(), hasLength(1));
      expect(bank(), 30000);
    });
  });

  testWidgets('refused by the database: the form stays with everything '
      'typed, and says the closed month', (t) async {
    await onBooks(
      t,
      phone,
      books: const Books(closedThrough: '2026-12'),
      () async {
        await open(t, row: 'p:AG1');
        await type(t, '30000');
        store.writeFails = (p) => p.startsWith('finTxns/') ? denied(p) : false;
        await post(t);
        expect(
          error(t),
          'Nothing was posted. ${monthName(monthKey(DateTime.now()))} is '
          'closed. Ask the CEO to reopen the month.',
        );
        expect(typed(t, 'combined-amount'), '30000');
        expect(txns(), isEmpty);
        await press(t, find.text('Cancel'));
        await press(t, find.text('Close without posting'));
        expect(find.byType(CombinedReceiptDialog), findsNothing);
      },
    );
  });

  testWidgets('a payment that looks posted already is named by the account '
      'it is on', (t) async {
    await onBooks(t, laptop, () async {
      await open(t, row: 'p:AG1');
      await type(t, '30000');
      await post(t);
      final first = group();
      await press(t, key('posted-close'));
      await open(t, row: 'p:AG1');
      await type(t, '30000');
      await press(t, key('combined-post'));
      expect(
        words(t, 'combined-already-posted'),
        'Rs 30,000 with reference HBL-22 is already on the account of Gill '
        'Travel (receipt $first). If it is part of this payment, go back and '
        'post only what is not posted yet. Use Excess Amount to put the '
        'money on account on an invoice.',
      );
      await press(t, find.text('Go back'));
      expect(bank(), 30000);
    });
  });

  testWidgets('two customers of one name: the money goes to the one whose '
      'phone the invoice has', (t) async {
    late String his;
    await onBooks(
      t,
      phone,
      prepare: () async {
        store.docs['parties/CU1'] = _ahmed.toMap();
        store.docs['parties/CU2'] = _ahmed2.toMap();
        his = await _customerInvoice(_ahmed2, 20000);
      },
      () async {
        await press(t, find.widgetWithText(FilledButton, 'Receive payment'));
        await press(t, find.text('B2C · Customer payment'));
        // The one without an invoice says so; the other one has his.
        expect(
          wordsOf(t, key('combined-account-p:CU1')),
          contains('No unpaid invoice'),
        );
        await press(t, key('combined-account-${receiptAccountKey(inv(his))}'));
        await type(t, '45000');
        expect(onAccount(t), 'Rs 25,000');
        await post(t);
        expect(inv(his).paidPkr, 20000);
        expect(onAccountEntries(), [(25000, 'CU2')]);
        expect(partyBalance(_ahmed2, txns()), -25000);
        expect(partyBalance(_ahmed, txns()), 0);
      },
    );
  });

  testWidgets('a customer whose name is in no master: the rest of the '
      'payment is on the same account as the invoice', (t) async {
    late String id;
    await onBooks(
      t,
      phone,
      prepare: () async {
        id = await _customerInvoice(
          const Party(name: 'Sara Malik', phone: '0333-1234567'),
          20000,
        );
        // Saved, but not enabled: it is not in the list of customers.
        for (final e in store.col('parties')) {
          if (e.value['name'] == 'Sara Malik') e.value['enabled'] = false;
        }
      },
      () async {
        await open(t, row: receiptAccountKey(inv(id)));
        await type(t, '50000');
        expect(onAccount(t), 'Rs 30,000');
        await post(t);
        final sara = [
          for (final e in store.col('parties'))
            if (e.value['name'] == 'Sara Malik') e.key.split('/').last,
        ].single;
        expect(onAccountEntries(), [(30000, sara)]);
        expect({for (final x in txns()) x.partyId}, {sara});
        expect(
          papers().firstWhere((p) => p.onAccount).customerName,
          'Sara Malik',
        );
      },
    );
  });

  testWidgets('riyals received: the riyals stay beside the money on account', (
    t,
  ) async {
    await onBooks(t, phone, () async {
      await open(t, row: 'p:AG1');
      await press(t, key('fx-convert-Payment-0'));
      await t.tap(find.text('SAR').last);
      await settle(t);
      await t.enterText(key('fx-convert-Payment-roe'), '76');
      await settle(t);
      await t.enterText(key('fx-convert-Payment-amount'), '500');
      await settle(t);
      expect(onAccount(t), 'Rs 38,000');
      // They are still what came in when the account is changed.
      await press(t, find.text('Change account'));
      await press(t, key('combined-account-p:AG1'));
      expect(typed(t, 'fx-convert-Payment-amount'), '500');
      expect(typed(t, 'fx-convert-Payment-roe'), '76');
      expect(onAccount(t), 'Rs 38,000');
      await t.enterText(key('combined-reference'), 'HBL-22');
      await settle(t);
      // The riyals and their rate are asked about, and told: 67 for 76 is
      // seen nowhere else before it is in the books.
      await press(t, key('combined-post'));
      expect(
        wordsOf(t, find.byType(AlertDialog).last),
        contains('Rs 38,000 (SAR 500 at 76) from Gill Travel'),
      );
      await press(t, key('combined-confirm'));
      await settle(t, 20);
      expect(
        posted(t),
        startsWith(
          'Payment received | SAR 500 | = Rs 38,000 at 76, received into '
          'Bank Account and kept on account of Gill Travel | ',
        ),
      );
      final entry = txns().single;
      expect(
        (entry.amountPkr, entry.currency, entry.amountFx, entry.fxRate),
        (38000, 'SAR', 500, 76),
      );
      expect(papers().single.totalFx, 500);
    });
  });

  testWidgets('twelve open invoices: that all of it can stay is offered above '
      'them, not only below the last one', (t) async {
    await onBooks(
      t,
      phone,
      prepare: () async {
        for (var i = 1; i <= 12; i++) {
          final n = i.toString().padLeft(4, '0');
          await secondInvoice(number: 'MF-INV-261220-$n', unitPkr: 10000);
        }
      },
      () async {
        await open(t);
        await type(t, '60000');
        final top = key('combined-keep-on-account-top');
        expect(top, findsOneWidget);
        expect(
          t.getRect(top).top,
          lessThan(t.getRect(find.byType(Checkbox).first).top),
        );
        await press(t, top);
        expect(onAccount(t), 'Rs 60,000');
        // Both places offer the way back.
        await press(t, top);
        expect(onAccount(t), 'Rs 0');
        await press(t, top);
        await post(t);
        expect(onAccountEntries(), [(60000, 'AG1')]);
      },
    );
  });

  testWidgets('it reads at large text on the smallest phone', (t) async {
    await onBooks(
      t,
      const Size(360, 640),
      prepare: () async {
        await _raise(50000);
        await secondInvoice();
      },
      () async {
        t.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await settle(t);
        await open(t);
        await type(t, '1234567');
        expect(onAccount(t), 'Rs 884,567');
        await press(t, find.text('Keep all on account'));
        expect(onAccount(t), 'Rs 1,234,567');
        await press(t, key('combined-post'));
        await press(t, find.text('Go back'));
        await press(t, find.text('Cancel'));
      },
    );
  });
}
