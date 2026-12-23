// Owner, 22 Dec: in "Costs and vendors" there was no way to add rooms.
// The window now opens in the basis the invoice line was sold in, says
// the line's rooms, nights and persons as the line's own (they are
// changed on the line, never here, so the bill always mirrors it) and
// offers the fourth basis, per person for the stay. The two carry
// rules of c2f1a484 stand: a cost carried from the booking opens as a
// Total with the very sum, and a posted cost re-opens as entered.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart'
    show QuotationDraft;
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart'
    show bookingInvoiceLines;
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

const _desk = Party(
    id: 'VE-ZZ',
    name: 'ZZ Test Hotel Desk',
    type: 'vendor',
    services: ['hotels']);
const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'CEO',
    department: Department.superAdmin,
    enabled: true,
    perms: {},
    permsConfigured: true);
const _fin = FinanceUser(email: 'ceo@example.test', admin: true);
const _number = 'MF-INV-261222-0001';
const _bookingNumber = 'MF-BKG-261222-0001';

final _in = DateTime(2027, 1, 10), _out = DateTime(2027, 1, 20);

/// The ZZ example: 15 quad rooms, 60 guests, 10 nights.
InvoiceItem _formLine(HotelRateMode mode, num rate) => hotelLine(
    hotel: 'ZZ Test Hotel',
    city: 'Makkah',
    roomType: 'Quad',
    checkIn: _in,
    checkOut: _out,
    rooms: 15,
    guests: 60,
    ratePerNightPkr: rate,
    mode: mode);

InvoiceDoc _invoice(List<InvoiceItem> items, {String booking = ''}) =>
    InvoiceDoc(
        id: 'id-1',
        number: _number,
        customerName: 'ZZ Test Agency',
        phone: '',
        dept: 'hotels',
        partyType: 'b2b',
        createdBy: 'staff@example.test',
        bookingNumber: booking,
        items: items);

/// A Booking CRM hotel: 2 rooms, 4 adults, 10 nights, PKR 300,000.
ConfirmedBooking _booking({Map<String, String> extra = const {}}) =>
    ConfirmedBooking(
        number: _bookingNumber,
        customerName: 'ZZ Test Agency',
        dept: 'hotels',
        invoiceNumber: _number,
        components: [
          BookingComponent(
              id: 'c1',
              kind: 'hotel',
              supplierId: _desk.id,
              supplierName: _desk.name,
              supplierRef: 'HCN-1',
              startAt: DateTime.utc(2027, 1, 10),
              endAt: DateTime.utc(2027, 1, 20),
              pax: 4,
              sellPkr: 300000,
              fields: {
                'hotelName': 'ZZ Test Makkah Hotel',
                'city': 'Makkah',
                'rooms': '2',
                'adults': '4',
                ...extra,
              }),
        ]);

class _Writer implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<_Writer> _pump(WidgetTester t, InvoiceDoc d,
    {Size size = const Size(1280, 1600),
    List<ConfirmedBooking> bookings = const [],
    Map<String, BookingCosts> costs = const {}}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final writer = _Writer();
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      finPermsProvider.overrideWithValue(_fin),
      finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
      partiesProvider.overrideWith((ref) => Stream.value(const [_desk])),
      invoicesProvider.overrideWith((ref) => Stream.value([d])),
      finAccountsProvider
          .overrideWith((ref) => Stream.value(const <FinAccount>[])),
      invoiceCostWriterProvider.overrideWithValue(writer),
      bookingCostsProvider.overrideWith((ref) async => costs),
      confirmedBookingsProvider.overrideWith((ref) => Stream.value(bookings)),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      // The screens behind the window keep the ledger, the vendors and
      // the bookings with their costs loaded, as in the console.
      home: Consumer(builder: (context, ref, child) {
        ref.watch(finTxnsProvider);
        ref.watch(partiesProvider);
        ref.watch(bookingCostsProvider);
        ref.watch(confirmedBookingsProvider);
        return child!;
      }, child: Scaffold(body: InvoiceCostsDialog(invoice: d))),
    ),
  ));
  await _settle(t);
  return writer;
}

Future<void> _press(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await _settle(t);
}

