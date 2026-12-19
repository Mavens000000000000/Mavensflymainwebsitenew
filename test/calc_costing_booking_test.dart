// A booking's cost and profit (calculation audit, costing stream): the
// profit is measured on the invoice less its tax (COST-02), the cost is
// the same figure for every login that may see it (COST-03), and the
// Add a cost dialog does not invite a minus cost (COST-14). Made-up
// customers, vendors and amounts.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_costing.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart' show rs;

const _invoice = InvoiceDoc(
  id: 'i3',
  number: 'MF-INV-T3',
  customerName: 'Bilal Ahmed (test)',
  phone: '',
  dept: 'umrah',
  items: [
    InvoiceItem(title: 'Makkah hotel', unitPkr: 130000),
    InvoiceItem(title: 'Madinah hotel', unitPkr: 70000),
  ],
  taxPkr: 12000,
);

const _booking = ConfirmedBooking(
  number: 'BK-T3',
  invoiceNumber: 'MF-INV-T3',
  customerName: 'Bilal Ahmed (test)',
  components: [
    BookingComponent(id: 'inv1', kind: 'hotel', supplierId: 'VE1',
        supplierName: 'Al Safwa Hotels (test)'),
    BookingComponent(id: 'inv2', kind: 'hotel', supplierId: 'VE1',
        supplierName: 'Al Safwa Hotels (test)'),
  ],
);

/// As the server serves it: the Makkah hotel's bill replaced its
/// estimate, the Madinah hotel is still an estimate, and a courier.
const _served = BookingCosts(
  components: {'inv1': 110000, 'inv2': 45000},
  otherCosts: [
    CostLine(description: 'Courier', vendor: 'Quick Courier (test)',
        amountPkr: 3000),
  ],
  links: {
    'inv1': (
      txnId: 'MF-INV-T3-COST-1',
      refNo: 'MF-INV-T3-COST-1',
      vendorId: 'VE1',
      vendorName: 'Al Safwa Hotels (test)',
      posted: true,
    ),
  },
);

final _ledger = [
  FinTxn(
    id: 'MF-INV-T3-COST-1',
    voucher: VoucherType.bill,
    date: DateTime.utc(2026, 12, 10),
    debitAccountId: 'cos_hotels',
    creditAccountId: kAccountsPayableId,
    amountPkr: 110000,
    partyId: 'VE1',
    description: 'Cost of invoice MF-INV-T3 — Hotel — Al Safwa — '
        'Line 1: Makkah hotel',
    refNo: 'MF-INV-T3-COST-1',
    approved: true,
  ),
];

const _ceo = StaffMember(
    email: 'ceo.desk@example.test',
    name: 'Made-up CEO',
    department: Department.superAdmin,
    enabled: true,
    permsConfigured: true);

/// A sales login the CEO gave View Purchase / Vendor Cost by name.
const _viewer = StaffMember(
    email: 'cost.viewer@example.test',
    name: 'Made-up Viewer',
    department: Department.sales,
    enabled: true,
    perms: {'bookings.view': true},
    costAccess: {'view': true},
    permsConfigured: true);

