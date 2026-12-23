// A hotel cost carried from the booking into "Costs and vendors" posts
// as entered (commit 46e73a4f). The hotel ways of 22 Dec left the
// window filling in the per-person share of the booking's figure and
// then working the bill out as share × persons × nights: PKR 240,000
// typed on a booking for 4 persons and 10 nights posted a vendor bill
// of PKR 2,400,000 under the words "nothing needs typing again".
//
// The REAL window and the REAL cost writer run over an in-memory
// Firestore (support/mem_firestore_costs.dart); every case reads back
// the rows written to finTxns, not only what the window says.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart'
    show buildCostBill, costLineTag;
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/cost_entry_steps.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart'
    show bookingInvoiceLines;
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

import 'support/mem_firestore_costs.dart';

const _hotelDesk = Party(
    id: 'VE-A',
    name: 'ZZ Test Hotel Desk',
    type: 'vendor',
    services: ['hotels']);
const _visaDesk = Party(
    id: 'VE-B', name: 'ZZ Test Visa Desk', type: 'vendor', services: ['visas']);
const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'CEO',
    department: Department.superAdmin,
    enabled: true,
    perms: {},
    permsConfigured: true);

String _number(int n) => 'MF-INV-261221-${'$n'.padLeft(4, '0')}';

/// A booking with one hotel service: 2 rooms, 4 persons, [nights]
/// nights from 10 January 2027, bought from the hotel desk.
ConfirmedBooking _booking(int n, {int nights = 10}) => ConfirmedBooking(
        number: 'MF-BKG-261221-${'$n'.padLeft(4, '0')}',
        customerName: 'ZZ Test Agency',
        dept: 'hotels',
        invoiceNumber: _number(n),
        components: [
          BookingComponent(
              id: 'c1',
              kind: 'hotel',
              supplierId: _hotelDesk.id,
              supplierName: _hotelDesk.name,
              supplierRef: 'HCN-1',
              startAt: DateTime.utc(2027, 1, 10),
              endAt: DateTime.utc(2027, 1, 10 + nights),
              pax: 4,
              sellPkr: 300000,
              fields: const {
                'hotelName': 'ZZ Test Makkah Hotel',
                'city': 'Makkah',
                'rooms': '2',
                'adults': '4',
              }),
        ]);

InvoiceDoc _invoice(int n, List<InvoiceItem> items,
        {String dept = 'hotels', String booking = ''}) =>
    InvoiceDoc(
        id: 'id-$n',
        number: _number(n),
        customerName: 'ZZ Test Agency',
        phone: '',
        dept: dept,
        partyType: 'b2b',
        createdBy: 'staff@example.test',
        bookingNumber: booking,
        items: items);

/// The ledger as the console keeps it alive behind a window: the
/// store's finTxns, again after every commit.
Stream<List<FinTxn>> _ledger(MemStore store) async* {
  List<FinTxn> rows() => [
        for (final e in store.col('finTxns'))
          FinTxn.fromMap(e.key.split('/').last, e.value),
      ];
  yield rows();
  await for (final _ in store.changes.stream) {
    yield rows();
  }
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

/// [child] on the console's theme, with the real writer over [store].
/// A fresh scope each time: a test that pumps twice gets a new ledger.
Future<void> _pump(WidgetTester t, MemStore store, Widget child,
    {required InvoiceDoc invoice,
    List<ConfirmedBooking> bookings = const [],
    List<Party> vendors = const [_hotelDesk],
    Map<String, BookingCosts> costs = const {}}) async {
  t.view.physicalSize = const Size(1280, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWith(
          (ref) => const FinanceUser(email: 'ceo@example.test', admin: true)),
      finTxnsProvider.overrideWith((ref) => _ledger(store)),
      invoicesProvider.overrideWith((ref) => Stream.value([invoice])),
      partiesProvider.overrideWith((ref) => Stream.value(vendors)),
      invoiceCostWriterProvider.overrideWithValue(FirestoreInvoiceCostWriter(
          FirebaseFirestore.instance, _ceo,
          ledger: () => const [])),
      bookingCostsProvider.overrideWith((ref) async => costs),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value(bookings)),
    ],
    child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        // The screens behind these windows keep the ledger, the vendors
        // and the bookings with their costs loaded, as in the console.
        home: Consumer(builder: (context, ref, child) {
          ref.watch(finTxnsProvider);
          ref.watch(partiesProvider);
          ref.watch(bookingCostsProvider);
          ref.watch(confirmedBookingsProvider);
          return child!;
        }, child: Scaffold(body: child))),
  ));
  await _settle(t);
}

Future<void> _press(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await _settle(t);
}

