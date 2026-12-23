// "In any agent's account" (owner, 23 Dec 2026): whose money the window
// Receive payment can take. Nobody is pushed out of its list, an agent or a
// customer without an account gets one there, a switched-off account says so,
// and the unpaid invoices of the account are asked for by the account, not
// taken from the newest papers. And what it says of money that waits for
// approval, of money that looks posted already, and to a login that may not
// make receipts. The console's real repository on the in-memory database;
// the posting itself is in on_account_window_test.dart.
import 'dart:async';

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

const _old = 'MF-INV-260901-0007';

/// Puts an account into the books.
void _party(
  String id,
  String name, {
  String type = 'agent',
  bool enabled = true,
  String phone = '',
}) => store.docs['parties/$id'] = Party(
  id: id,
  name: name,
  type: type,
  enabled: enabled,
  phone: phone,
).toMap();

/// Puts an unpaid invoice of [agentId] into the books. Its id is its number.
void _invoice(String number, String agentId, String name, {num pkr = 1000}) =>
    store.docs['invoices/$number'] = InvoiceDoc(
      number: number,
      partyType: 'b2b',
      agentId: agentId,
      customerName: name,
      agencyName: name,
      phone: '',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Umrah package', unitPkr: pkr)],
      createdAt: DateTime.utc(2026, 9),
    ).toMap();

/// The repository on a line that answers when the test says so.
class _Waits extends AdminRepo {
  _Waits() : super(accountsMember);
  final answer = Completer<void>();

  @override
  Future<List<InvoiceDoc>> unpaidInvoicesOf({
    String agentId = '',
    Set<String> names = const {},
    Set<String> phones = const {},
  }) async {
    await answer.future;
    return super.unpaidInvoicesOf(
      agentId: agentId,
      names: names,
      phones: phones,
    );
  }
}

/// The repository as it is over a real line: an account takes a moment to be
/// saved, and its window shows that it is saving.
class _Saves extends AdminRepo {
  _Saves() : super(accountsMember);