class _Api implements BookingCostsApi {
  final added = <CostLine>[];
  @override
  Future<void> addOther(String number, CostLine line) async => added.add(line);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<_Api> _panel(WidgetTester t, StaffMember me,
    {ConfirmedBooking booking = _booking,
    List<InvoiceDoc> invoices = const [_invoice],
    bool canManage = false}) async {
  t.view.physicalSize = const Size(1000, 1400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final api = _Api();
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
      finTxnsProvider.overrideWith((ref) => Stream.value(_ledger)),
      partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
      bookingCostsProvider
          .overrideWith((ref) async => {booking.number: _served}),
      bookingCostsApiProvider.overrideWithValue(api),
    ],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: SingleChildScrollView(
          child: BookingCostingPanel(
              booking: withBookingCosts(booking, _served),
              canManage: canManage),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  await t.pump();
  return api;
}

Finder _figure(String key, num pkr) => find.descendant(
    of: find.byKey(ValueKey(key)), matching: find.text(rs(pkr)));

void main() {
  test('COST-02: the booking margin leaves the tax out, as the margin '
      'report does', () {
    final b = withBookingCosts(_booking, _served);
    final m = bookingMoney(b, const [_invoice]);
    expect(_invoice.totalPkr, 212000);
    expect(_invoice.revenuePkr, 200000);
    expect(b.costPkr, 158000);
    expect(m.marginPkr, 42000);
    expect(m.marginPct, closeTo(0.21, 1e-9));
    // What the customer owes is still the whole invoice, tax and all.
    expect(m.outstandingPkr, 212000);
  });

  testWidgets('COST-02/COST-03: the CEO sees selling less tax, the cost of '
      'every service, and the profit on them', (t) async {
    await _panel(t, _ceo);
    expect(_figure('booking-costing-selling', 200000), findsOneWidget);
    expect(find.textContaining('less its tax of Rs 12,000'), findsOneWidget);
    // 110,000 posted for the Makkah hotel + 45,000 estimated for the
    // Madinah hotel + 3,000 courier: not the posted bill alone.
    expect(_figure('booking-costing-cost', 158000), findsOneWidget);
    expect(_figure('booking-costing-profit', 42000), findsOneWidget);
    expect(find.text('Cost part posted'), findsOneWidget);
    expect(
        find.textContaining('part posted to vendors on MF-INV-T3, the rest '
            'estimated'),
        findsOneWidget);
  });

  testWidgets('COST-03: a login that may only view costs sees the same total',
      (t) async {
    await _panel(t, _viewer);
    expect(_figure('booking-costing-cost', 158000), findsOneWidget);
    expect(find.text('Cost part posted'), findsOneWidget);
  });

  testWidgets('COST-01: once the service has its bill, "Post to" is gone; '
      'the one still estimated keeps it', (t) async {
    await _panel(t, _ceo);
    expect(find.byKey(const ValueKey('booking-cost-to-vendor-inv1')),
        findsNothing);
    expect(find.byKey(const ValueKey('booking-cost-to-vendor-inv2')),
        findsOneWidget);
  });

  testWidgets('COST-14: a minus cost is refused, and the dialog says how a '
      "vendor's refund is recorded", (t) async {
    // No invoice yet: the costing panel offers "Add an estimate".
    const open = ConfirmedBooking(number: 'BK-T14', customerName: 'Test');
    final api = await _panel(t, _ceo,
        booking: open, invoices: const [], canManage: true);
    await t.tap(find.text('Add an estimate'));
    await t.pumpAndSettle();
    expect(find.textContaining('negative records a refund'), findsNothing);
    expect(find.byKey(const ValueKey('booking-cost-refund-note')),
        findsOneWidget);
    expect(
        (t.widget(find.byKey(const ValueKey('booking-cost-refund-note')))
                as Text)
            .data,
        contains('debit note'));
    await t.enterText(
        find.widgetWithText(TextField, 'What was it for *'), 'Refund from hotel');
    await t.enterText(find.byType(TextField).last, '-15,000');
    await t.pump();
    await t.tap(find.text('Add'));
    await t.pumpAndSettle();
    expect(api.added, isEmpty);
    expect(find.textContaining('cannot be negative'), findsWidgets);
  });

  test('COST-02: booking detail measures its margin on the invoice less tax',
      () {
    final src =
        File('lib/features/admin/booking_detail.dart').readAsStringSync();
    expect(src, contains('num _sold(BookingMoney m) => m.hasInvoice ? '
        'm.revenuePkr : m.sellPkr;'));
    expect(src, contains('num _cost(BookingMoney m) => m.costPkr;'));
    expect(src, isNot(contains('ledgerCostByInvoice')));
  });
}