/// Chooses [name] in the window's vendor popup.
Future<void> _vendor(WidgetTester t, String name,
    {String at = 'cost-vendor'}) async {
  await t.tap(find.byWidgetPredicate(
      (w) => w is SearchPickerField && '${w.key}'.contains(at)));
  await _settle(t);
  await t.tap(find.text(name).last);
  await _settle(t);
}

/// Presses "Post cost" and answers yes; the real writer then runs.
Future<void> _postCost(WidgetTester t) async {
  await _press(t, 'cost-post');
  final question = find.byType(AlertDialog).last;
  await t.tap(find.descendant(of: question, matching: find.byType(FilledButton)));
  await _settle(t);
}

String _box(WidgetTester t, String key) =>
    t.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
String _label(WidgetTester t, String key) =>
    t.widget<TextField>(find.byKey(ValueKey(key))).decoration!.labelText ??
    '';
String _text(WidgetTester t, String key) =>
    t.widget<Text>(find.byKey(ValueKey(key))).data ?? '';
Set<HotelRateMode> _mode(WidgetTester t) => t
    .widget<SegmentedButton<HotelRateMode>>(
        find.byKey(const ValueKey('cost-hotel-mode')))
    .selected;

/// The way the first row of "Enter costs" is charged.
HotelRateMode? _stepsBasis(WidgetTester t) => t
    .widget<DropdownButton<HotelRateMode>>(
        find.byKey(const ValueKey('steps-hotel-mode-0')))
    .value;

/// The vendor bills written to finTxns, in reference order.
List<Map<String, dynamic>> _bills(MemStore store) => [
      for (final e in store.col('finTxns'))
        if (e.value['voucher'] == 'bill') e.value,
    ]..sort((a, b) => '${a['refNo']}'.compareTo('${b['refNo']}'));

