// One payment is one voucher (owner, 23 December 2026: "15,252 and 73,868 and
// 110,880 is the one payment of 200,000"). An accountant opens it anywhere: at
// the Vouchers list, in a statement, in the General Ledger, among the recent
// entries, in the payment's own window. Void takes all of it off in one step,
// Un-void brings all of it back, the paper of any part says the whole amount.
// Nothing is ever half voided.
//
// His own figures with Rs 40,000 more that stay on the account, posted through
// the console's real repository over the in-memory database, and voided through
// the real windows and the real writer (lib/data/ledger_entry_writer.dart).
// Made-up names only.
import 'package:cloud_firestore/cloud_firestore.dart'
    show FirebaseException, FirebaseFirestore;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/ledger_entry.dart';
import 'package:mavensfly/data/ledger_entry_writer.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/payment_rows.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/payment_entry.dart';
import 'package:mavensfly/features/admin/widgets/recent_entries.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';
import 'support/statement_bench.dart'
    show
        giveTheBrowserBack,
        handedOver,
        loadPaper,
        pdfWords,
        standInForTheBrowser;

/// What each invoice took of the Rs 240,000; the rest stays on the account.
const _shares = {kNoorA: 15252, kNoorB: 73868, kNoorC: 110880};
const _advance = 40000;

/// A fourth invoice of the same agent, unpaid.
const _open = 'MF-INV-261222-0001';

/// What the invoice C comes to: more than its share, so that it stays part
/// paid.
const _totals = {kNoorA: 15252, kNoorB: 73868, kNoorC: 120880, _open: 90000};

/// What Al Noor Travels owes without the payment.
const _owed = 300000;

Future<void> _books() async {
  await seedExample();
  for (final id in noorIds.values) {
    store.docs.remove('invoices/$id');
  }
  store.docs.removeWhere((path, _) => path.startsWith('finTxns/'));
  noorIds.clear();
  for (final e in _totals.entries) {
    await raiseNoor(e.key, e.value);
  }
  await payExample(on: _shares, onAccount: _advance);
}

List<FinTxn> _parts() => [
  for (final t in txns())
    if (t.voucher == VoucherType.receipt) t,
];

FinTxn _part(num amountPkr) =>
    _parts().firstWhere((t) => t.amountPkr == amountPkr);

List<InvoiceDoc> _docs() => [
  for (final e in store.col('invoices')) inv(e.key.split('/').last),
];

num _paid(String number) => noorInvoice(number).paidPkr;
String _status(String number) => noorInvoice(number).status;

LedgerRow _payment() => ledgerRows(_parts()).firstWhere((r) => r.isShared);

/// Every figure the owner looks at, and what each paper says.
Map<String, Object> _figures() => {
  'bank': bank(),
  'Al Noor owes': partyBalance(alNoor, txns()),
  'books balance': trial().debit == trial().credit,
  'live parts': _parts().where((t) => !t.voided).length,
  for (final n in _totals.keys) n: '${_paid(n)} ${_status(n)}',
  for (final d in _docs())
    if (d.kind == 'receipt') d.number: d.status,
};

/// The books with the payment in them, to the rupee.
final _whole = {
  'bank': 240000,
  'Al Noor owes': _owed - 240000,
  'books balance': true,
  'live parts': 4,
  kNoorA: '15252 paid',
  kNoorB: '73868 paid',
  kNoorC: '110880 partial',
  _open: '0 unpaid',
  'MF-RCP-261220-0001-P15252': 'paid',
  'MF-RCP-261220-0002-P73868': 'paid',
  'MF-RCP-261221-0001-P110880': 'paid',
  kNoorPaid: 'paid',
};