  @override
  Future<String> addDoc(
    String collection,
    Map<String, dynamic> data, {
    String? logAs,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return super.addDoc(collection, data, logAs: logAs);
  }
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  /// The window Receive payment over the books as [prepare] makes them. The
  /// screens under it hold only the papers [recent] lets through.
  Future<void> onBooks(
    WidgetTester t,
    Size size,
    Future<void> Function() body, {
    void Function()? prepare,
    bool Function(InvoiceDoc d)? recent,
    AdminRepo? writer,
    StaffMember me = manager,
  }) async {
    windowSize(t, size);
    await FakeServer().run(() async {
      seed();
      prepare?.call();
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
          writer: writer,
          me: me,
          recent: recent,
        ),
      );
      await settle(t);
      await press(t, find.widgetWithText(FilledButton, 'Receive payment'));
      await body();
      store.readFails = null;
      await t.pump(const Duration(seconds: 13));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  Future<void> search(WidgetTester t, String words) async {
    await t.enterText(key('combined-search'), words);
    await settle(t);
  }

  Future<void> type(WidgetTester t, String amount) async {
    await t.enterText(key('combined-amount'), amount);
    await settle(t);
    await t.enterText(key('combined-reference'), 'HBL-22');
    await settle(t);
  }

  String words(WidgetTester t, String k) => t.widget<Text>(key(k)).data ?? '';
  int rows(WidgetTester t) => find
      .byWidgetPredicate(
        (w) => w is ListTile && '${w.key}'.contains('combined-account-'),
        skipOffstage: false,
      )
      .evaluate()
      .length;
  bool postIsOn(WidgetTester t) =>
      t.widget<ButtonStyleButton>(key('combined-post')).onPressed != null;

  for (final (where, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets('$where: nobody is pushed out of the list: two headings with '
        'their counts, forty of each and a button for the rest', (t) async {
      await onBooks(
        t,
        size,
        () async {
          expect(
            words(t, 'combined-heading-with'),
            'With unpaid invoices (45)',
          );
          expect(
            words(t, 'combined-heading-without'),
            'Without an unpaid invoice (62)',
          );
          expect(rows(t), 80);
          expect(find.text('Show all 45'), findsOneWidget);
          await press(t, find.text('Show all 62'));
          expect(rows(t), 102);
          await press(t, find.text('Show all 45'));
          expect(rows(t), 107);
          expect(find.textContaining('Show all'), findsNothing);
          expect(
            t.getTopLeft(key('combined-heading-with')).dy,
            lessThan(t.getTopLeft(key('combined-heading-without')).dy),
          );
          // The search looks in both.
          await search(t, 'travels 05');
          expect(words(t, 'combined-heading-with'), 'With unpaid invoices (1)');
          expect(
            words(t, 'combined-heading-without'),
            'Without an unpaid invoice (1)',
          );
          expect(rows(t), 2);
          expect(t.takeException(), isNull);
        },
        prepare: () {
          store.docs.remove('parties/AG1');
          String two(int n) => '$n'.padLeft(2, '0');
          for (var i = 1; i <= 45; i++) {
            _party('W${two(i)}', 'Owing Travels ${two(i)}');
            _invoice(
              'MF-INV-261201-${two(i)}',
              'W${two(i)}',
              'Owing Travels ${two(i)}',
            );
          }
          for (var i = 1; i <= 62; i++) {
            _party('N${two(i)}', 'Quiet Travels ${two(i)}');
          }
        },
      );
    });

    for (final (side, button, name, kind) in [
      ('B2B', 'Add travel agent', 'Register Travels', 'agent'),
      ('B2C', 'Add customer', 'Sana Tariq', 'customer'),
    ]) {
      testWidgets('$where: $side: a name without an account gets one there, '
          'and the payment is posted on it', (t) async {
        await onBooks(t, size, () async {
          if (side == 'B2C') {
            await press(t, find.text('B2C · Customer payment'));
          }
          await search(t, name);
          expect(find.text('Nothing matches "$name".'), findsOneWidget);
          await press(t, find.widgetWithText(TextButton, button));
          // Its window opens with the name filled in, of the kind on show.
          expect(find.text('New ${Party.labelFor(kind)}'), findsOneWidget);
          expect(find.widgetWithText(TextField, name), findsWidgets);
          await press(t, find.widgetWithText(FilledButton, 'Save'));
          // The form opens on that account.
          expect(find.text('$name  ·  no unpaid invoice'), findsOneWidget);
          await type(t, '30000');
          await press(t, key('combined-post'));
          await press(t, key('combined-confirm'));
          await settle(t);
          final made = store
              .col('parties')
              .singleWhere((e) => e.value['name'] == name);
          expect(made.value['type'], kind);
          final entry = txns().single;
          expect(
            (entry.partyId, entry.amountPkr, entry.onAccount),
            (made.key.split('/').last, 30000, true),
          );
          expect(t.takeException(), isNull);
        }, writer: _Saves());
      });
    }

    testWidgets('$where: a switched-off account that matches says so, and '
        'cannot be chosen', (t) async {
      await onBooks(
        t,
        size,
        () async {
          // Not in the list until it is looked for.
          expect(find.textContaining('Switched off'), findsNothing);
          await search(t, 'sleeping');
          expect(find.textContaining('Nothing matches'), findsNothing);
          expect(
            wordsOf(t, key('combined-off-AG9')),
            'Sleeping Tours | Switched off. Switch it on under Travel Agents.',
          );
          await t.tap(key('combined-off-AG9'), warnIfMissed: false);
          await settle(t);
          expect(key('combined-search'), findsOneWidget);
          await press(t, find.text('B2C · Customer payment'));
          expect(
            wordsOf(t, key('combined-off-CU9')),
            'Sleeping Sara | Switched off. Switch it on under Customers.',
          );
        },
        prepare: () {
          _party('AG9', 'Sleeping Tours', enabled: false);
          _party('CU9', 'Sleeping Sara', type: 'customer', enabled: false);
        },
      );
    });

    testWidgets('$where: an invoice older than the papers on the screens is '
        'asked for by the account: listed, ticked and paid first', (t) async {
      await onBooks(
        t,
        size,
        () async {
          // The list has not asked: it does not say that he owes nothing.
          expect(
            wordsOf(t, key('combined-account-p:AG1')),
            contains(
              'No unpaid invoice in the recent list · the payment stays on '
              'the account',
            ),
          );
          await press(t, key('combined-account-p:AG1'));
          expect(find.text('Gill Travel  ·  1 unpaid invoice'), findsOneWidget);
          expect(t.widget<Checkbox>(key('combined-tick-$_old')).value, isTrue);
          await type(t, '200000');
          expect(
            words(t, 'combined-allocated'),
            'On invoices Rs 160,000 · On account Rs 40,000',
          );
          await press(t, key('combined-post'));
          await press(t, key('combined-confirm'));
          await settle(t);
          expect((inv(_old).paidPkr, inv(_old).status), (160000, 'paid'));
          expect(
            [
              for (final x in txns())
                if (x.onAccount) x.amountPkr,
            ],
            [40000],
          );
        },
        prepare: () => _invoice(_old, 'AG1', 'Gill Travel', pkr: 160000),
        recent: (d) => d.number != _old,
      );
    });
  }

  testWidgets('a customer\'s older invoice is found too, whatever is in the '
      'recent list', (t) async {
    await onBooks(
      t,
      laptop,
      () async {
        await press(t, find.text('B2C · Customer payment'));
        await press(t, key('combined-account-p:CU1'));
        expect(find.text('Ahmed Khan  ·  1 unpaid invoice'), findsOneWidget);
        expect(key('combined-row-$_old'), findsOneWidget);
        // The invoice of the other Ahmed Khan, by his phone, is not his.
        expect(key('combined-row-other'), findsNothing);
      },
      prepare: () {
        _party('CU1', 'Ahmed Khan', type: 'customer', phone: '0301-5550101');
        _party('CU2', 'Ahmed Khan', type: 'customer', phone: '0302-5550202');
        for (final (id, phone) in [
          (_old, '+92 301 5550101'),
          ('other', '0302-5550202'),
        ]) {
          store.docs['invoices/$id'] = InvoiceDoc(
            number: id,
            customerName: 'Ahmed Khan',
            phone: phone,
            dept: 'umrah',
            items: const [InvoiceItem(title: 'Umrah', unitPkr: 5000)],
            createdAt: DateTime.utc(2026, 9),
          ).toMap();
        }
      },
      recent: (d) => false,
    );
  });

  testWidgets('while they are being read the form says so and Post waits; '
      'nothing says that there is no unpaid invoice', (t) async {
    final slow = _Waits();
    await onBooks(
      t,
      laptop,
      () async {
        await press(t, key('combined-account-p:AG1'));
        expect(
          words(t, 'combined-reading'),
          'Reading the unpaid invoices of Gill Travel…',
        );
        expect(find.textContaining('no unpaid invoice'), findsNothing);
        await type(t, '200000');
        expect(postIsOn(t), isFalse);
        slow.answer.complete();
        await settle(t);
        expect(key('combined-reading'), findsNothing);
        expect(postIsOn(t), isTrue);
        // What was typed meanwhile is shared over them.
        expect(
          words(t, 'combined-allocated'),
          'On invoices Rs 160,000 · On account Rs 40,000',
        );
      },
      prepare: () => _invoice(_old, 'AG1', 'Gill Travel', pkr: 160000),
      recent: (d) => d.number != _old,
      writer: slow,
    );
  });

  testWidgets('they cannot be read: it says that and offers to try again, and '
      'does not say that he owes nothing', (t) async {
    await onBooks(
      t,
      laptop,
      () async {
        store.readFails = (p) => p == 'invoices';
        await press(t, key('combined-account-p:AG1'));
        expect(
          words(t, 'combined-unread'),
          'The older invoices of Gill Travel could not be read. One of them '
          'may still be unpaid.',
        );
        expect(find.textContaining('no unpaid invoice'), findsNothing);
        store.readFails = null;
        await press(t, find.widgetWithText(TextButton, 'Try again'));
        expect(key('combined-unread'), findsNothing);
        expect(find.text('Gill Travel  ·  1 unpaid invoice'), findsOneWidget);
      },
      prepare: () => _invoice(_old, 'AG1', 'Gill Travel', pkr: 160000),
      recent: (d) => d.number != _old,
    );
  });

  testWidgets('a voucher typed in Vouchers with the same reference is money '
      'that looks posted already', (t) async {
    await onBooks(t, laptop, () async {
      await press(t, key('combined-account-p:AG1'));
      await type(t, '150000');
      await t.enterText(key('combined-reference'), 'MZN-77');
      await settle(t);
      await press(t, key('combined-post'));
      expect(
        words(t, 'combined-already-posted'),
        'Rs 150,000 with reference MZN-77 is already on the account of Gill '
        'Travel (receipt $kOnAccount). If it is part of this payment, go '
        'back and post only what is not posted yet. Use Excess Amount to '
        'put the money on account on an invoice.',
      );
      await press(t, find.text('Go back'));
      // Another reference, or the voucher voided: nothing to warn of.
      await t.enterText(key('combined-reference'), 'MZN-78');
      await settle(t);
      await press(t, key('combined-post'));
      expect(key('combined-already-posted'), findsNothing);
    }, prepare: () => put('onacc1', onAccount()));
  });

  testWidgets('the payment waits for approval: the question says so', (
    t,
  ) async {
    await onBooks(t, laptop, () async {
      await press(t, key('combined-account-p:AG1'));
      await type(t, '30000');
      await press(t, key('combined-post'));
      expect(
        words(t, 'combined-waits'),
        'It waits for approval. It counts in the balance once it is '
        'approved.',
      );
      await press(t, key('combined-confirm'));
      await settle(t);
      expect(posted(t), contains('It waits for approval.'));
    }, writer: AdminRepo(accountsMember, canApprovePostings: false));
  });

  testWidgets('a login that may not make receipts is told at once, with the '
      'way; nothing can be posted here', (t) async {
    const desk = StaffMember(
      email: 'accounts@example.test',
      name: 'Omar Farooq',
      department: Department.transport,
      perms: {'accounts.desk': true},
    );
    const says =
        'A payment here makes a receipt, and your login has no tick for '
        '"Create invoices & receipts". Post the money under Vouchers › New '
        'Voucher › Customer Receipt, or ask the CEO for the tick.';
    await onBooks(
      t,
      laptop,
      () async {
        expect(words(t, 'combined-no-right'), says);
        await press(t, key('combined-account-p:AG1'));
        expect(words(t, 'combined-no-right'), says);
        await type(t, '30000');
        await press(t, key('combined-post'));
        expect(words(t, 'entry-shell-error'), says);
        expect(key('combined-confirm'), findsNothing);
        expect(txns(), isEmpty);
      },
      me: desk,
      writer: AdminRepo(desk),
    );
  });

  testWidgets('a login that may make receipts and not change invoices: told '
      'before the question which tick is missing, and that the money can '
      'stay on the account', (t) async {
    const desk = StaffMember(
      email: 'accounts@example.test',
      name: 'Omar Farooq',
      department: Department.transport,
      perms: {
        'accounts.desk': true,
        'invoices.create': true,
        'invoices.view': true,
      },
    );
    const says =
        'Your login has no tick for "Edit documents", so it cannot pay an '
        'invoice. Nothing was posted. Press Keep all on account to post the '
        'money on the account, or ask the CEO for the tick.';
    await onBooks(
      t,
      laptop,
      () async {
        await press(t, key('combined-account-a:AG1'));
        await type(t, '30000');
        await press(t, key('combined-post'));
        expect(words(t, 'entry-shell-error'), says);
        expect(key('combined-confirm'), findsNothing);
        expect(txns(), isEmpty);
        // The way it names works.
        await press(t, key('combined-keep-on-account'));
        await press(t, key('combined-post'));
        await press(t, key('combined-confirm'));
        await settle(t, 20);
        expect(
          [for (final x in txns()) (x.amountPkr, x.partyId, x.onAccount)],
          [(30000, 'AG1', true)],
        );
      },
      prepare: () => _invoice(kInv, 'AG1', 'Gill Travel', pkr: 50000),
      me: desk,
      writer: AdminRepo(desk),
    );
  });

  testWidgets('nobody is saved yet: the button beside it opens an account, so '
      'nobody is sent to another screen', (t) async {
    await onBooks(t, laptop, () async {
      expect(find.text('No travel agent is saved yet.'), findsOneWidget);
      await press(t, find.textContaining('Customer').first);
      expect(find.text('No customer is saved yet.'), findsOneWidget);
    }, prepare: () => store.docs.remove('parties/AG1'));
  });
}