void main() {
  late MemStore store;
  setUpAll(() async => store = await installMemFirestore());
  setUp(() => store.clear());

  testWidgets(
      'PKR 240,000 on the booking for 4 persons x 10 nights opens as '
      'Total 240,000 and posts one bill of 240,000, not 2,400,000',
      (t) async {
    final b = _booking(21);
    final d = _invoice(21, bookingInvoiceLines(b), booking: b.number);
    await _pump(t, store, InvoiceCostsDialog(invoice: d),
        invoice: d,
        bookings: [b],
        costs: {b.number: const BookingCosts(components: {'c1': 240000})});
    expect(find.byKey(const ValueKey('cost-from-booking')), findsOneWidget);
    expect(_mode(t), {HotelRateMode.total});
    expect(_box(t, 'cost-amount'), '240000');
    expect(_label(t, 'cost-amount'), 'Total for the stay (PKR) *');
    expect(_text(t, 'cost-preview'),
        contains('Total for the stay: PKR 240,000 (10 nights × 2 rooms, '
            '4 persons). Posts PKR 240,000 to the vendor.'));

    await _postCost(t);
    final rows = _bills(store);
    expect(rows, hasLength(1));
    final row = rows.single;
    expect(row['amountPkr'], 240000);
    expect(row.containsKey('amountFx'), isFalse, reason: 'a rupee bill');
    expect(row['partyId'], _hotelDesk.id);
    expect(
        row['description'],
        contains('Total for the stay: PKR 240,000 (10 nights × 2 rooms, '
            '4 persons) — Booking ${b.number} · HCN-1'));
    expect(row['description'], isNot(contains('per person')));
  });

  testWidgets(
      'SAR 3,200 on the booking at 77 posts SAR 3,200 = PKR 246,400, '
      'not SAR 32,000', (t) async {
    final b = _booking(22);
    final d = _invoice(22, bookingInvoiceLines(b), booking: b.number);
    await _pump(t, store, InvoiceCostsDialog(invoice: d),
        invoice: d,
        bookings: [b],
        costs: {
          b.number: const BookingCosts(components: {
            'c1': 246400
          }, fx: {
            'c1': (currency: 'SAR', amount: '3200', rate: '77')
          })
        });
    expect(_mode(t), {HotelRateMode.total});
    expect(_box(t, 'cost-amount'), '3200');
    expect(_label(t, 'cost-amount'), 'Total for the stay (SAR) *');
    expect(_text(t, 'cost-entered-on-booking'),
        contains('SAR 3200 at ROE 77 = PKR 246,400'));

    await _postCost(t);
    final row = _bills(store).single;
    expect(row['currency'], 'SAR');
    expect(row['amountFx'], 3200);
    expect(row['fxRate'], 77);
    expect(row['amountPkr'], 246400);
    expect(
        row['description'],
        contains('Total for the stay: SAR 3,200 at 77 = PKR 246,400 '
            '(10 nights × 2 rooms, 4 persons)'));
    expect(row['description'], isNot(contains('SAR 32,000')));
    // Edit reopens the whole riyal sum whole: '3200', never '3200.0'
    // (the bill stores its riyals to four decimals as a double).
    await _press(t, 'cost-line-edit-0');
    expect(_mode(t), {HotelRateMode.total});
    expect(_box(t, 'cost-amount'), '3200');
    expect(_label(t, 'cost-amount'), 'Total for the stay (SAR) *');
  });

  // The line quotation_to_invoice.dart writes for an airport transfer.
  // Its words name a hotel, so it is costed as a hotel service; before
  // the repair that alone gave it the hotel ways (per person per night).
  testWidgets('a transfer whose words name a hotel stays per vehicle',
      (t) async {
    const transfer = InvoiceItem(
        title: 'Transport: Airport to hotel - Jeddah - Makkah Hotel - '
            'HiAce x 2 @ SAR 300',
        unitPkr: 46200,
        details: [
          ItemDetail('Service', 'Airport to hotel'),
          ItemDetail('Route', 'Jeddah - Makkah Hotel'),
          ItemDetail('Vehicle', 'HiAce'),
          ItemDetail('Quantity', '2'),
          ItemDetail('Priced in SAR', 'SAR 600 at ROE 77'),
        ]);
    final d = _invoice(31, [transfer], dept: 'umrah');
    await _pump(t, store, InvoiceCostsDialog(invoice: d), invoice: d);
    await _press(t, 'cost-line-0');
    await _vendor(t, _hotelDesk.name);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '10000');
    await _settle(t);
    expect(find.byKey(const ValueKey('cost-hotel-mode')), findsNothing,
        reason: 'no hotel ways on a transfer');
    expect(_label(t, 'cost-amount'), 'Actual cost per vehicle (PKR) *');
    expect(_text(t, 'cost-preview'),
        contains('PKR 10,000 per vehicle × 1 vehicle = PKR 10,000'));

    await _postCost(t);
    final row = _bills(store).single;
    expect(row['amountPkr'], 10000);
    expect(row['description'],
        contains('PKR 10,000 per vehicle × 1 vehicle = PKR 10,000'));
    expect(row['description'], isNot(contains('per person')));
    expect(row['description'], isNot(contains('night')));
  });

  // A quotation's hotel line on an Umrah invoice can carry the dates of
  // the stay and no word "hotel": the window then offers every part of a
  // package on it. Only the hotel part is worked out by the night; the
  // live console says so (c2f1a484) and 1df39cb5 had dropped it, so a
  // visa of PKR 25,000 for 4 persons would have posted times the nights.
  testWidgets('a visa costed on a line with hotel dates is never per night',
      (t) async {
    const stay = InvoiceItem(
        title: 'Makkah: ZZ Test Residence - Quad - 10 nights',
        unitPkr: 300000,
        details: [
          ItemDetail('Check-in', '10 Jan 2027'),
          ItemDetail('Check-out', '20 Jan 2027'),
          ItemDetail('Nights', '10'),
          ItemDetail('Rooms', '1'),
          ItemDetail('Guests', '4'),
        ]);
    final d = _invoice(61, [stay], dept: 'umrah');
    await _pump(t, store, InvoiceCostsDialog(invoice: d),
        invoice: d, vendors: const [_hotelDesk, _visaDesk]);

    await _press(t, 'cost-line-0-visas');
    await _vendor(t, _visaDesk.name);
    await t.enterText(find.byKey(const ValueKey('cost-amount')), '25000');
    await _settle(t);
    expect(find.byKey(const ValueKey('cost-hotel-mode')), findsNothing,
        reason: 'no hotel ways on a visa');
    expect(_label(t, 'cost-amount'), 'Actual cost per person (PKR) *');
    await _postCost(t);
    final visa = _bills(store).single;
    expect(visa['amountPkr'], 100000);
    expect(visa['description'], isNot(contains('night =')));
    expect(visa['description'],
        contains('PKR 25,000 per person × 4 persons = PKR 100,000'));

    // The hotel part of the same line keeps the hotel ways, in the words
    // the live console uses.
    store.clear();
    await _pump(t, store, InvoiceCostsDialog(invoice: d), invoice: d);
    await _press(t, 'cost-line-0-hotels');
    expect(find.byKey(const ValueKey('cost-hotel-mode')), findsOneWidget);
    expect(find.text('Per person / night'), findsOneWidget);
  });

  // The booking's figure is its service's total, and since the rooms build
  // of 22 Dec both windows open it as that Total: "Enter costs" no longer
  // shares it over the persons first (60,000 each for 4). Both post the sum
  // that was typed; before the repair the window posted 60,000 × 4 persons
  // × 4 nights = 960,000.
  testWidgets(
      'the same booking figure posts the same bill from Costs and vendors '
      'and from Enter costs', (t) async {
    final b = _booking(41, nights: 4);
    final d = _invoice(41, bookingInvoiceLines(b), booking: b.number);
    final costs = {
      b.number: const BookingCosts(components: {'c1': 240000})
    };
    await _pump(t, store, InvoiceCostsDialog(invoice: d),
        invoice: d, bookings: [b], costs: costs);
    expect(_box(t, 'cost-amount'), '240000');
    await _postCost(t);
    final window = _bills(store).single;

    store.clear();
    await _pump(t, store, CostEntrySteps(invoice: d),
        invoice: d, bookings: [b], costs: costs);
    expect(find.byKey(const ValueKey('steps-from-booking')), findsOneWidget);
    expect(_stepsBasis(t), HotelRateMode.total);
    expect(_box(t, 'steps-amount-0'), '240000');
    expect(_label(t, 'steps-amount-0'), 'Total for the stay (PKR)');
    await _press(t, 'steps-next');
    expect(_text(t, 'steps-total'), 'PKR 240,000');
    await _press(t, 'steps-post');
    final steps = _bills(store).single;

    expect(window['amountPkr'], 240000);
    expect(steps['amountPkr'], 240000);
    for (final bill in [window, steps]) {
      expect(
          bill['description'],
          contains('Total for the stay: PKR 240,000 (4 nights × 2 rooms, '
              '4 persons)'));
      expect(bill['description'], isNot(contains('per person')));
    }
  });

  // A figure typed by hand. Both windows open in the way the line was sold
  // (here per room per night), both offer the same four ways, and the same
  // figure in the same way is the same bill: the split of before the rooms
  // build (60,000 per person was 960,000 in one window and 240,000 in the
  // other) is gone. PKR 60,000, 2 rooms, 4 persons, 4 nights, by hand:
  //   per room per night        60,000 × 2 × 4 = 480,000
  //   per person per night      60,000 × 4 × 4 = 960,000
  //   per person for the stay   60,000 × 4     = 240,000
  //   total                                       60,000
  for (final (basis, button, item, label, pkr, words) in const [
    (
      HotelRateMode.perRoomNight,
      'Per room / night',
      'Per room / night',
      'Per room per night (PKR) *',
      480000,
      'PKR 60,000 × 2 rooms × 4 nights = PKR 480,000'
    ),
    (
      HotelRateMode.perPerson,
      'Per person / night',
      'Per person / night',
      'Per person per night (PKR) *',
      960000,
      'PKR 60,000 per person × 4 persons × 4 nights = PKR 960,000 (2 rooms)'
    ),
    (
      HotelRateMode.perPersonStay,
      'Per person / stay',
      'Per person / stay',
      'Per person for the stay (PKR) *',
      240000,
      'PKR 60,000 per person for the stay × 4 persons = PKR 240,000 '
          '(2 rooms, 4 nights)'
    ),
    (
      HotelRateMode.total,
      'Total',
      'Total for the stay',
      'Total for the stay (PKR) *',
      60000,
      'Total for the stay: PKR 60,000 (4 nights × 2 rooms, 4 persons)'
    ),
  ]) {
    testWidgets(
        'typed by hand as $button: 60,000 for 2 rooms, 4 persons and 4 '
        'nights posts $pkr with that working, from both windows', (t) async {
      final d = _invoice(51, [
        hotelLine(
            hotel: 'ZZ Test Makkah Hotel',
            city: 'Makkah',
            roomType: 'Double',
            checkIn: DateTime(2027, 1, 10),
            checkOut: DateTime(2027, 1, 14),
            rooms: 2,
            guests: 4,
            ratePerNightPkr: 20000),
      ]);
      await _pump(t, store, InvoiceCostsDialog(invoice: d), invoice: d);
      await _press(t, 'cost-line-0');
      await _vendor(t, _hotelDesk.name);
      expect(_mode(t), {HotelRateMode.perRoomNight},
          reason: 'as the line was sold');
      expect(
          _text(t, 'cost-hotel-facts'),
          'Rooms 2 · Nights 4 · Persons 4 (from the invoice line; change '
          'them on the line, not here)');
      await t.tap(find.descendant(
          of: find.byKey(const ValueKey('cost-hotel-mode')),
          matching: find.text(button)));
      await _settle(t);
      expect(_mode(t), {basis});
      await t.enterText(find.byKey(const ValueKey('cost-amount')), '60000');
      await _settle(t);
      expect(_label(t, 'cost-amount'), label);
      await _postCost(t);
      final window = _bills(store).single;

      store.clear();
      await _pump(t, store, CostEntrySteps(invoice: d), invoice: d);
      expect(_stepsBasis(t), HotelRateMode.perRoomNight);
      if (basis != HotelRateMode.perRoomNight) {
        await _press(t, 'steps-hotel-mode-0');
        await t.tap(find.text(item).last);
        await _settle(t);
      }
      expect(_stepsBasis(t), basis);
      await _vendor(t, _hotelDesk.name, at: 'steps-vendor-0');
      await t.enterText(find.byKey(const ValueKey('steps-amount-0')), '60000');
      await _settle(t);
      await _press(t, 'steps-next');
      await _press(t, 'steps-post');
      final steps = _bills(store).single;

      for (final bill in [window, steps]) {
        expect(bill['amountPkr'], pkr);
        expect(bill['partyId'], _hotelDesk.id);
        expect(bill['description'], contains(words));
      }
    });
  }

  // Two hotels on one invoice, the ordinary Umrah booking: the window
  // cannot tell which line the booking's cost is for, so Accounts picks
  // it. Picking turned the total into a rate per person per night: PKR
  // 240,000 for 4 persons and 10 nights posted PKR 9,600,000.
  group('a carried cost and a line picked by hand', () {
    (ConfirmedBooking, InvoiceDoc) twoHotels(int n) {
      final one = _booking(n);
      final first = one.components.single;
      final b = ConfirmedBooking(
          number: one.number,
          customerName: one.customerName,
          dept: one.dept,
          invoiceNumber: one.invoiceNumber,
          components: [
            first,
            BookingComponent(
                id: 'c2',
                kind: 'hotel',
                supplierId: _hotelDesk.id,
                supplierName: _hotelDesk.name,
                startAt: DateTime.utc(2027, 1, 20),
                endAt: DateTime.utc(2027, 1, 25),
                pax: 4,
                sellPkr: 150000,
                fields: const {
                  'hotelName': 'ZZ Test Madinah Hotel',
                  'city': 'Madinah',
                  'rooms': '2',
                  'adults': '4',
                }),
          ]);
      return (b, _invoice(n, bookingInvoiceLines(b), booking: b.number));
    }

    Future<InvoiceDoc> openTwo(WidgetTester t, int n) async {
      final (b, d) = twoHotels(n);
      await _pump(t, store, InvoiceCostsDialog(invoice: d),
          invoice: d,
          bookings: [b],
          costs: {
            b.number:
                const BookingCosts(components: {'c1': 240000, 'c2': 90000})
          });
      expect(_text(t, 'cost-for'),
          'A cost that belongs to no service listed on the invoice.');
      expect(_box(t, 'cost-amount'), '240000');
      return d;
    }

    testWidgets('PKR 240,000 stays the total of the hotel that is picked',
        (t) async {
      await openTwo(t, 71);
      await _press(t, 'cost-line-0');
      expect(_mode(t), {HotelRateMode.total});
      expect(_box(t, 'cost-amount'), '240000');
      expect(_label(t, 'cost-amount'), 'Total for the stay (PKR) *');
      expect(_text(t, 'cost-preview'),
          contains('Posts PKR 240,000 to the vendor.'));

      await _postCost(t);
      final row = _bills(store).single;
      expect(row['amountPkr'], 240000);
      expect(
          row['description'],
          contains('Total for the stay: PKR 240,000 (10 nights × 2 rooms, '
              '4 persons)'));

      // It is posted: the second hotel does not open with it. A booking
      // line is priced as a total, so its empty box opens in Total.
      await _press(t, 'cost-line-1');
      expect(_box(t, 'cost-amount'), '');
      expect(_mode(t), {HotelRateMode.total});
      expect(find.byKey(const ValueKey('cost-entered-on-booking')),
          findsNothing,
          reason: 'it said the cost is not posted yet and stands below');
    });

    testWidgets('"Post to" on the booking: SAR 3,200 on the hotel of 5 nights',
        (t) async {
      final (b, d) = twoHotels(72);
      await _pump(
          t,
          store,
          InvoiceCostsDialog(invoice: d, prefill: (
            vendorId: _hotelDesk.id,
            service: 'hotels',
            currency: 'SAR',
            amount: 3200,
            rate: 77,
            note: 'Booking ${b.number}',
            lineTitle: 'Hotel',
          )),
          invoice: d);
      await _press(t, 'cost-line-1');
      await _postCost(t);
      final row = _bills(store).single;
      expect(row['amountFx'], 3200);
      expect(row['amountPkr'], 246400);
      expect(row['description'], contains(' — Line 2: '));
    });

    testWidgets('on a line of another service the box is empty; back on a '
        'hotel the cost is there again', (t) async {
      final d = _invoice(73, [
        for (final city in ['Makkah', 'Madinah'])
          hotelLine(
              hotel: 'ZZ Test $city Hotel',
              checkIn: DateTime(2027, 1, 10),
              checkOut: DateTime(2027, 1, 20),
              guests: 4,
              ratePerNightPkr: 1),
        visaLine(
            visaType: 'Umrah', country: 'Saudia', travellers: 4, feePkr: 1),
      ], dept: 'umrah');
      await _pump(
          t,
          store,
          InvoiceCostsDialog(invoice: d, prefill: (
            vendorId: _hotelDesk.id,
            service: 'hotels',
            currency: 'PKR',
            amount: 240000,
            rate: 0,
            note: '',
            lineTitle: '',
          )),
          invoice: d);
      await _press(t, 'cost-line-2');
      expect(_box(t, 'cost-amount'), '');
      await _press(t, 'cost-line-1');
      expect(_mode(t), {HotelRateMode.total});
      expect(_box(t, 'cost-amount'), '240000');

      // PKR 240,000 is not SAR 240,000.
      await _press(t, 'cost-currency');
      await t.tap(find.text('SAR').last);
      await _settle(t);
      await _press(t, 'cost-line-0');
      expect(_box(t, 'cost-amount'), '');
    });

    testWidgets('the booking note stands only over the service it is for',
        (t) async {
      final one = _booking(76);
      final d = _invoice(
          76,
          [
            ...bookingInvoiceLines(one),
            visaLine(
                visaType: 'Umrah', country: 'Saudia', travellers: 4, feePkr: 1),
          ],
          booking: one.number);
      await _pump(t, store, InvoiceCostsDialog(invoice: d),
          invoice: d,
          bookings: [one],
          costs: {one.number: const BookingCosts(components: {'c1': 240000})},
          vendors: const [_hotelDesk, _visaDesk]);
      expect(find.byKey(const ValueKey('cost-from-booking')), findsOneWidget);
      await _press(t, 'cost-line-1');
      expect(_box(t, 'cost-amount'), '');
      expect(find.byKey(const ValueKey('cost-from-booking')), findsNothing,
          reason: 'the visa has no figure from the booking');
      expect(_text(t, 'cost-entered-on-booking'),
          endsWith('PKR 240,000. Not yet posted to the vendor.'));

      // Back on the hotel its figure is in the box again.
      await _press(t, 'cost-line-0');
      expect(_box(t, 'cost-amount'), '240000');
      expect(find.byKey(const ValueKey('cost-from-booking')), findsOneWidget);
      expect(_text(t, 'cost-entered-on-booking'),
          contains('It is filled in below'));
    });

    // "It is filled in below", "as entered there", "nothing needs typing
    // again" stood over an empty box and over the clerk's own figure.
    group('the green notes speak of the figure in the box', () {
      void filledIn(WidgetTester t, bool yes) {
        expect(find.byKey(const ValueKey('cost-from-booking')),
            yes ? findsOneWidget : findsNothing);
        expect(
            _text(t, 'cost-entered-on-booking'),
            yes
                ? contains('It is filled in below: check it and post')
                : endsWith('PKR 240,000. Not yet posted to the vendor.'));
      }

      testWidgets('typed over with no line chosen, then in another currency '
          'and on a hotel', (t) async {
        await openTwo(t, 77);
        filledIn(t, true);
        await t.enterText(find.byKey(const ValueKey('cost-amount')), '3200');
        await _settle(t);
        filledIn(t, false);
        await _press(t, 'cost-currency');
        await t.tap(find.text('SAR').last);
        await _settle(t);
        filledIn(t, false);
        await _press(t, 'cost-line-0');
        expect(_box(t, 'cost-amount'), '');
        filledIn(t, false);
      });

      testWidgets('the booking\'s rupees read as riyals, and as rupees again',
          (t) async {
        await openTwo(t, 78);
        for (final (currency, yes) in [('SAR', false), ('PKR', true)]) {
          await _press(t, 'cost-currency');
          await t.tap(find.text(currency).last);
          await _settle(t);
          filledIn(t, yes);
        }
      });

      testWidgets('on the line: as it stands, read by the night, typed over',
          (t) async {
        await openTwo(t, 79);
        await _press(t, 'cost-line-0');
        filledIn(t, true);
        await t.tap(find.text('Per room / night'));
        await _settle(t);
        filledIn(t, false);

        await openTwo(t, 79);
        await _press(t, 'cost-line-0');
        await t.enterText(find.byKey(const ValueKey('cost-amount')), '250000');
        await _settle(t);
        filledIn(t, false);
      });

      testWidgets('a posted cost opened with Edit', (t) async {
        final d = await openTwo(t, 80);
        await FirestoreInvoiceCostWriter(FirebaseFirestore.instance, _ceo,
                ledger: () => const [])
            .post(
                buildCostBill(
                    invoice: d,
                    n: 1,
                    vendorId: _hotelDesk.id,
                    vendorName: _hotelDesk.name,
                    service: 'hotels',
                    amountPkr: 70000,
                    by: _ceo.email,
                    approved: true,
                    now: DateTime.now(),
                    note: costLineTag(1, d.items.last.title)),
                logAs: 'entered on another screen');
        await _settle(t);
        await _press(t, 'cost-line-edit-1');
        expect(_box(t, 'cost-amount'), '70000');
        filledIn(t, false);
      });
    });

    testWidgets('one visa cost of 90,000, a line for adults and one for a '
        'child: 90,000 on the line picked, not 180,000', (t) async {
      final d = _invoice(
          74,
          byAgeLines(
              visaLine(
                  visaType: 'Umrah',
                  country: 'Saudia',
                  travellers: 3,
                  feePkr: 1),
              adults: 2,
              children: 1,
              adultPkr: 50000,
              childPkr: 40000),
          dept: 'visas');
      await _pump(
          t,
          store,
          InvoiceCostsDialog(invoice: d, prefill: (
            vendorId: _visaDesk.id,
            service: 'visas',
            currency: 'PKR',
            amount: 90000,
            rate: 0,
            note: '',
            lineTitle: 'Visa',
          )),
          invoice: d,
          vendors: const [_visaDesk]);
      await _press(t, 'cost-line-0');
      expect(_box(t, 'cost-amount'), '45000');
      await _postCost(t);
      expect(_bills(store).single['amountPkr'], 90000);
    });

    // "Check it and post" invites a correction. The figure typed over
    // the carried one is still the whole bill.
    testWidgets('corrected to 250,000 before the hotel is picked, and the '
        'button pressed once more', (t) async {
      await openTwo(t, 75);
      await t.enterText(find.byKey(const ValueKey('cost-amount')), '250000');
      await _settle(t);
      await _press(t, 'cost-line-0');
      expect(_mode(t), {HotelRateMode.total});
      expect(_box(t, 'cost-amount'), '250000');

      // "Entering" on the same line, and "Add cost" on the other hotel,
      // keep the way the figure in the box was typed in.
      await t.enterText(find.byKey(const ValueKey('cost-amount')), '255000');
      await _settle(t);
      await _press(t, 'cost-line-0');
      expect(_mode(t), {HotelRateMode.total});
      await _press(t, 'cost-line-1');
      expect(_mode(t), {HotelRateMode.total});
      expect(_box(t, 'cost-amount'), '255000');
      await _postCost(t);
      expect(_bills(store).single['amountPkr'], 255000);
    });
  });

  // Travel insurance on the booking has no cost service of its own. The
  // window fell back on the service of the first line, so the insurance
  // was posted to the Visa line and the Visa cost account, and the visa's
  // real cost was then refused. It goes by the invoice's category, as on
  // the console staff had until 22 December.
  group('a booking cost that names no cost service (insurance)', () {
    const insurer = Party(id: 'VE-C', name: 'ZZ Second Desk', type: 'vendor');

    Future<void> open(WidgetTester t, int n, String dept) async {
      final b = ConfirmedBooking(
          number: 'MF-BKG-261221-${'$n'.padLeft(4, '0')}',
          customerName: 'ZZ Test Agency',
          dept: dept,
          invoiceNumber: _number(n),
          components: [
            BookingComponent(
                id: 'c9',
                kind: 'other',
                supplierId: insurer.id,
                supplierName: insurer.name,
                sellPkr: 9000,
                fields: const {'title': 'Travel insurance'}),
          ]);
      final d = _invoice(
          n,
          [
            visaLine(
                visaType: 'Umrah', country: 'Saudia', travellers: 3, feePkr: 1),
            const InvoiceItem(title: 'Travel insurance', unitPkr: 9000),
          ],
          dept: dept,
          booking: b.number);
      await _pump(t, store, InvoiceCostsDialog(invoice: d),
          invoice: d,
          bookings: [b],
          costs: {b.number: const BookingCosts(components: {'c9': 6000})},
          vendors: const [insurer, _visaDesk]);
      expect(find.byKey(const ValueKey('cost-from-booking')), findsOneWidget);
      expect(_box(t, 'cost-amount'), '6000');
    }

    for (final (n, dept) in [(91, 'ticketing'), (92, 'umrah')]) {
      testWidgets('$dept invoice: on the insurance line, not on the visa',
          (t) async {
        await open(t, n, dept);
        expect(_text(t, 'cost-for'), 'For: Travel insurance');
        await _postCost(t);
        final row = _bills(store).single;
        expect(row['debitAccountId'], 'cos_$dept');
        expect(row['amountPkr'], 6000);
        expect(row['description'], contains(' — Line 2: Travel insurance'));
        expect(find.byKey(const ValueKey('cost-entered-on-booking')),
            findsNothing);
      });
    }

    testWidgets('visa invoice: no line is guessed', (t) async {
      await open(t, 93, 'visas');
      expect(_text(t, 'cost-for'),
          'A cost that belongs to no service listed on the invoice.');
    });

    testWidgets('invoice of the category Other: the clerk says which service; '
        'the figure goes with it', (t) async {
      await open(t, 94, 'sales');
      expect(_text(t, 'cost-for'),
          'A cost that belongs to no service listed on the invoice.');
      await _press(t, 'cost-post');
      expect(_text(t, 'cost-error'), 'Choose the service.');
      expect(_bills(store), isEmpty);

      final tour = find.descendant(
          of: find.byKey(const ValueKey('cost-part-1-tours')),
          matching: find.byType(OutlinedButton));
      await t.ensureVisible(tour);
      await t.tap(tour);
      await _settle(t);
      expect(_box(t, 'cost-amount'), '6000');
      await _postCost(t);
      final row = _bills(store).single;
      expect(row['debitAccountId'], 'cos_tours');
      expect(row['amountPkr'], 6000);
    });
  });

  // A visa is entered per person: 100,000 for three was shared as
  // 33,333.33 and multiplied back to PKR 99,999.99. SAR 10,000 for 45
  // persons lost PKR 7.70.
  group('a carried cost that does not divide by the persons', () {
    Future<void> visa(WidgetTester t, int n, int persons, num amount,
        {String currency = 'PKR', double rate = 0}) async {
      final d = _invoice(
          n,
          [
            visaLine(
                visaType: 'Umrah',
                country: 'Saudia',
                travellers: persons,
                feePkr: 1)
          ],
          dept: 'visas');
      await _pump(
          t,
          store,
          InvoiceCostsDialog(invoice: d, prefill: (
            vendorId: _visaDesk.id,
            service: 'visas',
            currency: currency,
            amount: amount,
            rate: rate,
            note: '',
            lineTitle: '',
          )),
          invoice: d,
          vendors: const [_visaDesk]);
    }

    testWidgets('PKR 100,000 for three posts PKR 100,000; opened again and '
        'saved it is still PKR 100,000', (t) async {
      await visa(t, 81, 3, 100000);
      expect(_box(t, 'cost-amount'), '33333.33');
      expect(_text(t, 'cost-preview'),
          contains('Posts PKR 100,000 to the vendor.'));
      await _postCost(t);
      expect(_bills(store).single['amountPkr'], 100000);

      await _press(t, 'cost-line-edit-0');
      expect(_box(t, 'cost-amount'), '33333.33');
      await _postCost(t);
      expect([for (final r in _bills(store)) r['amountPkr']],
          [100000, 100000]);

      // A figure typed over it is per person again.
      await _press(t, 'cost-line-edit-0');
      await t.enterText(find.byKey(const ValueKey('cost-amount')), '30000');
      await _settle(t);
      await _postCost(t);
      expect(_bills(store).last['amountPkr'], 90000);
    });

    testWidgets('SAR 10,000 for 45 persons at 77 posts PKR 770,000',
        (t) async {
      await visa(t, 82, 45, 10000, currency: 'SAR', rate: 77);
      expect(_box(t, 'cost-amount'), '222.22');
      await _postCost(t);
      final row = _bills(store).single;
      expect(row['amountFx'], 10000);
      expect(row['amountPkr'], 770000);
    });

    testWidgets('taken off the line again it is still the whole bill',
        (t) async {
      await visa(t, 83, 3, 100000);
      await _press(t, 'cost-other');
      expect(_box(t, 'cost-amount'), '100000');
      await _postCost(t);
      expect(_bills(store).single['amountPkr'], 100000);
    });
  });
}