/// And without it.
final _gone = {
  'bank': 0,
  'Al Noor owes': _owed,
  'books balance': true,
  'live parts': 0,
  for (final n in _totals.keys) n: '0 unpaid',
  'MF-RCP-261220-0001-P15252': 'cancelled',
  'MF-RCP-261220-0002-P73868': 'cancelled',
  'MF-RCP-261221-0001-P110880': 'cancelled',
  kNoorPaid: 'cancelled',
};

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
    await loadPaper();
  });

  group('what one entry is', () {
    setUp(() => FakeServer().run(_books));

    test('three invoices and the account: one entry of four lines, whichever '
        'is pressed, with or without the papers', () {
      expect(_figures(), _whole);
      for (final docs in [_docs(), const <InvoiceDoc>[]]) {
        for (final t in _parts()) {
          final e = ledgerEntryOf(t, txns(), docs);
          expect(e.kind, EntryKind.combinedReceipt, reason: t.refNo);
          expect(e.ref, kNoorPaid, reason: t.refNo);
          expect(
            [for (final x in e.lines) x.amountPkr],
            unorderedEquals([15252, 73868, 110880, 40000]),
            reason: t.refNo,
          );
          expect(entryAmountPkr(e), 240000);
        }
      }
    });

    test('100,000, of which 60,000 is on an invoice: one entry of two lines; '
        'another desk that drew the same number is a payment of its own', () {
      final mine = [
        for (final (id, ref, pkr, onAccount) in [
          ('a', 'MF-RCP-261220-0001-P60000', 60000, false),
          ('b', 'MF-CRV-261201-101010', 40000, true),
        ])
          FinTxn(
            id: id,
            voucher: VoucherType.receipt,
            date: DateTime(2026, 12, 1),
            debitAccountId: 'bank',
            creditAccountId: 'ar_agents',
            amountPkr: pkr,
            refNo: ref,
            onAccount: onAccount,
            description: 'Payment — A · Receipt MF-CRV-261201-101010',
            createdBy: 'one@example.test',
          ),
      ];
      final theirs = [
        for (final t in mine)
          FinTxn.fromMap('${t.id}2', {
            ...t.toMap(),
            'refNo': '${t.refNo}-2',
            'createdBy': 'two@example.test',
          }),
      ];
      for (final t in mine) {
        final e = ledgerEntryOf(t, [...theirs, ...mine], const []);
        expect([for (final x in e.lines) x.id], ['a', 'b']);
      }
    });
  });

  // Every door that voids a payment, whichever part of it stands there.
  final doors =
      <String, ({Widget page, Future<void> Function(WidgetTester) void_})>{
        'the payment\'s own window': (
          page: _page((c, ref) => showPaymentEntry(c, ref, _payment())),
          void_: (t) async {
            await press(t, find.text('Open it'));
            await press(t, key('payment-entry-void'));
          },
        ),
        for (final e in [
          ..._shares.entries,
          const MapEntry('the account', _advance),
        ])
          'the voucher window of the part on ${e.key}': (
            page: _page((c, _) => showVoucherDetail(c, _part(e.value))),
            void_: (t) async {
              await press(t, find.text('Open it'));
              await press(t, key('voucher-detail-void'));
            },
          ),
        for (final e in [
          ..._shares.entries,
          const MapEntry('the account', _advance),
        ])
          'the statement window of the part on ${e.key}': (
            page: _page((c, ref) => showLedgerEntry(c, ref, _part(e.value))),
            void_: (t) async {
              await press(t, find.text('Open it'));
              await press(t, key('statement-entry-void'));
            },
          ),
        'Recent 10 entries': (
          page: const SingleChildScrollView(child: RecentEntriesCard()),
          void_: (t) async {
            final i = recentEntries(
              txns(),
            ).indexWhere((e) => e.ref == kNoorPaid);
            await press(t, key('posting-recent-void-$i'));
          },
        ),
        'the Vouchers list': (
          page: const VouchersScreen(),
          void_: (t) async {
            await t.enterText(
              find.widgetWithText(TextField, 'Search ref / party / amount…'),
              kNoorPaid,
            );
            await settle(t);
            await press(
              t,
              find.byTooltip('Void the whole payment (kept for audit)'),
            );
          },
        ),
      };

  for (final MapEntry(key: name, value: door) in doors.entries) {
    testWidgets('void from $name: all four parts, every invoice\'s Paid, the '
        'bank and the statement, in one step', (t) async {
      await _on(t, door.page, () async {
        expect(_figures(), _whole);
        final steps = <List<String>>[];
        store.answerLost = (paths, _) {
          steps.add(paths);
          return false;
        };
        await door.void_(t);
        final asked = wordsOf(t, _front);
        expect(asked, startsWith('Void payment $kNoorPaid?'));
        expect(
          asked,
          contains(
            'This payment of Rs 240,000 is on 3 invoices and on account. All '
            '4 parts are voided together:',
          ),
        );
        for (final e in _shares.entries) {
          expect(
            asked,
            contains('${e.key}: paid Rs ${_money(e.value)} › Rs 0'),
          );
        }
        expect(
          asked,
          contains(
            'On account: Rs 40,000 comes off the account of Al Noor Travels',
          ),
        );
        // Nothing says that a part stays: none does.
        expect(asked, isNot(contains('stays there')));
        expect(_figures(), _whole, reason: 'nothing before the answer');
        await _answer(t, 'Void all 4 parts');
        await settle(t, 20);
        expect(_figures(), _gone);
        final money = [
          for (final s in steps)
            if (s.any((p) => p.startsWith('finTxns/'))) s,
        ];
        expect(money, hasLength(1), reason: 'all of it or nothing');
        expect(t.takeException(), isNull);
      });
    });
  }

  testWidgets('from its own window and back: it stays open, says VOID and who '
      'did it, and Un-void brings every figure back to what it was', (t) async {
    await _on(
      t,
      _page((c, ref) => showPaymentEntry(c, ref, _payment())),
      () async {
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        await _answer(t, 'Void all 4 parts');
        await settle(t, 20);
        expect(_figures(), _gone);
        final window = wordsOf(t, key('payment-entry-dialog'));
        expect(
          window,
          contains(
            'Rs 240,000 | Voided. One payment by Bank Transfer on 3 invoices '
            'and on account | This payment is VOID: it counts in no balance, '
            'statement or report. Un-void below brings all of it back exactly '
            'as posted. | Voided by accounts on ',
          ),
        );
        expect(key('payment-entry-void'), findsNothing);
        expect(key('payment-entry-edit'), findsNothing);

        await press(t, key('payment-entry-unvoid'));
        final asked = wordsOf(t, _front);
        for (final e in _shares.entries) {
          expect(asked, contains(e.key));
        }
        expect(asked, contains('Rs 40,000'));
        await _answer(t, 'Un-void all 4 parts');
        await settle(t, 20);
        expect(_figures(), _whole);
        for (final p in _parts()) {
          expect(p.voidedBy, isEmpty, reason: p.refNo);
          expect(p.paidLoweredPkr, isNull, reason: p.refNo);
        }
        expect(key('payment-entry-void-box'), findsNothing);
        expect(key('payment-entry-void'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
      size: phone,
    );
  });

  testWidgets('one transfer to a vendor for three of his bills: Void in its '
      'window takes all of it off, Un-void brings it back', (t) async {
    List<FinTxn> shares() => [
      for (final x in txns())
        if (x.voucher == VoucherType.payment) x,
    ];
    (num, num, int) held() => (
      bank(),
      partyBalance(haramRooms, txns()),
      shares().where((x) => !x.voided).length,
    );
    await _on(
      t,
      _page((c, ref) => showPaymentEntry(c, ref, ledgerRows(shares()).single)),
      () async {
        expect(held(), (40000, 16130, 3));
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        expect(
          wordsOf(t, _front),
          startsWith(
            'Void $kRoomsPaid? | This voids the whole entry: all 3 lines.',
          ),
        );
        await _answer(t, 'Void all 3 lines');
        await settle(t, 20);
        expect(held(), (240000, 216130, 0));
        await press(t, key('payment-entry-unvoid'));
        await _answer(t, 'Un-void all 3 lines');
        await settle(t, 20);
        expect(held(), (40000, 16130, 3));
      },
      before: oweAndPayRooms,
    );
  });

  testWidgets('when one write of it cannot be made, none is made, and it is '
      'said', (t) async {
    await _on(
      t,
      _page((c, ref) => showPaymentEntry(c, ref, _payment())),
      () async {
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        store.writeFails = (path) => path == 'invoices/${noorIds[kNoorB]}';
        await _answer(t, 'Void all 4 parts');
        await settle(t, 20);
        store.writeFails = null;
        expect(_figures(), _whole);
        expect(key('payment-entry-void-box'), findsNothing);
      },
    );
  });

  testWidgets('money of it that went on another invoice since with Excess '
      'Amount: refused in words, from every part', (t) async {
    await _on(
      t,
      _page((c, ref) => showPaymentEntry(c, ref, _payment())),
      () async {
        final before = _figures();
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        final said = wordsOf(t, _front);
        expect(said, contains(_open));
        expect(said, contains('Excess Amount'));
        expect(_figures(), before);
      },
      before: () => repo.allocateExcessAmount(
        txn: _part(_advance),
        invoice: noorInvoice(_open),
        amountPkr: 25000,
      ),
    );
  });

  testWidgets('a login that may void and not change invoices: refused in '
      'words, nothing is half voided', (t) async {
    await _on(
      t,
      _page((c, ref) => showPaymentEntry(c, ref, _payment())),
      () async {
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        expect(
          wordsOf(t, _front),
          contains('your account may not change invoices'),
        );
        expect(_figures(), _whole);
      },
      me: const StaffMember(
        email: 'accounts@example.test',
        name: 'Clerk',
        department: Department.accounts,
        enabled: true,
        perms: {'invoices.edit': false},
      ),
    );
  });

  testWidgets('who may only read has no door that changes it', (t) async {
    await _on(
      t,
      _page((c, ref) => showPaymentEntry(c, ref, _payment())),
      () async {
        await press(t, find.text('Open it'));
        expect(key('payment-entry-dialog'), findsOneWidget);
        for (final door in ['void', 'unvoid', 'edit']) {
          expect(key('payment-entry-$door'), findsNothing, reason: door);
        }
        expect(key('payment-entry-download'), findsOneWidget);
      },
      me: const StaffMember(
        email: 'reader@example.test',
        name: 'Reader',
        department: Department.accounts,
        enabled: true,
      ),
      perms: const FinanceUser(email: 'reader@example.test'),
    );
  });

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: Edit payment asks which part is wrong, and opens the '
        'editor of that one', (t) async {
      await _on(
        t,
        _page((c, ref) => showPaymentEntry(c, ref, _payment())),
        () async {
          await press(t, find.text('Open it'));
          await press(t, key('payment-entry-edit'));
          expect(
            wordsOf(t, key('payment-edit-which')),
            'Edit payment | $kNoorPaid | Which part is wrong? The others stay '
            'as they are.\n\nIf it is the whole payment, another day or '
            'another bank, void it and record it again in Receive payment. | '
            '$kNoorA | Rs 15,252 | $kNoorB | Rs 73,868 | $kNoorC | '
            'Rs 110,880 | On account | Rs 40,000 | Cancel',
          );
          await press(t, key('payment-edit-part-3'));
          expect(
            wordsOf(t, key('receipt-edit-part-of')),
            contains('Part of one payment of Rs 240,000'),
          );
          await t.enterText(key('receipt-edit-amount'), '45000');
          await settle(t);
          await press(t, key('receipt-edit-save'));
          await settle(t, 20);
          expect(bank(), 245000);
          expect(
            t.widget<Text>(key('payment-entry-amount')).data,
            'Rs 245,000',
            reason: 'the window shows the payment as it is now',
          );
          expect(t.takeException(), isNull);
        },
        size: size,
      );
    });
  }

  for (final (where, size) in [
    ('laptop', laptop),
    ('tablet', const Size(820, 1180)),
    ('phone', phone),
  ]) {
    testWidgets('$where: the Vouchers list has the payment once, with all of '
        'its money and its invoices, and one of each button', (t) async {
      await _on(t, const VouchersScreen(), () async {
        Future<void> search(String words) async {
          await t.enterText(
            find.widgetWithText(TextField, 'Search ref / party / amount…'),
            words,
          );
          await settle(t);
        }

        // Found by its number, by an invoice of it, by the whole amount.
        for (final words in [kNoorPaid, '0002-P73868', '240,000']) {
          await search(words);
          // (The search box holds words too.)
          expect(
            find.byWidgetPredicate(
              (w) => w is Text && (w.data ?? '').contains(kNoorPaid),
            ),
            findsOneWidget,
            reason: words,
          );
          expect(find.textContaining('240,000'), findsWidgets, reason: words);
          for (final e in _shares.entries) {
            expect(
              find.text('${e.key} · ${_money(e.value)}'),
              findsOneWidget,
              reason: words,
            );
          }
          expect(find.text('On account · 40,000'), findsOneWidget);
          expect(
            find.byTooltip('Void the whole payment (kept for audit)'),
            findsOneWidget,
          );
          expect(find.byTooltip('Void voucher (kept for audit)'), findsNothing);
          expect(wordsOf(t, key('voucher-totals')), startsWith('1 voucher |'));
        }
        await press(t, find.byTooltip('View voucher details'));
        expect(key('payment-entry-dialog'), findsOneWidget);
        await press(t, find.text('Close').last);
        // All the vouchers: four invoices and the payment, the sums as before.
        await search('');
        final totals = wordsOf(t, key('voucher-totals'));
        expect(totals, startsWith('5 vouchers |'));
        expect(totals, contains('RECEIVED | Rs 240,000'));
        expect(t.takeException(), isNull);
      }, size: size);
    });
  }

  testWidgets('waiting for approval it is one line of the Vouchers list, and '
      'Approve there is for all four parts, in one step', (t) async {
    await _on(
      t,
      const VouchersScreen(),
      () async {
        final steps = <int>[];
        store.answerLost = (paths, _) {
          steps.add(paths.where((p) => p.startsWith('finTxns/')).length);
          return false;
        };
        await press(
          t,
          find.byWidgetPredicate(
            (w) => switch (w.key) {
              ValueKey(:final String value) => value.startsWith(
                'voucher-approve-',
              ),
              _ => false,
            },
          ),
        );
        final asked = wordsOf(t, _front);
        expect(asked, startsWith('Approve $kNoorPaid?'));
        expect(asked, contains('Rs 240,000'));
        await _answer(t, 'Approve all 4 lines');
        await settle(t, 20);
        expect(_parts().where((p) => !p.approved), isEmpty);
        expect(steps, [4]);
      },
      before: () async {
        for (final p in _parts()) {
          store.docs['finTxns/${p.id}']!['approved'] = false;
        }
      },
    );
  });

  testWidgets('voided it is one line of the General Ledger too, and is brought '
      'back from there', (t) async {
    await _on(
      t,
      const GeneralLedgerScreen(),
      () async {
        await press(t, key('gl-status-Voided'));
        expect(find.text(kNoorPaid), findsWidgets);
        await press(t, find.text(kNoorPaid).first);
        await press(t, key('payment-entry-unvoid'));
        await _answer(t, 'Un-void all 4 parts');
        await settle(t, 20);
        expect(_figures(), _whole);
      },
      size: const Size(1366, 1400),
      before: () async {
        for (final p in _parts()) {
          store.docs['finTxns/${p.id}']!.addAll({
            'voided': true,
            if (!p.onAccount) 'paidLoweredPkr': p.amountPkr,
          });
          store.docs['invoices/${p.refNo}']!['status'] = 'cancelled';
        }
        for (final n in _shares.keys) {
          store.docs['invoices/${noorIds[n]}']!.addAll({
            'paidPkr': 0,
            'status': 'unpaid',
          });
        }
      },
    );
  });

  testWidgets('a part that was voided by itself before: it stands in the '
      'window as gone, Void takes the rest, Un-void brings all of it', (
    t,
  ) async {
    await _on(
      t,
      _page((c, ref) => showPaymentEntry(c, ref, _payment())),
      () async {
        await press(t, find.text('Open it'));
        expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 166,132');
        expect(
          wordsOf(t, key('payment-part-3')),
          allOf(startsWith(kNoorB), contains('Voided. Not in this payment.')),
        );
        await press(t, key('payment-entry-void'));
        final asked = wordsOf(t, _front);
        expect(
          asked,
          contains(
            'This payment of Rs 240,000 is on 3 invoices and on account. The 3 '
            'parts that are left are voided together:',
          ),
        );
        expect(asked, contains('MF-RCP-261220-0002-P73868 was voided before'));
        await _answer(t, 'Void all 3 parts');
        await settle(t, 20);
        expect(bank(), 0);
        expect(partyBalance(alNoor, txns()), _owed);
        expect(_parts().where((x) => !x.voided), isEmpty);
      },
      before: () => repo.saveDoc('finTxns', _part(73868).id, {'voided': true}),
    );
  });

  // The rules look up the invoice of every line that is written, and the
  // database answers twenty look-ups in one write.
  group('over twenty-five invoices', () {
    const number = 'MF-CRV-261223-090909';
    final many = {
      for (var i = 1; i <= 25; i++)
        'MF-INV-261219-${'$i'.padLeft(4, '0')}': 1000 * i,
    };
    Iterable<FinTxn> parts() =>
        _parts().where((p) => combinedGroupOf(p) == number);
    FinTxn part(int i) => parts().firstWhere((p) => p.amountPkr == 1000 * i);

    Future<void> pay() async {
      for (final e in many.entries) {
        await raiseNoor(e.key, e.value);
      }
      await payExample(on: many, onAccount: 500, group: number);
    }

    final window = _page(
      (c, ref) => showPaymentEntry(
        c,
        ref,
        ledgerRows(_parts()).firstWhere((r) => r.number == number),
      ),
    );

    /// Every document as it stands, but for the activity log and for what is
    /// null or not ticked.
    Map<String, Map<String, Object?>> books() => {
      for (final e in store.docs.entries)
        if (!e.key.startsWith('activity/'))
          e.key: {
            for (final f in e.value.entries)
              if (f.value != null && f.value != false) f.key: f.value,
          },
    };

    /// The database takes seventeen lines in one write, and the line [never]
    /// in none.
    void takesSeventeen({String? never}) {
      var reading = false;
      var lines = 0;
      store.onRead = (_) {
        reading = true;
        lines = 0;
      };
      store.denied = (path) {
        if (reading) {
          reading = false;
          return false;
        }
        return path.startsWith('finTxns/') &&
            (path == 'finTxns/$never' || ++lines > 17);
      };
    }

    List<int> stepsOf() {
      final steps = <int>[];
      store.answerLost = (paths, _) {
        steps.add(paths.where((p) => p.startsWith('finTxns/')).length);
        return false;
      };
      return steps;
    }

    testWidgets('void and un-void go in steps, all of it each time', (t) async {
      await _on(t, window, () async {
        final before = books();
        final steps = stepsOf();
        takesSeventeen();
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        await _answer(t, 'Void all 26 parts');
        await settle(t, 40);
        expect(steps, [7, 6, 6, 6, 1]);
        expect(parts().where((p) => !p.voided), isEmpty);
        for (final n in many.keys) {
          expect((_paid(n), _status(n)), (0, 'unpaid'), reason: n);
        }
        expect(bank(), 240000);
        expect([
          for (final e in store.col('activity'))
            if ('${e.value['summary']}'.contains('(step ')) e,
        ], hasLength(5));

        steps.clear();
        await press(t, key('payment-entry-unvoid'));
        await _answer(t, 'Un-void all 26 parts');
        await settle(t, 40);
        expect(steps, [7, 6, 6, 6, 1]);
        expect(books(), before);
        expect(t.takeException(), isNull);
      }, before: pay);
    });

    testWidgets('a step that is refused takes the ones before it back, to the '
        'letter, on the way out and on the way in', (t) async {
      await _on(t, window, () async {
        final before = books();
        takesSeventeen(never: part(25).id);
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        await _answer(t, 'Void all 26 parts');
        await settle(t, 60);
        expect(wordsOf(t, _front), contains('The database refused'));
        await _answer(t, 'OK');
        expect(books(), before);

        store.denied = null;
        await press(t, key('payment-entry-void'));
        await _answer(t, 'Void all 26 parts');
        await settle(t, 40);
        final gone = books();
        expect(parts().where((p) => !p.voided), isEmpty);
        takesSeventeen(never: part(25).id);
        await press(t, key('payment-entry-unvoid'));
        await _answer(t, 'Un-void all 26 parts');
        await settle(t, 60);
        expect(wordsOf(t, _front), contains('The database refused'));
        await _answer(t, 'OK');
        expect(books(), gone, reason: 'also who voided it, and when');
      }, before: pay);
    });

    test('approved in steps as well; one that is refused leaves all of it '
        'waiting', () async {
      await FakeServer().run(() async {
        await _books();
        await pay();
        for (final p in parts()) {
          store.docs['finTxns/${p.id}']!['approved'] = false;
        }
        final before = books();
        Future<void> approve() => FirestoreLedgerEntryWriter(
          FirebaseFirestore.instance,
          byEmail: 'accounts@example.test',
        ).approve([...parts()], logAs: 'Voucher $number approved');
        takesSeventeen(never: part(25).id);
        await expectLater(approve(), throwsA(isA<FirebaseException>()));
        expect(books(), before);
        takesSeventeen();
        final steps = stepsOf();
        await approve();
        expect(steps, [7, 6, 6, 6, 1]);
        expect(parts().where((p) => !p.approved), isEmpty);
      });
    });

    testWidgets('the connection goes on the way: it says how much is done, and '
        'the next press does the rest', (t) async {
      await _on(t, window, () async {
        takesSeventeen();
        store.writeFails = (path) => path == 'finTxns/${part(20).id}';
        await press(t, find.text('Open it'));
        await press(t, key('payment-entry-void'));
        await _answer(t, 'Void all 26 parts');
        await settle(t, 40);
        expect(
          wordsOf(t, _front),
          contains(
            'The connection failed on the way: 19 of the 26 lines of $number '
            'are done, the rest may not be.',
          ),
        );
        await _answer(t, 'OK');
        expect(parts().where((p) => p.voided), hasLength(19));

        store.writeFails = null;
        await press(t, key('payment-entry-void'));
        await _answer(t, 'Void all 7 parts');
        await settle(t, 40);
        expect(parts().where((p) => !p.voided), isEmpty);
        for (final n in many.keys) {
          expect((_paid(n), _status(n)), (0, 'unpaid'), reason: n);
        }
        expect(bank(), 240000);
      }, before: pay);
    });
  });

  group('the paper', () {
    setUp(() => FakeServer().run(_books));

    /// The paper of each part, as the lists and the windows make it.
    List<Map<String, dynamic>> papers(List<InvoiceDoc> docs) => [
      for (final t in _parts())
        receiptPaper(
          docs.where((d) => d.number == t.refNo).firstOrNull ?? inv(t.refNo),
          docs,
          ledger: txns(),
        ).toMap(),
      receiptOfPayment(_payment(), docs, party: alNoor, ledger: txns()).toMap(),
    ];

    test('of any part is the paper of the whole payment, under its one number, '
        'whatever the screens hold', () {
      final given = {
        'number': kNoorPaid,
        'paidPkr': 240000,
        'status': 'paid',
        'relatedNumber': '$kNoorA, $kNoorB, $kNoorC',
        'paymentMethod': 'Bank Transfer',
        'customerName': 'Al Noor Travels',
      };
      for (final docs in [
        _docs(),
        [
          for (final d in _docs())
            if (d.relatedNumber != kNoorB) d,
        ],
      ]) {
        for (final p in papers(docs)) {
          expect(p, containsPair('number', kNoorPaid));
          expect({for (final k in given.keys) k: p[k]}, given);
          expect(
            [
              for (final i in p['items'] as List)
                '${(i as Map)['title']} ${i['unitPkr']}',
            ],
            [
              'Payment against $kNoorA 15252',
              'Payment against $kNoorB 73868',
              'Payment against $kNoorC 110880',
              'Payment on account (advance) 40000',
            ],
          );
        }
      }
    });

    test('says VOID, all of it, once the payment is void', () {
      for (final p in _parts()) {
        store.docs['finTxns/${p.id}']!['voided'] = true;
      }
      for (final p in papers(_docs())) {
        expect(
          (p['number'], p['paidPkr'], p['status']),
          (kNoorPaid, 240000, 'cancelled'),
        );
      }
    });

    test('a desk that sees its own papers only has the paper of its part', () {
      final own = _docs().firstWhere((d) => d.relatedNumber == kNoorB);
      final p = receiptPaper(own, [own]);
      expect((p.number, p.paidPkr), (kNoorPaid, 73868));
      expect(p.relatedNumber, kNoorB);
    });
  });

  group('as it is printed', () {
    setUp(standInForTheBrowser);
    tearDown(giveTheBrowserBack);

    testWidgets('from the payment\'s window, live and void', (t) async {
      await _on(
        t,
        _page((c, ref) => showPaymentEntry(c, ref, _payment())),
        () async {
          await press(t, find.text('Open it'));
          final live = pdfWords(await handedOver(t, 'Download receipt'));
          if (live == null) {
            return markTestSkipped('pdftotext is not installed');
          }
          expect(live, contains('240,000'));
          expect(live, isNot(contains('VOID')));
          await press(t, key('payment-entry-void'));
          await _answer(t, 'Void all 4 parts');
          await settle(t, 20);
          final gone = pdfWords(await handedOver(t, 'Download receipt'))!;
          expect(gone, contains('VOID'));
          expect(gone, contains('240,000'));
          expect(gone, contains(kNoorPaid));
        },
      );
    });

    testWidgets('from the statement\'s window of one part', (t) async {
      await _on(
        t,
        _page((c, ref) => showLedgerEntry(c, ref, _part(73868))),
        () async {
          await press(t, find.text('Open it'));
          final words = pdfWords(await handedOver(t, 'Download receipt'));
          if (words == null) {
            return markTestSkipped('pdftotext is not installed');
          }
          expect(words, contains(kNoorPaid));
          expect(words, contains('240,000'));
          for (final n in _shares.keys) {
            expect(words, contains('Payment against $n'));
          }
        },
      );
    });
  });
}

String _money(num v) =>
    v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
