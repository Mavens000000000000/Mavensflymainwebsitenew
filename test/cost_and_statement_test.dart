// Accounts' cost allocation on an invoice (vendor ledger, profit) and
// the read-only agent statement for a selling desk.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/agent_statement.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/agent_statement.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/sales_performance.dart';

const _invoice = InvoiceDoc(
  id: 'inv7',
  number: 'MF-INV-7',
  customerName: 'Al Noor Travels',
  phone: '',
  dept: 'sales',
  partyType: 'b2b',
  items: [InvoiceItem(title: 'Hotel, 3 nights', unitPkr: 150000)],
  taxPkr: 5000,
  createdBy: 'sana@example.test',
);
const _saudia = Party(id: 'VE1', name: 'Saudia', type: 'vendor');
const _hilton = Party(id: 'VE2', name: 'Makkah Hilton', type: 'vendor');
const _agent = Party(id: 'AG1', name: 'Al Noor Travels', type: 'agent');
final _now = DateTime.utc(2026, 12, 9, 10);

FinTxn _bill(int n, int amount,
        {String vendor = 'VE2', bool approved = true, bool voided = false}) =>
    FinTxn(
      id: 'MF-INV-7-COST-$n',
      voucher: VoucherType.bill,
      date: _now,
      debitAccountId: 'cos_hotels',
      creditAccountId: kAccountsPayableId,
      amountPkr: amount,
      partyId: vendor,
      dept: 'sales',
      invoiceId: 'inv7',
      refNo: 'MF-INV-7-COST-$n',
      approved: approved,
      voided: voided,
    );

StaffMember _staff(Department d, {Map<String, bool> perms = const {}}) =>
    StaffMember(
        email: '${d.id}@example.test',
        name: d.label,
        department: d,
        enabled: true,
        perms: perms,
        permsConfigured: true);

class _FakeWriter implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  final logs = <String>[];
  Object? fail;
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {
    if (fail != null) throw fail!;
    posted.add(txn);
    logs.add(logAs);
  }
}

class _FakeStatements implements AgentStatementApi {
  final asked = <String>[];
  Object? fail;
  @override
  Future<List<StatementAccount>> accounts() async => const [
        StatementAccount(id: 'AG1', name: 'Al Noor Travels', type: 'agent'),
        StatementAccount(id: 'CU1', name: 'Bilal Hussain', type: 'customer'),
      ];

