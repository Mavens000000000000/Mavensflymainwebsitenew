// The money lands, the answer does not come, and the button is pressed again
// (rule R11: pressing again never posts twice). The form of ONE invoice read
// the invoice afresh after such a press and judged the same money against the
// new figures: Rs 10,000 was posted a second time without a word, and
// Rs 50,000 was offered to the account, where it stood twice. The console's
// real repository on the in-memory database, through the invoice's own form.
//
// Beside it: the number of a payment, which two desks shared in one second,
// and whose payment a receipt on the same invoice is.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart'
    show newPaymentNumber;
import 'package:mavensfly/features/admin/widgets/admin_ui.dart' show rs;

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

/// Another person in Accounts.
final _nida = AdminRepo(
  const StaffMember(
    email: 'nida@example.test',
    name: 'Nida',
    department: Department.accounts,
  ),
);

/// Every receipt that stands, as `number amount account`.
List<String> _receipts() => [
  for (final t in txns())
    if (t.voucher == VoucherType.receipt && !t.voided)
      '${t.refNo} ${t.amountPkr}${t.onAccount ? ' on account' : ''}',
]..sort();

/// What the bank and the till hold together.
num _received() => txns()
    .where((t) => t.voucher == VoucherType.receipt && !t.voided)
    .fold<num>(0, (a, t) => a + t.amountPkr);

