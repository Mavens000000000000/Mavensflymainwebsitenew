// The costing fixes after their independent review (calculation audit,
// costing stream). A cost bill is posted on the line of the service it
// paid for, or says it is no service's; the form filled from a booking
// offers the service that has no bill yet; the booking's costing names
// its figure apart from the Money section's "Selling". Made-up
// customers, vendors and amounts.
//
// The bills these tests pin are the ones tool/rules/costingcalc.test.mjs
// serves through functions/booking-costs.js.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_costing.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart' show rs;
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

class _Writer implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
}

class _Fx extends FxApi {
  const _Fx();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, rate: '77', source: 'daily');
}

const _ceo = StaffMember(
    email: 'ceo.desk@example.test',
    name: 'Made-up CEO',
    department: Department.superAdmin,
    enabled: true,
    permsConfigured: true);

const _safwa =
    Party(id: 'V-SAF', name: 'Al Safwa Hotels (test)', type: 'vendor');
const _rahat =
    Party(id: 'V-RID', name: 'Rahat Transport (test)', type: 'vendor');
const _noor =
    Party(id: 'V-NOO', name: 'Noor Madinah Hotels (test)', type: 'vendor');

/// A Makkah hotel and a transport whose route names the hotel.
final _bk60 = ConfirmedBooking(
    number: 'BK-60',
    invoiceNumber: 'MF-INV-0060',
    customerName: 'Bilal Ahmed (test)',
    components: [
      BookingComponent(
          id: 'c1',
          kind: 'hotel',
          status: ComponentStatus.confirmed,
          supplierId: 'V-SAF',
          supplierName: 'Al Safwa Hotels (test)',
          startAt: DateTime.utc(2027, 2, 1, 12),
          endAt: DateTime.utc(2027, 2, 6, 12),
          costPkr: 100000,
          sellPkr: 120000,
          fields: const {'hotelName': 'Zamzam Tower (test)', 'city': 'Makkah'}),
      BookingComponent(
          id: 'c2',
          kind: 'transport',
          status: ComponentStatus.confirmed,
          supplierId: 'V-RID',
          supplierName: 'Rahat Transport (test)',
          startAt: DateTime.utc(2027, 2, 1, 8),
          costPkr: 20000,
          sellPkr: 25000,
          fields: const {
            'vehicle': 'GMC',
            'route': 'Jeddah Airport to Makkah Hotel'
          }),
    ]);

/// Two hotels from one vendor, on an invoice whose lines were typed by
/// hand: neither line reads as the booking's own wording.
const _bk7 = ConfirmedBooking(
  number: 'BK-7',
  invoiceNumber: 'MF-INV-0007',
  customerName: 'Bilal Ahmed (test)',
  components: [
    BookingComponent(
        id: 'c1',
        kind: 'hotel',
        supplierId: 'V-SAF',
        supplierName: 'Al Safwa Hotels (test)',
        costPkr: 100000),
    BookingComponent(
        id: 'c2',
        kind: 'hotel',
        supplierId: 'V-SAF',
        supplierName: 'Al Safwa Hotels (test)',
        costPkr: 80000),
  ],
);
const _inv7 = InvoiceDoc(
  id: 'i7',
  number: 'MF-INV-0007',
  customerName: 'Bilal Ahmed (test)',
  phone: '',
  dept: 'umrah',
  bookingNumber: 'BK-7',
  items: [
    InvoiceItem(title: 'Makkah hotel', unitPkr: 120000),
    InvoiceItem(title: 'Madinah hotel', unitPkr: 95000),
  ],
);

Future<_Writer> _dialog(
  WidgetTester t,
  InvoiceDoc inv, {
  CostPrefill? prefill,
  int? line,
  List<FinTxn> ledger = const [],
  List<Party> parties = const [_safwa, _rahat, _noor],
  Map<String, BookingCosts>? served,
  List<ConfirmedBooking> bookings = const [],
}) async {
  t.view.physicalSize = const Size(1280, 1800);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final w = _Writer();
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finTxnsProvider.overrideWith((ref) => Stream.value(ledger)),
      partiesProvider.overrideWith((ref) => Stream.value(parties)),
      rateTableProvider
          .overrideWith((ref) => Stream.value(RateTable.fromMap(null))),
      invoiceCostWriterProvider.overrideWithValue(w),
      fxApiProvider.overrideWithValue(const _Fx()),
      bookingCostsProvider.overrideWith((ref) async => served ?? const {}),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value(bookings)),
    ],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      // The console watches these lists elsewhere, as it does here.
      home: Scaffold(
          body: Consumer(builder: (context, ref, _) {
        ref.watch(confirmedBookingsProvider);
        ref.watch(bookingCostsProvider);
        ref.watch(finTxnsProvider);
        return InvoiceCostsDialog(invoice: inv, prefill: prefill, line: line);
      })),
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 200));
  }
  await t.pumpAndSettle();
  return w;
}

