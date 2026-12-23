// One payment received for several invoices, through the window and the
// console's real repository on the in-memory database (rule R11: pressing
// again never posts twice). The shares are posted one after another; these
// are the times when that stops half-way.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';

import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _second = 'MF-INV-261220-0002';
const _phone = Size(390, 844);
const _laptop = Size(1280, 900);

/// The repository, answering a combined payment only when [open] is done.
class _Slow extends AdminRepo {
  _Slow() : super(accountsMember);
  final open = Completer<void>();

  /// What the window said was received.
  num? received;

  @override
  Future<List<InvoiceDoc>> recordCombinedPayment(
      List<({InvoiceDoc invoice, num amountPkr})> shares,
      {required String group,
      required String method,
      required DateTime paidAt,
      String reference = '',
      String? accountId,
      String payerName = '',
      String remarks = '',
      String currency = 'PKR',
      double fxRate = 0,
      num? receivedPkr,
      OnAccountPart? onAccount}) async {
    received = receivedPkr;
    await open.future;
    return super.recordCombinedPayment(shares,
        group: group,
        method: method,
        paidAt: paidAt,
        reference: reference,
        accountId: accountId,
        payerName: payerName,
        remarks: remarks,
        currency: currency,
        fxRate: fxRate,
        receivedPkr: receivedPkr,
        onAccount: onAccount);
  }
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  /// The audit's invoice, which owes Rs 50,000: its share of the payment
  /// pays it in full, so it leaves the list of unpaid invoices.
  late String first;

  /// A second one of Rs 300,000, unpaid.
  late String second;

