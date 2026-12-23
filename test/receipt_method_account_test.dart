// Correcting a receipt never moves its money by accident (release 24
// repairs: papers major 2, minor 8, minor 12).
//
// Online / IBFT and Cheque are bank methods, as the receive window says.
// The money account of a receipt changes only when the person changed the
// method AND the new method's kind differs (cash for bank, or bank for cash);
// it never changes when the method was not touched. A receipt whose method
// is not one of the five is shown as its own line of the list, selected, and
// keeps its account. Riyals and dollars keep four decimals.
//
// The real AdminRepo on the in-memory Firestore, and the real window.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_cancel.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/receipt_edit_dialog.dart';

import 'support/gill_ledger.dart';
import 'support/signed_in.dart';

final _day = DateTime(2026, 12, 20);

Future<String> _invoice() async {
  seed();
  store.docs['finAccounts/meezan'] = {
    'id': 'meezan',
    'name': 'Meezan Bank',
    'type': 'asset',
    'isCash': true,
    'group': '',
    'openingPkr': 0,
    'order': 1,
    'enabled': true,
  };
  return (await repo.saveInvoice(
    InvoiceDoc(
      number: kInv,
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: 'Gill Travel',
      agencyName: 'Gill Travel',
      phone: '0300-7777777',
      dept: 'umrah',
      items: const [InvoiceItem(title: 'Umrah package', unitPkr: 300000)],
      createdAt: DateTime.utc(2026, 12, 19, 5),
    ),
  )).id;
}

Future<InvoiceDoc> _receive(
  String id,
  num amountPkr, {
  String method = 'Bank Transfer',
  String? into,
  String ref = 'HBL-1',
}) => repo.recordInvoicePayment(
  inv(id),
  amountPkr: amountPkr,
  method: method,
  paidAt: _day,
  reference: ref,
  accountId: into,
);

Future<void> _correct(
  String number, {
  required String method,
  num amountPkr = 100000,
  String reference = 'HBL-1',
}) => repo.editReceipt(
  inv(number),
  amountPkr: amountPkr,
  method: method,
  paidAt: _day,
  reference: reference,
);

/// Debits less credits of one money account, counted by hand.
num _inAccount(String id) => txns()
    .where((t) => !t.voided)
    .fold<num>(
      0,
      (a, t) =>
          a +
          (t.debitAccountId == id ? t.amountPkr : 0) -
          (t.creditAccountId == id ? t.amountPkr : 0),
    );