void _heal() => store
  ..readFails = null
  ..writeFails = null
  ..answerLost = null
  ..onRead = null;

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  /// The invoice of Rs 50,000.
  late String id;
  final rest = key('receive-rest-on-account');
  String error(WidgetTester t) =>
      t.widget<Text>(key('entry-shell-error')).data!;

  /// The form, from the invoice's window.
  Future<void> openForm(WidgetTester t) async {
    if (find.byType(AlertDialog).evaluate().isEmpty) {
      await press(t, find.byTooltip('Open').first);
    }
    await press(t, find.text('Receive payment').last);
  }

  /// Invoices & Receipts over that one invoice, its window, and its form.
  Future<void> onForm(WidgetTester t, Future<void> Function() body) async {
    windowSize(t, laptop);
    await FakeServer().run(() async {
      await t.runAsync(() async {
        seed();
        id = await secondInvoice(number: kInv, unitPkr: 50000);
      });
      await t.pumpWidget(
        consoleWindows(
          const AdminInvoicesSection(),
          me: ceo,
          writer: AdminRepo(ceo),
        ),
      );
      await settle(t);
      await openForm(t);
      await body();
      _heal();
      await t.pump(const Duration(seconds: 13));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  Future<void> type(WidgetTester t, num pkr, {bool cash = false}) async {
    if (cash) {
      await press(t, key('receive-method'));
      await press(t, find.text('Cash').last);
    }
    await t.enterText(key('receive-amount'), '$pkr');
    if (!cash) await t.enterText(key('receive-reference'), 'HBL-9');
    await settle(t, 4);
  }

  /// Record payment: the money lands on the invoice, and then the line is
  /// dead, so that the window hears nothing of it.
  Future<void> landsUnanswered(WidgetTester t) async {
    store.answerLost = (paths, transaction) {
      if (!transaction || !paths.contains('invoices/$id')) return false;
      store.readFails = (_) => true;
      store.writeFails = (_) => true;
      return true;
    };
    await press(t, key('receive-save'));
    await settle(t, 20);
    _heal();
    await settle(t, 10);
  }

  for (final cash in [false, true]) {
    for (final pkr in [50000, 30000, 10000]) {
      final how = cash ? 'cash' : 'by bank';
      testWidgets('${rs(pkr)} of Rs 50,000 $how: pressed again it is there '
          'once, and nothing is offered to the account', (t) async {
        await onForm(t, () async {
          await type(t, pkr, cash: cash);
          await landsUnanswered(t);
          final once = ['MF-RCP-261219-0001-P$pkr $pkr'];
          expect(_receipts(), once);
          // Neither that it is recorded nor that it is not: nobody knows.
          expect(
            error(t),
            'The connection failed, so it is not known whether ${rs(pkr)} '
            'was recorded. Press Record payment again: what is recorded is '
            'not recorded twice.',
          );
          expect(rest, findsNothing);

          await press(t, key('receive-save'));
          await settle(t, 20);
          expect(key('receive-save'), findsNothing, reason: 'the form closed');
          expect(_receipts(), once);
          expect((_received(), inv(id).paidPkr), (pkr, pkr));
          expect(statement(), 50000 - pkr);
        });
      });
    }
  }

  /// The receipt stands since ten minutes: longer than a second press takes.
  void longAgo() {
    for (final e in store.col('invoices')) {
      if (e.value['kind'] == 'receipt') {
        store.docs[e.key]!['createdAt'] = DateTime.now()
            .subtract(const Duration(minutes: 10))
            .toUtc()
            .toIso8601String();
      }
    }
  }

  testWidgets('pressed again after ten minutes: the bank reference still '
      'says that it is the same payment', (t) async {
    await onForm(t, () async {
      await type(t, 10000);
      await landsUnanswered(t);
      longAgo();
      await press(t, key('receive-save'));
      await settle(t, 20);
      expect(key('receive-save'), findsNothing);
      expect(_receipts(), ['MF-RCP-261219-0001-P10000 10000']);
    });
  });

  testWidgets('cash has no reference: after ten minutes it is named, and '
      'posted only when the accountant says that more came in', (t) async {
    await onForm(t, () async {
      await type(t, 10000, cash: true);
      await landsUnanswered(t);
      longAgo();
      await press(t, key('receive-save'));
      await settle(t, 20);
      expect(
        error(t),
        'Rs 10,000 by Cash is already on $kInv (receipt '
        'MF-RCP-261219-0001-P10000). Nothing was posted this time. If more '
        'came in, record it once more.',
      );
      expect(_received(), 10000);
      await press(t, key('receive-save'));
      await settle(t, 20);
      expect(key('receive-save'), findsNothing);
      expect(_receipts(), [
        'MF-RCP-261219-0001-P10000 10000',
        'MF-RCP-261219-0001-P20000 10000',
      ]);
    });
  });

  testWidgets('the form was closed and opened again: the same money is named '
      'first, and never offered to the account', (t) async {
    await onForm(t, () async {
      await type(t, 30000);
      await landsUnanswered(t);
      await press(t, find.widgetWithText(TextButton, 'Cancel').last);
      // Closing says no more than anybody knows.
      expect(
        wordsOf(t, find.byType(AlertDialog).last),
        contains(
          'The connection failed, so it is not known whether this payment '
          'was posted. Look on the account before you enter it again.',
        ),
      );
      await press(t, find.text('Close window'));
      expect(key('receive-save'), findsNothing);

      // Rs 20,000 is still owed. The bank slip is typed once more.
      await openForm(t);
      await type(t, 30000);
      await press(t, key('receive-save'));
      expect(
        error(t),
        'Rs 30,000 with reference HBL-9 is already on $kInv (receipt '
        'MF-RCP-261219-0001-P30000). Nothing was posted this time. If more '
        'came in, post it with Receive payment in Invoices & Receipts.',
      );
      expect(rest, findsNothing);
      expect(_receipts(), hasLength(1));
    });
  });

  testWidgets('the same after a smaller amount: it is asked once, and posted '
      'when Record payment is pressed again', (t) async {
    await onForm(t, () async {
      await type(t, 10000);
      await landsUnanswered(t);
      await press(t, find.widgetWithText(TextButton, 'Cancel').last);
      await press(t, find.text('Close window'));
      await openForm(t);
      await type(t, 10000);
      await press(t, key('receive-save'));
      expect(
        error(t),
        'Rs 10,000 with reference HBL-9 is already on $kInv (receipt '
        'MF-RCP-261219-0001-P10000). Nothing was posted this time. If more '
        'came in, press Record payment once more.',
      );
      expect(_received(), 10000);
      await press(t, key('receive-save'));
      await settle(t, 20);
      expect(key('receive-save'), findsNothing);
      expect(_received(), 20000);
    });
  });

  group('two payments on one invoice', () {
    const g = 'MF-CRV-261223-101500';
    final at = DateTime(2026, 12, 22, 9);

    Future<List<InvoiceDoc>> pay(
      AdminRepo by,
      List<(InvoiceDoc, num)> on, {
      num rest = 0,
      String ref = '',
    }) => by.recordCombinedPayment(
      [for (final (d, a) in on) (invoice: d, amountPkr: a)],
      group: g,
      method: ref.isEmpty ? 'Cash' : 'Bank Transfer',
      paidAt: at,
      reference: ref,
      receivedPkr: on.fold<num>(rest, (a, s) => a + s.$2),
      onAccount: rest > 0 ? (account: gill, amountPkr: rest) : null,
    );

    /// Firestore answers a range of numbers in their order: the neighbour's
    /// `-2` stands in front of what has none.
    void inOrder() {
      final all = {...store.docs};
      String number(String k) =>
          '${all[k]!['refNo'] ?? all[k]!['number'] ?? k}';
      final keys = all.keys.toList()
        ..sort((a, b) => number(a).compareTo(number(b)));
      store.docs
        ..clear()
        ..addAll({for (final k in keys) k: all[k]!});
    }

    test('mine stopped half-way, a neighbour took the -2 on the same '
        'invoice: his is not mine, and mine goes on', () async {
      seed();
      final a = await secondInvoice(number: kInv, unitPkr: 200000);
      final copy = inv(a);
      store.writeFails = (p) => p == 'invoices/$g' ? offline(p) : false;
      await expectLater(
        pay(repo, [(copy, 9000)], rest: 5000, ref: 'A1'),
        throwsA(isA<CombinedPaymentStopped>()),
      );
      _heal();
      await pay(_nida, [(inv(a), 100000)], ref: 'B1');
      expect(
        store.col('invoices').map((e) => e.value['receiptGroup']),
        contains('$g-2'),
      );
      inOrder();
      await pay(repo, [(copy, 9000)], rest: 5000, ref: 'A1');
      expect(_receipts(), [
        '$g 5000 on account',
        'MF-RCP-261219-0001-P109000 100000',
        'MF-RCP-261219-0001-P9000 9000',
      ]);
    });

    test(
      'cash of the same sum from a neighbour is never answered as mine',
      () async {
        seed();
        final one = await secondInvoice(number: kInv, unitPkr: 50000);
        final two = await secondInvoice(unitPkr: 200000);
        final copies = <(InvoiceDoc, num)>[
          (inv(one), 50000),
          (inv(two), 20000),
        ];
        store.writeFails = (p) =>
            p.startsWith('invoices/MF-RCP-261220-0002') ? offline(p) : false;
        await expectLater(
          pay(repo, copies),
          throwsA(isA<CombinedPaymentStopped>()),
        );
        _heal();
        await pay(_nida, [(inv(two), 20000)]);
        inOrder();
        // My Rs 20,000 is not in the books, and it is said so.
        await expectLater(
          pay(repo, copies),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('Nothing was posted this time'),
            ),
          ),
        );
        expect(_received(), 70000);
      },
    );

    test('a part of a payment is known by the whole of its number', () {
      expect(saysPartOf('AUTO · Payment $kInv · Receipt $g', g), isTrue);
      expect(saysPartOf('Payment $kInv · Receipt $g · Ref: B1', g), isTrue);
      expect(saysPartOf('Payment $kInv · Receipt $g-2 · Ref: B1', g), isFalse);
      expect(saysPartOf('Payment $kInv · Receipt ${g}37', g), isFalse);
      expect(saysPartOf('Payment $kInv', g), isFalse);
    });
  });

  test('the number of a payment goes down to the hundredth of a second: two '
      'desks in one second have two', () {
    final at = DateTime(2026, 12, 23, 10, 15, 7, 370);
    expect(newPaymentNumber(at), 'MF-CRV-261223-10150737');
    expect(
      newPaymentNumber(at.add(const Duration(milliseconds: 10))),
      'MF-CRV-261223-10150738',
    );
    // As the statement and the ledger read it.
    expect(RegExp(r'^MF-CRV-[0-9-]+$').hasMatch(newPaymentNumber(at)), isTrue);
    expect(
      isNumberOfPayment('${newPaymentNumber(at)}-2', newPaymentNumber(at)),
      isTrue,
    );
  });
}
