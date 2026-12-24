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
/// And the other way round ([haramRooms]): a vendor bills us the same three
/// amounts, and we send him one transfer of Rs 200,000 ("Pay a vendor").
///
/// Made-up names only.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_money_move.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/vendor_payables.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/vendor_payment_dialog.dart'
    show FirestoreVendorPaymentWriter;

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

/// The three invoices, unpaid; [first] is what the first of them is for.
Future<void> seedExample({num first = 15250}) async {
  seed();
  noorIds.clear();
  store.docs['parties/${alNoor.id}'] = {...alNoor.toMap()};
  await raiseNoor(kNoorA, first, daysAgo: 5);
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

/// What the database's rules ask of a ledger entry that is written: it stands
/// on the department of its invoice, as the invoice is before the write
/// (`invoiceDeptAgrees`), and it is of no closed month, neither as it was nor
/// as it is to be (`booksOpen`). For [MemStore.rules].
bool ledgerRules(
  String path,
  Map<String, dynamic>? was,
  Map<String, dynamic>? next,
) {
  if (!path.startsWith('finTxns/')) return true;
  final until = '${store.docs['settings/books']?['closedUntilIso'] ?? ''}';
  for (final e in [was, next]) {
    if (e != null && '${e['date'] ?? ''}'.compareTo(until) < 0) return false;
  }
  final invoice = store.docs['invoices/${next?['invoiceId'] ?? ''}'];
  return next == null || invoice == null || invoice['dept'] == next['dept'];
}

/// The live receipts of the ledger, the parts of the payment among them.
List<FinTxn> noorReceipts() => [
  for (final t in txns())
    if (t.voucher == VoucherType.receipt && !t.voided) t,
];

/// The invoice [number] goes to the account of [to], and its money with it: the
/// invoice window as the CEO has it, answered "Move the money too".
Future<void> moveNoorInvoice(String number, Party to) async {
  final ceo = AdminRepo(
    const StaffMember(
      email: 'ceo@example.test',
      name: 'CEO',
      department: Department.superAdmin,
    ),
  );
  final d = noorInvoice(number);
  final goes = InvoiceDoc.fromMap(d.id, {
    ...d.toMap(),
    'agentId': to.id,
    'customerName': to.name,
    'agencyName': to.name,
    'phone': to.phone,
  });
  final money = (await ceo.moneyOnMovedInvoice(d, goes))!;
  await ceo.saveInvoiceWithMoney(
    money.invoiceAfter(goes, InvoiceMoneyAnswer.move),
    money: money,
    answer: InvoiceMoneyAnswer.move,
  );
}

/// The part of [amountPkr] as "Edit receipt" left it until 23 December 2026:
/// its words were written afresh, without the number of the payment. Its paper
/// kept the number.
void loseTheNumber(num amountPkr) {
  final t = noorReceipts().singleWhere((t) => t.amountPkr == amountPkr);
  store.docs['finTxns/${t.id}']!['description'] = t.description.replaceFirst(
    RegExp(r' · Receipt MF-CRV-[0-9-]+'),
    '',
  );
}

const haramRooms = Party(
  id: 'VE9',
  name: 'Haram Rooms',
  type: 'vendor',
  code: 'VE-0009',
  phone: '0300-8888888',
);

/// The number of what we paid him.
const kRoomsPaid = 'MF-VPV-261223-204500';

/// The number of his bill for the rooms of [invoice].
String roomsBill(String invoice) => costRef(invoice, 1);

/// His bill for the rooms of [invoice], as "Costs and vendors" posts it; [sar]
/// when he bills in riyals, at 77.
void oweRooms(String invoice, num amountPkr, int daysAgo, {num sar = 0}) {
  store.docs['parties/${haramRooms.id}'] = {...haramRooms.toMap()};
  final bill = buildCostBill(
    invoice: noorInvoice(invoice),
    n: 1,
    vendorId: haramRooms.id,
    vendorName: haramRooms.name,
    service: 'hotels',
    amountPkr: amountPkr,
    by: 'accounts@example.test',
    approved: true,
    now: _ago(daysAgo),
    currency: sar > 0 ? 'SAR' : 'PKR',
    fxAmount: sar,
    fxRate: sar > 0 ? 77 : 1,
  );
  store.docs['finTxns/${costDocId(bill.refNo)}'] = bill.toMap();
}

/// Pays his bills for the invoices [on] with one transfer, through the writer
/// of the "Pay a vendor" window.
Future<void> payRooms(
  Map<String, num> on, {
  double payRate = 0,
  String reference = 'FT-9001',
}) async {
  final due = {
    for (final b in vendorPayables(txns(), haramRooms.id)) b.bill.refNo: b,
  };
  await FirestoreVendorPaymentWriter(FirebaseFirestore.instance, null).post(
    haramRooms.id,
    buildVendorPayment(
      group: kRoomsPaid,
      vendorId: haramRooms.id,
      vendorName: haramRooms.name,
      shares: [
        for (final e in on.entries)
          (bill: due[roomsBill(e.key)]!, amount: e.value),
      ],
      cashAccountId: kBankId,
      date: noorPaidOn,
      method: 'Bank Transfer',
      by: 'accounts@example.test',
      approved: true,
      payRate: payRate,
      reference: reference,
    ),
    logAs: 'Paid ${haramRooms.name}',
  );
}

/// The example the other way round: three bills, one transfer.
Future<void> oweAndPayRooms() async {
  oweRooms(kNoorA, 15250, 5);
  oweRooms(kNoorB, 110880, 4);
  oweRooms(kNoorC, 90000, 3);
  await payRooms({kNoorA: 15250, kNoorB: 110880, kNoorC: 73870});
}

/// His bill for the rooms of [invoice] is corrected to [amountPkr] the day
/// after the payment, as "Costs and vendors" does it: the bill that stands is
/// taken back by an entry of its own and a new one comes in its place.
void correctRooms(String invoice, num amountPkr, {int daysAgo = 1}) {
  final old = txns().singleWhere((t) => t.refNo == roomsBill(invoice));
  final back = buildCostReversal(
    old,
    by: 'accounts@example.test',
    approved: true,
    now: _ago(daysAgo),
  );
  final anew = buildCostBill(
    invoice: noorInvoice(invoice),
    n: 2,
    vendorId: haramRooms.id,
    vendorName: haramRooms.name,
    service: 'hotels',
    amountPkr: amountPkr,
    by: 'accounts@example.test',
    approved: true,
    now: _ago(daysAgo),
  );
  for (final t in [back, anew]) {
    store.docs['finTxns/${costDocId(t.refNo)}'] = t.toMap();
  }
}
