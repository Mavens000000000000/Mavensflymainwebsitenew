// "Enter all costs at once" on the invoice of a booking. The cost typed
// on the booking is the total of its service. One visa service for three
// travellers, billed by name, has three lines: the total was filled in
// on every line, so 30,000 was posted three times (from 18 to 22
// December). It goes to "One bill total" now and is shared out by hand.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/format.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/cost_entry_steps.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';

const _booking = 'MF-BKG-261221-0051';

class _Writer implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
  num get total => posted.fold<num>(0, (a, t) => a + t.amountPkr);
}

class _Rate77 extends FxApi {
  const _Rate77();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, rate: '77', source: 'daily');
  @override
  Future<FxOverview> overview() async => const FxOverview();
}

const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'CEO',
    department: Department.superAdmin,
    enabled: true,
    perms: {},
    permsConfigured: true);

BookingComponent _visa(String id,
        {ComponentStatus status = ComponentStatus.confirmed}) =>
    BookingComponent(
        id: id,
        kind: 'visa',
        status: status,
        supplierId: 'VE-V',
        supplierName: 'Sample Visa Vendor',
        pax: 3,
        fields: const {'visaType': 'Umrah Visa'});

BookingComponent _hotel(String id,
        {ComponentStatus status = ComponentStatus.confirmed}) =>
    BookingComponent(
        id: id,
        kind: 'hotel',
        status: status,
        supplierId: 'VE-H',
        supplierName: 'Sample Hotel Vendor',
        pax: 3);

InvoiceItem _line(String title) =>
    InvoiceItem(title: title, qty: 1, unitPkr: 45000);

/// The three travellers of one visa service, billed by name.
final _byName = [
  _line('Visa · Passenger One'),
  _line('Visa · Passenger Two'),
  _line('Visa · Passenger Three'),
];

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<_Writer> _open(WidgetTester t,
    {required List<InvoiceItem> lines,
    required List<BookingComponent> services,
    required BookingCosts costs,
    List<FinTxn> txns = const []}) async {
  t.view.physicalSize = const Size(1280, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final writer = _Writer();
  final invoice = InvoiceDoc(
      id: 'id-51',
      number: 'MF-INV-261221-0051',
      customerName: 'Sample Agency',
      phone: '',
      dept: 'visas',
      partyType: 'b2b',
      bookingNumber: _booking,
      createdBy: 'staff',
      items: lines);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWith(
          (ref) => const FinanceUser(email: 'ceo@example.test', admin: true)),
      finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
      invoicesProvider.overrideWith((ref) => Stream.value([invoice])),
      partiesProvider.overrideWith((ref) => Stream.value(const [
            Party(
                id: 'VE-V',
                name: 'Sample Visa Vendor',
                type: 'vendor',
                services: ['visas']),
            Party(
                id: 'VE-H',
                name: 'Sample Hotel Vendor',
                type: 'vendor',
                services: ['hotels']),
          ])),
      fxApiProvider.overrideWithValue(const _Rate77()),
      invoiceCostWriterProvider.overrideWithValue(writer),
      bookingCostsProvider.overrideWith((ref) async => {_booking: costs}),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value([
            ConfirmedBooking(
                number: _booking,
                customerName: 'Sample Agency',
                dept: 'visas',
                invoiceNumber: invoice.number,
                components: services),
          ])),
    ],
    child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        // The report "Invoices with no vendor cost" stands behind these
        // windows and keeps the bookings and their costs loaded.
        home: Consumer(builder: (context, ref, child) {
          ref.watch(bookingCostsProvider);
          ref.watch(confirmedBookingsProvider);
          return child!;
        }, child: Scaffold(body: InvoiceCostsDialog(invoice: invoice)))),
  ));
  await _settle(t);
  // The door staff use: "Enter all costs at once" in Costs and vendors.
  await _press(t, 'cost-steps');
  expect(find.byType(CostEntrySteps), findsOneWidget);
  expect(t.takeException(), isNull);
  return writer;
}

String _box(WidgetTester t, String key) =>
    t.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

Future<void> _press(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await _settle(t);
}

final _note = find.byKey(const ValueKey('steps-one-cost'));

