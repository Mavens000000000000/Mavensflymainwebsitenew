// What a booking prints on its invoice: every detail of the service,
// and adults, children and infants priced on their own lines.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/pricing_basis.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';

ConfirmedBooking _b(BookingComponent c) => ConfirmedBooking(
    number: 'BK-1', customerName: 'Ali', components: [c]);

void main() {
  test('every service that counts people counts infants', () {
    for (final k in [
      'flight', 'hotel', 'visa', 'umrah', 'tour', 'transport', 'other',
    ]) {
      final keys = {for (final f in bookingSpecFor(k).fields) f.key};
      expect(keys, containsAll(['adults', 'children', 'infants']), reason: k);
    }
  });

  test('by-age pricing adds up, and an infant may be free', () {
    expect(paxTypeTotal({'adults': 2, 'children': 1, 'infants': 1},
        {'rateAdult': 50000, 'rateChild': 30000, 'rateInfant': 5000}), 135000);
    expect(paxTypeTotal({'adults': 2, 'infants': 1}, {'rateAdult': 50000}),
        100000);
    expect(paxTypeTotal({'adults': 2, 'children': 1}, {'rateAdult': 50000}),
        isNull);
    expect(pricingCounts(fields: {'adults': '2', 'children': '1', 'infants': '1'})
        ['persons'], 4);
    expect(pricingBasesFor('visa').map((b) => b.id), contains('paxType'));
    expect(pricingBasesFor('transport').map((b) => b.id), contains('paxType'));
  });

  test('a hotel line carries the hotel, city, room, dates and nights', () {
    final lines = bookingInvoiceLines(_b(BookingComponent(
        id: 'c1',
        kind: 'hotel',
        supplierRef: 'HCN-77',
        startAt: DateTime(2026, 12, 20),
        endAt: DateTime(2026, 12, 25),
        sellPkr: 500000,
        fields: const {
          'hotelName': 'Swissotel Makkah',
          'city': 'Makkah',
          'roomType': 'Quad',
          'rooms': '2',
          'adults': '3',
          'children': '1',
          'infants': '1',
          'mealPlan': 'Breakfast',
          'travellers': 'ALI KHAN\nSARA KHAN',
          'sellBasis_basis': 'roomNight',
          'sellBasis_rate': '50000',
          'sellBasis_rooms': '2',
          'sellBasis_nights': '5',
          'sellBasis_qty': '10',
          'sellBasis_calc': '50000 × 2 rooms × 5 nights = PKR 500000',
        })));
    expect(lines, hasLength(1));
    final l = lines.single;
    expect(l.title, contains('Swissotel Makkah'));
    expect(l.qty * l.unitPkr, 500000);
    final d = {for (final x in l.details) x.label: x.value};
    expect(d['Hotel'], 'Swissotel Makkah');
    expect(d['City'], 'Makkah');
    expect(d['Room type'], 'Quad');
    expect(d['Rooms'], '2');
    expect(d['Meal plan'], 'Breakfast');
    expect(d['Check-in'], '20 Dec 2026');
    expect(d['Check-out'], '25 Dec 2026');
    expect(d['Nights'], '5');
    expect(d['Guests'], '3 adults, 1 child, 1 infant (5 in all)');
    expect(d['Hotel confirmation number'], 'HCN-77');
    // Travellers whole, one row each — never names alone.
    expect(d['Traveller 1'], contains('ALI KHAN'));
    expect(d['Traveller 2'], contains('SARA KHAN'));
    expect(d['Calculation'], contains('2 rooms × 5 nights'));
    // The basis the unit price is the rate of (owner, 22 Dec), so the
    // costing windows open the line in it.
    expect(d['Rate basis'], 'Per room per night');
    expect(l.title, contains('2 rooms × 5 nights'));
  });

  // The older copy of an invoice has the QUANTITY of its line where the
  // guests stand (600 = 120 persons × 5 nights), until a sync or the
  // booking form takes it off. The customer never reads it as guests.
  test('the quantity of an older invoice copy is not printed as guests', () {
    InvoiceItem line(String id, Map<String, Object?> fields,
            {String kind = 'hotel'}) =>
        bookingInvoiceLines(_b(BookingComponent(
            id: id,
            kind: kind,
            pax: 600,
            sellPkr: 600000,
            fields: fields))).single;
    Map<String, String> facts(String id, Map<String, Object?> fields,
            {String kind = 'hotel'}) =>
        {for (final x in line(id, fields, kind: kind).details) x.label: x.value};

    const title = {'title': 'Umrah group hotel, Makkah, five nights'};
    expect(facts('inv1', title), isNot(contains('Guests')));
    expect(line('inv1', title).title, title['title']);
    expect(line('inv1', title).totalPkr, 600000);
    expect(line('inv1', const {}).title, isNot(contains('600')));
    // A number the desk gave stays: in the form, on its own service, and
    // on a service that is not a hotel.
    expect(facts('inv1', {...title, 'hotelName': 'ZZ Test Hotel'})['Guests'],
        '600');
    expect(facts('inv1', {...title, 'pax': '40'})['Guests'], '40');
    expect(facts('c1', title)['Guests'], '600');
    expect(facts('inv1', title, kind: 'visa')['Travellers'], '600');
  });

  // Owner, 22 Dec: the rooms are said in every hotel title, and the
  // line says which basis its unit price is the rate of.
  group('a hotel line says its rooms and its basis', () {
    BookingComponent hotel(Map<String, String> fields,
            {int pax = 4, num sell = 300000, int nights = 10}) =>
        BookingComponent(
            id: 'c1',
            kind: 'hotel',
            startAt: DateTime(2027, 1, 10),
            endAt: DateTime(2027, 1, 10 + nights),
            pax: pax,
            sellPkr: sell,
            fields: {
              'hotelName': 'ZZ Test Hotel',
              'city': 'Makkah',
              'roomType': 'Quad',
              ...fields,
            });
    Map<String, String> facts(InvoiceItem l) =>
        {for (final x in l.details) x.label: x.value};

    test('priced as a total: rooms × nights and the guests in the title',
        () {
      final l = bookingInvoiceLines(_b(hotel({'rooms': '2', 'adults': '4'})))
          .single;
      expect(l.title, contains('2 rooms × 10 nights · 4 guests'));
      expect(l.title, isNot(contains('travellers')));
      expect([l.qty, l.unitPkr], [1, 300000]);
      expect(facts(l)['Rate basis'], 'Total');
      expect(facts(l)['Calculation'],
          'PKR 300,000 for the whole stay: 2 rooms × 10 nights');
      // The PDF's per-person row reads the total with its rooms.
      expect(perPersonCalculation(l),
          'Total for the stay: PKR 300,000 (10 nights × 2 rooms, 4 persons)');
      // With neither rooms nor dates the old words stay.
      final bare = bookingInvoiceLines(_b(BookingComponent(
          id: 'c1',
          kind: 'hotel',
          pax: 4,
          sellPkr: 300000,
          fields: const {'hotelName': 'ZZ Test Hotel', 'city': 'Makkah'})))
          .single;
      expect(bare.title, contains('4 travellers'));
      // Rooms known before the dates: the total says the rooms and the
      // guests, never "0 nights".
      final undated = bookingInvoiceLines(_b(BookingComponent(
          id: 'c1',
          kind: 'hotel',
          pax: 6,
          sellPkr: 450000,
          fields: const {
            'hotelName': 'ZZ Test Hotel',
            'city': 'Makkah',
            'rooms': '3',
            'adults': '6',
          }))).single;
      expect(undated.title, contains('3 rooms · 6 guests'));
      expect(facts(undated)['Rate basis'], 'Total');
      expect(perPersonCalculation(undated),
          'Total for the stay: PKR 450,000 (3 rooms, 6 persons)');
    });

    test('per person per night: the rooms in front of the working', () {
      final l = bookingInvoiceLines(_b(hotel({
        'rooms': '15',
        'adults': '60',
        'sellBasis_basis': 'personNight',
        'sellBasis_rate': '2500',
        'sellBasis_persons': '60',
        'sellBasis_nights': '10',
        'sellBasis_qty': '600',
      }, pax: 60, sell: 1500000)))
          .single;
      expect(l.title,
          contains('15 rooms · 60 persons × 10 nights (per person per night)'));
      expect([l.qty, l.unitPkr], [600, 2500]);
      expect(facts(l)['Rate basis'], 'Per person per night');
      expect(hotelModeOfInvoiceLine(l), HotelRateMode.perPerson);
    });

    test('per person for the stay', () {
      final l = bookingInvoiceLines(_b(hotel({
        'rooms': '15',
        'adults': '60',
        'sellBasis_basis': 'person',
        'sellBasis_rate': '60000',
        'sellBasis_persons': '60',
        'sellBasis_qty': '60',
      }, pax: 60, sell: 3600000)))
          .single;
      expect(l.title, contains('15 rooms · 60 persons (per person)'));
      expect([l.qty, l.unitPkr], [60, 60000]);
      expect(facts(l)['Rate basis'], 'Per person for the stay');
      expect(hotelModeOfInvoiceLine(l), HotelRateMode.perPersonStay);
    });

    test('per room per night keeps its title; per room and by age carry '
        'no basis', () {
      final roomNight = bookingInvoiceLines(_b(hotel({
        'rooms': '2',
        'adults': '4',
        'sellBasis_basis': 'roomNight',
        'sellBasis_rate': '15000',
        'sellBasis_rooms': '2',
        'sellBasis_nights': '10',
        'sellBasis_qty': '20',
      })))
          .single;
      expect(roomNight.title, contains('2 rooms × 10 nights (per room per night)'));
      expect(roomNight.title, isNot(contains('2 rooms · 2 rooms')));
      expect(facts(roomNight)['Rate basis'], 'Per room per night');
      // "Per room" is qty = rooms at the room's stay rate: no hotel way
      // is that, so no basis is written and the window opens as before.
      final room = bookingInvoiceLines(_b(hotel({
        'rooms': '2',
        'adults': '4',
        'sellBasis_basis': 'room',
        'sellBasis_rate': '150000',
        'sellBasis_rooms': '2',
        'sellBasis_qty': '2',
      })))
          .single;
      expect(facts(room).containsKey('Rate basis'), isFalse);
      expect(hotelModeOfInvoiceLine(room), isNull);
      final byAge = bookingInvoiceLines(_b(hotel({
        'rooms': '2',
        'sellBasis_basis': 'paxType',
        'sellBasis_adults': '2',
        'sellBasis_children': '1',
        'sellBasis_rateAdult': '100000',
        'sellBasis_rateChild': '100000',
        'sellBasis_qty': '3',
      })));
      expect(byAge, hasLength(2));
      for (final l in byAge) {
        expect(facts(l).containsKey('Rate basis'), isFalse, reason: l.title);
      }
    });
  });

  test('priced by age: one line each for adults, children and infants', () {
    final lines = bookingInvoiceLines(_b(const BookingComponent(
        id: 'c1',
        kind: 'visa',
        sellPkr: 135000,
        fields: {
          'visaType': 'Umrah',
          'country': 'Saudi Arabia',
          'sellBasis_basis': 'paxType',
          'sellBasis_adults': '2',
          'sellBasis_children': '1',
          'sellBasis_infants': '1',
          'sellBasis_rateAdult': '50000',
          'sellBasis_rateChild': '30000',
          'sellBasis_rateInfant': '5000',
          'sellBasis_qty': '4',
          'sellBasis_calc': 'x',
        })));
    expect([for (final l in lines) (l.qty, l.unitPkr)],
        [(2, 50000), (1, 30000), (1, 5000)]);
    expect(lines.first.title, contains('2 adults'));
    expect(lines[2].title, contains('1 infant'));
    expect(lines.first.details.map((d) => d.label), contains('Visa type'));
    expect(lines[1].details, isEmpty);
  });

  test('invoice editor: a visa priced by age is one line per age', () {
    final lines = byAgeLines(
        visaLine(visaType: 'Umrah', country: 'Saudi Arabia', feePkr: 0),
        adults: 2,
        children: 1,
        infants: 1,
        adultPkr: 50000,
        childPkr: 30000);
    expect([for (final l in lines) (l.qty, l.unitPkr)],
        [(2, 50000), (1, 30000), (1, 0)]);
    expect(lines.first.title, 'Visa · Umrah · Saudi Arabia · 2 adults (per adult)');
    expect(
        lines.first.details.firstWhere((d) => d.label == 'Travellers').value,
        '2 adults, 1 child, 1 infant');
    expect(lines.last.details, isEmpty);
    final h = hotelLine(
        hotel: 'Swissotel',
        checkIn: DateTime(2026, 12, 20),
        checkOut: DateTime(2026, 12, 22),
        guests: 2,
        children: 1,
        infants: 1,
        ratePerNightPkr: 10000);
    expect(h.details.firstWhere((d) => d.label == 'Guests').value,
        '2 adults, 1 child, 1 infant');
  });

  test('refresh: an old invoice takes the full details at the same total',
      () {
    final b = _b(BookingComponent(
        id: 'c1',
        kind: 'hotel',
        startAt: DateTime(2026, 12, 20),
        endAt: DateTime(2026, 12, 25),
        sellPkr: 90000,
        fields: const {'hotelName': 'Swissotel Makkah', 'city': 'Makkah'}));
    const old = InvoiceDoc(
        id: 'i1',
        number: 'INV-1',
        kind: 'invoice',
        customerName: 'Ali',
        phone: '',
        dept: 'hotels',
        items: [InvoiceItem(title: 'Hotel · 20 Dec', unitPkr: 90000)]);
    final r = refreshedInvoiceLines(b, old);
    expect(r.problem, isNull);
    expect(r.lines.single.totalPkr, 90000);
    expect(r.lines.single.details.map((d) => d.label),
        containsAll(['Hotel', 'City', 'Check-in', 'Check-out', 'Nights']));
    // A total that would move is refused, with the two figures.
    const other = InvoiceDoc(
        id: 'i2',
        number: 'INV-2',
        kind: 'invoice',
        customerName: 'Ali',
        phone: '',
        dept: 'hotels',
        items: [InvoiceItem(title: 'Hotel', unitPkr: 95000)]);
    final no = refreshedInvoiceLines(b, other);
    expect(no.lines, isEmpty);
    expect(no.problem, allOf(contains('95,000'), contains('90,000')));
  });

  test('bulk refresh: changes the old, counts the done, skips a moved total',
      () {
    ConfirmedBooking bk(String n, String inv, num sell) => ConfirmedBooking(
            number: n,
            customerName: 'Ali',
            invoiceNumber: inv,
            components: [
              BookingComponent(
                  id: 'c1',
                  kind: 'hotel',
                  sellPkr: sell,
                  fields: const {'hotelName': 'Swissotel', 'city': 'Makkah'}),
            ]);
    InvoiceDoc inv(String n, List<InvoiceItem> items) => InvoiceDoc(
        id: n,
        number: n,
        kind: 'invoice',
        customerName: 'Ali',
        phone: '',
        dept: 'hotels',
        items: items);
    final b1 = bk('B1', 'I1', 1000), b2 = bk('B2', 'I2', 2000);
    final b3 = bk('B3', 'I3', 3000), b4 = bk('B4', 'I4', 4000);
    final plan = planInvoiceRefresh([
      b1, b2, b3, b4,
    ], [
      inv('I1', const [InvoiceItem(title: 'Hotel', unitPkr: 1000)]),
      inv('I2', bookingInvoiceLines(b2)),
      inv('I3', const [InvoiceItem(title: 'Hotel', unitPkr: 3500)]),
      // I4 is not loaded: left out without a word.
    ]);
    expect([for (final c in plan.change) c.invoice.number], ['I1']);
    expect(plan.same, 1);
    expect(plan.skipped.single, contains('I3'));
  });

  test('entered line on an other-kind leg keeps its detail (Gill Travel)',
      () {
    // An Accounts invoice's legs land as kind 'other' carrying only
    // the entered line in fields['title']; regenerating the invoice
    // must not collapse them to "Other service / Travellers N".
    final b = ConfirmedBooking(
        number: 'MF-BKG-261219-112439',
        customerName: 'Gill Travel',
        components: const [
          BookingComponent(
              id: 'inv1',
              kind: 'other',
              pax: 3,
              sellPkr: 113190,
              fields: {
                'title': 'Visa · Umrah Visa · Saudia · 15 Days · '
                    'kashif MTTL · SAR 1410 at 77'
              }),
          BookingComponent(
              id: 'inv4',
              kind: 'other',
              pax: 3,
              sellPkr: 130900,
              fields: {
                'title': 'Hotel · Badar Al Maasa, Makkah · Double · '
                    'Room only · 3 guests · 6 Dec 2026 › 11 Dec 2026'
              }),
          BookingComponent(
              id: 'inv7',
              kind: 'other',
              pax: 1,
              sellPkr: 115115,
              fields: {
                'title': 'Air ticket · Test Traveller One · Airblue (PA) · '
                    'Lahore (LHE) › Jeddah (JED) · Economy · 6 Dec 2026'
              }),
          BookingComponent(
              id: 'inv10',
              kind: 'other',
              pax: 1,
              sellPkr: 20020,
              fields: {
                'title': 'Transport · Jeddah Airport - Makkah Hotel · '
                    '6 Dec 2026'
              }),
        ]);
    final lines = bookingInvoiceLines(b);
    expect(lines.map((l) => l.title), [
      contains('Umrah Visa'),
      contains('Badar Al Maasa'),
      contains('Test Traveller One'),
      contains('Jeddah Airport'),
    ]);
    for (final l in lines) {
      expect(l.title, isNot(startsWith('Other service')));
      expect(l.details.map((d) => d.label), contains('Details'));
    }
    expect(lines.first.details.first.value, contains('SAR 1410 at 77'));
  });
}
