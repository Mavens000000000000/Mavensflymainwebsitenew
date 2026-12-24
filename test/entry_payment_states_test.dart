// What a payment says of itself in each of its states (two reviews of 24
// December 2026): while it waits for approval, once it is void, void in part,
// to a login that may void it and not change invoices, and when one of its
// invoices went to another account or was cancelled while it was void. The
// ledger was right in all of them. The words were not; and a receipt went on
// saying "paid" for money that was void, or one agent's money marked another
// agent's invoice as paid.
//
// The owner's own figures with Rs 40,000 more that stay on the account, through
// the console's real windows, repository and writer over the in-memory
// database. Made-up names only.
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseFirestore;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/ledger_entry.dart';
import 'package:mavensfly/data/ledger_entry_writer.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/payment_rows.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/payment_entry.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

/// What each invoice took of the Rs 240,000; the rest stays on the account.
const _shares = {kNoorA: 15252, kNoorB: 110880, kNoorC: 73868};
const _advance = 40000;

/// Money that is all on account, a payment of its own.
const _alone = 'MF-CRV-261223-113000';

/// Accounts with every right but "Edit invoices", and one with "Void entries"
/// that is neither CEO nor manager.
const _noInvoices = StaffMember(
  email: 'accounts@example.test',
  name: 'Clerk',
  department: Department.accounts,
  enabled: true,
  perms: {'invoices.edit': false},
);
const _clerk = StaffMember(
  email: 'clerk@example.test',
  name: 'Clerk',
  department: Department.accounts,
  enabled: true,
);
const _mayVoid = FinanceUser(
  email: 'clerk@example.test',
  role: 'custom',
  perms: {'view': true, 'post': true, 'void': true},
);

Future<void> _books() async {
  await seedExample(first: 15252);
  await payExample(on: _shares, onAccount: _advance);
}

List<FinTxn> _parts() => [
  for (final t in txns())
    if (t.voucher == VoucherType.receipt) t,
];
FinTxn _part(num amountPkr) =>
    _parts().firstWhere((t) => t.amountPkr == amountPkr);
LedgerRow _payment() => ledgerRows(_parts()).firstWhere((r) => r.isShared);

/// Every document as it stands, but for the activity log and for what is null
/// or not ticked.
Map<String, Map<String, Object?>> _all() => {
  for (final e in store.docs.entries)
    if (!e.key.startsWith('activity/'))
      e.key: {
        for (final f in e.value.entries)
          if (f.value != null && f.value != false) f.key: f.value,
      },
};

/// What the console's doors plan for the payment, with its documents read.
Future<EntryPlan> _plan({required bool unvoid}) async {
  final read = await resolveEntryDocs(
    ledgerEntryOf(_part(15252), txns(), const []),
    FirestoreEntryInvoiceReader(FirebaseFirestore.instance),
  );
  return unvoid
      ? planUnvoid(read.entry, all: txns(), shares: read.shares)
      : planVoid(read.entry, all: txns(), shares: read.shares);
}

Future<void> _write(EntryPlan plan) {
  final go = plan as EntryGo;
  return FirestoreLedgerEntryWriter(
    FirebaseFirestore.instance,
    byEmail: 'accounts@example.test',
  ).setVoided(
    go.lines,
    voided: go.action == EntryAction.voidEntry,
    receipts: go.receipts,
    logAs: go.activity,
  );
}

Future<void> _voided() async => _write(await _plan(unvoid: false));

/// The invoice [number] goes to the account of Gill Travel, as the CEO saves it.
Future<void> _give(String number) async {
  final d = noorInvoice(number);
  await AdminRepo(ceo).saveInvoice(
    edited(d, {
      'agentId': gill.id,
      'customerName': gill.name,
      'agencyName': gill.name,
      'phone': gill.phone,
    }),
    existingId: d.id,
  );
}

/// The page the doors stand on: a button that opens [what].
Widget _page(void Function(BuildContext context, WidgetRef ref) what) =>
    Consumer(
      builder: (context, ref, _) {
        ref.watch(finTxnsProvider);
        ref.watch(invoicesProvider);
        ref.watch(partiesProvider);
        ref.watch(finAccountsProvider);
        ref.watch(staffSelfProvider);
        return Center(
          child: TextButton(
            onPressed: () => what(context, ref),
            child: const Text('Open it'),
          ),
        );
      },
    );

