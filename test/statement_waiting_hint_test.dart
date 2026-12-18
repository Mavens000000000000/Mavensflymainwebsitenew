// An empty statement says what of the agent's is not posted yet.
import 'package:flutter_test/flutter_test.dart';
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

void main() {
  const agent = Party(id: 'a1', name: 'Urbavian Travels', type: 'agent');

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
}
