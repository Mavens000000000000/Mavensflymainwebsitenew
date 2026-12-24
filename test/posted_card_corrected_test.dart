// After Edit on the card of a posting, the person stands in front of the entry
// that counts. Release 3 never changes a posted amount in place: it voids the
// entry and posts a corrected copy under a number of its own. The card stayed
// with the void one: "Voided, Rs 18,450", printed that, opened that, and had
// no Edit any more, while the recent entries under it said Rs 18,540.
//
// Every kind of posting is made here through its own window on the real
// repository, and corrected, opened, printed and voided from its card.
// Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/ledger_entry.dart' show EntryWords;
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;
import 'package:mavensfly/features/admin/admin_invoices.dart'
    show AdminInvoicesSection;
import 'package:mavensfly/features/admin/widgets/admin_ui.dart' show rs;

import 'support/accounts_desk.dart';
import 'support/statement_bench.dart'
    show
        giveTheBrowserBack,
        handedOver,
        handedOverName,
        loadPaper,
        pdfWords,
        standInForTheBrowser;

final card = key('posted-card');
final journalCard = key('journal-posted-card');
String said(WidgetTester t) =>
    wordsIn(t, card).replaceAll('\u00A0', ' '); // `Rs 18,450` in one piece
String window(WidgetTester t, String k) => wordsIn(t, key(k));

/// The entries of [voucher] in the ledger, the last one written first.
List<FinTxn> written(VoucherType voucher) => [
  for (final t in deskRows())
    if (t.voucher == voucher) t,
]..sort((a, b) => b.createdAt!.compareTo(a.createdAt!));

/// Closes the window on top, not the card under it.
Future<void> closeWindow(WidgetTester t) async {
  await t.tap(
    find
        .descendant(
          of: find.byType(Dialog).last,
          matching: find.widgetWithText(TextButton, 'Close'),
        )
        .last,
  );
  await settle(t);
}

Future<void> typeAmount(WidgetTester t, num pkr) async {
  await t.enterText(key('voucher-edit-amount'), '$pkr');
  await press(t, key('voucher-edit-save'));
}

/// The voucher that Print on the card hands over is that of [entry].
Future<void> printsVoucherOf(WidgetTester t, FinTxn entry) async {
  final paper = pdfWords(await handedOver(t, 'Print'));
  expect(handedOverName, contains(entry.refNo));
  if (paper == null) return; // No pdftotext on this computer.
  expect(paper, contains('Voucher No: ${entry.refNo} '));
  expect(paper, contains(rs(entry.amountPkr)));
  expect(paper, isNot(contains('VOID')));
}

void desk_(String what, Future<void> Function(WidgetTester t) body) =>
    testWidgets(what, (t) async {
      await FakeServer({
        '/admin/next-invoice-number': {'number': 'MF-INV-20261224-0001'},
      }).run(() => body(t));
      expect(t.takeException(), isNull);
    });