final _window = _page((c, ref) => showPaymentEntry(c, ref, _payment()));

/// [body] with [child] on the screen, over the books of [_books].
Future<void> _on(
  WidgetTester t,
  Widget child,
  Future<void> Function() body, {
  Size size = laptop,
  StaffMember me = manager,
  FinanceUser perms = managerPerms,
  bool Function(InvoiceDoc d)? recent,
  Future<void> Function()? before,
}) async {
  windowSize(t, size);
  await FakeServer().run(() async {
    await t.runAsync(() async {
      await _books();
      await before?.call();
    });
    await t.pumpWidget(
      consoleWindows(child, me: me, perms: perms, recent: recent),
    );
    await settle(t);
    await body();
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
    await t.pumpWidget(const SizedBox());
  });
}

/// The window that stands in front.
Finder get _front => find.byType(AlertDialog).last;

/// Presses the button that says [words] in the window in front.
Future<void> _answer(WidgetTester t, String words) =>
    press(t, find.descendant(of: _front, matching: find.text(words)).last);

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  group('while it waits for approval', () {
    Future<void> waits() async {
      for (final p in _parts()) {
        store.docs['finTxns/${p.id}']!['approved'] = false;
      }
    }

    testWidgets('Void says that it counts nowhere yet, and never that money '
        'comes off an account it was not on; it comes back waiting', (t) async {
      await _on(t, _window, () async {
        final owed = partyBalance(alNoor, txns());
        expect(owed, 216132);
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        final asked = wordsOf(t, _front);
        expect(
          asked,
          contains(
            '$kNoorPaid is waiting for approval and counts nowhere yet. '
            'Voiding it takes it off the list to approve; it stays in the '
            'Register, struck through.',
          ),
        );
        expect(asked, contains('On account: Rs 40,000 is not counted yet'));
        expect(asked, isNot(contains('comes off the account')));
        // Recorded, it is on its invoices already.
        expect(asked, contains('$kNoorA: paid Rs 15,252 › Rs 0'));
        await _answer(t, 'Void all 4 parts');
        await settle(t, 20);
        expect(bar(t), contains('$kNoorC now shows Rs 0 paid'));
        expect(bar(t), isNot(contains('off the account')));
        expect((bank(), partyBalance(alNoor, txns())), (0, owed));

        await press(t, key('payment-entry-unvoid'));
        final again = wordsOf(t, _front);
        expect(
          again,
          contains(
            'All 4 parts come back as they were posted: they wait for '
            'approval, and count nowhere until then.',
          ),
        );
        expect(again, isNot(contains('will count again')));
        expect(again, isNot(contains('is on the account of')));
        await _answer(t, 'Un-void all 4 parts');
        await settle(t, 20);
        expect(_parts().where((p) => p.voided || p.approved), isEmpty);
      }, before: waits);
    });

    testWidgets('money that is all on account, the same', (t) async {
      await _on(
        t,
        _page((c, _) => showVoucherDetail(c, live(_alone).single)),
        () async {
          await press(t, find.text('Open it'));
          await press(t, key('voucher-detail-void'));
          expect(wordsOf(t, _front), contains('is waiting for approval'));
          await _answer(t, 'Void receipt');
          await settle(t, 20);
          expect(live(_alone), isEmpty);
          expect(bar(t), contains(_alone));
          expect(bar(t), isNot(contains('off the account')));
        },
        before: () async {
          await payExample(on: const {}, onAccount: 30000, group: _alone);
          await waits();
        },
      );
    });
  });

  group('once it is void', () {
    for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
      testWidgets('$where: the heading says VOID, the window stands at its top '
          'where the rest is said, and no part offers what it cannot do', (
        t,
      ) async {
        await _on(t, _window, () async {
          final window = key('payment-entry-dialog');
          Finder said(String words) =>
              find.descendant(of: window, matching: find.textContaining(words));
          await press(t, find.text('Open it'));
          expect(said('On no invoice yet.'), findsOneWidget);
          expect(said('Open / edit entry'), findsNWidgets(4));
          final scroll = t.state<ScrollableState>(
            find
                .descendant(of: window, matching: find.byType(Scrollable))
                .first,
          );
          scroll.position.jumpTo(scroll.position.maxScrollExtent);
          await settle(t, 3);
          await press(t, key('payment-entry-void'));
          expect(wordsOf(t, _front), contains('use Edit instead.'));
          expect(wordsOf(t, _front), isNot(contains('Edit receipt')));
          await _answer(t, 'Void all 4 parts');
          await settle(t, 20);
          expect(scroll.position.pixels, 0);
          expect(key('payment-entry-void-box').hitTestable(), findsOneWidget);
          expect(
            find.descendant(of: window, matching: find.text('VOID')),
            findsOneWidget,
          );
          expect(said('On no invoice yet.'), findsNothing);
          expect(said('Open / edit entry'), findsNothing);
          expect(said('Open entry'), findsNWidgets(4));

          await press(t, key('payment-entry-unvoid'));
          // (A phone writes the number under the words.)
          expect(
            wordsOf(t, _front).replaceFirst(' | $kNoorPaid', ' $kNoorPaid'),
            startsWith('Un-void payment $kNoorPaid? | All 4 parts will count'),
          );
          // Line for line as the void said them, the other way round.
          expect(
            wordsOf(t, _front),
            contains(
              '$kNoorA: paid Rs 0 › Rs 15,252\n$kNoorB: paid Rs 0 › Rs 110,880\n'
              '$kNoorC: paid Rs 0 › Rs 73,868\nRs 40,000 is on the account of '
              'Al Noor Travels again',
            ),
          );
          await _answer(t, 'Un-void all 4 parts');
          await settle(t, 20);
          expect(
            find.descendant(of: window, matching: find.text('VOID')),
            findsNothing,
          );
        }, size: size);
      });
    }

    testWidgets('who may void and not un-void is not told "View only", and '
        'reads who brings it back', (t) async {
      await _on(
        t,
        _window,
        () async {
          await press(t, find.text('Open it'));
          final window = key('payment-entry-dialog');
          expect(wordsOf(t, window), isNot(contains('View only')));
          await press(t, key('payment-entry-void'));
          await _answer(t, 'Void all 4 parts');
          await settle(t, 20);
          expect(
            wordsOf(t, key('payment-entry-void-box')),
            contains('The CEO or the Accounts Manager can bring it back.'),
          );
          expect(key('payment-entry-unvoid'), findsNothing);
        },
        me: _clerk,
        perms: _mayVoid,
      );
    });

    testWidgets('and the voucher window tells him so too', (t) async {
      await _on(
        t,
        _page((c, _) => showVoucherDetail(c, _part(73868))),
        () async {
          await press(t, find.text('Open it'));
          final said = wordsOf(t, _front);
          expect(said, isNot(contains('View only')));
          expect(
            said,
            contains('The CEO or the Accounts Manager can bring it back.'),
          );
          expect(key('voucher-detail-unvoid'), findsNothing);
        },
        me: _clerk,
        perms: _mayVoid,
        before: _voided,
      );
    });

    testWidgets('its receipt in Invoices & Receipts says of which payment it '
        'was a part; its invoice says no day it was paid on', (t) async {
      // (The receipts of an invoice stand inside its row, unless the list is
      // asked for receipts.)
      Future<void> open(String type, String number) async {
        await press(t, key('invoice-type-filter'));
        await press(t, find.text('Type: $type').last);
        await press(t, find.text(number).first);
        final button = find.widgetWithText(FilledButton, 'Open');
        if (button.evaluate().isNotEmpty) await press(t, button.last);
        expect(saidOf(t, 'Number'), number);
      }

      await _on(t, const AdminInvoicesSection(), () async {
        await open('Receipts', 'MF-RCP-261220-0002-P110880');
        expect(
          wordsOf(t, key('receipt-part-of')),
          'Was part of one payment of Rs 240,000 (receipt $kNoorPaid), which '
          'is void.',
        );
        await press(t, find.text('Close').last);
        await open('Invoices', kNoorB);
        expect(wordsOf(t, _front), matches(RegExp(r'Paid: +\| PKR 0 \|')));
        expect(saidOf(t, 'Paid on'), '');
      }, before: _voided);
    });

    test('a part that was voided by itself says what still stands', () {
      InvoiceDoc receipt(int n, {String status = 'paid'}) => InvoiceDoc(
        number: 'MF-RCP-261220-000$n',
        kind: 'receipt',
        customerName: 'Al Noor Travels',
        phone: '',
        dept: 'umrah',
        items: const [],
        paidPkr: 1000 * n,
        status: status,
        relatedNumber: 'MF-INV-261220-000$n',
        receiptGroup: kNoorPaid,
      );
      final gone = receipt(1, status: 'cancelled');
      expect(voidPartOfPaymentText(gone, const []), '');
      expect(
        voidPartOfPaymentText(gone, [receipt(2)]),
        'Was part of one payment of Rs 3,000 (receipt $kNoorPaid), which is '
        'void.',
      );
      expect(
        voidPartOfPaymentText(gone, [receipt(2)], stands: [receipt(3)]),
        'Was part of one payment of Rs 6,000 (receipt $kNoorPaid). Rs 3,000 of '
        'it still stands on MF-INV-261220-0003.',
      );
    });

    test('an invoice with nothing paid on it has no day it was paid on', () {
      final on = DateTime(2026, 12, 22);
      InvoiceDoc doc(String kind, num paidPkr) => InvoiceDoc(
        number: 'X',
        kind: kind,
        customerName: '',
        phone: '',
        dept: '',
        items: const [],
        paidPkr: paidPkr,
        paidAt: on,
      );
      expect(paidOnOf(doc('invoice', 0)), isNull);
      expect(paidOnOf(doc('invoice', 1)), on);
      expect(paidOnOf(doc('receipt', 0)), on);
    });
  });

  group('a login that may void and not change invoices', () {
    const refused =
        '$kNoorPaid: voiding this payment also lowers Paid on 3 invoices '
        '($kNoorA, $kNoorB, $kNoorC), and your account may not change '
        'invoices. Ask the CEO or the Accounts Manager. Nothing was changed.';

    testWidgets('is told every invoice of the payment', (t) async {
      await _on(t, _window, () async {
        final before = _all();
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        expect(
          wordsOf(t, _front),
          '$kNoorPaid cannot be voided here | $refused | OK',
        );
        expect(_all(), before);
      }, me: _noInvoices);
    });

    testWidgets('and in a list the bar begins with the payment\'s number', (
      t,
    ) async {
      await _on(t, const VouchersScreen(), () async {
        final before = _all();
        await t.enterText(
          find.widgetWithText(TextField, 'Search ref / party / amount…'),
          kNoorPaid,
        );
        await settle(t);
        await press(
          t,
          find.byTooltip('Void the whole payment (kept for audit)'),
        );
        expect(bar(t), refused);
        expect(_all(), before);
      }, me: _noInvoices);
    });

    testWidgets('is refused for a payment that is only on account too: its '
        'receipt would go on saying "paid" for money that is void', (t) async {
      await _on(
        t,
        _page((c, _) => showVoucherDetail(c, live(_alone).single)),
        () async {
          final before = _all();
          await press(t, find.text('Open it'));
          await press(t, key('voucher-detail-void'));
          expect(
            wordsOf(t, _front),
            '$_alone cannot be voided here | Voiding $_alone also marks its '
            'receipt VOID, and your account may not change receipts. Ask the '
            'CEO or the Accounts Manager. Nothing was changed. | OK',
          );
          expect(_all(), before);
        },
        me: _noInvoices,
        before: () => payExample(on: const {}, onAccount: 30000, group: _alone),
      );
    });

    testWidgets('and when it may not even read whether there is a receipt', (
      t,
    ) async {
      await _on(
        t,
        _page((c, _) => showVoucherDetail(c, live(_alone).single)),
        () async {
          final before = _all();
          await press(t, find.text('Open it'));
          store.denied = (p) => p == 'invoices/$_alone';
          await press(t, key('voucher-detail-void'));
          store.denied = null;
          expect(
            wordsOf(t, _front),
            contains('Voiding $_alone also marks its receipt VOID'),
          );
          expect(_all(), before);
        },
        me: _noInvoices,
        // Of the papers the screens hold the newest only: not this one.
        recent: (d) => d.number != _alone,
        before: () => payExample(on: const {}, onAccount: 30000, group: _alone),
      );
    });
  });

  group('while it was void', () {
    testWidgets('an invoice of it went to another account: Un-void is refused '
        'in words, and nobody\'s invoice is paid with another\'s money', (
      t,
    ) async {
      await _on(
        t,
        _window,
        () async {
          final before = _all();
          await press(t, find.text('Open it'));
          await press(t, key('payment-entry-unvoid'));
          expect(
            wordsOf(t, _front),
            '$kNoorPaid cannot be un-voided here | $kNoorC is on the account '
            'of Gill Travel now, and $kNoorPaid on the account of Al Noor '
            'Travels: un-voiding would mark the invoice as paid with '
            "Rs 73,868 that is not that account's. Nothing was changed. If "
            'this money did arrive, post it as a receipt on the account of Al '
            'Noor Travels and use Excess Amount. | OK',
          );
          expect(_all(), before);
          expect(partyBalance(gill, txns()), 90000);
        },
        before: () async {
          await _voided();
          await _give(kNoorC);
        },
      );
    });

    test('and when it goes there while the question stands open', () async {
      await FakeServer().run(() async {
        await _books();
        await _voided();
        final plan = await _plan(unvoid: true);
        await _give(kNoorC);
        final before = _all();
        await expectLater(
          _write(plan),
          refusal('$kNoorC changed while this was open.'),
        );
        expect(_all(), before);
      });
    });

    testWidgets('an invoice of it was cancelled: the question says so', (
      t,
    ) async {
      await _on(
        t,
        _window,
        () async {
          await press(t, find.text('Open it'));
          await press(t, key('payment-entry-unvoid'));
          final asked = wordsOf(t, _front);
          expect(
            asked,
            contains(
              '$kNoorA was cancelled: its Paid goes from Rs 0 to Rs 15,252 and '
              'its status stays cancelled. The money is then a credit on the '
              'account.',
            ),
          );
          expect(asked, contains('$kNoorB: paid Rs 0 › Rs 110,880'));
          await _answer(t, 'Un-void all 4 parts');
          await settle(t, 20);
          expect(bank(), 240000);
          expect(
            (noorInvoice(kNoorA).paidPkr, noorInvoice(kNoorA).status),
            (15252, 'cancelled'),
          );
        },
        before: () async {
          await _voided();
          await repo.cancelInvoiceDoc(noorInvoice(kNoorA), refund: false);
        },
      );
    });
  });

  // Eight invoices and a part on account: the database looks up the invoices of
  // so many lines in no single write, and the payment goes in steps of six.
  group('void in part, because the connection went between two steps', () {
    const number = 'MF-CRV-261223-080808';
    final many = {for (var i = 1; i <= 8; i++) 'MF-INV-261219-000$i': 1000 * i};
    List<FinTxn> parts() => [
      for (final p in _parts())
        if (combinedGroupOf(p) == number) p,
    ];

    Future<void> pay() async {
      for (final e in many.entries) {
        await raiseNoor(e.key, e.value);
      }
      await payExample(on: many, onAccount: 500, group: number);
    }

    /// Seven lines in one write, no more; and the line of Rs 8,000 is not
    /// answered while [cut] is true.
    var cut = false;
    void slowLine() {
      var lines = 0;
      var reading = false;
      store.onRead = (_) {
        reading = true;
        lines = 0;
      };
      store.denied = (path) {
        if (reading) {
          reading = false;
          return false;
        }
        return path.startsWith('finTxns/') && ++lines > 7;
      };
      final last = parts().firstWhere((p) => p.amountPkr == 8000).id;
      store.writeFails = (path) => cut && path == 'finTxns/$last';
    }

    /// The line of the payment that a list has: of what is void, or of what
    /// counts.
    bool? ofVoid;
    final window = _page(
      (c, ref) => showPaymentEntry(
        c,
        ref,
        ledgerRows(_parts()).firstWhere(
          (r) => r.number == number && r.first.voided == (ofVoid ?? false),
        ),
      ),
    );

    testWidgets('opened again from either of its two lines the window says how '
        'much is done, and the same button does the rest', (t) async {
      await _on(t, window, () async {
        final whole = _all();
        final (inBank, owes) = (bank(), partyBalance(alNoor, txns()));
        slowLine();
        cut = true;
        ofVoid = false;
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        await _answer(t, 'Void all 9 parts');
        await settle(t, 40);
        expect(
          wordsOf(t, _front),
          contains(
            'The connection failed on the way: 7 of the 9 lines of $number are '
            'done, the rest may not be.',
          ),
        );
        await _answer(t, 'OK');
        await _answer(t, 'Close');
        expect(key('payment-entry-dialog'), findsNothing);
        expect(parts().where((p) => p.voided), hasLength(7));

        // Another day, another press on the list: both lines say it.
        const said =
            '7 of the 9 parts of this payment are void, the other 2 still '
            'count. Void payment below takes out the rest. Un-void payment '
            'brings back what is void.';
        ofVoid = false;
        await press(t, find.text('Open it'));
        expect(wordsOf(t, key('payment-entry-void-box')), startsWith(said));
        expect(key('payment-entry-unvoid'), findsOneWidget);
        await _answer(t, 'Close');
        ofVoid = true;
        await press(t, find.text('Open it'));
        expect(wordsOf(t, key('payment-entry-void-box')), startsWith(said));
        expect(
          wordsOf(t, key('payment-entry-dialog')),
          contains('Not voided. It counts, with a line of its own.'),
        );
        cut = false;
        await press(t, key('payment-entry-void'));
        await _answer(t, 'Void all 2 parts');
        await settle(t, 40);
        expect(parts().where((p) => !p.voided), isEmpty);
        for (final n in many.keys) {
          expect(
            (noorInvoice(n).paidPkr, noorInvoice(n).status),
            (0, 'unpaid'),
            reason: n,
          );
        }
        expect(bank(), inBank - 36500);
        expect(partyBalance(alNoor, txns()), owes + 36500);
        // It is one payment again, whole and void.
        expect(
          wordsOf(t, key('payment-entry-void-box')),
          startsWith('This payment is VOID: it counts in no balance'),
        );
        expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 36,500');

        // The way back stops as well, and is finished from the other line.
        cut = true;
        await press(t, key('payment-entry-unvoid'));
        await _answer(t, 'Un-void all 9 parts');
        await settle(t, 40);
        expect(wordsOf(t, _front), contains('The connection failed'));
        await _answer(t, 'OK');
        await _answer(t, 'Close');
        expect(parts().where((p) => p.voided), hasLength(2));
        ofVoid = false;
        await press(t, find.text('Open it'));
        expect(
          wordsOf(t, key('payment-entry-void-box')),
          startsWith(
            '2 of the 9 parts of this payment are void, the other 7 still '
            'count.',
          ),
        );
        cut = false;
        await press(t, key('payment-entry-unvoid'));
        await _answer(t, 'Un-void all 2 parts');
        await settle(t, 40);
        expect(_all(), whole, reason: 'to the letter');
        expect(key('payment-entry-void-box'), findsNothing);
        expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 36,500');
      }, before: pay);
    });
  });

  testWidgets('one transfer for three bills of a vendor: the question names '
      'each bill', (t) async {
    await _on(
      t,
      _page(
        (c, ref) => showPaymentEntry(
          c,
          ref,
          ledgerRows([
            for (final x in txns())
              if (x.voucher == VoucherType.payment) x,
          ]).single,
        ),
      ),
      () async {
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        final asked = wordsOf(t, _front);
        for (final n in _shares.keys) {
          expect(asked, contains('• ${roomsBill(n)} · Dr '));
        }
        await _answer(t, 'Cancel');
      },
      before: oweAndPayRooms,
    );
  });

  final minute = matches(RegExp(r'^\d+ [A-Z][a-z]{2} \d{4}, \d\d:\d\d$'));
  for (final (name, open) in [
    (
      'the payment',
      (BuildContext c, WidgetRef ref) {
        showPaymentEntry(c, ref, _payment());
      },
    ),
    (
      'a voucher',
      (BuildContext c, WidgetRef ref) {
        showVoucherDetail(c, _part(73868));
      },
    ),
    (
      'a line of a statement',
      (BuildContext c, WidgetRef ref) {
        showLedgerEntry(c, ref, _part(73868));
      },
    ),
  ]) {
    testWidgets('the window of $name says the minute it was entered: it tells '
        'two of one day apart', (t) async {
      await _on(t, _page(open), () async {
        await press(t, find.text('Open it'));
        expect(saidOf(t, 'Entered on'), minute);
      });
    });
  }
}
