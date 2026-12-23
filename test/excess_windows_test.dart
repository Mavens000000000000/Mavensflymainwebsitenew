// The Excess Amount windows (release 24, screens review: minors 7, 11, 12
// and 19 b): the "Applied to an invoice" window keeps its words and Close
// on the screen with twelve invoices; after an Allocate every box is worked
// out afresh; a refusal writes both amounts with Rs and separators; money
// that waits for approval is said to wait; Allocate pressed twice in one
// moment applies the money once. The real repository on the in-memory
// database, in the console's own look, on a phone and a laptop.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

/// Gill Travel's Rs 1,234,567.50 voucher, spread over [n] invoices of
/// Rs 100,000 each besides the first.
Future<void> spread(int n) async {
  final id = await stepsOneToFour();
  final first = store.docs['invoices/$id']!;
  for (var i = 2; i <= n; i++) {
    store.docs['invoices/x$i'] = {
      ...first,
      'number': 'MF-INV-261219-${'$i'.padLeft(4, '0')}',
      'paidPkr': 100000,
      'status': 'partial',
    };
  }
  store.docs['finTxns/onacc1']!.addAll({
    'amountPkr': 1234567.5,
    'invoiceAllocations': [
      {'invoiceNumber': kInv, 'amountPkr': 150000},
      for (var i = 2; i <= n; i++)
        {
          'invoiceNumber': 'MF-INV-261219-${'$i'.padLeft(4, '0')}',
          'amountPkr': 100000,
        },
    ],
  });
}

/// A second and a third receipt on Gill's account, not yet applied.
void moreOnAccount(List<(int, num)> vouchers) {
  for (final (i, a) in vouchers) {
    store.docs['finTxns/onacc$i'] = {
      ...onAccount(amountPkr: a).toMap(),
      'refNo': 'MF-VCH-26122$i-00000$i',
    };
  }
}

/// The real repository on a slow line: Allocate takes 400 ms to answer, so
/// a second press in that time reaches the window before the first answer
/// does. On the in-memory database alone the answer came back before the
/// second press, and a window without its guard still passed.
class _Slow extends AdminRepo {
  _Slow(super.me);

  @override
  Future<void> allocateExcessAmount({
    required FinTxn txn,
    required InvoiceDoc invoice,
    required num amountPkr,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return super.allocateExcessAmount(
      txn: txn,
      invoice: invoice,
      amountPkr: amountPkr,
    );
  }
}

String typed(WidgetTester t, String k) =>
    t.widget<TextField>(key(k)).controller!.text;

String? said(WidgetTester t, String k) =>
    key(k).evaluate().isEmpty ? null : t.widget<Text>(key(k)).data;

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  test('a refusal writes both amounts with Rs and separators', () {
    final voucher = FinTxn.fromMap('v', {
      ...onAccount(amountPkr: 20000).toMap(),
      'refNo': 'MF-VCH-261222-000002',
    });
    final source = ExcessSource(voucher, 20000, 0);
    final invoice = InvoiceDoc(
      number: kInv,
      customerName: 'Gill Travel',
      phone: '0300',
      dept: 'umrah',
      items: const [InvoiceItem(title: 'Umrah package', unitPkr: 300000)],
      paidPkr: 250000,
      status: 'partial',
    );
    expect(
      allocationError(source: source, invoice: invoice, amountPkr: 25000),
      'Only Rs 20,000 is left unallocated on MF-VCH-261222-000002.',
    );
    expect(
      allocationError(
        source: ExcessSource(voucher, 60000, 0),
        invoice: invoice,
        amountPkr: 60000,
      ),
      '$kInv only owes Rs 50,000.',
    );
    expect(
      waitingApprovalText(gill, [voucher]),
      'Rs 20,000 (MF-VCH-261222-000002) waits for approval and can be '
      'applied after that.',
    );
  });

