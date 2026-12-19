import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/sale_agent.dart';
import 'package:mavensfly/features/admin/dashboard/ceo_overview.dart';
import 'package:mavensfly/features/admin/uncosted_report.dart';

void main() {
  test('the CEO figures come from the invoices and the ledger', () {
    final now = DateTime(2026, 12, 12, 15);
    InvoiceDoc inv(String n, String dept, int total, int paid, DateTime at,
            {String status = 'unpaid'}) =>
        InvoiceDoc(
            id: n, number: n, customerName: 'C', phone: '', dept: dept,
            items: [InvoiceItem(title: 'x', unitPkr: total)],
            paidPkr: paid, status: status, createdAt: at);
    FinTxn txn(VoucherType v, int pkr, String dr, String cr,
            {String invoice = '', bool approved = true, DateTime? at}) =>
        FinTxn(
            id: '$v$pkr$dr', voucher: v, date: at ?? now, amountPkr: pkr,
            debitAccountId: dr, creditAccountId: cr,
            refNo: invoice.isEmpty ? '' : '$invoice-COST-1',
            approved: approved);
    final f = CeoFigures(
      now: now,
      invoices: [
        inv('I1', 'umrah', 100000, 40000, now),
        inv('I2', 'hotels', 50000, 50000, DateTime(2026, 12, 3), status: 'paid'),
        inv('I3', 'umrah', 70000, 0, DateTime(2026, 11, 20)),
        inv('I4', 'umrah', 999999, 0, now, status: 'cancelled'),
      ],
      txns: [
        txn(VoucherType.receipt, 40000, 'bank', 'ar'),
        txn(VoucherType.receipt, 50000, 'cash', 'ar', at: DateTime(2026, 12, 3)),
        txn(VoucherType.receipt, 9000, 'bank', 'ar', at: DateTime(2026, 11, 2)),
        txn(VoucherType.bill, 60000, 'cos_umrah', 'ap', invoice: 'I1'),
        txn(VoucherType.expense, 5000, 'exp', 'cash', approved: false),
      ],
      accounts: const [
        FinAccount(id: 'cash', name: 'Cash', type: AccountType.asset, isCash: true),
        FinAccount(id: 'bank', name: 'Bank', type: AccountType.asset, isCash: true),
        FinAccount(id: 'ap', name: 'Payable', type: AccountType.liability),
      ],
    );
    expect(f.salesMonthPkr, 150000);
    expect(f.salesTodayPkr, 100000);
    expect(f.byDept, {'umrah': 100000, 'hotels': 50000});
    expect(f.collectedMonthPkr, 90000);
    expect(f.receivablePkr, 60000 + 70000);
    expect(f.unpaidInvoices, 2);
    expect(f.costMonthPkr, 60000);
    expect(f.profitMonthPkr, 90000);
    expect(f.payablePkr, 60000);
    expect(f.awaitingApproval, 1);
    // The Missing costs tab's own count: I2 and I3 have no cost, and
    // I1's cost bill names no line ("Line n"), so its line still counts.
    expect(f.uncostedSales, 3);
    expect(f.weakDeals, isEmpty);
  });

  test('the CEO tile counts the same invoices as Service Costing\'s tab',
      () {
    InvoiceDoc inv(String n, List<InvoiceItem> items) => InvoiceDoc(
        number: n,
        customerName: 'Bilal Traders',
        phone: '0300',
        dept: 'umrah',
        items: items,
        createdAt: DateTime(2026, 12, 10));
    FinTxn bill(String ref, String desc, num pkr, {bool approved = true}) =>
        FinTxn(
            voucher: VoucherType.bill,
            date: DateTime(2026, 12, 11),
            debitAccountId: 'cos_umrah',
            creditAccountId: 'ap',
            amountPkr: pkr,
            description: desc,
            refNo: ref,
            approved: approved);
    const a1 = InvoiceItem(title: 'Umrah visa', unitPkr: 30000);
    const a2 = InvoiceItem(title: 'Hotel Makkah', unitPkr: 50000);
    final invoices = [
      // A: line 1 costed, line 2 not.
      inv('A', [a1, a2]),
      // B: its only line has a cost bill still waiting for approval.
      inv('B', [a1]),
      // C: its only line is costed by a vendor bill linked on the booking.
      inv('C', [a1]),
      // D: a whole-invoice cost, no "Line n" in the description.
      inv('D', [a1]),
      // E: no lines at all.
      inv('E', const []),
    ];
    final txns = [
      bill('A-COST-1', 'Cost of invoice A — Line 1: Umrah visa — V', 25000),
      bill('B-COST-1', 'Cost of invoice B — Line 1: Umrah visa — V', 25000,
          approved: false),
      bill('D-COST-1', 'Cost of invoice D — whole — V', 25000),
    ];
    final linked = {
      'C': {0},
    };
    final tab = uncostedInvoices(invoices, txns, linked);
    expect([for (final r in tab) r.invoice.number], ['A', 'D']);
    final f = CeoFigures(
        invoices: invoices,
        txns: txns,
        accounts: const [],
        now: DateTime(2026, 12, 18),
        linked: linked);
    expect(f.uncostedSales, tab.length);
    expect(f.uncostedSales, 2);
    // Without the booking links C counts too, as it did on the Accounts
    // dashboard before.
    expect(
        CeoFigures(
                invoices: invoices,
                txns: txns,
                accounts: const [],
                now: DateTime(2026, 12, 18))
            .uncostedSales,
        3);
  });

  test('weak deals: this month, costed, at a loss or under 5%, worst first',
      () {
    final now = DateTime(2026, 12, 12, 15);
    InvoiceDoc inv(String n, int total, DateTime at, {String status = 'unpaid'}) =>
        InvoiceDoc(
            id: n, number: n, customerName: 'C', phone: '', dept: 'umrah',
            items: [InvoiceItem(title: 'x', unitPkr: total)],
            status: status, createdAt: at);
    FinTxn cost(String invoice, int pkr) => FinTxn(
        id: 'c$invoice', voucher: VoucherType.bill, date: now, amountPkr: pkr,
        debitAccountId: 'cos_umrah', creditAccountId: 'ap',
        refNo: '$invoice-COST-1');
    final f = CeoFigures(now: now, accounts: const [], invoices: [
      inv('GOOD', 100000, now),
      inv('THIN', 100000, now),
      inv('LOSS', 100000, now),
      inv('EDGE', 100000, now),
      inv('OLD', 100000, DateTime(2026, 11, 30)),
      inv('NOCOST', 100000, now),
      inv('GONE', 100000, now, status: 'cancelled'),
    ], txns: [
      cost('GOOD', 80000), cost('THIN', 97000), cost('LOSS', 120000),
      cost('EDGE', 95000), cost('OLD', 150000), cost('GONE', 150000),
    ]);
    expect([for (final d in f.weakDeals) '${d.invoice.number}:${d.pkr}'],
        ['LOSS:-20000', 'THIN:3000']);
  });

  // Owner, 19 Dec 2026: a weak deal says which sale agent it counts for,
  // not the Accounts login that typed it ("dealt by" before).
  test('a weak deal names its sale agent, by the sale agent rule', () {
    const sana = StaffMember(
        email: 'sana.sales@example.test',
        name: 'Sana Khalid',
        department: Department.sales);
    const nida = StaffMember(
        email: 'nida.accounts@example.test',
        name: 'Nida Akram',
        department: Department.accounts);
    final people = staffByEmailOf(const [sana, nida]);
    InvoiceDoc inv(String by, {String? agent}) => InvoiceDoc(
        id: 'x', number: 'x', customerName: 'C', phone: '', dept: 'umrah',
        items: const [], createdBy: by, saleAgent: agent);
    expect(saleAgentLine(inv(sana.email), people), 'sale agent Sana Khalid');
    expect(saleAgentLine(inv(nida.email), people), 'sale agent not set');
    expect(saleAgentLine(inv(nida.email, agent: sana.email), people),
        'sale agent Sana Khalid');
    expect(saleAgentLine(inv(nida.email, agent: ''), people),
        'no sale agent (office sale)');
    expect(saleAgentLine(inv(''), people), 'sale agent not set');
  });
}
