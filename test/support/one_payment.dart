/// The owner's own example of 23 December 2026, on the console's real
/// repository over the in-memory database: a travel agent owes three
/// invoices, Rs 15,250 and Rs 110,880 and Rs 90,000 (Rs 216,130 in all), and
/// sends ONE bank transfer of Rs 200,000, reference 554821. Accounts posts it
/// once in Receive payment, shared over the three.
///
/// The bank's paper has one deposit of Rs 200,000 and so do the agent's own
/// books; what he still owes is Rs 16,130.
///
///     setUpAll(installLedger);
///     setUp(() async { await seedExample(); await payExample(); });
///
/// Made-up names only.
library;

import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'gill_ledger.dart';

const alNoor = Party(
  id: 'AG9',
  name: 'Al Noor Travels',
  type: 'agent',
  code: 'AG-0009',
  phone: '0300-9999999',
  email: 'accounts@alnoor.example.test',
);

/// The three invoices, in the order they were raised.
const kNoorA = 'MF-INV-261220-0001';
const kNoorB = 'MF-INV-261220-0002';
const kNoorC = 'MF-INV-261221-0001';

/// The number of the payment.
const kNoorPaid = 'MF-CRV-261223-201546';

/// Lately, so that a statement of any day holds all of it: the invoices five
/// to three days ago, the money the day before yesterday.
final _today = DateTime.now();
DateTime _ago(int days) =>
    DateTime(_today.year, _today.month, _today.day - days);
final noorPaidOn = _ago(2);

/// The document of each invoice, by its number.
final noorIds = <String, String>{};
InvoiceDoc noorInvoice(String number) => inv(noorIds[number]!);

/// Raises an invoice of [alNoor] as the invoice form does.
Future<void> raiseNoor(
  String number,
  num amountPkr, {
  int daysAgo = 4,
  String dept = 'umrah',
}) async => noorIds[number] = (await repo.saveInvoice(
  InvoiceDoc(
    number: number,
    partyType: 'b2b',
    agentId: alNoor.id,
    customerName: alNoor.name,
    agencyName: alNoor.name,
    phone: alNoor.phone,
    email: alNoor.email,
    dept: dept,
    items: [InvoiceItem(title: 'Umrah package', unitPkr: amountPkr)],
    createdAt: _ago(daysAgo),
  ),
)).id;

/// The three invoices, unpaid.
Future<void> seedExample() async {
  seed();
  noorIds.clear();
  store.docs['parties/${alNoor.id}'] = {...alNoor.toMap()};
  await raiseNoor(kNoorA, 15250, daysAgo: 5);
  await raiseNoor(kNoorB, 110880, daysAgo: 4);
  await raiseNoor(kNoorC, 90000, daysAgo: 3);
}

/// The payment, shared over the invoices as in the example. [on] and
/// [onAccount] share it otherwise.
Future<List<InvoiceDoc>> payExample({
  Map<String, num> on = const {kNoorA: 15250, kNoorB: 110880, kNoorC: 73870},
  num onAccount = 0,
  String group = kNoorPaid,
  String reference = '554821',
  DateTime? paidAt,
  String currency = 'PKR',
  double fxRate = 0,
  AdminRepo? by,
}) => (by ?? repo).recordCombinedPayment(
  [
    for (final e in on.entries)
      (invoice: noorInvoice(e.key), amountPkr: e.value),
  ],
  group: group,
  method: 'Bank Transfer',
  paidAt: paidAt ?? noorPaidOn,
  reference: reference,
  payerName: 'Kamran',
  currency: currency,
  fxRate: fxRate,
  receivedPkr: on.values.fold<num>(0, (a, b) => a + b) + onAccount,
  onAccount: onAccount > 0 ? (account: alNoor, amountPkr: onAccount) : null,
);

/// The live receipts of the ledger, the parts of the payment among them.
List<FinTxn> noorReceipts() => [
  for (final t in txns())
    if (t.voucher == VoucherType.receipt && !t.voided) t,
];
