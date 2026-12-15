// Sales to Accounts: the queue of invoices waiting to be posted, who
// owns an invoice, and sales performance by employee.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/invoice_posting_queue.dart';
import 'package:mavensfly/features/admin/sales_performance.dart';

StaffMember _staff(String email, String name, Department d,
        {Map<String, bool> perms = const {}, bool enabled = true}) =>
    StaffMember(
        email: email,
        name: name,
        department: d,
        enabled: enabled,
        perms: perms,
        permsConfigured: true);

final _sana = _staff('sana@example.test', 'Sana Khalid', Department.sales,
    perms: {'invoices.view': true, 'invoices.create': true});
final _omar = _staff('omar@example.test', 'Omar Farooq', Department.ticketing,
    perms: {'invoices.view': true, 'invoices.create': true});
final _nida = _staff('nida@example.test', 'Nida Akram', Department.accounts,
    perms: {'accounts.view': true, 'accounts.reports': true, 'accounts.costing': true});
final _ceo = _staff('ceo@example.test', 'CEO', Department.superAdmin);

InvoiceDoc _inv(String n, String by, int unit,
        {String dept = 'sales',
        int paid = 0,
        int tax = 0,
        String status = 'unpaid',
        String kind = 'invoice',
        String category = '',
        DateTime? at}) =>
    InvoiceDoc(
        id: 'id-$n',
        number: n,
        kind: kind,
        customerName: 'Customer $n',
        phone: '',
        dept: dept,
        serviceCategory: category,
        items: [InvoiceItem(title: 'Service', unitPkr: unit)],
        taxPkr: tax,
        paidPkr: paid,
        status: status,
        createdBy: by,
        createdAt: at ?? DateTime.utc(2026, 12, 5, 9));

ConfirmedBooking _bk(String n, String invoice, List<int> costs,
        {int other = 0, BookingStage stage = BookingStage.confirmed}) =>
    ConfirmedBooking(
      number: n,
      customerName: 'c',
      invoiceNumber: invoice,
      stage: stage,
      components: [
        for (final (i, c) in costs.indexed)
          BookingComponent(id: 'c$i', kind: 'hotel', costPkr: c),
      ],
      otherCosts: [
        if (other > 0) CostLine(description: 'Courier', amountPkr: other),
      ],
    );

// 9 Dec 2026 (a Wednesday), 15:00 in Lahore.
final _now = DateTime.utc(2026, 12, 9, 10);

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