void main() {
  testWidgets('one visa cost for three names is posted once, not three times',
      (t) async {
    final w = await _open(t,
        lines: _byName,
        services: [_visa('c1')],
        costs: const BookingCosts(components: {'c1': 30000}));
    expect([for (var n = 0; n < 3; n++) _box(t, 'steps-amount-$n')],
        ['', '', '']);
    expect(_box(t, 'steps-bill-total'), '30000');
    expect(t.widget<Text>(_note).data,
        contains('one Visa cost for all these lines'));
    expect(t.widget<Text>(_note).data, contains('PKR 30,000'));

    await _press(t, 'steps-split');
    expect([for (var n = 0; n < 3; n++) _box(t, 'steps-amount-$n')],
        everyElement(startsWith('10000')));
    await _press(t, 'steps-next');
    await _press(t, 'steps-post');
    expect(w.posted, hasLength(3));
    expect(w.total, 30000);
    expect({for (final x in w.posted) x.partyId}, {'VE-V'});
  });

  testWidgets('nothing can be posted before the total is shared out',
      (t) async {
    final w = await _open(t,
        lines: _byName,
        services: [_visa('c1')],
        costs: const BookingCosts(components: {'c1': 30000}));
    await _press(t, 'steps-next');
    expect(find.byKey(const ValueKey('steps-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('steps-post')), findsNothing);
    expect(w.posted, isEmpty);
  });

  testWidgets('a cancelled service of the booking does not count', (t) async {
    await _open(t,
        lines: _byName,
        services: [
          _visa('c0', status: ComponentStatus.cancelled),
          _visa('c1'),
          _visa('c2', status: ComponentStatus.cancelled),
        ],
        costs: const BookingCosts(
            components: {'c0': 99000, 'c1': 30000, 'c2': 99000}));
    expect([for (var n = 0; n < 3; n++) _box(t, 'steps-amount-$n')],
        ['', '', '']);
    expect(_box(t, 'steps-bill-total'), '30000');
  });

  testWidgets('a cost in riyals is offered in riyals, at its own rate',
      (t) async {
    await _open(t,
        lines: _byName,
        services: [_visa('c1')],
        costs: const BookingCosts(components: {
          'c1': 77000
        }, fx: {
          'c1': (currency: 'SAR', amount: '1000', rate: '77')
        }));
    expect(_box(t, 'steps-bill-total'), '1000');
    expect(_box(t, 'steps-rate'), '77');
    expect(t.widget<Text>(_note).data, contains('SAR 1,000'));
  });

  testWidgets('already a vendor bill, or a line costed: nothing is offered',
      (t) async {
    await _open(t,
        lines: _byName,
        services: [_visa('c1')],
        costs: const BookingCosts(components: {
          'c1': 30000
        }, links: {
          'c1': (
            txnId: 't9',
            refNo: 'MF-VCH-261220-000009',
            vendorId: 'VE-V',
            vendorName: 'Sample Visa Vendor',
            posted: true
          ),
        }));
    expect(_box(t, 'steps-bill-total'), '');
    expect(_note, findsNothing);
  });

  testWidgets('two adults and an infant on one cost: the total stays right',
      (t) async {
    final w = await _open(t,
        lines: byAgeLines(
            visaLine(
                visaType: 'Umrah Visa',
                country: 'Saudi Arabia',
                duration: '15 Days',
                feePkr: 0),
            adults: 2,
            infants: 1,
            adultPkr: 52000,
            infantPkr: 45000),
        services: [_visa('c1')],
        costs: const BookingCosts(components: {'c1': 30000}));
    expect(_box(t, 'steps-bill-total'), '30000');
    await _press(t, 'steps-split');
    await _press(t, 'steps-next');
    await _press(t, 'steps-post');
    expect(w.posted, hasLength(2), reason: 'the infant is a line of its own');
    expect(w.total, closeTo(30000, 0.02));
  });

  testWidgets('two services, two lines: each its own cost, as before',
      (t) async {
    final w = await _open(t,
        lines: [_line('Visa · Umrah Visa'), _line('Visa · Dubai Visa')],
        services: [_visa('c1'), _visa('c2')],
        costs: const BookingCosts(components: {'c1': 30000, 'c2': 12000}));
    expect([_box(t, 'steps-amount-0'), _box(t, 'steps-amount-1')],
        ['30000', '12000']);
    await _press(t, 'steps-next');
    await _press(t, 'steps-post');
    expect(w.total, 42000);
  });

  // The one cost belongs to one service. The invoice can carry a line of
  // another service beside it: a hotel cancelled after the invoice was
  // raised keeps its line until a credit note, or Accounts typed a line
  // by hand. Those lines take none of the figure.
  testWidgets('a hotel cancelled after the invoice was raised keeps its '
      'line: the visa cost is not shared over it', (t) async {
    await _open(t,
        lines: [
          _line('Visa · Umrah Visa'),
          _line('Hotel · Sample Makkah Hotel'),
        ],
        services: [_visa('c1'), _hotel('c2', status: ComponentStatus.cancelled)],
        costs: const BookingCosts(components: {'c1': 30000, 'c2': 95000}));
    expect([_box(t, 'steps-amount-0'), _box(t, 'steps-amount-1')], ['', '']);
    expect(_box(t, 'steps-bill-total'), '');
    expect(_note, findsNothing);
  });

  testWidgets('a line typed by hand for another service takes none of the '
      'one cost', (t) async {
    await _open(t,
        lines: [
          _line('Visa · Umrah Visa'),
          _line('Transport · Jeddah airport to Makkah'),
        ],
        services: [_visa('c1')],
        costs: const BookingCosts(components: {'c1': 30000}));
    expect([_box(t, 'steps-amount-0'), _box(t, 'steps-amount-1')], ['', '']);
    expect(_box(t, 'steps-bill-total'), '');
    expect(_note, findsNothing);
  });

  // Two live services and two lines, by accident of the count: the lines
  // are the visa's two travellers. The hotel's cost is not the second
  // traveller's visa, and nothing says that nothing needs typing.
  testWidgets('two services, two lines billed by name for one of them: '
      'the line at the same place must be for the service', (t) async {
    await _open(t,
        lines: [_line('Visa · Passenger One'), _line('Visa · Passenger Two')],
        services: [_visa('c1'), _hotel('c2')],
        costs: const BookingCosts(components: {'c1': 20000, 'c2': 95000}));
    expect([_box(t, 'steps-amount-0'), _box(t, 'steps-amount-1')],
        ['20000', '']);
    expect(find.byKey(const ValueKey('steps-vendor-1-')), findsOneWidget,
        reason: 'no vendor on the line the hotel does not belong to');
    expect(find.byKey(const ValueKey('steps-from-booking')), findsNothing,
        reason: 'the second line still needs typing');
  });

  testWidgets('the figure leaves "One bill total" with its note when the '
      'currency box is changed', (t) async {
    await _open(t,
        lines: _byName,
        services: [_visa('c1')],
        costs: const BookingCosts(components: {
          'c1': 77000
        }, fx: {
          'c1': (currency: 'SAR', amount: '1000', rate: '77')
        }));
    expect(_box(t, 'steps-bill-total'), '1000');
    await t.tap(find.byKey(const ValueKey('steps-currency')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('PKR').last);
    await _settle(t);
    expect(find.byKey(const ValueKey('steps-rate')), findsNothing);
    expect(_box(t, 'steps-bill-total'), '',
        reason: 'SAR 1,000 is not PKR 1,000');
    expect(_note, findsNothing);
  });

  // The box is per person, so a share over two adults is rounded to the
  // paisa; the line for one person takes the difference, and what was
  // typed as the bill total is what is posted.
  testWidgets('a total that does not divide evenly: the one-person line '
      'takes the paisa', (t) async {
    final w = await _open(t,
        lines: byAgeLines(
            visaLine(
                visaType: 'Umrah Visa',
                country: 'Saudi Arabia',
                duration: '15 Days',
                feePkr: 0),
            adults: 2,
            infants: 1,
            adultPkr: 52000,
            infantPkr: 45000),
        services: [_visa('c1')],
        costs: const BookingCosts(components: {'c1': 30004}));
    await _press(t, 'steps-split');
    expect([_box(t, 'steps-amount-0'), _box(t, 'steps-amount-1')],
        ['10471.2', '9061.6']);
    await _press(t, 'steps-next');
    expect(t.widget<Text>(find.byKey(const ValueKey('steps-total'))).data,
        'PKR 30,004');
    await _press(t, 'steps-post');
    expect(money2(w.total), 30004);
  });

  testWidgets('a line already costed: nothing is offered for the others',
      (t) async {
    final standing = FinTxn(
        id: 'c-1',
        voucher: VoucherType.bill,
        date: DateTime(2026, 12, 21),
        debitAccountId: 'cos_visas',
        creditAccountId: kAccountsPayableId,
        amountPkr: 10000,
        partyId: 'VE-V',
        dept: 'visas',
        invoiceId: 'id-51',
        refNo: 'MF-INV-261221-0051-COST-1',
        description: 'Cost of invoice MF-INV-261221-0051 — Visa — Sample '
            'Visa Vendor — Line 1: Visa · Passenger One — PKR 10,000 per '
            'person × 1 person = PKR 10,000');
    await _open(t,
        lines: _byName,
        services: [_visa('c1')],
        costs: const BookingCosts(components: {'c1': 30000}),
        txns: [standing]);
    expect(find.byKey(const ValueKey('steps-row-2')), findsNothing,
        reason: 'the costed line has no row');
    expect([_box(t, 'steps-amount-0'), _box(t, 'steps-amount-1')], ['', '']);
    expect(_box(t, 'steps-bill-total'), '');
    expect(_note, findsNothing);
  });
}