  Finder key(String k) => find.byKey(ValueKey(k));
  String words(WidgetTester t, String k) => t.widget<Text>(key(k)).data!;

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 14; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)));
      await t.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> press(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(f);
    await settle(t);
  }

  /// The books, and the window over them.
  Future<void> onTheseBooks(
      WidgetTester t, Size size, Future<void> Function() body,
      {AdminRepo? writer}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await FakeServer().run(() async {
      await t.runAsync(() async {
        first = await stepsOneToFour();
        second = (await repo.saveInvoice(InvoiceDoc(
          number: _second,
          partyType: 'b2b',
          agentId: 'AG1',
          customerName: 'Gill Travel',
          agencyName: 'Gill Travel',
          phone: '0300-7777777',
          dept: 'umrah',
          items: const [
            InvoiceItem(title: 'Umrah package x 2', unitPkr: 300000)
          ],
          paymentMethod: 'Bank Transfer',
          createdAt: DateTime.utc(2026, 12, 20, 5),
        )))
            .id;
      });
      expect((bank(), inv(first).balancePkr), (250000, 50000));
      await t.pumpWidget(consoleOnLedger(
          Consumer(builder: (context, ref, _) {
            // The Invoices screen under the window keeps both loaded.
            ref.watch(invoicesProvider);
            ref.watch(finTxnsProvider);
            return Center(
                child: FilledButton(
                    onPressed: () => showCombinedReceipt(context),
                    child: const Text('Receive for several invoices')));
          }),
          writer: writer));
      await settle(t);
      await body();
      // The message at the end leaves by itself.
      await t.pump(const Duration(seconds: 11));
      await settle(t);
    });
  }

  /// Opens the window on Gill Travel, all of whose unpaid invoices are then
  /// ticked, and types the payment.
  Future<void> type(WidgetTester t, String amount,
      {String reference = 'HBL-22'}) async {
    // The card of the payment before stands until it is closed.
    final close = key('posted-close');
    if (close.evaluate().isNotEmpty) await press(t, close);
    await press(t, find.text('Receive for several invoices'));
    await press(t, key('combined-account-a:AG1'));
    await t.enterText(key('combined-amount'), amount);
    await settle(t);
    await t.enterText(key('combined-reference'), reference);
    await settle(t);
  }

  Future<void> post(WidgetTester t) async {
    await press(t, key('combined-post'));
    await press(t, key('combined-confirm'));
  }

  /// The connection fails wherever something of [invoice] is written.
  void connectionFailsAt(String id, String number) {
    final receipt = number.replaceFirst('INV', 'RCP');
    store.writeFails = (path) => path == 'invoices/$id' || path.contains(receipt);
  }

  List<FinTxn> receiptsOf(String number) => [
        for (final t in txns())
          if (!t.voided &&
              t.refNo.startsWith(number.replaceFirst('INV', 'RCP')))
            t,
      ];

  /// The combined number every receipt of the payment carries.
  Set<String> groups() => {
        for (final e in store.col('invoices'))
          if ('${e.value['receiptGroup'] ?? ''}'.isNotEmpty)
            '${e.value['receiptGroup']}',
      };

  for (final size in [_phone, _laptop]) {
    testWidgets('the connection fails at the second invoice, '
        '${size.width.toInt()} wide: Post payment again posts the rest and '
        'nothing twice', (t) async {
      await onTheseBooks(t, size, () async {
        await type(t, '110000');
        connectionFailsAt(second, _second);
        await post(t);

        // Rs 50,000 is in the bank; the first invoice is paid and not in the
        // list of unpaid ones any more.
        expect(bank(), 300000);
        expect(inv(first).status, 'paid');
        expect(
            words(t, 'entry-shell-error'),
            'Rs 50,000 is posted on $kInv. The connection failed, so it is '
            'not known whether the other Rs 60,000 was posted. Press Post '
            'payment again; what is posted is not posted twice.');
        final painted = t.renderObject<RenderParagraph>(find.descendant(
            of: key('entry-shell-error'), matching: find.byType(RichText)));
        expect(painted.didExceedMaxLines, isFalse);

        // The payment stands there as it was asked for, and cannot be
        // shared out again.
        expect(
            find.descendant(
                of: key('combined-share-of-$first'),
                matching: find.text('Posted')),
            findsOneWidget);
        expect(
            find.descendant(
                of: key('combined-share-of-$second'),
                matching: find.text('No answer yet')),
            findsOneWidget);
        expect(find.text('Gill Travel  ·  1 of 2 invoices posted'),
            findsOneWidget);
        expect(key('combined-amount'), findsNothing);
        expect(find.byType(Checkbox), findsNothing);
        expect(find.text('Share again'), findsNothing);
        expect(find.text('Change account'), findsNothing);

        // It fails again: nothing more is posted, and it says the same.
        await press(t, key('combined-post'));
        expect(bank(), 300000);
        expect(words(t, 'entry-shell-error'),
            contains('not known whether the other Rs 60,000 was posted'));

        store.writeFails = null;
        await press(t, key('combined-post'));
        expect(find.byType(CombinedReceiptDialog), findsNothing);
        expect(bank(), 360000, reason: 'Rs 110,000 received, once');
        expect((inv(first).paidPkr, inv(second).paidPkr), (300000, 60000));
        expect(receiptsOf(_second).single.amountPkr, 60000);
        expect(
            [for (final r in receiptsOf(kInv)) r.amountPkr], [100000, 50000]);
        expect(groups(), hasLength(1));
        // The card has the whole payment, not what the last press added.
        for (final words in [
          'Rs 110,000',
          'received into Bank Account and shared over 2 invoices',
          groups().single,
        ]) {
          expect(
              find.descendant(
                  of: key('posted-card'), matching: find.text(words)),
              findsOneWidget,
              reason: words);
        }
        // And the statement: 600,000 sold, 100,000 + 150,000 + 110,000 in.
        expect(statement(), 240000);
      });
    });
  }

  testWidgets('it fails at the first invoice: nothing is posted, the form '
      'stays with the reason, and the same payment posts all of it',
      (t) async {
    await onTheseBooks(t, _phone, () async {
      await type(t, '110000');
      connectionFailsAt(first, kInv);
      await post(t);
      expect(bank(), 250000);
      // Nothing is in the ledger, so the window is not half posted: the
      // form stays as it was typed, and says why.
      expect(find.text('Gill Travel  ·  0 of 2 invoices posted'),
          findsNothing);
      expect(key('combined-amount'), findsOneWidget);
      expect(
          words(t, 'entry-shell-error'),
          'The connection failed, so it is not known whether Rs 110,000 was '
          'posted. Press Post payment again; what is posted is not posted '
          'twice.');
      store.writeFails = null;
      await post(t);
      expect(bank(), 360000);
      expect((inv(first).paidPkr, inv(second).paidPkr), (300000, 60000));
    });
  });

  testWidgets('a payment that is refused before anything is posted can still '
      'be changed', (t) async {
    await onTheseBooks(t, _laptop, () async {
      await type(t, '110000');
      // Somebody else receives Rs 20,000 on the first invoice meanwhile: the
      // window has not heard of it when Post is pressed.
      await press(t, key('combined-post'));
      await t.runAsync(() => repo.recordInvoicePayment(inv(first),
          amountPkr: 20000,
          method: 'Cash',
          paidAt: DateTime(2026, 12, 21)));
      await press(t, key('combined-confirm'));
      expect(bank(), 250000);
      // The refusal's own words, with the way for this window, which
      // stayed open with everything typed.
      expect(
          words(t, 'entry-shell-error'),
          'Paid on $kInv changed after the payment window was opened '
          '(Rs 250,000 then, Rs 270,000 now), for example by Excess Amount, '
          'Take off or another payment. Nothing was posted this time. Press '
          'Share again, then Post payment.');
      expect(key('combined-amount'), findsOneWidget);
      // The list has moved on: the first invoice owes Rs 30,000 now.
      await press(t, key('combined-respread'));
      await post(t);
      expect(bank(), 360000);
      expect((inv(first).paidPkr, inv(second).paidPkr), (300000, 80000));
    });
  });

  testWidgets('closed half-way, it says how much is left; opened again, the '
      'question names what is posted already', (t) async {
    await onTheseBooks(t, _phone, () async {
      await type(t, '110000');
      connectionFailsAt(second, _second);
      await post(t);
      store.writeFails = null;
      final group = groups().single;
      final asks = 'Rs 50,000 is posted on $kInv (receipt $group) and stays '
          'there. It is not known whether Rs 60,000 was posted: the '
          'connection failed. Look on the account first, and record it later '
          'only when it is not there.';

      // The cross, the Cancel button and the browser's Back all ask.
      await press(t, find.byTooltip('Close'));
      expect(find.text(asks), findsOneWidget);
      await press(t, find.text('Cancel').last);
      expect(find.text(asks), findsNothing);
      expect(find.byType(CombinedReceiptDialog), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.text(asks), findsOneWidget);
      await press(t, find.text('Cancel').last);
      await press(t, find.text('Cancel'));
      expect(find.text(asks), findsOneWidget);
      await press(t, find.text('Close window'));
      expect(find.byType(CombinedReceiptDialog), findsNothing);
      // What is posted has its card, which does not say more than is known.
      expect(find.text('Rs 50,000'), findsOneWidget);
      expect(
          find.text('It is not known whether the other Rs 60,000 of '
              'Rs 110,000 was posted: the connection failed. Look on the '
              'account first.'),
          findsOneWidget);

      // The clerk types the bank slip once more: Rs 110,000, HBL-22.
      await type(t, '110000');
      await press(t, key('combined-post'));
      expect(
          words(t, 'combined-already-posted'),
          'Rs 50,000 with reference HBL-22 is already posted on $kInv '
          '(receipt $group). If it is part of this payment, go back and post '
          'only what is not posted yet.');
      await press(t, find.text('Go back'));
      await t.enterText(key('combined-amount'), '60000');
      await settle(t);
      await post(t);
      expect(bank(), 360000);
      expect((inv(first).paidPkr, inv(second).paidPkr), (300000, 60000));
      expect(groups(), hasLength(2), reason: 'a receipt of its own');
    });
  });

  testWidgets('another payment of the same account is not questioned; nor is '
      'a receipt that was voided', (t) async {
    await onTheseBooks(t, _laptop, () async {
      await type(t, '110000');
      await post(t);
      expect(bank(), 360000);
      await type(t, '40000', reference: 'HBL-23');
      await press(t, key('combined-post'));
      expect(key('combined-confirm'), findsOneWidget);
      expect(key('combined-already-posted'), findsNothing);
      await press(t, find.text('Go back'));

      await t.enterText(key('combined-reference'), 'HBL-22');
      await settle(t);
      await press(t, key('combined-post'));
      expect(words(t, 'combined-already-posted'),
          startsWith('Rs 110,000 with reference HBL-22 is already posted on'));
      await press(t, find.text('Go back'));

      await t.runAsync(() async {
        for (final r in [...receiptsOf(kInv), ...receiptsOf(_second)]) {
          if (r.description.contains('HBL-22')) {
            await repo.saveDoc('finTxns', r.id, {'voided': true});
          }
        }
      });
      await settle(t);
      await press(t, key('combined-post'));
      expect(key('combined-confirm'), findsOneWidget);
      expect(key('combined-already-posted'), findsNothing);
      await press(t, find.text('Go back'));
      await press(t, find.text('Cancel'));
    });
  });

  testWidgets('while it is posting the window cannot be closed; the books are '
      'told how much was received', (t) async {
    final slow = _Slow();
    await onTheseBooks(t, _phone, writer: slow, () async {
      await type(t, '110000');
      await post(t);
      expect(find.text('Posting…'), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.text('Posting…'), findsOneWidget);
      expect(slow.received, 110000);
      slow.open.complete();
      await settle(t);
      expect(find.byType(CombinedReceiptDialog), findsNothing);
      expect(bank(), 360000);
    });
  });

  group('the receipts that look like the payment about to be posted', () {
    InvoiceDoc receipt(String notes,
            {String method = 'Cash', DateTime? paidAt, num pkr = 50000}) =>
        InvoiceDoc(
          number: 'MF-RCP-261219-0001-P$pkr',
          kind: 'receipt',
          customerName: 'Gill Travel',
          phone: '',
          dept: 'umrah',
          items: const [],
          paidPkr: pkr,
          notes: notes,
          paymentMethod: method,
          relatedNumber: kInv,
          paidAt: paidAt ?? DateTime(2026, 12, 22, 9),
        );
    final today = DateTime(2026, 12, 22, 17);

    test('go by the reference, whatever the day and the method', () {
      final same = receipt('Combined receipt MF-CRV-1 · Ref: HBL-22',
          method: 'Cheque', paidAt: DateTime(2026, 12, 1));
      expect(
          receiptsLike([
            same,
            receipt('Ref: HBL-2', method: 'Bank Transfer'),
            receipt('Ref: HBL-222', method: 'Bank Transfer'),
            receipt('', method: 'Bank Transfer'),
          ], reference: ' HBL-22 ', method: 'Bank Transfer', paidAt: today),
          [same]);
    });

    test('and without one by the method and the day', () {
      final same = receipt('Paid by: Bilal Ahmed');
      expect(
          receiptsLike([
            same,
            receipt('Ref: 77'),
            receipt('', method: 'Card'),
            receipt('', paidAt: DateTime(2026, 12, 21, 9)),
          ], reference: '', method: 'Cash', paidAt: today),
          [same]);
      expect(
          alreadyPostedText([same], reference: '', method: 'Cash'),
          'Rs 50,000 received by Cash on the same day is already posted on '
          '$kInv (receipt MF-RCP-261219-0001-P50000). If it is part of this '
          'payment, go back and post only what is not posted yet.');
    });
  });
}