void main() {
  group('the invoice owner', () {
    test('stays the person who raised it, whoever saves it later', () {
      final raised = _inv('I1', 'sana@example.test', 100);
      expect(invoiceOwner(raised, _nida), 'sana@example.test');
      expect(invoiceOwner(null, _sana), 'sana@example.test');
      // An old invoice with nobody recorded takes whoever saves it.
      expect(invoiceOwner(_inv('I2', ' ', 100), _nida), 'nida@example.test');
    });
  });

  group('waiting for Accounts', () {
    test('only Accounts and the CEO can post to the ledger', () {
      expect(canPostLedger(_nida), isTrue);
      expect(canPostLedger(_ceo), isTrue);
      expect(canPostLedger(_sana), isFalse);
      expect(canPostLedger(null), isFalse);
      expect(
          canPostLedger(_staff('x@example.test', 'x', Department.accounts,
              enabled: false)),
          isFalse);
    });

    test('the queue is read from the ledger: every invoice with no sale '
        'voucher, newest first', () {
      FinTxn sale(String ref, {bool voided = false, VoucherType v = VoucherType.sale}) =>
          FinTxn(
              voucher: v,
              date: DateTime.utc(2026, 12, 5),
              debitAccountId: 'ar',
              creditAccountId: 'sales',
              amountPkr: 1,
              refNo: ref,
              voided: voided);
      final q = pendingInvoices([
        _inv('I-OLD', 'omar@example.test', 100, at: DateTime.utc(2026, 12, 2)),
        _inv('I-NEW', 'sana@example.test', 200, at: DateTime.utc(2026, 12, 6)),
        _inv('I-POSTED', 'x', 100),
        // Voiding its sale was somebody's decision: not asked for again.
        _inv('I-VOIDED', 'x', 100),
        // Only an advance receipt reached the ledger: the sale is missing.
        _inv('I-ADV', 'x', 100, at: DateTime.utc(2026, 12, 1)),
        _inv('I-CANCELLED', 'x', 100, status: 'cancelled'),
        _inv('I-RECEIPT', 'x', 100, kind: 'receipt'),
        _inv('I-ZERO', 'x', 0),
      ], [
        sale('I-POSTED'),
        sale('I-VOIDED', voided: true),
        sale('I-ADV-ADV', v: VoucherType.receipt),
        sale('I-ADV', v: VoucherType.receipt),
      ]);
      expect(q.map((d) => d.number), ['I-NEW', 'I-OLD', 'I-ADV']);
    });

    testWidgets('Accounts sees each one and posts it once', (t) async {
      t.view.physicalSize = const Size(1144, 900);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final posted = <String>[];
      final pending = [
        _inv('MF-INV-1', 'sana@example.test', 150000, paid: 50000),
        _inv('MF-INV-2', 'omar@example.test', 90000, dept: 'ticketing'),
      ];
      await t.pumpWidget(ProviderScope(
        overrides: [
          pendingLedgerInvoicesProvider.overrideWithValue(pending),
          invoicePosterProvider.overrideWithValue((doc) async {
            posted.add(doc.number);
            return InvoiceSaveResult(id: doc.id, ledgerPosted: true);
          }),
        ],
        child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: const Scaffold(body: InvoicePostingQueue()),
        ),
      ));
      await _settle(t);
      expect(find.text('WAITING FOR ACCOUNTS (2)'), findsOneWidget);
      expect(find.textContaining('PKR 240,000 in all'), findsOneWidget);
      expect(
          find.text('MF-INV-1 · Customer MF-INV-1 · PKR 150,000 · raised by '
              'sana@example.test (${Department.sales.label})'),
          findsOneWidget);
      await t.tap(find.byKey(const ValueKey('posting-queue-post-id-MF-INV-1')));
      await _settle(t);
      // Read back before anything posts.
      expect(find.textContaining('total PKR 150,000, advance received '
          'PKR 50,000'), findsOneWidget);
      expect(posted, isEmpty);
      await t.tap(find.text('Post to ledger').last);
      await _settle(t);
      expect(posted, ['MF-INV-1']);
      expect(find.text('Invoice MF-INV-1 posted to the ledger.'), findsOneWidget);
    });

    testWidgets('nothing waiting: nothing shown', (t) async {
      await t.pumpWidget(ProviderScope(
        overrides: [
          pendingLedgerInvoicesProvider.overrideWithValue(const []),
        ],
        child: const MaterialApp(home: Scaffold(body: InvoicePostingQueue())),
      ));
      await _settle(t);
      expect(find.textContaining('WAITING FOR ACCOUNTS'), findsNothing);
    });
  });

  group('sales performance', () {
    test('the periods, on the Pakistan calendar', () {
      String r(PerfPeriod p, [DateTime? now]) {
        final (a, b) = perfRange(p, now ?? _now);
        return '${a.toIso8601String().substring(0, 10)}..'
            '${b.toIso8601String().substring(0, 10)}';
      }

      expect(r(PerfPeriod.today), '2026-12-09..2026-12-09');
      expect(r(PerfPeriod.week), '2026-12-07..2026-12-09');
      expect(r(PerfPeriod.month), '2026-12-01..2026-12-09');
      expect(r(PerfPeriod.lastMonth), '2026-11-01..2026-11-30');
      expect(r(PerfPeriod.year), '2026-01-01..2026-12-09');
      // 20:00 UTC on the 9th is already the 10th in Lahore.
      expect(r(PerfPeriod.today, DateTime.utc(2026, 12, 9, 20)),
          '2026-12-10..2026-12-10');
      // January's previous month is last December.
      expect(r(PerfPeriod.lastMonth, DateTime.utc(2027, 1, 15)),
          '2026-12-01..2026-12-31');
    });

    test('a booking cost is confirmed only when every live service has one',
        () {
      expect(confirmedBookingCost(_bk('B', 'I', [120000, 30000], other: 2000)),
          152000);
      expect(confirmedBookingCost(_bk('B', 'I', [120000, 0])), isNull);
      expect(confirmedBookingCost(_bk('B', 'I', [])), isNull);
    });

    final invoices = [
      // Sana: two sales, one costed (150,000 sale, 120,000 cost).
      _inv('I1', 'sana@example.test', 150000, paid: 150000, status: 'paid',
          category: 'Hotel'),
      _inv('I2', 'Sana@Example.test', 80000, paid: 20000, tax: 5000,
          category: 'Air ticket'),
      // Omar: one sale, cost not complete.
      _inv('I3', 'omar@example.test', 200000, dept: 'ticketing'),
      // Left out: cancelled, a receipt, last month, nobody's.
      _inv('I4', 'omar@example.test', 999999, status: 'cancelled'),
      _inv('I5', 'omar@example.test', 999999, kind: 'receipt'),
      _inv('I6', 'omar@example.test', 70000, at: DateTime.utc(2026, 11, 20)),
    ];
    final bookings = [
      _bk('B1', 'I1', [120000]),
      _bk('B3', 'I3', [150000, 0]),
      _bk('B9', 'I2', [1], stage: BookingStage.cancelled),
    ];
    final staff = [_sana, _omar, _nida];
    PerfReport report({String dept = '', String employee = '', DateTime? from}) =>
        salesPerformance(invoices, bookings, staff,
            from: from ?? DateTime.utc(2026, 12, 1),
            to: DateTime.utc(2026, 12, 9),
            dept: dept,
            employee: employee,
            windowFull: true);

    test('each employee: sales, collected, outstanding, confirmed profit', () {
      final r = report();
      expect(r.rows.map((x) => x.name), ['Sana Khalid', 'Omar Farooq']);
      final sana = r.rows.first;
      expect(sana.invoices, 2);
      // Tax is not a sale: 150,000 + 80,000.
      expect(sana.salesPkr, 230000);
      expect(sana.collectedPkr, 170000);
      expect(sana.outstandingPkr, 60000);
      expect(sana.confirmedCostPkr, 120000);
      expect(sana.confirmedProfitPkr, 30000);
      // The 80,000 sale has no confirmed cost: no profit claimed on it.
      expect(sana.uncostedSalesPkr, 80000);
      expect(sana.uncostedInvoices, 1);
      expect(sana.byService, {'Hotel': 150000, 'Air ticket': 80000});
      final omar = r.rows.last;
      expect(omar.salesPkr, 200000);
      expect(omar.confirmedProfitPkr, 0);
      expect(omar.uncostedSalesPkr, 200000);
      expect(r.salesPkr, 430000);
      expect(r.confirmedProfitPkr, 30000);
      expect(r.uncostedSalesPkr, 280000);
      expect(r.outsideLoaded, isFalse);
    });

    test('travel agents: the ones invoiced and the ones the CEO linked', () {
      InvoiceDoc b2b(String n, String agent, int unit, int paid) => InvoiceDoc(
          id: 'id-$n',
          number: n,
          customerName: 'Agency $agent',
          phone: '',
          dept: 'sales',
          partyType: 'b2b',
          agentId: agent,
          items: [InvoiceItem(title: 'Service', unitPkr: unit)],
          paidPkr: paid,
          createdBy: 'sana@example.test',
          createdAt: DateTime.utc(2026, 12, 5, 9));
      final r = salesPerformance(
          [b2b('B1', 'a1', 100000, 40000), b2b('B2', 'a1', 50000, 50000),
            _inv('R1', 'sana@example.test', 20000)],
          const [], [_sana, _omar],
          parties: const [
            Party(id: 'a1', name: 'Al Noor Travels', type: 'agent',
                salesAgent: 'sana@example.test'),
            Party(id: 'a2', name: 'Hira Tours', type: 'agent',
                salesAgent: 'omar@example.test'),
            Party(id: 'c1', name: 'A customer', salesAgent: 'omar@example.test'),
          ],
          from: DateTime.utc(2026, 12), to: DateTime.utc(2026, 12, 31));
      final sana = r.rows.firstWhere((x) => x.email == 'sana@example.test');
      expect(sana.docs.map((d) => d.number), ['B1', 'B2', 'R1']);
      final a1 = sana.agents['a1']!;
      expect([a1.name, a1.linked, a1.invoices, a1.salesPkr, a1.collectedPkr,
        a1.outstandingPkr], ['Al Noor Travels', true, 2, 150000, 90000, 60000]);
      // A linked agent with no sale still shows, on a row of zeros.
      final omar = r.rows.firstWhere((x) => x.email == 'omar@example.test');
      expect(omar.invoices, 0);
      expect(omar.agents.keys, ['a2']);
      expect(omar.agents['a2']!.linked, isTrue);
    });

    test('profit on an invoice: sale less posted vendor cost', () {
      final inv = _inv('MF-1', 'sana@example.test', 100000, tax: 5000);
      expect(invoiceProfit(inv, const {}, null), isNull);
      final p = invoiceProfit(inv, const {'MF-1': 96000}, null)!;
      expect([p.pkr, p.percent, p.partial], [4000, 4.0, true]);
      expect(invoiceProfit(inv, const {'MF-1': 120000}, null)!.pkr, -20000);
      expect(
          invoiceProfit(_inv('MF-2', 'x', 1, kind: 'receipt'),
              const {'MF-2': 1}, null),
          isNull);
    });

    test('filters, and a warning when the period is older than what is loaded',
        () {
      expect(report(dept: 'ticketing').rows.map((x) => x.name), ['Omar Farooq']);
      // The screen filters by service category, not by department.
      expect(
          salesPerformance(invoices, bookings, staff,
                  from: DateTime.utc(2026, 12, 1),
                  to: DateTime.utc(2026, 12, 9),
                  category: 'ticketing',
                  windowFull: true)
              .rows
              .map((x) => x.name),
          ['Omar Farooq']);
      expect(report(employee: 'SANA@example.test').rows.single.invoices, 2);
      final wide = report(from: DateTime.utc(2026, 1, 1));
      expect(wide.rows.first.name, 'Omar Farooq');
      expect(wide.rows.first.salesPkr, 270000);
      expect(wide.outsideLoaded, isTrue);
    });

    test('a login without cost access gets sales only, no profit', () {
      final r = salesPerformance(invoices, const [], staff,
          from: DateTime.utc(2026, 12, 1), to: DateTime.utc(2026, 12, 9));
      expect(r.confirmedProfitPkr, 0);
      expect(r.uncostedSalesPkr, r.salesPkr);
    });

    test('who may open it', () {
      expect(canSeeSalesPerformance(_ceo), isTrue);
      expect(canSeeSalesPerformance(_nida), isTrue);
      expect(canSeeSalesPerformance(_sana), isFalse);
      expect(canSeeSalesPerformance(null), isFalse);
    });

    for (final dark in [false, true]) {
      for (final w in [390.0, 820.0, 1280.0]) {
        testWidgets(
            'the report at W ${w.toInt()}${dark ? ' at night' : ''}: '
            '${'totals, ranking and the profit columns'}', (t) async {
          t.view.physicalSize = Size(w, 1200);
          t.view.devicePixelRatio = 1.0;
          addTearDown(t.view.reset);
          if (dark) {
            setConsoleBrightness(true);
            addTearDown(() => setConsoleBrightness(false));
          }
          await t.pumpWidget(ProviderScope(
            overrides: [
              staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
              invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
              confirmedBookingsProvider
                  .overrideWith((ref) => Stream.value(bookings)),
              staffListProvider.overrideWith((ref) => Stream.value(staff)),
            ],
            child: MaterialApp(
              theme: consoleTheme(cc, AppTheme.console),
              home: Scaffold(
                  body: Padding(
                      padding: const EdgeInsets.all(12),
                      child: SalesPerformanceView(now: _now))),
            ),
          ));
          await _settle(t);
          expect(t.takeException(), isNull);
          expect(find.textContaining('2026-12-01 to 2026-12-09'), findsOneWidget);
          expect(find.text('PKR 430,000'), findsOneWidget);
          expect(find.text('Sana Khalid'), findsOneWidget);
          expect(find.text('Hotel PKR 150,000 · Air ticket PKR 80,000'),
              findsOneWidget);
          expect(find.text('Confirmed profit'), findsNWidgets(2));
          expect(find.text('PKR 80,000 (1)'), findsOneWidget);
        });
      }
    }

    testWidgets('Accounts without booking access sees no cost columns',
        (t) async {
      t.view.physicalSize = const Size(1280, 1200);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final reports = _staff('r@example.test', 'Reports', Department.hr,
          perms: {'accounts.view': true, 'accounts.reports': true});
      await t.pumpWidget(ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(reports)),
          invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
          staffListProvider.overrideWith((ref) => Stream.value(staff)),
        ],
        child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: Scaffold(body: SalesPerformanceView(now: _now)),
        ),
      ));
      await _settle(t);
      expect(find.text('PKR 430,000'), findsOneWidget);
      expect(find.text('Confirmed profit'), findsNothing);
      expect(find.text('Confirmed cost'), findsNothing);
    });
  });
}
