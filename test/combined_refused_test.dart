// One payment for several invoices that the database refuses, or that
// stops half-way, through the window and the console's real repository on
// the in-memory database (release 24, screens review: majors 2 and 3,
// minor 20). Nothing posted: the form stays with everything typed and the
// reason is said in plain words. Half posted: the words say what is in the
// ledger and what is not, and never invite posting the money twice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/combined_receipt_dialog.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _two = 'MF-INV-261220-0002';

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  late String one, two;

  /// Gill Travel's two invoices (the first owes Rs 50,000, the second
  /// Rs 300,000) and the window over them.
  Future<void> onBooks(
    WidgetTester t,
    Size size,
    Future<void> Function() body, {
    Books books = const Books(),
  }) async {
    windowSize(t, size);
    await FakeServer().run(() async {
      await t.runAsync(() async {
        one = await stepsOneToFour();
        two = await secondInvoice();
      });
      expect((bank(), inv(one).balancePkr), (250000, 50000));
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
                  child: const Text('Receive for several invoices'),
                ),
              );
            },
          ),
          books: books,
        ),
      );
      await settle(t);
      await body();
      store.writeFails = null;
      store.onRead = null;
      await t.pump(const Duration(seconds: 11));
      await settle(t);
      await t.pumpWidget(const SizedBox());
    });
  }

  /// Opens the window on Gill Travel, whose two unpaid invoices are then
  /// ticked, and types Rs 110,000 with its reference and remarks.
  Future<void> type(WidgetTester t) async {
    await press(t, find.text('Receive for several invoices'));
    await press(t, key('combined-account-a:AG1'));
    await t.enterText(key('combined-amount'), '110000');
    await settle(t);
    await t.enterText(key('combined-reference'), 'HBL-22');
    await settle(t);
    await t.enterText(key('combined-remarks'), 'cheque handed over by Bilal');
    await settle(t);
  }

  Future<void> post(WidgetTester t) async {
    await press(t, key('combined-post'));
    await press(t, key('combined-confirm'));
  }

  String error(WidgetTester t) =>
      t.widget<Text>(key('entry-shell-error')).data ?? '';

  String typed(WidgetTester t, String k) =>
      t.widget<TextField>(key(k)).controller!.text;

  /// Between the first share and the second, somebody changes the second
  /// invoice.
  void meanwhile(Map<String, dynamic> change) {
    var done = false;
    store.onRead = (p) {
      if (!done && p == 'invoices/$two' && inv(one).status == 'paid') {
        done = true;
        store.docs['invoices/$two']!.addAll(change);
      }
    };
  }

  for (final (where, size) in [('phone', phone), ('laptop', laptop)]) {
    testWidgets('$where: refused by the database on a day of a closed '
        'month, the form stays and says the month', (t) async {
      await onBooks(
        t,
        size,
        books: const Books(closedThrough: '2026-12'),
        () async {
          await type(t);
          // As firestore.rules answers for a day of a closed month.
          store.writeFails = (p) =>
              p.startsWith('finTxns/') ? denied(p) : false;
          await post(t);
          expect(
            error(t),
            'Nothing was posted. ${monthName(monthKey(DateTime.now()))} is '
            'closed. Ask the CEO to reopen the month.',
          );
          // Everything typed is still there, so the date can be changed.
          expect(typed(t, 'combined-amount'), '110000');
          expect(typed(t, 'combined-reference'), 'HBL-22');
          expect(typed(t, 'combined-remarks'), 'cheque handed over by Bilal');
          expect(key('combined-date'), findsOneWidget);
          debugPrint(
            'COMBINED REFUSED ${size.width.round()} px: the reason at '
            '${t.getRect(key('entry-shell-error'))}, the amount box at '
            '${t.getRect(key('combined-amount'))}, the date at '
            '${t.getRect(key('combined-date'))}, Post payment at '
            '${t.getRect(key('combined-post'))}',
          );
          expect(
            find.text('Not posted yet'),
            findsNothing,
            reason: 'nothing was posted, so the window is not half posted',
          );
          expect(bank(), 250000);
          // Leaving: nothing is half posted, only what is typed would go.
          await press(t, find.text('Cancel'));
          expect(find.text('Close before all of it is posted?'), findsNothing);
          expect(find.text('Close without posting?'), findsOneWidget);
          await press(t, find.text('Close without posting'));
          expect(key('combined-post'), findsNothing);
        },
      );
    });

    testWidgets('$where: denied for another reason, the standard sentence', (
      t,
    ) async {
      await onBooks(t, size, () async {
        await type(t);
        store.writeFails = (p) => p.startsWith('finTxns/') ? denied(p) : false;
        await post(t);
        expect(
          error(t),
          'Nothing was posted. Your account does not have permission for '
          'this action. Ask an admin to grant it under User Management.',
        );
        expect(typed(t, 'combined-amount'), '110000');
        expect(bank(), 250000);
        await press(t, find.text('Cancel'));
      });
    });

    testWidgets('$where: the connection fails before anything is posted', (
      t,
    ) async {
      await onBooks(t, size, () async {
        await type(t);
        store.writeFails = (p) => p.startsWith('finTxns/') ? offline(p) : false;
        await post(t);
        expect(
          error(t),
          'The connection failed, so it is not known whether Rs 110,000 was '
          'posted. Press Post payment again; what is posted is not posted '
          'twice.',
        );
        expect(typed(t, 'combined-amount'), '110000');
        expect(bank(), 250000);
        store.writeFails = null;
        // The same press, once the line is back: posted once.
        await post(t);
        expect(bank(), 360000);
        expect(key('combined-post'), findsNothing);
      });
    });

    testWidgets('$where: the second invoice goes to another account '
        'half-way', (t) async {
      await onBooks(t, size, () async {
        store.docs['parties/AG2'] = {...noorTours.toMap()};
        await type(t);
        await press(t, key('combined-post'));
        meanwhile({
          'agentId': 'AG2',
          'customerName': 'Noor Tours',
          'agencyName': 'Noor Tours',
          'phone': '0300-8888888',
        });
        await press(t, key('combined-confirm'));
        store.onRead = null;
        final first = error(t);
        expect(
          first,
          startsWith(
            'Rs 50,000 is posted on MF-INV-261219-0001. Rs 60,000 '
            'is not posted: ',
          ),
        );
        expect(
          first,
          endsWith(
            '. Press Post payment again to post only what is not '
            'posted yet.',
          ),
        );
        expect(first, isNot(contains('not posted twice')));
        expect(find.text('Posted'), findsOneWidget);
        expect(find.text('Not posted yet'), findsOneWidget);
        expect(bank(), 300000);
        debugPrint(
          'COMBINED HALF-POSTED ${size.width.round()} px: the words at '
          '${t.getRect(key('entry-shell-error'))}, Post payment at '
          '${t.getRect(key('combined-post'))}',
        );

        await press(t, key('combined-post'));
        final second = error(t);
        expect(
          second,
          startsWith(
            'Nothing was posted this time. Rs 50,000 stays posted '
            'on MF-INV-261219-0001. Rs 60,000 for $_two was not '
            'posted: ',
          ),
        );
        expect(second, contains('Noor Tours'));
        expect(second, endsWith('. Record only that Rs 60,000 later.'));
        expect(second, isNot(contains('record the payment once more')));
        expect(second, isNot(contains('Nothing was posted.')));
        expect(find.text('Posted'), findsOneWidget);
        expect(find.text('Not posted'), findsOneWidget);
        expect(find.text('Not posted yet'), findsNothing);
        expect(
          (bank(), inv(one).paidPkr, inv(two).paidPkr),
          (300000, 300000, 0),
          reason: 'the Rs 50,000 is posted once, the Rs 60,000 never',
        );

        // Leaving: the first button says what it does.
        await press(t, find.text('Cancel'));
        expect(find.text('Close before all of it is posted?'), findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Stay here'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Close window'),
          findsOneWidget,
        );
        await press(t, find.text('Stay here'));
        expect(key('combined-post'), findsOneWidget, reason: 'stayed');
        await press(t, find.text('Cancel'));
        await press(t, find.text('Close window'));
        expect(key('combined-post'), findsNothing);
      });
    });

    testWidgets('$where: the second invoice is cancelled half-way', (t) async {
      await onBooks(t, size, () async {
        await type(t);
        await press(t, key('combined-post'));
        meanwhile({'status': 'cancelled'});
        await press(t, key('combined-confirm'));
        store.onRead = null;
        expect(
          error(t),
          startsWith(
            'Rs 50,000 is posted on MF-INV-261219-0001. Rs 60,000 '
            'is not posted: ',
          ),
        );
        await press(t, key('combined-post'));
        final second = error(t);
        expect(
          second,
          startsWith(
            'Nothing was posted this time. Rs 50,000 stays posted '
            'on MF-INV-261219-0001. Rs 60,000 for $_two was not '
            'posted: ',
          ),
        );
        expect(second, contains('cancelled'));
        expect(second, endsWith('. Record only that Rs 60,000 later.'));
        expect(find.text('Not posted'), findsOneWidget);
        expect(bank(), 300000);
        await press(t, find.text('Cancel'));
        await press(t, find.text('Close window'));
      });
    });
  }

  group('the words alone', () {
    final posted = [
      InvoiceDoc(
        number: 'MF-RCP-261219-0001-P300000',
        kind: 'receipt',
        customerName: 'Gill Travel',
        phone: '0300',
        dept: 'umrah',
        items: const [InvoiceItem(title: 'Payment', unitPkr: 50000)],
        paidPkr: 50000,
        relatedNumber: 'MF-INV-261219-0001',
      ),
    ];
    InvoiceDoc invoice(String n) => InvoiceDoc(
      number: n,
      customerName: 'Gill Travel',
      phone: '0300',
      dept: 'umrah',
      items: const [InvoiceItem(title: 'Umrah package', unitPkr: 300000)],
    );
    final shares = [
      (invoice: invoice('MF-INV-261219-0001'), amountPkr: 50000),
      (invoice: invoice(_two), amountPkr: 60000),
    ];

    test('stopped half-way, and nothing this time', () {
      expect(
        stoppedHalfWayText(
          posted: posted,
          shares: shares,
          reason: 'the posting stopped at $_two',
        ),
        'Rs 50,000 is posted on MF-INV-261219-0001. Rs 60,000 is not '
        'posted: the posting stopped at $_two. Press Post payment again to '
        'post only what is not posted yet.',
      );
      expect(
        nothingThisTimeText(
          posted: posted,
          shares: shares,
          reason:
              '$_two is on Noor Tours now: it was changed after this '
              'window was opened',
        ),
        'Nothing was posted this time. Rs 50,000 stays posted on '
        'MF-INV-261219-0001. Rs 60,000 for $_two was not posted: $_two is '
        'on Noor Tours now: it was changed after this window was opened. '
        'Record only that Rs 60,000 later.',
      );
    });

    test('a line that broke: neither that the rest is posted nor that it is '
        'not', () {
      const reason = 'the connection failed at $_two';
      expect(
        stoppedHalfWayText(posted: posted, shares: shares, reason: reason),
        'Rs 50,000 is posted on MF-INV-261219-0001. The connection failed, so '
        'it is not known whether the other Rs 60,000 was posted. Press Post '
        'payment again; what is posted is not posted twice.',
      );
      expect(
        nothingThisTimeText(posted: posted, shares: shares, reason: reason),
        'Rs 50,000 is posted on MF-INV-261219-0001. The connection failed, so '
        'it is not known whether Rs 60,000 for $_two was posted. Press Post '
        'payment again; what is posted is not posted twice.',
      );
    });

    test('the reason is taken out of what the posting says', () {
      expect(
        combinedReasonText(
          StateError(
            '$_two is on Noor Tours now: it was changed after this window '
            'was opened. Nothing was posted. Close this window, open the '
            'invoice again and record the payment once more.',
          ),
        ),
        '$_two is on Noor Tours now: it was changed after this window was '
        'opened',
      );
      expect(
        combinedReasonText(
          StateError(
            '$_two: This invoice is cancelled. '
            'Raise a new invoice rather than recording a payment against '
            'it. Nothing was posted.',
          ),
        ),
        '$_two: This invoice is cancelled. Raise a new invoice rather than '
        'recording a payment against it',
      );
    });
  });
}