  @override
  Future<AgentStatement> statement(String partyId,
      {String from = '', String to = ''}) async {
    asked.add('$partyId/$from/$to');
    if (fail != null) throw fail!;
    return const AgentStatement(
        account: StatementAccount(
            id: 'AG1', name: 'Al Noor Travels', type: 'agent'),
        opening: 20000,
        invoiced: 150000,
        received: 50000,
        balance: 120000,
        lines: [
          AgentStatementLine(
              date: '2026-10-01',
              type: 'Invoice',
              ref: 'MF-INV-1',
              debit: 150000,
              credit: 0,
              balance: 170000),
          AgentStatementLine(
              date: '2026-10-20',
              type: 'Receipt',
              ref: 'MF-RCP-1',
              debit: 0,
              credit: 50000,
              balance: 120000),
        ],
        aging: [0, 0, 120000, 0]);
  }
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

void main() {
  group('the cost of an invoice', () {
    test('the bill: owed to the vendor, charged to the service, tied to '
        'the invoice', () {
      final b = buildCostBill(
          invoice: _invoice,
          n: 1,
          vendorId: 'VE2',
          vendorName: 'Makkah Hilton',
          service: 'hotels',
          amountPkr: 120000,
          by: 'acc@example.test',
          approved: true,
          now: _now,
          note: 'Vendor invoice 4411');
      expect(b.voucher, VoucherType.bill);
      expect([b.debitAccountId, b.creditAccountId], ['cos_hotels', 'ap']);
      expect(b.partyId, 'VE2');
      expect(b.refNo, 'MF-INV-7-COST-1');
      expect(b.invoiceId, 'inv7');
      // The invoice's own department, which the database insists on.
      expect(b.dept, 'sales');
      expect(b.description,
          'Cost of invoice MF-INV-7 — Hotel — Makkah Hilton — Vendor invoice 4411');
      expect([b.currency, b.fxRate, b.amountFx], ['PKR', 1, 0]);
      // The vendor ledger moves by exactly this.
      expect(partySignedAmount(_hilton, b), 120000);
      expect(partySignedAmount(_agent, b), 0);
    });

    test('a foreign bill keeps the amount, the rate and the rupees apart',
        () {
      expect(pkrFor(1600, 75.25), 120400);
      final b = buildCostBill(
          invoice: _invoice,
          n: 2,
          vendorId: 'VE2',
          vendorName: 'Makkah Hilton',
          service: 'hotels',
          amountPkr: pkrFor(1600, 75.25),
          by: 'a',
          approved: true,
          now: _now,
          currency: 'SAR',
          fxAmount: 1600,
          fxRate: 75.25);
      expect([b.currency, b.amountFx, b.fxRate, b.amountPkr],
          ['SAR', 1600, 75.25, 120400]);
    });

    test('a reversal takes the same amount back out of the vendor ledger',
        () {
      final bill = _bill(1, 120000);
      final r = buildCostReversal(bill,
          by: 'acc@example.test', approved: true, now: _now);
      expect(r.voucher, VoucherType.journal);
      expect([r.debitAccountId, r.creditAccountId], ['ap', 'cos_hotels']);
      expect(r.refNo, 'MF-INV-7-COST-1-REV');
      expect([r.partyId, r.dept, r.invoiceId], ['VE2', 'sales', 'inv7']);
      expect(partySignedAmount(_hilton, bill) + partySignedAmount(_hilton, r), 0);
    });

    test('what counts as the cost, and the profit', () {
      final txns = [
        _bill(1, 120000),
        _bill(2, 9000),
        buildCostReversal(_bill(2, 9000), by: 'a', approved: true, now: _now),
        _bill(3, 4000, approved: false),
        _bill(4, 7000, voided: true),
        // Another invoice whose number starts the same.
        FinTxn(
            voucher: VoucherType.bill,
            date: _now,
            debitAccountId: 'cos_hotels',
            creditAccountId: 'ap',
            amountPkr: 55555,
            refNo: 'MF-INV-70-COST-1'),
      ];
      final lines = invoiceCostLines('MF-INV-7', txns);
      expect(lines.map((l) => l.bill.refNo.split('-').last), ['1', '2', '3', '4']);
      expect(lines.map((l) => l.counts), [true, false, false, false]);
      expect(lines[1].reversed, isTrue);
      expect(lines[2].awaitingApproval, isTrue);
      expect(lines[3].reversed, isTrue);
      final t = InvoiceCostTotals(_invoice, lines);
      // Sale is 150,000: the 5,000 tax is not income.
      expect([t.salePkr, t.costPkr, t.profitPkr, t.awaitingPkr],
          [150000, 120000, 30000, 4000]);
      expect(t.hasCost, isTrue);
      // The next line never reuses a number, reversed or not.
      expect(nextCostNumber('MF-INV-7', txns), 5);
      expect(nextCostNumber('MF-INV-8', txns), 1);
      expect(ledgerCostByInvoice(txns), {'MF-INV-7': 120000, 'MF-INV-70': 55555});
      // No cost yet: no profit figure, not a profit equal to the sale.
      expect(InvoiceCostTotals(_invoice, const []).hasCost, isFalse);
    });

    test('what cannot be posted', () {
      String? p(
              {InvoiceDoc inv = _invoice,
              String vendor = 'VE1',
              String service = 'hotels',
              int pkr = 100,
              String cur = 'PKR',
              int fx = 0,
              double rate = 0}) =>
          costLineProblem(
              invoice: inv,
              vendorId: vendor,
              service: service,
              amountPkr: pkr,
              currency: cur,
              fxAmount: fx,
              fxRate: rate);
      expect(p(), isNull);
      expect(p(vendor: ''), 'Choose the vendor.');
      expect(p(service: 'sales'), 'Choose the service.');
      expect(p(pkr: 0), 'Write the cost.');
      expect(p(cur: 'SAR', fx: 0, rate: 75), 'Write the amount in SAR.');
      expect(p(cur: 'SAR', fx: 100, rate: 0), contains('rupees for 1 SAR'));
      expect(p(cur: 'SAR', fx: 100, rate: 75, pkr: 7500), isNull);
    });

    test('who may allocate costs', () {
      expect(canAllocateCosts(_staff(Department.superAdmin)), isTrue);
      expect(
          canAllocateCosts(
              _staff(Department.accounts, perms: {'accounts.costing': true})),
          isTrue);
      expect(
          canAllocateCosts(
              _staff(Department.accounts, perms: {'accounts.view': true})),
          isFalse);
      // Costing ticked on a selling desk still cannot post to the ledger.
      expect(
          canAllocateCosts(
              _staff(Department.sales, perms: {'accounts.costing': true})),
          isFalse);
      expect(canAllocateCosts(null), isFalse);
    });

    test('a posted cost is the profit in sales performance', () {
      final inv = InvoiceDoc(
          id: 'inv7',
          number: 'MF-INV-7',
          customerName: 'x',
          phone: '',
          dept: 'sales',
          items: const [InvoiceItem(title: 'Hotel', unitPkr: 150000)],
          createdBy: 'sana@example.test',
          createdAt: DateTime.utc(2026, 12, 5));
      PerfReport r(Map<String, int> costs) => salesPerformance(
          [inv], const [], const [],
          from: DateTime.utc(2026, 12, 1),
          to: DateTime.utc(2026, 12, 9),
          ledgerCosts: costs);
      expect(r(const {}).confirmedProfitPkr, 0);
      expect(r(const {}).uncostedSalesPkr, 150000);
      expect(r(const {'MF-INV-7': 120000}).confirmedProfitPkr, 30000);
      expect(r(const {'MF-INV-7': 120000}).uncostedSalesPkr, 0);
    });
  });

  for (final dark in [false, true]) {
    for (final w in [390.0, 820.0, 1280.0]) {
      testWidgets(
          'Costs and vendors at W ${w.toInt()}${dark ? ' at night' : ''}: post '
          'a cost, see the profit, reverse a line', (t) async {
        t.view.physicalSize = Size(w, 1500);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);
        if (dark) {
          setConsoleBrightness(true);
          addTearDown(() => setConsoleBrightness(false));
        }
        final writer = _FakeWriter();
        final ledger = [
          FinTxn(
              voucher: VoucherType.sale,
              date: _now,
              debitAccountId: 'ar',
              creditAccountId: 'other_income',
              amountPkr: 150000,
              refNo: 'MF-INV-7'),
          _bill(1, 100000),
        ];
        await t.pumpWidget(ProviderScope(
          overrides: [
            staffSelfProvider
                .overrideWith((ref) => Stream.value(_staff(Department.superAdmin))),
            finTxnsProvider.overrideWith((ref) => Stream.value(ledger)),
            partiesProvider.overrideWith(
                (ref) => Stream.value(const [_saudia, _hilton, _agent])),
            rateTableProvider
                .overrideWith((ref) => Stream.value(RateTable.fromMap(null))),
            invoiceCostWriterProvider.overrideWithValue(writer),
          ],
          child: MaterialApp(
            theme: consoleTheme(cc, AppTheme.console),
            home: const Scaffold(body: InvoiceCostsDialog(invoice: _invoice)),
          ),
        ));
        await _settle(t);
        expect(t.takeException(), isNull);
        expect(find.text('PKR 100,000'), findsOneWidget);
        expect(find.text('PKR 50,000'), findsOneWidget);
        expect(find.textContaining('MF-INV-7-COST-1 · Makkah Hilton'),
            findsOneWidget);
        expect(find.byKey(const ValueKey('cost-sale-missing')), findsNothing);
        // Nothing chosen yet.
        await t.tap(find.byKey(const ValueKey('cost-post')));
        await _settle(t);
        expect(find.text('Choose the vendor.'), findsOneWidget);
        await t.tap(find.byWidgetPredicate((x) =>
            x is DropdownButtonFormField<String> &&
            '${x.key}'.contains('cost-vendor')));
        await _settle(t);
        await t.tap(find.text('Saudia').last);
        await _settle(t);
        await t.tap(find.byKey(const ValueKey('cost-service')));
        await _settle(t);
        await t.tap(find.text('Air ticket').last);
        await _settle(t);
        await t.enterText(find.byKey(const ValueKey('cost-amount')), '20,000');
        await _settle(t);
        expect(
            find.text('Posts PKR 20,000 to the vendor. Profit on this invoice '
                'becomes PKR 30,000.'),
            findsOneWidget);
        await t.tap(find.byKey(const ValueKey('cost-post')));
        await _settle(t);
        // Read back before posting.
        expect(find.textContaining('PKR 20,000 will be owed to Saudia for '
            'Air ticket on invoice MF-INV-7'), findsOneWidget);
        expect(writer.posted, isEmpty);
        await t.tap(find.text('Post cost').last);
        await _settle(t);
        final b = writer.posted.single;
        expect(b.refNo, 'MF-INV-7-COST-2');
        expect([b.partyId, b.amountPkr, b.debitAccountId], ['VE1', 20000, 'cos_ticketing']);
        expect(writer.logs.single, 'Cost MF-INV-7-COST-2: PKR 20,000 to Saudia');

        await t.tap(find.byKey(const ValueKey('cost-reverse-MF-INV-7-COST-1')));
        await _settle(t);
        await t.tap(find.text('Reverse cost'));
        await _settle(t);
        expect(writer.posted.last.refNo, 'MF-INV-7-COST-1-REV');
        expect(writer.posted.last.amountPkr, 100000);
      });
    }
  }