  /// [child] over Gill Travel's books after [before].
  Future<void> onBooks(
    WidgetTester t,
    Size size, {
    required Future<void> Function() before,
    required Future<void> Function() body,
    Widget child = const VouchersScreen(),
    AdminRepo? writer,
  }) async {
    windowSize(t, size);
    await FakeServer({
      '/admin/books': {'approvalLimitPkr': 100000000, 'canApprove': true},
    }).run(() async {
      await t.runAsync(before);
      await t.pumpWidget(consoleWindows(child, writer: writer));
      await settle(t);
      await body();
      await t.pump(const Duration(seconds: 11));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  /// A button that opens Excess Amount on the invoice [id] holds.
  Widget opener(String Function() id) => Builder(
    builder: (context) => Center(
      child: TextButton(
        onPressed: () => showExcessAllocation(context, inv(id())),
        child: const Text('go'),
      ),
    ),
  );

  for (final (w, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets('$w: "Applied to an invoice" with twelve invoices keeps its '
        'words and Close on the screen', (t) async {
      await onBooks(
        t,
        size,
        before: () => spread(12),
        body: () async {
          await press(t, key('voucher-info-onacc1'));
          await press(t, key('voucher-detail-void'));
          final refusal = key('applied-refusal');
          expect(refusal, findsOneWidget);
          expect(t.takeException(), isNull, reason: 'nothing overflows');
          final words = find.descendant(
            of: refusal,
            matching: find.textContaining('cannot be voided yet'),
          );
          expect(words.hitTestable(), findsOneWidget);
          final buttons = find.descendant(
            of: refusal,
            matching: find.byType(FilledButton),
          );
          expect(buttons, findsNWidgets(12));
          final close = find.descendant(
            of: refusal,
            matching: find.widgetWithText(TextButton, 'Close'),
          );
          expect(close.hitTestable(), findsOneWidget);
          debugPrint(
            'APPLIED WINDOW ${size.width.round()} px as opened: window '
            '${t.getRect(refusal)}, words at ${t.getRect(words)}, Close at '
            '${t.getRect(close)}, first button at ${t.getRect(buttons.first)}',
          );
          // The last invoice's button is reached by scrolling the words.
          await t.ensureVisible(buttons.last);
          await t.pump(const Duration(milliseconds: 300));
          expect(buttons.last.hitTestable(), findsOneWidget);
          expect(close.hitTestable(), findsOneWidget);
          debugPrint(
            'APPLIED WINDOW ${size.width.round()} px: words at '
            '${t.getRect(words)}, Close at ${t.getRect(close)}, last button '
            'at ${t.getRect(buttons.last)}',
          );
          // One of them opens the invoice's own window.
          await t.ensureVisible(buttons.at(1));
          await t.pump(const Duration(milliseconds: 300));
          await press(t, buttons.at(1));
          expect(find.byType(ExcessAllocationDialog), findsOneWidget);
          expect(
            find.textContaining('MF-INV-261219-0002'),
            findsWidgets,
            reason: 'the second invoice\'s own window opened',
          );
          expect(store.docs['finTxns/onacc1']!['voided'], isNot(true));
        },
      );
    });
  }

  testWidgets('phone: after an Allocate the other boxes are worked out '
      'afresh, and pressed as suggested they go through', (t) async {
    late String id;
    await onBooks(
      t,
      phone,
      child: opener(() => id),
      before: () async {
        id = await stepsOneToFour();
        moreOnAccount([(2, 30000), (3, 45000)]);
      },
      body: () async {
        await press(t, find.text('go'));
        // Rs 50,000 is owed: both boxes suggest what they can.
        expect(typed(t, 'excess-amount-onacc2'), '30,000');
        expect(typed(t, 'excess-amount-onacc3'), '45,000');
        await press(t, key('excess-allocate-onacc2'));
        expect(inv(id).paidPkr, 280000);
        expect(said(t, 'excess-error'), isNull);
        // Rs 20,000 is owed now: the other box says so.
        expect(typed(t, 'excess-amount-onacc3'), '20,000');
        await press(t, key('excess-allocate-onacc3'));
        expect(said(t, 'excess-error'), isNull);
        expect(inv(id).paidPkr, 300000);
        expect(inv(id).status, 'paid');
        expect(txn('onacc3').allocatedToInvoicesPkr, 20000);
      },
    );
  });

  testWidgets('phone: the refusals in the window write Rs with separators', (
    t,
  ) async {
    late String id;
    await onBooks(
      t,
      phone,
      child: opener(() => id),
      before: () async {
        id = await stepsOneToFour();
        moreOnAccount([(2, 20000), (3, 60000)]);
      },
      body: () async {
        await press(t, find.text('go'));
        await t.enterText(key('excess-amount-onacc2'), '25000');
        await press(t, key('excess-allocate-onacc2'));
        expect(
          said(t, 'excess-error'),
          'Only Rs 20,000 is left unallocated on MF-VCH-261222-000002.',
        );
        await t.enterText(key('excess-amount-onacc3'), '60000');
        await press(t, key('excess-allocate-onacc3'));
        expect(said(t, 'excess-error'), '$kInv only owes Rs 50,000.');
        expect(inv(id).paidPkr, 250000);
      },
    );
  });

  testWidgets('phone: money that waits for approval is said to wait', (
    t,
  ) async {
    late String id;
    await onBooks(
      t,
      phone,
      child: opener(() => id),
      before: () async {
        id = await stepsOneToFour();
        store.docs['finTxns/onacc2'] = {
          ...onAccount(amountPkr: 50000).toMap(),
          'refNo': 'MF-VCH-261221-000004',
          'approved': false,
        };
      },
      body: () async {
        await press(t, find.text('go'));
        expect(key('excess-none'), findsNothing);
        expect(
          said(t, 'excess-waiting'),
          'Rs 50,000 (MF-VCH-261221-000004) waits for approval and can be '
          'applied after that.',
        );
        // Not offered: it is not in the balances yet.
        expect(key('excess-allocate-onacc2'), findsNothing);
      },
    );
  });

  testWidgets('phone: with nothing waiting at all, the window says so', (
    t,
  ) async {
    late String id;
    await onBooks(
      t,
      phone,
      child: opener(() => id),
      before: () async => id = await stepsOneToFour(),
      body: () async {
        await press(t, find.text('go'));
        expect(key('excess-waiting'), findsNothing);
        expect(
          said(t, 'excess-none'),
          'Nothing on this account is waiting to be applied: every payment '
          'and credit is already applied to an invoice.',
        );
      },
    );
  });

  for (final apart in [false, true]) {
    testWidgets(
      'phone: Allocate pressed twice ${apart ? 'one frame apart' : 'in the same moment'} '
      'on a slow line applies the money once',
      (t) async {
        late String id;
        await onBooks(
          t,
          phone,
          child: opener(() => id),
          writer: _Slow(manager),
          before: () async {
            id = await stepsOneToFour();
            moreOnAccount([(2, 60000)]);
          },
          body: () async {
            await press(t, find.text('go'));
            await t.enterText(key('excess-amount-onacc2'), '20000');
            await settle(t, 3);
            final button = key('excess-allocate-onacc2');
            await t.ensureVisible(button);
            await t.pump(const Duration(milliseconds: 300));
            final at = t.getCenter(button);
            await t.tapAt(at);
            if (apart) await t.pump(const Duration(milliseconds: 16));
            await t.tapAt(at);
            await settle(t, 20);
            debugPrint(
              'TWICE ${apart ? 'apart' : 'at once'}: '
              '${wordsOf(t, find.byType(ExcessAllocationDialog))} | fault: '
              '${t.takeException()}',
            );
            expect(inv(id).paidPkr, 270000);
            expect(txn('onacc2').allocatedToInvoicesPkr, 20000);
            expect(txn('onacc2').invoiceAllocations, hasLength(1));
            expect(said(t, 'excess-done'), 'Rs 20,000 allocated to $kInv.');
          },
        );
      },
    );
  }
}
