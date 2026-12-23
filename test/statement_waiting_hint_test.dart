// An empty statement says what of the agent's is not posted yet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart'
    show StatementLine;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/invoice_posting_queue.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

import 'support/statement_bench.dart' show pumpStatement;

InvoiceDoc _inv(String n, String agentId, {String name = 'X'}) => InvoiceDoc(
    number: n,
    customerName: name,
    phone: '',
    dept: 'visas',
    agentId: agentId,
    items: const [InvoiceItem(title: 'Visa', unitPkr: 50000)]);

const agent = Party(id: 'a1', name: 'Urbavian Travels', type: 'agent');

void main() {

  test('counts the agent\'s unposted invoices and unapproved entries', () {
    final pending = [
      _inv('INV-1', 'a1'),
      _inv('INV-2', '', name: 'urbavian travels'),
      _inv('INV-3', 'a9'),
    ];
    final txns = [
      FinTxn(
          id: 't1', voucher: VoucherType.sale, date: DateTime(2026, 12, 1),
          debitAccountId: 'ar', creditAccountId: 'sales', amountPkr: 10,
          partyId: 'a1', approved: false),
    ];
    final words = waitingHint(agent, pending, txns);
    expect(words, contains('2 invoices are waiting to be posted (PKR 100,000)'));
    expect(words, contains('INV-1, INV-2'));
    expect(words, isNot(contains('INV-3')));
    // Named where its Approve button is: the Posting Center only counts.
    expect(
        words,
        endsWith(' 1 entry of PKR 10 waits for approval and is not counted '
            'yet. Approve it under Vouchers.'));
    expect(
        waitingHint(agent, const [], [txns.single, txns.single]),
        '2 entries wait for approval and are not counted yet. Approve them '
        'under Vouchers.');
  });

  test('says nothing when nothing waits', () {
    expect(waitingHint(agent, [_inv('INV-3', 'a9')], const []), '');
  });

  // Money received on account that waits for approval (owner, 23 Dec 2026):
  // the statement said that nothing had ever been posted.
  testWidgets('an advance that waits is said on the statement, with entries '
      'before it and without', (t) async {
    FinTxn received(String id, num pkr, {bool approved = true}) => FinTxn(
        id: id, voucher: VoucherType.receipt, date: DateTime(2026, 12, 1),
        debitAccountId: 'bank', creditAccountId: 'ar', amountPkr: pkr,
        partyId: 'a1', refNo: id, onAccount: true, approved: approved);
    final waits = received('MF-CRV-1', 200000, approved: false);
    const says = '1 entry of PKR 200,000 waits for approval and is not '
        'counted yet. Approve it under Vouchers.';

    await pumpStatement(t, agent, [waits]);
    expect(find.text(says), findsOneWidget);
    // Above the table: on a phone the words of an empty one are out of sight.
    expect(
        t.getRect(find.text(says)).bottom,
        lessThan(t.getRect(find.byType(AppTable<StatementLine>)).top));
    expect(find.text('No approved entry yet'), findsOneWidget);
    expect(find.textContaining('Nothing has ever been posted'), findsNothing);

    await pumpStatement(t, agent, [received('MF-CRV-0', 50000), waits]);
    expect(find.text(says), findsOneWidget);

    await pumpStatement(t, agent, [received('MF-CRV-0', 50000)]);
    expect(find.textContaining('waits for approval'), findsNothing);

    await pumpStatement(t, agent, const []);
    expect(find.text('No transactions yet'), findsOneWidget);
    expect(find.textContaining('Nothing has ever been posted'), findsOneWidget);
  });

  testWidgets('Post now posts the agent\'s invoice from the statement',
      (t) async {
    final posted = <String>[];
    await t.pumpWidget(ProviderScope(
        overrides: [
          pendingLedgerInvoicesProvider.overrideWithValue(
              [_inv('INV-1', 'a1'), _inv('INV-2', 'a1'), _inv('INV-3', 'a9')]),
          invoicePosterProvider.overrideWithValue((d) async {
            posted.add(d.number);
            return const InvoiceSaveResult(id: 'x', ledgerPosted: true);
          }),
        ],
        child: const MaterialApp(
            home: Scaffold(body: PartyWaitingInvoices(party: agent)))));
    expect(find.textContaining('2 invoices not in this statement yet'),
        findsOneWidget);
    expect(find.textContaining('INV-3'), findsNothing);
    await t.tap(find.byKey(const ValueKey('statement-waiting-post-all')));
    await t.pumpAndSettle();
    await t.tap(find.text('Post now').last);
    await t.pumpAndSettle();
    expect(posted, ['INV-1', 'INV-2']);
  });
}
