// Accounts' cost allocation on an invoice (vendor ledger, profit) and
// the read-only agent statement for a selling desk.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/agent_statement.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/agent_statement.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/uncosted_report.dart';
import 'package:mavensfly/features/admin/vendor_spend_report.dart';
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
      {String from = '', String to = '', String service = ''}) async {
    asked.add('$partyId/$from/$to${service.isEmpty ? '' : '/$service'}');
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
        aging: [0, 0, 120000, 0],
        services: ['ticketing', 'umrah']);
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

    FinTxn cost(int n,
            {num amount = 77000,
            String service = 'hotels',
            String vendor = 'VE2',
            String by = 'acc@example.test',
            bool approved = false,
            DateTime? at,
            String note = 'Vendor invoice 4411',
            String currency = 'SAR'}) =>
        buildCostBill(
            invoice: _invoice,
            n: n,
            vendorId: vendor,
            vendorName: 'Makkah Hilton',
            service: service,
            amountPkr: amount,
            by: by,
            approved: approved,
            now: at ?? _now,
            note: note,
            currency: currency,
            fxAmount: 1000,
            fxRate: 77);

    test('a corrected cost is the new bill, and takes the old one out', () {
      final old = cost(1, approved: true);
      final bill = cost(2, note: 'Vendor invoice 4412');
      final c = CorrectedCost(bill, replaces: old);
      Map<String, dynamic> stored(FinTxn t) => t.toMap()..remove('createdAt');
      expect(stored(c), {...stored(bill), 'replacesRef': 'MF-INV-7-COST-1'},
          reason: 'nothing of the bill is lost');
      expect(c.reversal.refNo, 'MF-INV-7-COST-1-REV');
      expect([c.reversal.createdBy, c.reversal.approved],
          ['acc@example.test', false]);
      expect(
          partySignedAmount(_hilton, old) +
              partySignedAmount(_hilton, c.reversal),
          0);
    });

    test('one and the same entry is told from one like it', () {
      final sent = cost(1);
      FinTxn stored(Map<String, dynamic> change) =>
          FinTxn.fromMap('MF-INV-7-COST-1', {...sent.toMap(), ...change});
      expect(sameCostEntry(sent, stored({})), isTrue);
      expect(sameCostEntry(sent, stored({'approved': true})), isTrue,
          reason: 'approved meanwhile');
      expect(sameCostEntry(sent, stored({'voided': true})), isFalse);
      final moment = _now.add(const Duration(milliseconds: 1));
      for (final (what, other) in [
        ('another moment', cost(1, at: moment)),
        ('another login', cost(1, by: 'other@example.test')),
        ('another vendor', cost(1, vendor: 'VE1')),
        ('another amount', cost(1, amount: 77000.5)),
        ('the same rupees, but no riyals', cost(1, currency: 'PKR')),
        ('another service', cost(1, service: 'visas')),
        ('another note', cost(1, note: '')),
      ]) {
        expect(sameCostEntry(sent, other), isFalse, reason: what);
      }
    });

    test('a vendor statement names the passengers, never a passport '
        'number or a gender', () {
      // A traveller fact is written "Name · Passport X · Gender" by the
      // service form and the import alike (8b73a488): only its first
      // part is the name, and nothing else of it reaches a vendor.
      const inv = InvoiceDoc(
        id: 'inv9',
        number: 'MF-INV-9',
        customerName: 'Sample Agency',
        phone: '',
        dept: 'sales',
        partyType: 'b2b',
        createdBy: 'sana@example.test',
        items: [
          InvoiceItem(
              title: 'Visa · Umrah Visa · Saudia · 2 travellers',
              qty: 2,
              unitPkr: 50000,
              details: [
                ItemDetail('Travellers', '2'),
                ItemDetail('Traveller 1',
                    'Sample Person One · Passport ZZ1234567 · Male'),
                ItemDetail('Traveller 2',
                    'Sample Person Two · Passport ZZ7654321 · Female'),
              ]),
        ],
      );
      expect(passengerNamesOnLine(inv.items.single),
          ['Sample Person One', 'Sample Person Two']);
      final bill = buildCostBill(
          invoice: inv,
          n: 1,
          vendorId: 'VE3',
          vendorName: 'Sample Visa Desk',
          service: 'visas',
          amountPkr: 60000,
          by: 'acc@example.test',
          approved: true,
          now: _now,
          note: costLineTag(0, inv.items.single.title));
      final stmt = costStatementDetails(bill, [inv]).join('\n');
      expect(stmt, contains('Against invoice MF-INV-9'));
      expect(stmt, contains('Sample Person One, Sample Person Two'));
      for (final leak in [
        'Passport', 'ZZ1234567', 'ZZ7654321', 'Male', 'Female',
      ]) {
        expect(stmt, isNot(contains(leak)), reason: leak);
      }
    });

    test('a bill with only its total is shared over the travellers it '
        'names, never over vehicles or room nights', () {
      // Bills from before the working was written on them, and those of
      // Posting Center's Add entry, carry the total alone.
      String cost(InvoiceItem item, String service, num pkr) {
        final inv = InvoiceDoc(
            id: 'inv9',
            number: 'MF-INV-9',
            customerName: 'Sample Agency',
            phone: '',
            dept: 'umrah',
            items: [item]);
        final bill = buildCostBill(
            invoice: inv,
            n: 1,
            vendorId: 'VE3',
            vendorName: 'ZZ Test Desk',
            service: service,
            amountPkr: pkr,
            by: 'acc@example.test',
            approved: true,
            now: _now,
            note: costLineTag(0, item.title));
        return costStatementDetails(bill, [inv]).last;
      }

      const two = 'Test Traveller One · Passport ZZ1000001 · Male\n'
          'Test Traveller Two · Passport ZZ1000002 · Female';
      expect(
          cost(
              visaLine(
                  visaType: 'Umrah Visa',
                  country: 'Saudi Arabia',
                  travellers: 2,
                  travellerNames: two,
                  feePkr: 50000),
              'visas',
              72380),
          'Cost: PKR 36,190 per person × 2 persons = PKR 72,380');
      // A transfer is charged for its vehicle, however many ride in it.
      expect(
          cost(
              transportLine(
                  route: 'JED to Makkah',
                  vehicle: 'GMC',
                  passengers: two,
                  ratePkr: 30000),
              'transport',
              20000),
          'Cost: PKR 20,000');
      InvoiceItem hotel({int children = 0}) => hotelLine(
          hotel: 'Sample Hotel',
          city: 'Makkah',
          checkIn: DateTime(2027, 1, 10),
          checkOut: DateTime(2027, 1, 20),
          rooms: 2,
          guests: 4,
          children: children,
          ratePerNightPkr: 20000);
      // Two rooms for ten nights are not twenty persons.
      expect(cost(hotel(), 'hotels', 240000), 'Cost: PKR 240,000');
      expect(cost(hotel(children: 1), 'hotels', 240000), 'Cost: PKR 240,000');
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
        // The invoice lists a hotel: no cost can be posted until a
        // service is chosen. This one is for something not listed.
        expect(find.byKey(const ValueKey('cost-post')), findsNothing);
        await t.ensureVisible(find.byKey(const ValueKey('cost-other')));
        await t.tap(find.byKey(const ValueKey('cost-other')));
        await _settle(t);
        await t.tap(find.byKey(const ValueKey('cost-post')));
        await _settle(t);
        expect(find.text('Choose the vendor.'), findsOneWidget);
        await t.tap(find.byWidgetPredicate((x) =>
            x is SearchPickerField && '${x.key}'.contains('cost-vendor')));
        await _settle(t);
        await t.tap(find.text('Saudia').last);
        await _settle(t);
        await t.ensureVisible(find.byKey(const ValueKey('cost-service')));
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

        // The invoice has one service, so the bill, which names none, is its
        // cost (cost_places.dart), and its buttons stand on the service.
        await t.tap(find.byKey(const ValueKey('cost-line-remove-0')));
        await _settle(t);
        await t.tap(find.text('Remove cost'));
        await _settle(t);
        expect(writer.posted.last.refNo, 'MF-INV-7-COST-1-REV');
        expect(writer.posted.last.amountPkr, 100000);
      });
    }
  }

  testWidgets('each service on the invoice takes its own vendor and cost', (t) async {
    t.view.physicalSize = const Size(1144, 1600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    const invoice = InvoiceDoc(
      id: 'inv8',
      number: 'MF-INV-8',
      customerName: 'Khalil Awan',
      phone: '',
      dept: 'umrah',
      partyType: 'b2c',
      items: [
        InvoiceItem(title: 'Hotel: Fajar Badie 5', unitPkr: 474320),
        InvoiceItem(title: 'Visa: Umrah Visa 85 Days', unitPkr: 40810),
        InvoiceItem(title: 'Service: Air Ticket, Air Blue', unitPkr: 195000),
      ],
      createdBy: 'sana@example.test',
    );
    expect(costServiceForLine('Transport: All Round Sharing'), 'transport');
    expect(costServiceForLine('Service: Ziyarat Makkah', fallback: 'umrah'),
        'transport');
    // A package is costed service by service, never as one lump choice.
    final pkg = costChoicesForLine('Umrah Package 15 days', fallback: 'umrah');
    expect(pkg.package, isTrue);
    expect(pkg.services, ['hotels', 'visas', 'transport', 'ticketing', 'umrah']);
    expect(costChoiceLabel('umrah', package: true),
        'Complete package (one vendor)');
    // A line that names nothing takes the invoice's own department.
    expect(costChoicesForLine('Makkah block, 10 rooms', fallback: 'hotels').services,
        ['hotels']);
    expect(costServiceForCategory('ZIYARAT', ''), 'transport');
    expect(costServiceForCategory('OTHER', 'Air Ticket, Air Blue'), 'ticketing');
    expect(costServiceForCategory('OTHER', 'Zamzam'), '');
    // Vendors: only those marked for the service, once any is marked for
    // it.
    const vs = [
      Party(id: 'A', name: 'A', type: 'vendor', services: ['hotels']),
      Party(id: 'B', name: 'B', type: 'vendor'),
    ];
    List<String> ids(String service, {bool all = false, String keep = ''}) => [
          for (final v in vendorsForService(vs, service,
              servicesOf: (v) => v.services,
              all: all,
              keep: (v) => v.id == keep))
            v.id,
        ];
    expect(ids('hotels'), ['A']);
    expect(ids('hotels', keep: 'B'), ['A', 'B']);
    expect(ids('hotels', all: true), ['A', 'B']);
    // Nobody marked for visas: every vendor is offered, or a login that
    // may not change the Vendor Master could enter no vendor at all.
    expect(ids('visas'), ['A', 'B']);
    expect(Party.fromMap('A', vs.first.toMap()).services, ['hotels']);
    final hotelCost = FinTxn(
        id: 'MF-INV-8-COST-1',
        voucher: VoucherType.bill,
        date: _now,
        debitAccountId: 'cos_hotels',
        creditAccountId: kAccountsPayableId,
        amountPkr: 400000,
        partyId: 'VE2',
        invoiceId: 'inv8',
        description: 'Cost of invoice MF-INV-8 — Hotel — Makkah Hilton — '
            '${costLineTag(0, 'Hotel: Fajar Badie 5')}',
        refNo: 'MF-INV-8-COST-1',
        approved: true);
    expect(costLineIndexOf(hotelCost.description), 0);
    expect(costLineIndexOf('Cost of invoice X — Hotel — Hilton'), isNull);
    final writer = _FakeWriter();
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider
            .overrideWith((ref) => Stream.value(_staff(Department.superAdmin))),
        finTxnsProvider.overrideWith((ref) => Stream.value([hotelCost])),
        partiesProvider
            .overrideWith((ref) => Stream.value(const [_saudia, _hilton])),
        rateTableProvider.overrideWith((ref) => Stream.value(RateTable.fromMap(null))),
        invoiceCostWriterProvider.overrideWithValue(writer),
      ],
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: const Scaffold(body: InvoiceCostsDialog(invoice: invoice)),
      ),
    ));
    await _settle(t);
    expect(t.takeException(), isNull);
    // Every service is listed; the hotel shows its vendor, the others wait.
    for (var i = 0; i < 3; i++) {
      expect(find.byKey(ValueKey('cost-line-row-$i')), findsOneWidget);
    }
    expect(find.textContaining('Makkah Hilton · PKR 400,000'), findsWidgets);
    expect(find.textContaining('no cost yet'), findsNWidgets(2));
    expect(t.widget<Text>(find.byKey(const ValueKey('cost-progress'))).data,
        '1 of 3');
    // The air ticket gets its own vendor.
    await t.tap(find.byKey(const ValueKey('cost-line-2')));
    await _settle(t);
    expect(find.text('For: Service: Air Ticket, Air Blue'), findsOneWidget);
    expect(find.byKey(const ValueKey('cost-service')), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('cost-service-fixed')),
            matching: find.text('Air ticket')),
        findsOneWidget);
    await t.tap(find.byWidgetPredicate((x) =>
        x is SearchPickerField && '${x.key}'.contains('cost-vendor')));
    await _settle(t);
    await t.tap(find.text('Saudia').last);
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '180000');
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('cost-post')));
    await _settle(t);
    await t.tap(find.text('Post cost').last);
    await _settle(t);
    final b = writer.posted.single;
    expect(b.partyId, 'VE1');
    expect(b.debitAccountId, cosAccountFor('ticketing'));
    expect(costLineIndexOf(b.description), 2);
    expect(t.takeException(), isNull);
  });

  for (final w in [390.0, 1144.0]) {
  testWidgets('W ${w.toInt()}: a package line is costed part by part, each '
      'with its vendor', (t) async {
    t.view.physicalSize = Size(w, 1600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    const invoice = InvoiceDoc(
      id: 'inv9',
      number: 'MF-INV-9',
      customerName: 'Khalil Awan',
      phone: '',
      dept: 'umrah',
      partyType: 'b2c',
      items: [InvoiceItem(title: 'Umrah Package 15 days', unitPkr: 700000)],
      createdBy: 'sana@example.test',
    );
    final writer = _FakeWriter();
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider
            .overrideWith((ref) => Stream.value(_staff(Department.superAdmin))),
        finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
        partiesProvider
            .overrideWith((ref) => Stream.value(const [_saudia, _hilton])),
        rateTableProvider.overrideWith((ref) => Stream.value(RateTable.fromMap(null))),
        invoiceCostWriterProvider.overrideWithValue(writer),
      ],
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: const Scaffold(body: InvoiceCostsDialog(invoice: invoice)),
      ),
    ));
    await _settle(t);
    for (final s in ['hotels', 'visas', 'transport', 'ticketing', 'umrah']) {
      expect(find.byKey(ValueKey('cost-part-0-$s')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('cost-post')), findsNothing);
    expect(t.takeException(), isNull);
    await t.ensureVisible(find.byKey(const ValueKey('cost-line-0-visas')));
    await t.tap(find.byKey(const ValueKey('cost-line-0-visas')));
    await _settle(t);
    expect(find.byKey(const ValueKey('cost-service')), findsNothing);
    await t.tap(find.byWidgetPredicate((x) =>
        x is SearchPickerField && '${x.key}'.contains('cost-vendor')));
    await _settle(t);
    await t.tap(find.text('Saudia').last);
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '40000');
    await _settle(t);
    await t.ensureVisible(find.byKey(const ValueKey('cost-post')));
    await t.tap(find.byKey(const ValueKey('cost-post')));
    await _settle(t);
    await t.tap(find.text('Post cost').last);
    await _settle(t);
    final b = writer.posted.single;
    expect(b.debitAccountId, cosAccountFor('visas'));
    expect(costServiceOf(b), 'visas');
    expect(costLineIndexOf(b.description), 0);
    expect(t.takeException(), isNull);
  });
  }

  testWidgets('vendor spend: cost by service and payments, for the month',
      (t) async {
    t.view.physicalSize = const Size(1144, 1200);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final now = DateTime(2026, 12, 15);
    FinTxn tx(String id, VoucherType v, String service, int amount, DateTime at,
            {String party = 'VE2', bool voided = false, String ref = ''}) =>
        FinTxn(
            id: id,
            voucher: v,
            date: at,
            debitAccountId: v == VoucherType.bill
                ? cosAccountFor(service)
                : kAccountsPayableId,
            creditAccountId:
                v == VoucherType.bill ? kAccountsPayableId : 'cash',
            amountPkr: amount,
            partyId: party,
            dept: v == VoucherType.payment && service.isNotEmpty ? service : null,
            description: id,
            refNo: ref.isEmpty ? id : ref,
            voided: voided,
            approved: true);
    final txns = [
      tx('b1', VoucherType.bill, 'hotels', 400000, DateTime(2026, 12, 2)),
      tx('b2', VoucherType.bill, 'transport', 60000, DateTime(2026, 12, 31, 22)),
      tx('b3', VoucherType.bill, 'hotels', 90000, DateTime(2026, 11, 30)), // last month
      tx('b4', VoucherType.bill, 'hotels', 70000, DateTime(2026, 12, 3), voided: true),
      tx('b5', VoucherType.bill, 'visas', 50000, DateTime(2026, 12, 4)), // reversed
      tx('j5', VoucherType.journal, '', 50000, DateTime(2026, 12, 5), ref: 'b5-REV'),
      tx('p1', VoucherType.payment, 'hotels', 250000, DateTime(2026, 12, 10)),
      tx('p2', VoucherType.payment, '', 50000, DateTime(2026, 12, 11)),
      tx('b6', VoucherType.bill, 'ticketing', 180000, DateTime(2026, 12, 6), party: 'VE1'),
    ];
    final rows = vendorSpend(
        const [_saudia, _hilton], txns, DateTime(2026, 12), DateTime(2026, 12, 31));
    expect([
      for (final r in rows)
        '${r.vendor.name} ${r.bookedPkr} ${r.paidPkr} ${r.byService} ${r.paidByService}'
    ], [
      'Makkah Hilton 460000 300000 {hotels: 400000, transport: 60000} {hotels: 250000, : 50000}',
      'Saudia 180000 0 {ticketing: 180000} {}',
    ]);
    await t.pumpWidget(ProviderScope(
      overrides: [
        partiesProvider
            .overrideWith((ref) => Stream.value(const [_saudia, _hilton])),
        finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
      ],
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(body: VendorSpendDialog(now: now)),
      ),
    ));
    await _settle(t);
    expect(t.takeException(), isNull);
    expect(t.widget<Text>(find.byKey(const ValueKey('vendor-spend-booked'))).data,
        'PKR 640,000');
    expect(t.widget<Text>(find.byKey(const ValueKey('vendor-spend-paid'))).data,
        'PKR 300,000');
    expect(find.textContaining('Hotel: cost PKR 400,000, paid PKR 250,000'),
        findsOneWidget);
    expect(find.textContaining('Other: cost PKR 0, paid PKR 50,000'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('vendor-spend-last')));
    await _settle(t);
    expect(t.widget<Text>(find.byKey(const ValueKey('vendor-spend-booked'))).data,
        'PKR 90,000');
    expect(find.byKey(const ValueKey('vendor-spend-row-VE1')), findsNothing);
  });

  testWidgets('the uncosted report lists the services with no vendor cost',
      (t) async {
    t.view.physicalSize = const Size(1144, 1200);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    InvoiceDoc inv(String n, List<InvoiceItem> items, {String status = 'unpaid'}) =>
        InvoiceDoc(
            id: n, number: n, customerName: 'C $n', phone: '', dept: 'umrah',
            status: status, items: items, createdBy: 'x');
    const hotel = InvoiceItem(title: 'Hotel: Fajar', unitPkr: 400000);
    const visa = InvoiceItem(title: 'Visa: Umrah', unitPkr: 40000);
    // The cost of the hotel (line 0) or of the visa (line 1).
    FinTxn cost(String n, int k, int line, {bool voided = false}) => FinTxn(
        id: '$n-COST-$k',
        voucher: VoucherType.bill,
        date: _now,
        debitAccountId: line == 0 ? 'cos_hotels' : 'cos_visas',
        creditAccountId: kAccountsPayableId,
        amountPkr: 1000,
        partyId: 'VE2',
        invoiceId: n,
        description: 'Cost of invoice $n — ${line == 0 ? 'Hotel' : 'Visa'} — H '
            '— ${costLineTag(line, (line == 0 ? hotel : visa).title)}',
        refNo: '$n-COST-$k',
        voided: voided,
        approved: true);
    final invoices = [
      inv('A', const [hotel, visa]), // hotel costed, visa not
      inv('B', const [hotel, visa]), // both costed
      inv('C', const [hotel]), // nothing costed
      inv('D', const [hotel], status: 'cancelled'),
      inv('E', const [hotel]), // its only cost was voided
    ];
    final txns = [
      cost('A', 1, 0), cost('B', 1, 0), cost('B', 2, 1), //
      cost('E', 1, 0, voided: true),
    ];
    final rows = uncostedInvoices(invoices, txns);
    expect([for (final r in rows) '${r.invoice.number} ${r.done}/${r.of} ${r.missingSalePkr}'],
        ['C 0/1 400000', 'E 0/1 400000', 'A 1/2 40000']);
    await t.pumpWidget(ProviderScope(
      overrides: [
        invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
        finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
      ],
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: const Scaffold(body: UncostedReportDialog()),
      ),
    ));
    await _settle(t);
    expect(t.takeException(), isNull);
    expect(find.textContaining('3 invoices, PKR 840,000'), findsOneWidget);
    expect(find.byKey(const ValueKey('uncosted-A')), findsOneWidget);
    expect(find.byKey(const ValueKey('uncosted-B')), findsNothing);
    expect(find.byKey(const ValueKey('uncosted-D')), findsNothing);
    expect(find.textContaining('• Visa: Umrah'), findsOneWidget);
    expect(find.byKey(const ValueKey('uncosted-excel')), findsOneWidget);
  });

  testWidgets('the CEO costing report groups every uncosted sale by account',
      (t) async {
    t.view.physicalSize = const Size(1144, 1200);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    InvoiceDoc inv(String n, String who, int amount, {String agency = ''}) =>
        InvoiceDoc(
            id: n, number: n, customerName: who, phone: '', dept: 'visas',
            partyType: agency.isEmpty ? 'b2c' : 'b2b', agencyName: agency,
            status: 'unpaid',
            items: [InvoiceItem(title: 'Visa: Umrah', unitPkr: amount)],
            createdBy: 'x');
    final invoices = [
      inv('A', 'Ali', 40000, agency: 'Fly Deals'),
      inv('B', 'Sara', 60000, agency: 'Fly Deals'),
      inv('C', 'Walk-in Omar', 150000),
    ];
    final accounts =
        uncostedByAccount(uncostedInvoices(invoices, const <FinTxn>[]));
    expect([
      for (final a in accounts)
        '${a.account} ${a.b2b ? 'agent' : 'customer'} ${a.invoices} ${a.salePkr}',
    ], ['Walk-in Omar customer 1 150000', 'Fly Deals agent 2 100000']);
    await t.pumpWidget(ProviderScope(
      overrides: [
        invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
        finTxnsProvider.overrideWith((ref) => Stream.value(<FinTxn>[])),
      ],
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: const Scaffold(body: CostingReportDialog()),
      ),
    ));
    await _settle(t);
    expect(t.takeException(), isNull);
    expect(find.textContaining('2 accounts, 3 invoices, PKR 250,000'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('costing-account-Fly Deals')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uncosted-A')), findsNothing);
    await t.tap(find.byKey(const ValueKey('costing-account-Fly Deals')));
    await _settle(t);
    expect(find.byKey(const ValueKey('uncosted-A')), findsOneWidget);
    expect(find.byKey(const ValueKey('uncosted-B')), findsOneWidget);
    await t.tap(find.text('By invoice'));
    await _settle(t);
    expect(find.byKey(const ValueKey('uncosted-C')), findsOneWidget);
    expect(find.byKey(const ValueKey('costing-report-excel')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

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
    // The hotel line is costed as a hotel: there is no service to choose.
    await t.tap(find.byKey(const ValueKey('cost-line-0')));
    await _settle(t);
    expect(find.byKey(const ValueKey('cost-service')), findsNothing);
    expect(find.byKey(const ValueKey('cost-service-fixed')), findsOneWidget);
    await t.tap(find.byWidgetPredicate((x) =>
        x is SearchPickerField && '${x.key}'.contains('cost-vendor')));
    await _settle(t);
    await t.tap(find.text('Saudia').last);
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
          expect(api.asked.single, startsWith('AG1/'));
          expect(api.asked.single.split('/')[1], isNotEmpty);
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

    testWidgets('one service: the statement is asked again for it, and says so',
        (t) async {
      t.view.physicalSize = const Size(1200, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final api = _FakeStatements();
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
      await t.tap(find.text('Al Noor Travels · Travel agent').last);
      await _settle(t);
      expect(find.byKey(const ValueKey('statement-preview')), findsOneWidget);
      expect(find.byKey(const ValueKey('statement-service-note')), findsNothing);
      await t.tap(find.byKey(const ValueKey('statement-service')));
      await _settle(t);
      await t.tap(find.text('Ticketing Department').last);
      await _settle(t);
      expect(api.asked.last, endsWith('/ticketing'));
      expect(find.byKey(const ValueKey('statement-service-note')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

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
