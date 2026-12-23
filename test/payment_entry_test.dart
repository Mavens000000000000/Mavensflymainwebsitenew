// The window of one payment, whole (owner, 23 December 2026): all of its
// money, how it came, the invoices it went on, and one receipt for the whole
// of it. Each part still opens its own entry. What its Void, Un-void and Edit
// do is in entry_payment_test.dart.
//
// The owner's own example, over the console's real repository on the
// in-memory database.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/payment_rows.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/payment_entry.dart';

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

/// Opens the first line of several parts, or the first line at all, from a
/// list as the console's lists do.
Future<void> open(
  WidgetTester t,
  Size size, {
  StaffMember me = manager,
  FinanceUser perms = managerPerms,
  bool Function(InvoiceDoc d)? recent,
  bool byParty = true,
}) async {
  windowSize(t, size);
  await t.pumpWidget(
    consoleWindows(
      Consumer(
        builder: (context, ref, _) {
          final rows = ledgerRows(
            (ref.watch(finTxnsProvider).value ?? const <FinTxn>[]).where(
              (t) => t.voucher != VoucherType.sale,
            ),
            byParty: byParty,
          );
          ref.watch(invoicesProvider);
          ref.watch(partiesProvider);
          ref.watch(finAccountsProvider);
          return Center(
            child: TextButton(
              onPressed: () => showPaymentEntry(
                context,
                ref,
                rows.where((r) => r.isShared).firstOrNull ?? rows.first,
              ),
              child: const Text('Open the line'),
            ),
          );
        },
      ),
      me: me,
      perms: perms,
      recent: recent,
    ),
  );
  await settle(t);
  await press(t, find.text('Open the line'));
}

