// An empty statement says what of the agent's is not posted yet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/invoice_posting_queue.dart';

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
    expect(words, contains('1 posted entry is waiting for approval'));
  });

  test('says nothing when nothing waits', () {
    expect(waitingHint(agent, [_inv('INV-3', 'a9')], const []), '');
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