  testWidgets('no cost yet: profit is "Not known yet"; an unposted invoice is '
      'flagged; a refused post is shown', (t) async {
    t.view.physicalSize = const Size(1144, 1400);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final writer = _FakeWriter()
      ..fail = const CostPostRefused(
          'MF-INV-7-COST-1 is already in the ledger. Nothing was posted again.');
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider
            .overrideWith((ref) => Stream.value(_staff(Department.superAdmin))),
        finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
        partiesProvider.overrideWith((ref) => Stream.value(const [_saudia])),
        rateTableProvider.overrideWith((ref) => Stream.value(RateTable.fromMap(null))),
        invoiceCostWriterProvider.overrideWithValue(writer),
      ],
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: const Scaffold(body: InvoiceCostsDialog(invoice: _invoice)),
      ),
    ));
    await _settle(t);
    expect(find.text('Not entered'), findsOneWidget);
    expect(find.text('Not known yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('cost-sale-missing')), findsOneWidget);
    await t.tap(find.byWidgetPredicate((x) =>
        x is DropdownButtonFormField<String> && '${x.key}'.contains('cost-vendor')));
    await _settle(t);
    await t.tap(find.text('Saudia').last);
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('cost-service')));
    await _settle(t);
    await t.tap(find.text('Hotel').last);
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '120000');
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('cost-post')));
    await _settle(t);
    await t.tap(find.text('Post cost').last);
    await _settle(t);
    expect(
        find.text('MF-INV-7-COST-1 is already in the ledger. Nothing was '
            'posted again.'),
        findsOneWidget);
  });

  group('the cost status of an invoice', () {
    FinTxn reversal(int n) => FinTxn(
        id: 'r$n',
        voucher: VoucherType.journal,
        date: _now,
        debitAccountId: kAccountsPayableId,
        creditAccountId: 'cos_hotels',
        amountPkr: 1,
        refNo: 'MF-INV-7-COST-$n-REV');

    test('waiting until a cost is posted, posted once one stands', () {
      expect(invoiceCostState(_invoice, costStateByInvoice(const [])),
          InvoiceCostState.waiting);
      expect(invoiceCostState(_invoice, costStateByInvoice([_bill(1, 90000)])),
          InvoiceCostState.posted);
    });

    test('a cost waiting for an approver says so; a posted one wins', () {
      expect(
          invoiceCostState(_invoice,
              costStateByInvoice([_bill(1, 90000, approved: false)])),
          InvoiceCostState.awaitingApproval);
      expect(
          invoiceCostState(
              _invoice,
              costStateByInvoice(
                  [_bill(1, 90000, approved: false), _bill(2, 5000)])),
          InvoiceCostState.posted);
    });

    test('a reversed or voided cost puts the invoice back to waiting', () {
      expect(
          invoiceCostState(
              _invoice, costStateByInvoice([_bill(1, 90000), reversal(1)])),
          InvoiceCostState.waiting);
      expect(
          invoiceCostState(_invoice,
              costStateByInvoice([_bill(1, 90000, voided: true)])),
          InvoiceCostState.waiting);
      // One reversed, one standing: posted.
      expect(
          invoiceCostState(
              _invoice,
              costStateByInvoice(
                  [_bill(1, 90000), reversal(1), _bill(2, 80000)])),
          InvoiceCostState.posted);
    });

    test('a receipt and a cancelled invoice take no cost', () {
      const receipt = InvoiceDoc(
          id: 'r',
          number: 'MF-RCP-7',
          kind: 'receipt',
          customerName: 'x',
          phone: '',
          dept: 'sales',
          items: []);
      const cancelled = InvoiceDoc(
          id: 'c',
          number: 'MF-INV-8',
          customerName: 'x',
          phone: '',
          dept: 'sales',
          items: [],
          status: 'cancelled');
      expect(invoiceCostState(receipt, const {}), isNull);
      expect(invoiceCostState(cancelled, const {}), isNull);
    });

    test('the Cost column is on the list only when the ledger was given', () {
      expect([for (final c in invoiceColumns()) c.id], isNot(contains('cost')));
      final cols = invoiceColumns(
          costStates: costStateByInvoice([_bill(1, 90000)]));
      final cost = cols.firstWhere((c) => c.id == 'cost');
      expect(cost.text(_invoice), 'POSTED');
      expect(
          invoiceColumns(costStates: const {})
              .firstWhere((c) => c.id == 'cost')
              .text(_invoice),
          'WAITING');
      expect({for (final c in cols) c.id}.length, cols.length);
    });
  });

  group('the agent statement for a selling desk', () {
    test('the balance in words', () {
      expect(balanceWords(120000), 'Owes us PKR 120,000');
      expect(balanceWords(-5000), 'We owe PKR 5,000');
      expect(balanceWords(0), 'Nothing outstanding');
    });

    test('the words sent with a statement on WhatsApp', () {
      AgentStatement s(int balance) => AgentStatement.fromMap({
            'account': {'id': 'AG1', 'name': 'Al Noor Travels', 'type': 'agent'},
            'balance': balance,
          });
      expect(
          statementShareText(s(120000), '2026-10-01', '2026-12-10'),
          'Assalam-o-Alaikum Al Noor Travels, your statement of account '
          'from MavensFLY Travel & Tours for 2026-10-01 to 2026-12-10 is '
          'attached as a PDF. Balance due: PKR 120,000.');
      expect(statementShareText(s(-5000), 'a', 'b'),
          endsWith('Balance in your favour: PKR 5,000.'));
      expect(statementShareText(s(0), 'a', 'b'),
          endsWith('Nothing is outstanding.'));
    });

    test('what the server sends is read without any cost field', () {
      final s = AgentStatement.fromMap({
        'account': {'id': 'AG1', 'name': 'Al Noor Travels', 'type': 'agent'},
        'opening': 20000,
        'invoiced': 150000,
        'received': 50000,
        'balance': 120000,
        'lines': [
          {'date': '2026-10-01', 'type': 'Invoice', 'ref': 'MF-INV-1', 'debit': 150000, 'credit': 0, 'balance': 170000},
          'rubbish',
        ],
        'aging': [0, 0, 120000, 0],
      });
      expect(s.account.label, 'Al Noor Travels · Travel agent');
      expect(s.lines.single.ref, 'MF-INV-1');
      expect(s.aging, [0, 0, 120000, 0]);
    });

    for (final dark in [false, true]) {
      for (final w in [390.0, 820.0, 1280.0]) {
        testWidgets(
            'the statement at W ${w.toInt()}${dark ? ' at night' : ''}: choose '
            'an account, see the balance and the lines', (t) async {
          t.view.physicalSize = Size(w, 1200);
          t.view.devicePixelRatio = 1.0;
          addTearDown(t.view.reset);
          if (dark) {
            setConsoleBrightness(true);
            addTearDown(() => setConsoleBrightness(false));
          }
          final api = _FakeStatements();
          await t.pumpWidget(ProviderScope(
            overrides: [agentStatementApiProvider.overrideWithValue(api)],
            child: MaterialApp(
              theme: consoleTheme(cc, AppTheme.console),
              home: const Scaffold(
                  body: Padding(
                      padding: EdgeInsets.all(12), child: AgentStatementView())),
            ),
          ));
          await _settle(t);
          expect(t.takeException(), isNull);
          await t.tap(find.byKey(const ValueKey('statement-account')));
          await _settle(t);
          await t.tap(find.text('Al Noor Travels · Travel agent').last);
          await _settle(t);
          expect(t.takeException(), isNull);
          expect(api.asked, ['AG1//']);
          expect(find.text('Owes us PKR 120,000'), findsOneWidget);
          expect(find.text('MF-INV-1'), findsOneWidget);
          expect(find.text('MF-RCP-1'), findsOneWidget);
          expect(find.text('Older than 30 days'), findsOneWidget);
          expect(find.byKey(const ValueKey('statement-pdf')), findsOneWidget);
          expect(find.byKey(const ValueKey('statement-email')), findsOneWidget);
          expect(
              find.byKey(const ValueKey('statement-whatsapp')), findsOneWidget);
          // Nothing about cost or profit anywhere on the screen.
          expect(find.textContaining(RegExp('cost|profit|vendor|margin',
              caseSensitive: false)), findsOneWidget);
          expect(find.textContaining('Costs and profit are not shown here'),
              findsOneWidget);
        });
      }
    }

    testWidgets('an account that is not theirs says so', (t) async {
      final api = _FakeStatements()
        ..fail = const AgentStatementFailure(
            'This account is not available to you. You can open the accounts '
            'your department has invoiced.');
      await t.pumpWidget(ProviderScope(
        overrides: [agentStatementApiProvider.overrideWithValue(api)],
        child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: const Scaffold(body: AgentStatementView()),
        ),
      ));
      await _settle(t);
      await t.tap(find.byKey(const ValueKey('statement-account')));
      await _settle(t);
      await t.tap(find.text('Bilal Hussain · Customer').last);
      await _settle(t);
      expect(find.textContaining('This account is not available to you'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('statement-pdf')), findsNothing);
    });
  });
}