Future<void> onBooks(
  WidgetTester t,
  Future<void> Function() body, {
  Future<void> Function()? pay,
}) => FakeServer().run(() async {
  await t.runAsync(() async {
    await seedExample();
    await (pay ?? payExample)();
  });
  await body();
  await t.pumpWidget(const SizedBox());
});

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
    await loadPaper();
  });
  setUp(standInForTheBrowser);
  tearDown(giveTheBrowserBack);

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    testWidgets('$where: Rs 200,000 whole, its three invoices, and what is '
        'owed after it', (t) async {
      await onBooks(t, () async {
        await open(t, size);
        expect(key('payment-entry-dialog'), findsOneWidget);
        final words = wordsOf(t, key('payment-entry-dialog'));
        expect(words, startsWith('Payment | $kNoorPaid | Al Noor Travels'));
        expect(
          words,
          contains(
            'Rs 200,000 | One payment by Bank Transfer on 3 '
            'invoices',
          ),
        );
        for (final (i, said) in [
          (0, '$kNoorA | Receipt MF-RCP-261220-0001-P15250'),
          (1, '$kNoorB | Receipt MF-RCP-261220-0002-P110880'),
          (2, '$kNoorC | Receipt MF-RCP-261221-0001-P73870'),
        ]) {
          expect(wordsOf(t, key('payment-part-$i')), startsWith(said));
        }
        expect(wordsOf(t, key('payment-part-0')), contains('Rs 15,250'));
        expect(wordsOf(t, key('payment-part-1')), contains('Rs 110,880'));
        expect(wordsOf(t, key('payment-part-2')), contains('Rs 73,870'));
        // DetailRow writes its value as text that can be copied.
        final said = [
          for (final v in t.widgetList<SelectableText>(
            find.descendant(
              of: key('payment-entry-dialog'),
              matching: find.byType(SelectableText),
            ),
          ))
            v.data,
        ];
        expect(
          said,
          containsAll([
            kNoorPaid,
            'Bank Transfer',
            '554821',
            'Kamran',
            'Bank Account',
            'Rs 200,000',
            'Rs 16,130',
            'Approved',
          ]),
        );
        expect(find.text('Print receipt'), findsOneWidget);
        expect(find.text('Download receipt'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    });
  }

  testWidgets('one receipt of Rs 200,000 with the three invoices on it, also '
      'when the screens do not hold every paper', (t) async {
    await onBooks(t, () async {
      for (final recent in <bool Function(InvoiceDoc)?>[
        null,
        // The newest papers only: two of the three receipts are not loaded.
        (d) => d.kind != 'receipt' || d.relatedNumber == kNoorC,
        (d) => false,
      ]) {
        await open(t, laptop, recent: recent);
        final words = pdfWords(await handedOver(t, 'Download receipt'));
        if (words == null) return markTestSkipped('pdftotext is not installed');
        expect(words, contains(kNoorPaid));
        expect(words, contains('200,000'));
        for (final (number, amount) in [
          (kNoorA, '15,250'),
          (kNoorB, '110,880'),
          (kNoorC, '73,870'),
        ]) {
          expect(words, contains('Payment against $number'));
          expect(words, contains(amount));
        }
        expect(words, contains('Al Noor Travels'));
        expect(words, contains('554821'));
        await t.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('a button opens the invoice, another the part itself, with '
      'everything that could be done with it', (t) async {
    await onBooks(t, () async {
      await open(t, laptop);
      await press(t, key('payment-part-invoice-1'));
      expect(key('statement-entry-dialog'), findsOneWidget);
      expect(
        wordsOf(t, key('statement-entry-dialog')),
        startsWith('Invoice · $kNoorB'),
      );
      await press(t, find.text('Close').last);
      await press(t, key('payment-part-entry-1'));
      final words = wordsOf(t, key('statement-entry-dialog'));
      expect(words, startsWith('Receipt · MF-RCP-261220-0002-P110880'));
      for (final button in [
        'View PDF',
        'Download receipt',
        'Edit receipt',
        'Void entry',
      ]) {
        expect(words, contains(button));
      }
    });
  });

  testWidgets('who may only read sees no edit, and all the papers', (t) async {
    await onBooks(t, () async {
      await open(
        t,
        laptop,
        me: const StaffMember(
          email: 'reader@example.test',
          name: 'Reader',
          department: Department.accounts,
          enabled: true,
        ),
        perms: const FinanceUser(email: 'reader@example.test'),
      );
      final words = wordsOf(t, key('payment-entry-dialog'));
      expect(words, isNot(contains('Open / edit entry')));
      expect(find.text('Open entry'), findsNWidgets(3));
      expect(find.text('Download receipt'), findsOneWidget);
    });
  });

  testWidgets('a part that was voided since is out of the payment, and the '
      'window says so', (t) async {
    await onBooks(t, () async {
      await open(t, laptop);
      final last = noorReceipts().firstWhere((t) => t.amountPkr == 73870);
      await t.runAsync(
        () => FirebaseFirestore.instance.doc('finTxns/${last.id}').update({
          'voided': true,
        }),
      );
      await settle(t);
      expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 126,130');
      expect(
        wordsOf(t, key('payment-part-2')),
        allOf(startsWith(kNoorC), contains('Voided. Not in this payment.')),
      );
      expect(
        wordsOf(t, key('payment-entry-dialog')),
        contains('One payment by Bank Transfer on 2 invoices'),
      );
    });
  });

  testWidgets('what stays on the account, and what of it went on an invoice '
      'since', (t) async {
    await onBooks(
      t,
      () async {
        await open(t, phone);
        expect(
          wordsOf(t, key('payment-entry-dialog')),
          contains('One payment by Bank Transfer on 2 invoices and on account'),
        );
        expect(
          wordsOf(t, key('payment-part-2')),
          allOf(
            startsWith('On account | On no invoice yet.'),
            contains('Rs 73,870'),
          ),
        );
        await t.runAsync(
          () => repo.allocateExcessAmount(
            txn: noorReceipts().firstWhere((t) => t.onAccount),
            invoice: noorInvoice(kNoorC),
            amountPkr: 50000,
          ),
        );
        await settle(t);
        expect(
          wordsOf(t, key('payment-part-2')),
          startsWith(
            '1 invoice + on account | $kNoorC · 50,000 | On account · 23,870',
          ),
        );
        await press(t, key('payment-tag-$kNoorC'));
        // On a phone the number stands on a line of its own.
        expect(
          wordsOf(t, key('statement-entry-dialog')),
          startsWith('Invoice | $kNoorC | '),
        );
      },
      pay: () =>
          payExample(on: {kNoorA: 15250, kNoorB: 110880}, onAccount: 73870),
    );
  });

  testWidgets('a line of one entry opens the window it always had', (t) async {
    await onBooks(t, () async {
      await open(t, laptop);
      expect(key('payment-entry-dialog'), findsNothing);
      expect(key('statement-entry-dialog'), findsOneWidget);
    }, pay: () => payExample(on: {kNoorA: 15250}));
  });

  testWidgets('one deposit whose parts are on two accounts names them', (
    t,
  ) async {
    await onBooks(t, () async {
      final part = noorReceipts().firstWhere((t) => t.amountPkr == 73870);
      store.docs['finTxns/${part.id}']!['partyId'] = gill.id;
      await open(t, laptop, byParty: false);
      expect(t.widget<Text>(key('payment-entry-amount')).data, 'Rs 200,000');
      expect(wordsOf(t, key('payment-part-0')), contains('Al Noor Travels'));
      expect(wordsOf(t, key('payment-part-2')), contains('Gill Travel'));
    });
  });
}