Future<void> _basis(WidgetTester t, String label) async {
  final f = find.descendant(
      of: find.byKey(const ValueKey('cost-hotel-mode')),
      matching: find.text(label));
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _amount(WidgetTester t, String v) async {
  await t.enterText(find.byKey(const ValueKey('cost-amount')), v);
  await t.pumpAndSettle();
}

/// Chooses the hotel desk in the window's vendor popup.
Future<void> _vendor(WidgetTester t) async {
  await t.tap(find.byWidgetPredicate(
      (w) => w is SearchPickerField && '${w.key}'.contains('cost-vendor')));
  await _settle(t);
  await t.tap(find.text(_desk.name).last);
  await _settle(t);
}

/// Presses "Post cost" and answers yes.
Future<void> _postCost(WidgetTester t) async {
  await _press(t, 'cost-post');
  final question = find.byType(AlertDialog).last;
  await t.tap(
      find.descendant(of: question, matching: find.byType(FilledButton)));
  await _settle(t);
}

String _box(WidgetTester t, String key) =>
    t.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;
String _label(WidgetTester t, String key) =>
    t.widget<TextField>(find.byKey(ValueKey(key))).decoration!.labelText ??
    '';
String _text(WidgetTester t, String key) =>
    t.widget<Text>(find.byKey(ValueKey(key))).data ?? '';
/// The chosen basis: a segmented control where the four fit, chips that
/// wrap on a phone.
Set<HotelRateMode> _mode(WidgetTester t) {
  final control = find.byKey(const ValueKey('cost-hotel-mode'));
  final w = t.widget(control);
  if (w is SegmentedButton<HotelRateMode>) return w.selected;
  return {
    for (final chip in t.widgetList<ChoiceChip>(
        find.descendant(of: control, matching: find.byType(ChoiceChip))))
      if (chip.selected) hotelModeOfLabel((chip.label as Text).data!)!,
  };
}

const _fromLine = ' (from the invoice line; change them on the line, not here)';

void main() {
  testWidgets(
      'a form line sold per person per night: opens in it, says the stay, '
      'works every basis and posts the stay basis as entered', (t) async {
    final d = _invoice([_formLine(HotelRateMode.perPerson, 2500)]);
    final w = await _pump(t, d);
    // The row itself says the rooms, nights and persons.
    expect(_text(t, 'cost-line-stay-0'), 'Rooms 15 · Nights 10 · Persons 60');
    await _press(t, 'cost-line-0');
    expect(_mode(t), {HotelRateMode.perPerson});
    expect(_text(t, 'cost-hotel-facts'),
        'Rooms 15 · Nights 10 · Persons 60$_fromLine');
    expect(
        t
            .widget<SegmentedButton<HotelRateMode>>(
                find.byKey(const ValueKey('cost-hotel-mode')))
            .segments
            .length,
        4);
    await _amount(t, '2500');
    expect(
        _text(t, 'cost-preview'),
        contains('PKR 2,500 per person × 60 persons × 10 nights = '
            'PKR 1,500,000 (15 rooms)'));
    await _basis(t, 'Per room / night');
    expect(_label(t, 'cost-amount'), 'Per room per night (PKR) *');
    await _amount(t, '9000');
    expect(_text(t, 'cost-preview'),
        contains('PKR 9,000 × 15 rooms × 10 nights = PKR 1,350,000'));
    await _basis(t, 'Per person / stay');
    expect(_label(t, 'cost-amount'), 'Per person for the stay (PKR) *');
    await _amount(t, '60000');
    const stay = 'PKR 60,000 per person for the stay × 60 persons = '
        'PKR 3,600,000 (15 rooms, 10 nights)';
    expect(_text(t, 'cost-preview'),
        contains('$stay. Posts PKR 3,600,000 to the vendor.'));
    await _vendor(t);
    await _postCost(t);
    expect(find.byKey(const ValueKey('cost-error')), findsNothing);
    expect(w.posted, hasLength(1));
    expect(w.posted.single.amountPkr, 3600000);
    expect(w.posted.single.partyId, _desk.id);
    expect(w.posted.single.description, contains(stay));
    expect(t.takeException(), isNull);
  });

  testWidgets('a form line sold per room per night opens per room per night',
      (t) async {
    await _pump(t, _invoice([_formLine(HotelRateMode.perRoomNight, 12000)]));
    await _press(t, 'cost-line-0');
    expect(_mode(t), {HotelRateMode.perRoomNight});
    expect(_label(t, 'cost-amount'), 'Per room per night (PKR) *');
  });

  testWidgets('a form line sold per person for the stay opens in it',
      (t) async {
    await _pump(t, _invoice([_formLine(HotelRateMode.perPersonStay, 60000)]));
    await _press(t, 'cost-line-0');
    expect(_mode(t), {HotelRateMode.perPersonStay});
    expect(_text(t, 'cost-hotel-facts'),
        'Rooms 15 · Nights 10 · Persons 60$_fromLine');
  });

  testWidgets('a booking line priced per room per night opens per room '
      'per night', (t) async {
    final b = _booking(extra: const {
      'sellBasis_basis': 'roomNight',
      'sellBasis_rate': '15000',
      'sellBasis_rooms': '2',
      'sellBasis_nights': '10',
      'sellBasis_qty': '20',
    });
    final lines = bookingInvoiceLines(b);
    expect(lines.single.title, contains('2 rooms × 10 nights (per room per night)'));
    await _pump(t, _invoice(lines));
    await _press(t, 'cost-line-0');
    expect(_mode(t), {HotelRateMode.perRoomNight});
    expect(_text(t, 'cost-hotel-facts'),
        'Rooms 2 · Nights 10 · Persons 4$_fromLine');
  });

  testWidgets('a booking line priced as a total says its rooms and opens '
      'as a Total', (t) async {
    final lines = bookingInvoiceLines(_booking());
    expect(lines.single.title, contains('2 rooms × 10 nights · 4 guests'));
    expect(lines.single.title, isNot(contains('travellers')));
    await _pump(t, _invoice(lines));
    expect(_text(t, 'cost-line-stay-0'), 'Rooms 2 · Nights 10 · Persons 4');
    await _press(t, 'cost-line-0');
    expect(_mode(t), {HotelRateMode.total});
    expect(_text(t, 'cost-hotel-facts'),
        'Rooms 2 · Nights 10 · Persons 4$_fromLine');
    await _amount(t, '240000');
    expect(
        _text(t, 'cost-preview'),
        contains('Total for the stay: PKR 240,000 (10 nights × 2 rooms, '
            '4 persons)'));
  });

  testWidgets('a quotation line says rooms and pax and opens as a Total',
      (t) async {
    final p = quotationToInvoicePrefill(
      QuotationDraft(
        type: QuotationType.hotel,
        clientType: QuotationClientType.b2b,
        header: const QuotationHeader(
            customer: 'ZZ Test Agency',
            agentOrAgency: 'ZZ Test Agency',
            preparedBy: 'Test'),
        hotels: [
          HotelLine(
            city: 'Makkah',
            hotel: 'ZZ Test Hotel',
            roomType: 'Quad',
            rooms: 15,
            pax: 60,
            checkIn: _in,
            checkOut: _out,
            rateSar: 100,
            basis: RateBasis.perPerson,
          ),
        ],
        visas: const [],
        transport: const [],
        services: const [],
        payments: const [],
        roe: 75,
        discountType: DiscountType.none,
        discountValue: null,
        theme: DocumentTheme.premium,
        language: DocumentLanguage.english,
        preparedBy: 'Test',
      ),
      quotationNo: 'MFLY-HTL-2027-0001',
    );
    expect(p.items.single.title,
        'Hotel: ZZ Test Hotel (Makkah, Quad) - 10 nights x 60 pax (15 rooms) @ SAR 100');
    await _pump(t, _invoice(p.items));
    await _press(t, 'cost-line-0');
    expect(_mode(t), {HotelRateMode.total});
    expect(_text(t, 'cost-hotel-facts'),
        'Rooms 15 · Nights 10 · Persons 60$_fromLine');
  });

  testWidgets('an old stored line with the old label opens per person per '
      'night', (t) async {
    const old = InvoiceItem(
        title: 'Hotel · ZZ Test Hotel, Makkah · Quad · 4 guests · '
            '25 Dec 2026 › 29 Dec 2026 · 4 nights × 2 rooms · '
            '(per person sharing)',
        qty: 16,
        unitPkr: 2500,
        details: [
          ItemDetail('Hotel', 'ZZ Test Hotel'),
          ItemDetail('Guests', '4'),
          ItemDetail('Check-in', '25 Dec 2026'),
          ItemDetail('Check-out', '29 Dec 2026'),
          ItemDetail('Nights', '4'),
          ItemDetail('Rooms', '2'),
          ItemDetail('Rate basis', 'Per person'),
          ItemDetail('Calculation',
              'PKR 2,500 per person × 4 persons × 4 nights = PKR 40,000'),
        ]);
    await _pump(t, _invoice(const [old]));
    await _press(t, 'cost-line-0');
    expect(_mode(t), {HotelRateMode.perPerson});
    expect(_text(t, 'cost-hotel-facts'),
        'Rooms 2 · Nights 4 · Persons 4$_fromLine');
  });

  testWidgets('a description typed anew on the invoice: the window opens as for '
      'the line it was, and posts the same bill', (t) async {
    for (final (mode, words, pkr) in const [
      (HotelRateMode.perPerson, 'PKR 800 per person × 60 persons × 10 nights = PKR 480,000 (15 rooms)', 480000),
      (HotelRateMode.perRoomNight, 'PKR 800 × 15 rooms × 10 nights = PKR 120,000', 120000),
    ]) {
      final line = _formLine(mode, 2500);
      final w = await _pump(t, _invoice([
        InvoiceItem(
            title: '${line.title} · Haram view',
            qty: line.qty,
            unitPkr: line.unitPkr),
      ]));
      expect(_text(t, 'cost-line-stay-0'), 'Rooms 15 · Nights 10 · Persons 60');
      await _press(t, 'cost-line-0');
      expect(_mode(t), {mode});
      await _amount(t, '800');
      expect(_text(t, 'cost-preview'), contains(words));
      await _vendor(t);
      await _postCost(t);
      expect(w.posted.single.amountPkr, pkr);
      expect(w.posted.single.description, contains(words));
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a hand-typed line says what it does not state', (t) async {
    await _pump(t,
        _invoice(const [InvoiceItem(title: 'Hotel · ZZ Test Hotel', unitPkr: 50000)]));
    await _press(t, 'cost-line-0');
    expect(_mode(t), {HotelRateMode.perPerson});
    expect(
        _text(t, 'cost-hotel-facts'),
        'Rooms not stated (1 used) · Nights not stated (1 used) · '
        'Persons not stated (1 used)$_fromLine');
  });

  testWidgets(
      'a cost carried from the booking still opens as a Total of the very '
      'sum (c2f1a484), under a title that says the rooms', (t) async {
    final b = _booking();
    final d = _invoice(bookingInvoiceLines(b), booking: b.number);
    await _pump(t, d,
        bookings: [b],
        costs: {b.number: const BookingCosts(components: {'c1': 240000})});
    expect(find.byKey(const ValueKey('cost-from-booking')), findsOneWidget);
    expect(_mode(t), {HotelRateMode.total});
    expect(_box(t, 'cost-amount'), '240000');
    expect(_label(t, 'cost-amount'), 'Total for the stay (PKR) *');
    expect(
        _text(t, 'cost-preview'),
        contains('Total for the stay: PKR 240,000 (10 nights × 2 rooms, '
            '4 persons). Posts PKR 240,000 to the vendor.'));
    expect(find.textContaining('2 rooms × 10 nights · 4 guests'), findsWidgets);
    expect(_text(t, 'cost-hotel-facts'),
        'Rooms 2 · Nights 10 · Persons 4$_fromLine');
  });

  testWidgets('on a phone all four bases are in sight and the facts wrap',
      (t) async {
    await _pump(t, _invoice([_formLine(HotelRateMode.perPerson, 2500)]),
        size: const Size(390, 844));
    expect(t.takeException(), isNull);
    await _press(t, 'cost-line-0');
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('cost-hotel-facts')), findsOneWidget);
    // The four are chips that wrap: none is off the edge, so the chosen
    // one is never hidden (a scrolled control hid two of them).
    final control = find.byKey(const ValueKey('cost-hotel-mode'));
    expect(find.descendant(of: control, matching: find.byType(ChoiceChip)),
        findsNWidgets(4));
    for (final word in [
      'Per person / night',
      'Per person / stay',
      'Per room / night',
      'Total',
    ]) {
      final r = t.getRect(find.descendant(of: control, matching: find.text(word)));
      expect(r.left, greaterThanOrEqualTo(0), reason: word);
      expect(r.right, lessThanOrEqualTo(390), reason: word);
    }
    expect(_mode(t), {HotelRateMode.perPerson});
    await _basis(t, 'Per person / stay');
    expect(_mode(t), {HotelRateMode.perPersonStay});
    expect(_label(t, 'cost-amount'), 'Per person for the stay (PKR) *');
    expect(t.takeException(), isNull);
  });
}