void main() {
  setUpAll(() async {
    await installDesk();
    await loadPaper();
  });
  setUp(() async {
    await seedDesk();
    standInForTheBrowser();
  });
  tearDown(giveTheBrowserBack);

  final kinds =
      <String, (Future<void> Function(WidgetTester), VoucherType, String, num)>{
        'an expense': (
          postExpense,
          VoucherType.expense,
          'Expense posted',
          18540,
        ),
        'a transfer': (
          postTransfer,
          VoucherType.transfer,
          'Transfer posted',
          55000,
        ),
        'a vendor bill': (
          postBill,
          VoucherType.bill,
          'Vendor bill posted',
          41000,
        ),
        'a payment to a vendor': (
          payMakkahRooms,
          VoucherType.payment,
          'Vendor paid',
          180000,
        ),
        'a credit note': (
          (t) => postNote(t, credit: true),
          VoucherType.journal,
          'Credit note posted',
          5500,
        ),
        'a debit note': (
          (t) => postNote(t, credit: false),
          VoucherType.journal,
          'Debit note posted',
          5500,
        ),
      };
  for (final MapEntry(key: name, value: (post, voucher, title, pkr))
      in kinds.entries) {
    desk_('$name corrected from its card: the card, its View and its Print '
        'are the corrected entry', (t) async {
      await openDesk(t, const PostingCenterScreen());
      await post(t);
      final old = written(voucher).first;
      final asPosted = said(t);
      await press(t, key('posted-edit'));
      await typeAmount(t, pkr);

      final now = written(voucher).first;
      expect((now.refNo, now.amountPkr), ('${old.refNo}-C1', pkr));
      final text = said(t);
      expect(text, startsWith('$title | ${rs(pkr)} | '));
      expect(text, contains('| Number | ${now.refNo} |'));
      expect(
        text,
        contains(
          '| It replaces ${old.refNo} for ${rs(old.amountPkr)}, which is '
          'void. |',
        ),
      );
      // All else it said it still says: the account, how it was paid, the
      // reference, the reason.
      String rest(String s) => s
          .replaceFirst(RegExp(r'^.*? \| Number \| \S+ \|'), '')
          .replaceFirst(RegExp(r' \| View \| .*$'), '');
      expect(rest(text), rest(asPosted));

      await press(t, key('posted-view'));
      final opened = window(t, 'voucher-detail-dialog');
      expect(opened, contains(now.refNo));
      expect(opened, contains('POSTED'));
      await closeWindow(t);
      await printsVoucherOf(t, now);

      // Wrong again: Edit is there for the one that counts.
      await press(t, key('posted-edit'));
      expect(
        find.text(EntryWords.editTitle(now.refNo)),
        findsOneWidget,
        reason: 'the corrected entry is the one to correct',
      );
      await t.tap(find.text('Cancel').last);
      await settle(t);

      await press(t, key('posted-close'));
      expect(window(t, 'posting-recent-0'), contains(now.refNo));
    });
  }

  desk_('corrected twice, then voided and brought back from its window', (
    t,
  ) async {
    await openDesk(t, const PostingCenterScreen());
    await postExpense(t);
    final ref = written(VoucherType.expense).first.refNo;
    await press(t, key('posted-edit'));
    await typeAmount(t, 18540);
    await press(t, key('posted-edit'));
    await typeAmount(t, 18600);
    expect(said(t), startsWith('Expense posted | Rs 18,600 | '));
    expect(
      said(t),
      contains(
        '| It replaces $ref for Rs 18,450 and $ref-C1 for Rs 18,540, which '
        'are void. |',
      ),
    );
    expect(standsAt(kCashId), 60000 - 18600);

    await press(t, key('posted-view'));
    await press(t, key('voucher-detail-void'));
    await t.tap(find.text('Void entry').last);
    await settle(t);
    await closeWindow(t);
    expect(said(t), startsWith('Voided | Rs 18,600 | '));
    expect(said(t), contains('| Number | $ref-C2 |'));
    // Nothing is left to press that would be refused.
    expect(key('posted-edit'), findsNothing);
    expect(standsAt(kCashId), 60000);

    await press(t, key('posted-view'));
    await press(t, key('voucher-detail-unvoid'));
    await t.tap(find.text('Un-void entry').last);
    await settle(t);
    await closeWindow(t);
    expect(said(t), startsWith('Expense posted | Rs 18,600 | '));
    expect(key('posted-edit'), findsOneWidget);
    expect(standsAt(kCashId), 60000 - 18600);
  });

  desk_('a payment over three invoices: Edit asks which part, as its window '
      'does, and corrects that receipt with its invoice', (t) async {
    await openDesk(t, const PostingCenterScreen());
    await receiveFromAlNoor(t);
    await press(t, key('posted-edit'));
    // The question of the payment's own window, not one of the card's.
    expect(key('payment-edit-which'), findsOneWidget);
    expect(find.text('Correct which part?'), findsNothing);
    await press(t, key('payment-edit-part-1'));
    expect(
      find.text('Edit receipt MF-RCP-20261203-0007-P110880'),
      findsOneWidget,
    );
    await t.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.controller?.text == '110880',
      ),
      '100000',
    );
    await settle(t, 4);
    await press(t, find.widgetWithText(FilledButton, 'Save').last);
    await settle(t, 30);
    expect(said(t), startsWith('Payment received | Rs 189,120 | '));
    expect(said(t), contains('MF-INV-20261203-0007 | Rs 100,000'));
    expect(statementOf(alNoor), 10880);
    final invoice = deskPapers().firstWhere(
      (d) => d.number == 'MF-INV-20261203-0007',
    );
    expect((invoice.paidPkr, invoice.balancePkr), (100000, 10880));
  });

  desk_('a payment on one invoice: Edit is its receipt, no question asked', (
    t,
  ) async {
    await openDesk(t, const AdminInvoicesSection());
    await press(t, find.byTooltip('Open').first);
    await press(t, find.text('Receive payment').last);
    await t.enterText(key('receive-amount'), '50000');
    await t.enterText(key('receive-reference'), 'HBL-88');
    await press(t, key('receive-save'));
    await settle(t, 30);
    await press(t, key('posted-edit'));
    expect(key('payment-edit-which'), findsNothing);
    expect(
      find.text('Edit receipt MF-RCP-20261210-0002-P50000'),
      findsOneWidget,
    );
  });

  desk_('a payment voided whole from View is VOID on the card, and comes back '
      'whole', (t) async {
    await openDesk(t, const PostingCenterScreen());
    await receiveFromAlNoor(t);
    await press(t, key('posted-view'));
    expect(key('payment-entry-edit'), findsOneWidget);
    await press(t, key('payment-entry-void'));
    await t.tap(find.textContaining(RegExp(r'^Void all')).last);
    await settle(t, 30);
    await closeWindow(t);
    expect(said(t), startsWith('Voided | Rs 200,000 | '));
    expect('VOID'.allMatches(said(t)), hasLength(3), reason: 'each part');
    // No receipt of a payment that is void goes to anybody, and no Edit.
    for (final k in ['posted-edit', 'posted-download', 'posted-send']) {
      expect(key(k), findsNothing, reason: k);
    }
    expect(statementOf(alNoor), 200000);

    await press(t, key('posted-view'));
    await press(t, key('payment-entry-unvoid'));
    await t.tap(find.textContaining(RegExp(r'^Un-void all')).last);
    await settle(t, 30);
    await closeWindow(t);
    expect(said(t), startsWith('Payment received | Rs 200,000 | '));
    expect(said(t), isNot(contains('VOID')));
    for (final k in ['posted-edit', 'posted-download', 'posted-send']) {
      expect(key(k), findsOneWidget, reason: k);
    }
    expect(statementOf(alNoor), 0);
  });

  desk_('a journal is corrected and printed from its card, as from its own '
      'window', (t) async {
    await openDesk(t, const PostingCenterScreen());
    await postJournal(t);
    final ref = written(VoucherType.journal).first.refNo;
    expect(key('posted-why-not-edit'), findsNothing);

    // Print: one voucher with every line of it.
    final paper = pdfWords(await handedOver(t, 'Print'));
    expect(handedOverName, contains(ref));
    if (paper != null) {
      expect(paper, contains('Loss on Cancelled Tickets Rs 3,500'));
      expect(paper, contains('Receivable - Travel Agents Rs 3,500'));
    }

    // Edit: of an entry of several lines the narration, and how to change
    // the rest of it (Release 3). No sentence of it is about a button that
    // is not there, and the line it changes is named.
    await press(t, key('posted-edit'));
    final box = window(t, 'voucher-edit-whole');
    expect(box, contains('$ref is one entry of 2 lines'));
    expect(box, contains('void the whole entry'));
    expect(box, isNot(contains('here')));
    expect(
      wordsIn(t, find.byType(Dialog).last),
      contains('Dr Loss on Cancelled Tickets'),
    );
    await t.enterText(key('voucher-edit-narration'), 'Fare lost');
    await press(t, key('voucher-edit-save'));
    expect(
      wordsIn(t, journalCard),
      contains('Dr Loss on Cancelled Tickets — PKR 3,500\nFare lost |'),
    );

    // The other line, the one his statement shows, opens with a press on it:
    // its own window, with its Edit.
    await press(t, key('posted-line-1'));
    expect(
      window(t, 'voucher-detail-dialog'),
      contains('ALL LINES OF THIS ENTRY'),
    );
    await press(t, key('voucher-detail-edit'));
    await t.enterText(key('voucher-edit-narration'), 'Fare lost, his part');
    await press(t, key('voucher-edit-save'));
    if (key('voucher-detail-dialog').evaluate().isNotEmpty) {
      await closeWindow(t);
    }
    final text = wordsIn(t, journalCard);
    expect(
      text,
      contains('Cr Al Noor Travels — PKR 3,500\nFare lost, his part |'),
    );
    expect(text, isNot(contains('Ticket cancelled, not refundable')));
  });
}