void main() {
  setUpAll(installLedger);
  setUp(() => store.clear());

  group('Where a method puts the money', () {
    test('Online / IBFT and Cheque are bank methods, Cash is the till', () {
      for (final m in [
        'Bank Transfer',
        'Online / IBFT',
        'Cheque',
        'Card',
        'online/ibft',
        'IBFT',
      ]) {
        expect(cashAccountNameFor(m), 'Bank Account', reason: m);
        expect(isCashMethod(m), isFalse, reason: m);
      }
      expect(cashAccountNameFor('Cash'), 'Cash in Hand');
      expect(isCashMethod('JazzCash'), isTrue);
      expect(isCashMethod(null), isTrue);
    });

    test('a payment verified without an account goes where its method '
        'says: a cheque and an IBFT into the bank', () async {
      for (final (method, account) in [
        ('Cheque', 'bank'),
        ('Online / IBFT', 'bank'),
        ('Card', 'bank'),
        ('Cash', 'cash'),
      ]) {
        final id = await _invoice();
        final r = await _receive(id, 40000, method: method, into: null);
        expect(live(r.number).single.debitAccountId, account, reason: method);
      }
    });
  });

  group('Correcting the method', () {
    test(
      'Bank Transfer to Online / IBFT: the money stays in the bank',
      () async {
        final id = await _invoice();
        final r = (await _receive(id, 100000, into: 'bank')).number;
        await _correct(r, method: 'Online / IBFT', reference: 'IB-1');
        expect(
          (_inAccount('bank'), _inAccount('cash')),
          (100000, 0),
          reason: 'the bank used to go to 0 and the till to 100,000',
        );
        expect(inv(r).paymentMethod, 'Online / IBFT');
        expect(live(r).single.description, contains('via Online / IBFT'));
        expect(inv(id).paymentMethod, 'Online / IBFT');
        expect(referenceInNotes(inv(r).notes), 'IB-1');
      },
    );

    test('a cheque into Meezan, corrected to Bank Transfer and back: it '
        'stays in Meezan', () async {
      final id = await _invoice();
      final r = (await _receive(
        id,
        100000,
        method: 'Cheque',
        into: 'meezan',
        ref: 'CH-1',
      )).number;
      expect(_inAccount('meezan'), 100000);
      await _correct(r, method: 'Bank Transfer', reference: 'CH-1');
      expect((_inAccount('meezan'), _inAccount('bank')), (100000, 0));
      await _correct(r, method: 'Cheque', reference: 'CH-1');
      expect(
        (_inAccount('meezan'), _inAccount('bank'), _inAccount('cash')),
        (100000, 0, 0),
        reason: 'it used to go to the bank, and then to the till',
      );
      expect(live(r).single.debitAccountId, 'meezan');
    });

    test('Bank Transfer to Cash moves it to the till, and Cash to Cheque '
        'back to the bank', () async {
      final id = await _invoice();
      final r = (await _receive(id, 100000, into: 'bank')).number;
      await _correct(r, method: 'Cash');
      expect((_inAccount('bank'), _inAccount('cash')), (0, 100000));
      await _correct(r, method: 'Cheque');
      expect((_inAccount('bank'), _inAccount('cash')), (100000, 0));
      expect(statement(), 200000);
      expect(trial().debit, trial().credit);
    });

    test('a method outside the list, not touched: the money stays', () async {
      final id = await _invoice();
      final r = (await _receive(id, 40000, into: 'bank')).number;
      store.docs['invoices/$r']!['paymentMethod'] = 'JazzCash';
      await _correct(r, method: 'JazzCash', amountPkr: 40000, reference: 'J-2');
      expect((_inAccount('bank'), _inAccount('cash')), (40000, 0));
      expect(inv(r).paymentMethod, 'JazzCash');
      // Changed to Cash by hand, it goes to the till: that is a change of kind.
      await _correct(r, method: 'Cash', amountPkr: 40000, reference: 'J-2');
      expect((_inAccount('bank'), _inAccount('cash')), (0, 40000));
    });
  });

  group('The window', () {
    Future<void> open(WidgetTester t, String number) async {
      await t.pumpWidget(
        consoleOnLedger(
          Consumer(
            builder: (c, ref, _) => TextButton(
              onPressed: () => showReceiptEditor(c, ref, inv(number)),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await _pumps(t);
    }

    for (final had in ['JazzCash', 'Bank', '']) {
      testWidgets(
        'a receipt whose method is "$had" shows it as its own line, '
        'selected, and keeps its account when only the reference changes',
        (t) => FakeServer().run(() async {
          late String r;
          await t.runAsync(() async {
            final id = await _invoice();
            r = (await _receive(id, 40000, into: 'bank')).number;
            store.docs['invoices/$r']!['paymentMethod'] = had.isEmpty
                ? null
                : had;
          });
          await open(t, r);
          expect(
            find.byKey(const ValueKey('receipt-edit-amount')),
            findsOneWidget,
          );
          // The list shows the receipt's own method, selected.
          final shown = had.isEmpty ? 'Not recorded' : had;
          expect(find.text(shown), findsOneWidget, reason: 'selected: $shown');
          await t.tap(find.byKey(const ValueKey('receipt-edit-method')));
          await t.pumpAndSettle();
          expect(find.text(shown), findsWidgets);
          expect(find.text('Cash'), findsWidgets);
          await t.tap(find.text(shown).last);
          await t.pumpAndSettle();
          await t.enterText(
            find.byKey(const ValueKey('receipt-edit-reference')),
            'HBL-2',
          );
          await t.tap(find.byKey(const ValueKey('receipt-edit-save')));
          await _pumps(t);
          expect(
            (_inAccount('bank'), _inAccount('cash')),
            (40000, 0),
            reason: 'the money used to move to the till ($had)',
          );
          expect(inv(r).paymentMethod, had.isEmpty ? null : had);
          expect(referenceInNotes(inv(r).notes), 'HBL-2');
        }),
      );
    }

    testWidgets(
      'Bank Transfer corrected to Online / IBFT through the window',
      (t) => FakeServer().run(() async {
        late String r;
        await t.runAsync(() async {
          final id = await _invoice();
          r = (await _receive(id, 40000, into: 'bank')).number;
        });
        await open(t, r);
        await t.tap(find.byKey(const ValueKey('receipt-edit-method')));
        await t.pumpAndSettle();
        await t.tap(find.text('Online / IBFT').last);
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('receipt-edit-save')));
        await _pumps(t);
        expect((_inAccount('bank'), _inAccount('cash')), (40000, 0));
        expect(inv(r).paymentMethod, 'Online / IBFT');
      }),
    );
  });

  group('Riyals and dollars keep four decimals', () {
    test('the entry of Rs 77,777.50 at 281.35 holds 276.4439 dollars, which '
        'agrees with its rate to the rupee', () {
      expect(amountInCurrency(77777.5, 281.35), 276.4439);
      final t = FinTxn(
        voucher: VoucherType.receipt,
        date: _day,
        debitAccountId: 'bank',
        creditAccountId: 'ar',
        amountPkr: 77777.5,
        currency: 'USD',
        fxRate: 281.35,
        amountFx: amountInCurrency(77777.5, 281.35),
        refNo: '$kRcp-P77777.5',
        description: 'Payment',
        createdBy: 'accounts@example.test',
      );
      expect(t.toMap()['amountFx'], 276.4439);
      expect(
        FinTxn.fromMap('x', t.toMap()).agreesWithItsRate,
        isTrue,
        reason: '276.44 dollars were 1.11 rupees off, and refused',
      );
      expect((276.44 * 281.35 - 77777.5).abs() > 1, isTrue);
    });

    test(
      'the shares of a combined payment in dollars agree with their rate',
      () async {
        final id = await _invoice();
        await repo.recordCombinedPayment(
          [(invoice: inv(id), amountPkr: 77777.5)],
          group: 'MF-CRV-261222-0001',
          method: 'Bank Transfer',
          paidAt: _day,
          accountId: 'bank',
          currency: 'USD',
          fxRate: 281.35,
        );
        final entry = txns().singleWhere(
          (t) => t.voucher == VoucherType.receipt,
        );
        expect(entry.amountFx, 276.4439);
        expect(entry.agreesWithItsRate, isTrue);
      },
    );
  });
}

/// Lets the store's answers and the window's redraws through.
Future<void> _pumps(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}