String _for(WidgetTester t) =>
    (t.widget(find.byKey(const ValueKey('cost-for'))) as Text).data!;

Future<void> _post(WidgetTester t) async {
  await t.ensureVisible(find.byKey(const ValueKey('cost-post')));
  await t.tap(find.byKey(const ValueKey('cost-post')));
  await t.pumpAndSettle();
  await t.tap(find.text('Post cost').last);
  await t.pumpAndSettle();
}

Future<void> _panel(WidgetTester t, ConfirmedBooking b, InvoiceDoc inv,
    BookingCosts served) async {
  t.view.physicalSize = const Size(1000, 1400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      invoicesProvider.overrideWith((ref) => Stream.value([inv])),
      finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
      partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
      bookingCostsProvider.overrideWith((ref) async => {b.number: served}),
    ],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: SingleChildScrollView(
          child: BookingCostingPanel(
              booking: withBookingCosts(b, served), canManage: true),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  await t.pump();
}

Finder _figure(String key, num pkr) => find.descendant(
    of: find.byKey(ValueKey(key)), matching: find.text(rs(pkr)));

void main() {
  group('REV-COST-1: a transport whose route names a hotel', () {
    testWidgets('its cost, entered on its line, is the bill the server lays '
        'on the transport', (t) async {
      final inv = InvoiceDoc(
          id: 'i60',
          number: 'MF-INV-0060',
          customerName: 'Bilal Ahmed (test)',
          phone: '',
          dept: 'umrah',
          items: bookingInvoiceLines(_bk60));
      expect(inv.items[1].title,
          'Transport · GMC, Jeddah Airport to Makkah Hotel · 1 Feb 2027');
      // The line's wording names a hotel, so the form offers it as a
      // hotel cost: the bill's account cannot tell the server whose it is.
      expect(costChoicesForLine(inv.items[1].title, fallback: 'umrah').services,
          ['hotels']);
      final w = await _dialog(t, inv, parties: const [_rahat]);
      await t.tap(find.byKey(const ValueKey('cost-line-1')));
      await t.pumpAndSettle();
      await t.tap(find.byWidgetPredicate(
          (x) => x is SearchPickerField && '${x.key}'.contains('cost-vendor')));
      await t.pumpAndSettle();
      await t.tap(find.text('Rahat Transport (test)').last);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('cost-amount')), '22,000');
      await t.pumpAndSettle();
      await _post(t);
      final bill = w.posted.single;
      // Exactly the bill the node rig serves (section 5b): 122,000.
      expect(bill.debitAccountId, 'cos_hotels');
      expect(bill.partyId, 'V-RID');
      expect(bill.amountPkr, 22000);
      expect(
          bill.description,
          'Cost of invoice MF-INV-0060 — Hotel — Rahat Transport (test) — '
          'Line 2: Transport · GMC, Jeddah Airport to Makkah Hotel · '
          '1 Feb 2027');
    });

    testWidgets('as served, the transport has its bill: 122,000 in all and '
        'no second "Post to Rahat Transport"', (t) async {
      final inv = InvoiceDoc(
          id: 'i60',
          number: 'MF-INV-0060',
          customerName: 'Bilal Ahmed (test)',
          phone: '',
          dept: 'umrah',
          items: bookingInvoiceLines(_bk60));
      // What functions/booking-costs.js serves for that bill.
      const served = BookingCosts(
        components: {'c1': 100000, 'c2': 22000},
        links: {
          'c2': (
            txnId: 'MF-INV-0060-COST-1',
            refNo: 'MF-INV-0060-COST-1',
            vendorId: 'V-RID',
            vendorName: 'Rahat Transport (test)',
            posted: true,
          ),
        },
      );
      await _panel(t, _bk60, inv, served);
      expect(_figure('booking-costing-cost', 122000), findsOneWidget);
      expect(find.byKey(const ValueKey('booking-cost-to-vendor-c2')),
          findsNothing);
      expect(find.byKey(const ValueKey('booking-cost-to-vendor-c1')),
          findsOneWidget);
    });
  });

  group('REV-COST-2: the form filled from the booking offers the service '
      'with no bill yet', () {
    final b = ConfirmedBooking(
        number: 'BK-70',
        invoiceNumber: 'MF-INV-0070',
        components: [
          BookingComponent(
              id: 'c1',
              kind: 'hotel',
              status: ComponentStatus.confirmed,
              supplierId: 'V-SAF',
              supplierName: 'Al Safwa Hotels (test)',
              startAt: DateTime.utc(2027, 2, 1, 12),
              endAt: DateTime.utc(2027, 2, 6, 12),
              costPkr: 100000,
              fields: const {
                'hotelName': 'Zamzam Tower (test)',
                'city': 'Makkah'
              }),
          BookingComponent(
              id: 'c2',
              kind: 'hotel',
              status: ComponentStatus.confirmed,
              supplierId: 'V-NOO',
              supplierName: 'Noor Madinah Hotels (test)',
              startAt: DateTime.utc(2027, 2, 6, 12),
              endAt: DateTime.utc(2027, 2, 10, 12),
              costPkr: 80000,
              fields: const {'hotelName': 'Anwar Inn (test)', 'city': 'Madinah'}),
        ]);
    final inv = InvoiceDoc(
        id: 'i70',
        number: 'MF-INV-0070',
        customerName: 'Bilal Ahmed (test)',
        phone: '',
        dept: 'umrah',
        bookingNumber: 'BK-70',
        items: bookingInvoiceLines(b));
    FinTxn bill(int n, num pkr, String note, {bool approved = true}) => FinTxn(
          id: 'MF-INV-0070-COST-$n',
          voucher: VoucherType.bill,
          date: DateTime.utc(2026, 12, 10),
          debitAccountId: 'cos_hotels',
          creditAccountId: kAccountsPayableId,
          amountPkr: pkr,
          partyId: 'V-NOO',
          description: 'Cost of invoice MF-INV-0070 — Hotel — Noor — $note',
          refNo: 'MF-INV-0070-COST-$n',
          approved: approved,
        );
    // The Madinah hotel's bill, on its own line, waiting for approval.
    final waiting =
        bill(1, 80000, 'Line 2: ${inv.items[1].title}', approved: false);
    // As the server serves it: a bill waiting for approval is not yet a
    // cost, so the Madinah hotel has no link.
    const served = BookingCosts(components: {'c1': 100000, 'c2': 80000});

    test('a bill waiting for approval on a line: that service is not '
        'offered again', () {
      expect(firstUnbilledService(inv, b, served, [waiting])?.id, 'c1');
      // Approved and laid over the Madinah hotel by the server: the same.
      const linked = BookingCosts(
          components: {'c1': 100000, 'c2': 80000},
          links: {
            'c2': (
              txnId: 'MF-INV-0070-COST-1',
              refNo: 'MF-INV-0070-COST-1',
              vendorId: 'V-NOO',
              vendorName: 'Noor Madinah Hotels (test)',
              posted: true,
            ),
          });
      expect(firstUnbilledService(inv, b, linked, [waiting])?.id, 'c1');
      // Nothing posted yet: the first service.
      expect(firstUnbilledService(inv, b, served, const [])?.id, 'c1');
      // Both lines have a bill: nothing is offered.
      final makkah = bill(2, 100000, 'Line 1: ${inv.items[0].title}');
      expect(firstUnbilledService(inv, b, served, [waiting, makkah]), isNull);
      // An older bill on no line that the server could not place may be
      // any service's: one service is passed over, as before.
      final loose = bill(3, 95000, 'Booking BK-70');
      expect(firstUnbilledService(inv, b, served, [loose])?.id, 'c2');
      // "A cost not listed above" is no service's: none is passed over.
      final extra = bill(4, 5000, '$kNotListedTag — Booking BK-70');
      expect(firstUnbilledService(inv, b, served, [extra])?.id, 'c1');
    });

    testWidgets('the Makkah hotel is offered, at its own estimate', (t) async {
      await _dialog(t, inv,
          ledger: [waiting], served: {'BK-70': served}, bookings: [b]);
      expect(_for(t), 'For: ${inv.items[0].title}');
      expect(
          t
              .widget<TextField>(find.byKey(const ValueKey('cost-amount')))
              .controller!
              .text,
          '100000');
    });
  });

  group('REV-COST-4: a cost filled in from the booking always says its line',
      () {
    testWidgets('"Post to" on an invoice whose lines were typed by hand: the '
        'form asks for the line, then posts on it', (t) async {
      final w = await _dialog(t, _inv7,
          prefill: vendorBillPrefill(_bk7, _bk7.components[0]),
          line: invoiceLineOfService(_inv7, _bk7, _bk7.components[0]));
      expect(invoiceLineOfService(_inv7, _bk7, _bk7.components[0]), isNull);
      // Not posted on no line: the form waits for the service.
      expect(_for(t), startsWith('Which service above is this cost for?'));
      expect(find.byKey(const ValueKey('cost-post')), findsNothing);
      await t.tap(find.byKey(const ValueKey('cost-line-0')));
      await t.pumpAndSettle();
      expect(_for(t), 'For: Makkah hotel');
      // The vendor and amount stayed filled in.
      expect(
          t
              .widget<TextField>(find.byKey(const ValueKey('cost-amount')))
              .controller!
              .text,
          '100000');
      await _post(t);
      final bill = w.posted.single;
      expect(bill.partyId, 'V-SAF');
      expect(bill.amountPkr, 100000);
      expect(costLineIndexOf(bill.description), 0);
      expect(
          bill.description,
          'Cost of invoice MF-INV-0007 — Hotel — Al Safwa Hotels (test) — '
          'Line 1: Makkah hotel — Booking BK-7');
    });

    testWidgets('opened on the invoice, filled from the booking: the same',
        (t) async {
      const served = BookingCosts(components: {'c1': 100000, 'c2': 80000});
      final w = await _dialog(t, _inv7,
          served: {'BK-7': served}, bookings: const [_bk7]);
      expect(find.byKey(const ValueKey('cost-entered-on-booking')),
          findsOneWidget);
      expect(
          (t.widget(find.byKey(const ValueKey('cost-entered-on-booking')))
                  as Text)
              .data,
          contains('Choose its service below'));
      expect(_for(t), startsWith('Which service above is this cost for?'));
      expect(find.byKey(const ValueKey('cost-post')), findsNothing);
      await t.tap(find.byKey(const ValueKey('cost-line-0')));
      await t.pumpAndSettle();
      await _post(t);
      expect(costLineIndexOf(w.posted.single.description), 0);
    });

    testWidgets('"A cost not listed above", chosen by Accounts, says so on '
        'the bill', (t) async {
      final w = await _dialog(t, _inv7,
          prefill: vendorBillPrefill(_bk7, _bk7.components[0]));
      await t.tap(find.byKey(const ValueKey('cost-other')));
      await t.pumpAndSettle();
      expect(_for(t), 'A cost that belongs to no service listed on the '
          'invoice.');
      await t.enterText(find.byKey(const ValueKey('cost-amount')), '5,000');
      await t.pumpAndSettle();
      await _post(t);
      final bill = w.posted.single;
      expect(costLineIndexOf(bill.description), isNull);
      expect(costNotListed(bill.description), isTrue);
      // The bill the node rig serves beside the estimate (section 1).
      expect(
          bill.description,
          'Cost of invoice MF-INV-0007 — Hotel — Al Safwa Hotels (test) — '
          'Not for a service on the invoice — Booking BK-7');
    });

    testWidgets('an older bill the server could not place is pointed out',
        (t) async {
      const served = BookingCosts(
        components: {'c1': 100000, 'c2': 80000},
        otherCosts: [
          CostLine(
              description:
                  'Posted to vendor · MF-INV-0007-COST-1 · not matched to a '
                  'service',
              vendor: 'Al Safwa Hotels (test)',
              amountPkr: 40000),
        ],
      );
      await _panel(t, _bk7, _inv7, served);
      expect(find.byKey(const ValueKey('booking-cost-unmatched')),
          findsOneWidget);
      expect(
          (t.widget(find.byKey(const ValueKey('booking-cost-unmatched')))
                  as Text)
              .data,
          contains('remove the bill and post it again on its service'));
      expect(isUnmatchedBillLine(served.otherCosts.single), isTrue);
      expect(
          isUnmatchedBillLine(const CostLine(
              description: 'Posted to vendor · MF-INV-0007-COST-2')),
          isFalse);
    });
  });

  testWidgets('REV-COST-5: the costing panel names the invoice less its tax '
      '"Sale without tax", not a second "Selling"', (t) async {
    const inv = InvoiceDoc(
      id: 'i3',
      number: 'MF-INV-0003',
      customerName: 'Bilal Ahmed (test)',
      phone: '',
      dept: 'umrah',
      items: [InvoiceItem(title: 'Makkah hotel', unitPkr: 200000)],
      taxPkr: 12000,
    );
    const b = ConfirmedBooking(
        number: 'BK-3',
        invoiceNumber: 'MF-INV-0003',
        components: [BookingComponent(id: 'inv1', kind: 'hotel')]);
    await _panel(t, b, inv, const BookingCosts(components: {'inv1': 150000}));
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('booking-costing-selling')),
            matching: find.text('SALE WITHOUT TAX')),
        findsOneWidget);
    expect(find.text('SELLING'), findsNothing);
    expect(_figure('booking-costing-selling', 200000), findsOneWidget);
  });
}
