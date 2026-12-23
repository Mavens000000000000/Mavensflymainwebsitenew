/// Ready-made invoice lines per service: the desk fills a short form
/// (ticket, hotel, visa, transport, Umrah package) and the line's
/// description, quantity and price are written for it.
library;

import '../core/utils/format.dart';
import 'airports.dart';
import 'package:intl/intl.dart';

import 'models/cms_models.dart';

enum InvoiceService {
  airTicket('Air ticket', 'Air ticket'),
  hotel('Hotel', 'Hotel'),
  visa('Visa', 'Visa'),
  transport('Transport', 'Transport'),
  umrahPackage('Umrah / Hajj package', 'Umrah package');

  const InvoiceService(this.label, this.category);
  final String label;

  /// What the invoice's "Service / category" box is filled with.
  final String category;
}

class Airport {
  const Airport(this.code, this.city, this.name, this.country);
  final String code;
  final String city;
  final String name;
  final String country;

  /// As written on the invoice: `LHE Lahore`.
  String get short => '$code $city';
}

/// The bundled list: one `CODE|City|Airport name|CC` per line.
List<Airport> parseAirports(String text) => [
      for (final line in text.split('\n'))
        if (line.split('|') case [final c, final city, final name, final cc]
            when c.length == 3)
          // The city the desk calls it by: ISB is Islamabad, not Attock.
          Airport(c, kAirportCities[c] ?? city, name, cc.trim()),
    ];

/// Airports for what was typed: the exact code first, then codes and
/// cities that start with it, then anything containing it.
List<Airport> matchingAirports(List<Airport> all, String typed, {int max = 8}) {
  final q = typed.trim().toLowerCase();
  if (q.isEmpty) return const [];
  int rank(Airport a) {
    final code = a.code.toLowerCase();
    final city = a.city.toLowerCase();
    if (code == q) return 0;
    if (city.startsWith(q)) return 1;
    if (code.startsWith(q)) return 2;
    if (city.contains(q) || a.name.toLowerCase().contains(q)) return 3;
    return 9;
  }

  final hits = [
    for (final a in all)
      if (rank(a) < 9) a,
  ]..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      if (r != 0) return r;
      // The airports the desk sells first: Islamabad before Isla Baltra.
      final known = (kAirportCities.containsKey(a.code) ? 0 : 1)
          .compareTo(kAirportCities.containsKey(b.code) ? 0 : 1);
      return known != 0 ? known : a.city.compareTo(b.city);
    });
  return hits.take(max).toList();
}

/// The airlines the desk sells most, with their two-letter codes. A
/// starting list: any other airline can simply be typed.
const kAirlines = <(String, String)>[
  ('SV', 'Saudia'), ('PK', 'PIA Pakistan International'), ('PA', 'Airblue'),
  ('ER', 'SereneAir'), ('PF', 'AirSial'), ('9P', 'Fly Jinnah'),
  ('XY', 'flynas'), ('F3', 'flyadeal'), ('EK', 'Emirates'),
  ('FZ', 'flydubai'), ('EY', 'Etihad Airways'), ('G9', 'Air Arabia'),
  ('QR', 'Qatar Airways'), ('GF', 'Gulf Air'), ('KU', 'Kuwait Airways'),
  ('J9', 'Jazeera Airways'), ('WY', 'Oman Air'), ('OV', 'SalamAir'),
  ('TK', 'Turkish Airlines'), ('PC', 'Pegasus Airlines'),
  ('MS', 'EgyptAir'), ('RJ', 'Royal Jordanian'), ('ME', 'Middle East Airlines'),
  ('BA', 'British Airways'), ('VS', 'Virgin Atlantic'), ('LH', 'Lufthansa'),
  ('AF', 'Air France'), ('KL', 'KLM'), ('LX', 'Swiss'),
  ('AZ', 'ITA Airways'), ('IB', 'Iberia'), ('OS', 'Austrian Airlines'),
  ('SK', 'SAS Scandinavian'), ('AY', 'Finnair'), ('LO', 'LOT Polish'),
  ('AA', 'American Airlines'), ('UA', 'United Airlines'),
  ('DL', 'Delta Air Lines'), ('AC', 'Air Canada'), ('WS', 'WestJet'),
  ('CX', 'Cathay Pacific'), ('SQ', 'Singapore Airlines'),
  ('MH', 'Malaysia Airlines'), ('AK', 'AirAsia'), ('OD', 'Batik Air Malaysia'),
  ('TG', 'Thai Airways'), ('GA', 'Garuda Indonesia'),
  ('PR', 'Philippine Airlines'), ('VN', 'Vietnam Airlines'),
  ('CZ', 'China Southern'), ('CA', 'Air China'), ('MU', 'China Eastern'),
  ('JL', 'Japan Airlines'), ('NH', 'ANA All Nippon'), ('KE', 'Korean Air'),
  ('OZ', 'Asiana Airlines'), ('QF', 'Qantas'), ('NZ', 'Air New Zealand'),
  ('UL', 'SriLankan Airlines'), ('BG', 'Biman Bangladesh'),
  ('AI', 'Air India'), ('6E', 'IndiGo'), ('ET', 'Ethiopian Airlines'),
  ('KQ', 'Kenya Airways'), ('AT', 'Royal Air Maroc'), ('TU', 'Tunisair'),
  ('HY', 'Uzbekistan Airways'), ('J2', 'Azerbaijan Airlines'),
  ('KC', 'Air Astana'), ('W5', 'Mahan Air'), ('IR', 'Iran Air'),
  ('IA', 'Iraqi Airways'), ('FG', 'Ariana Afghan'), ('RQ', 'Kam Air'),
];

/// Airlines for what was typed: the code, or any part of the name.
List<(String, String)> matchingAirlines(String typed, {int max = 6}) {
  final q = typed.trim().toLowerCase();
  if (q.isEmpty) return const [];
  return [
    for (final a in kAirlines)
      if (a.$1.toLowerCase() == q || a.$2.toLowerCase().contains(q)) a,
  ].take(max).toList();
}

/// What is wrong with a typed airport, else null: three letters
/// that are no airport's code and begin no city's name.
String? airportProblem(List<Airport> all, String typed) {
  final t = typed.trim();
  if (all.isEmpty || !RegExp(r'^[A-Za-z]{3}$').hasMatch(t)) return null;
  return matchingAirports(all, t, max: 1).isEmpty
      ? 'No airport has the code ${t.toUpperCase()}'
      : null;
}

final _day = DateFormat('d MMM yyyy');
String serviceDate(DateTime d) => _day.format(d);

/// A further flight of the same ticket: a connection or the next city.
class FlightLeg {
  const FlightLeg(
      {required this.from, required this.to, this.depart, this.flightNo = ''});
  final String from;
  final String to;
  final DateTime? depart;
  final String flightNo;

  bool get isEmpty => from.trim().isEmpty && to.trim().isEmpty;

  String get words => _join([
        '${airportLabel(from)} › ${airportLabel(to)}',
        if (flightNo.trim().isNotEmpty)
          'Flight ${flightNo.trim().toUpperCase()}',
        if (depart != null) serviceDate(depart!),
      ]);
}

const kMealPlans = ['Room only', 'Breakfast', 'Half board', 'Full board'];

/// The facts that have a value, in the order given.
List<ItemDetail> _facts(List<(String, String)> pairs) => [
      for (final (l, v) in pairs)
        if (v.trim().isNotEmpty) ItemDetail(l, v.trim()),
    ];

/// `Name · passport` rows, one traveller per line as typed.
List<(String, String)> _travellerFacts(String names) => [
      for (final (i, n) in names
          .split('\n')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .indexed)
        ('Traveller ${i + 1}', n),
    ];

String _join(List<String> parts) =>
    [for (final p in parts) if (p.trim().isNotEmpty) p.trim()].join(' · ');

/// One passenger's ticket: one line, quantity 1.
InvoiceItem airTicketLine({
  required String passenger,
  required String airline,
  required String from,
  required String to,
  DateTime? depart,
  DateTime? returnOn,
  String pnr = '',
  String ticketNo = '',
  String flightNo = '',
  String bookingClass = '',
  String baggage = '',
  List<FlightLeg> onward = const [],
  String passport = '',
  required num farePkr,

  /// The passenger in the Traveller Register, when chosen from it.
  LineTraveller? traveller,
}) =>
    InvoiceItem(
      travellers: [?traveller],
      details: _facts([
        ('Passenger', passenger),
        ('Passport no.', passport.toUpperCase()),
        ('Airline', airline),
        (
          'Sector',
          from.trim().isEmpty && to.trim().isEmpty
              ? ''
              : '${airportLabel(from)} › ${airportLabel(to)}'
        ),
        ('Flight', flightNo.toUpperCase()),
        ('Class', bookingClass),
        ('Departure', depart == null ? '' : serviceDate(depart)),
        for (final (i, l) in onward.where((l) => !l.isEmpty).indexed)
          ('Flight ${i + 2}', l.words),
        ('Return', returnOn == null ? '' : serviceDate(returnOn)),
        ('PNR', pnr.toUpperCase()),
        ('Ticket no.', ticketNo),
        ('Baggage', baggage),
      ]),
      title: _join([
        'Air ticket',
        passenger,
        airline,
        if (from.trim().isNotEmpty || to.trim().isNotEmpty)
          '${airportLabel(from)} › ${airportLabel(to)}',
        if (flightNo.trim().isNotEmpty)
          'Flight ${flightNo.trim().toUpperCase()}',
        if (bookingClass.trim().isNotEmpty) bookingClass.trim(),
        if (depart != null) serviceDate(depart),
        for (final l in onward)
          if (!l.isEmpty) 'then ${l.words}',
        if (returnOn != null) 'return ${serviceDate(returnOn)}',
        if (pnr.trim().isNotEmpty) 'PNR ${pnr.trim().toUpperCase()}',
        if (ticketNo.trim().isNotEmpty) 'Ticket ${ticketNo.trim()}',
        if (baggage.trim().isNotEmpty) 'Baggage ${baggage.trim()}',
      ]),
      unitPkr: farePkr,
    );

/// The baggage allowances offered on a ticket. A starting list only:
/// airlines differ by fare and route, so the desk may type its own.
const kBaggagePresets = [
  '7 kg cabin only',
  '20 kg + 7 kg cabin',
  '23 kg + 7 kg cabin',
  '30 kg + 7 kg cabin',
  '40 kg + 7 kg cabin',
  '1 piece (23 kg) + 7 kg cabin',
  '2 pieces (23 kg each) + 7 kg cabin',
];

const kBookingClasses = ['Economy', 'Premium Economy', 'Business', 'First'];

/// What a service costs the company and what it is sold for:
/// cost in the vendor's currency at [rate] rupees, plus charges in
/// rupees, plus the margin. A PKR cost has a rate of 1.
({num costPkr, num totalCostPkr, num sellingPkr}) priceFromCost({
  required double cost,
  double rate = 1,
  num chargesPkr = 0,
  num marginPkr = 0,
}) {
  final costPkr = money2(cost * (rate <= 0 ? 1 : rate));
  final total = costPkr + chargesPkr;
  return (costPkr: costPkr, totalCostPkr: total, sellingPkr: total + marginPkr);
}

/// The selling price in the invoice's currency [currency], where one
/// unit of it is [rate] rupees: the cost in [costCurrency] (one unit is
/// [costRate] rupees; a cost in the invoice's own currency needs no
/// rate), plus [charges] and [margin], both in the invoice's currency.
/// Rounded once per step to two decimals. Null when a rate it needs is
/// missing.
({num cost, num totalCost, num selling})? priceInCurrency({
  required double cost,
  required String costCurrency,
  double costRate = 0,
  String currency = 'PKR',
  double rate = 0,
  num charges = 0,
  num margin = 0,
}) {
  final num costIn;
  if (costCurrency == currency) {
    costIn = money2(cost);
  } else if (currency == 'PKR') {
    if (costRate <= 0) return null;
    costIn = money2(cost * costRate);
  } else if (costCurrency == 'PKR') {
    if (rate <= 0) return null;
    costIn = money2(cost / rate);
  } else {
    if (costRate <= 0 || rate <= 0) return null;
    costIn = money2(cost * costRate / rate);
  }
  final total = money2(costIn + charges);
  return (cost: costIn, totalCost: total, selling: money2(total + margin));
}

/// Nights between two dates, never less than one.
int hotelNights(DateTime checkIn, DateTime checkOut) {
  final n = DateTime.utc(checkOut.year, checkOut.month, checkOut.day)
      .difference(DateTime.utc(checkIn.year, checkIn.month, checkIn.day))
      .inDays;
  return n < 1 ? 1 : n;
}

/// Rooms × nights at the nightly rate.
InvoiceItem hotelLine({
  required String hotel,
  String city = '',
  String roomType = '',
  required DateTime checkIn,
  required DateTime checkOut,
  int rooms = 1,
  String mealPlan = '',
  int guests = 0,
  int children = 0,
  int infants = 0,
  String guestNames = '',
  String confirmationNo = '',
  required num ratePerNightPkr,

  /// The currency [ratePerNightPkr] is in: the invoice's own.
  String currency = 'PKR',

  /// The guests in the Traveller Register.
  List<LineTraveller> lineTravellers = const [],
}) {
  final nights = hotelNights(checkIn, checkOut);
  final r = rooms < 1 ? 1 : rooms;
  return InvoiceItem(
    travellers: lineTravellers,
    details: _facts([
      ('Hotel', hotel),
      ('City', city),
      ('Room type', roomType),
      ('Meal plan', mealPlan),
      (
        'Guests',
        children + infants > 0
            ? [
                if (guests > 0) '$guests adult${guests == 1 ? '' : 's'}',
                if (children > 0)
                  '$children child${children == 1 ? '' : 'ren'}',
                if (infants > 0) '$infants infant${infants == 1 ? '' : 's'}',
              ].join(', ')
            : (guests > 0 ? '$guests' : '')
      ),
      ('Check-in', serviceDate(checkIn)),
      ('Check-out', serviceDate(checkOut)),
      ('Nights', '$nights'),
      ('Rooms', '$r'),
      ('Hotel confirmation no. (HCN)', confirmationNo),
      ..._travellerFacts(guestNames),
      // The sum the customer can check: rate × rooms × nights.
      (
        'Calculation',
        '$currency ${MoneyFormat().format(ratePerNightPkr)} × $r room${r == 1 ? '' : 's'} '
            '× $nights night${nights == 1 ? '' : 's'} = $currency '
            '${MoneyFormat().format(money2(ratePerNightPkr * nights * r))}'
      ),
    ]),
    title: _join([
      'Hotel',
      [hotel.trim(), city.trim()].where((s) => s.isNotEmpty).join(', '),
      roomType,
      mealPlan,
      if (guests > 0) '$guests guest${guests == 1 ? '' : 's'}',
      '${serviceDate(checkIn)} › ${serviceDate(checkOut)}',
      '$nights night${nights == 1 ? '' : 's'} × $r room${r == 1 ? '' : 's'}',
    ]),
    qty: nights * r,
    unitPkr: ratePerNightPkr,
  );
}

InvoiceItem visaLine({
  required String visaType,
  required String country,
  String duration = '',
  int travellers = 1,
  String travellerNames = '',
  required num feePkr,
  List<LineTraveller> lineTravellers = const [],
}) =>
    InvoiceItem(
      travellers: lineTravellers,
      details: _facts([
        ('Visa type', visaType),
        ('Country', country),
        ('Duration', duration),
        ('Travellers', '${travellers < 1 ? 1 : travellers}'),
        ..._travellerFacts(travellerNames),
      ]),
      title: _join(['Visa', visaType, country, duration]),
      qty: travellers < 1 ? 1 : travellers,
      unitPkr: feePkr,
    );

InvoiceItem transportLine({
  required String route,
  String vehicle = '',
  DateTime? date,
  int vehicles = 1,
  String passengers = '',
  required num ratePkr,
  List<LineTraveller> lineTravellers = const [],
}) =>
    InvoiceItem(
      travellers: lineTravellers,
      details: _facts([
        ('Route', route),
        ('Vehicle', vehicle),
        ('Service date', date == null ? '' : serviceDate(date)),
        ('Vehicles', '${vehicles < 1 ? 1 : vehicles}'),
        ('Passengers', passengers),
      ]),
      title: _join([
        'Transport',
        route,
        vehicle,
        if (date != null) serviceDate(date),
      ]),
      qty: vehicles < 1 ? 1 : vehicles,
      unitPkr: ratePkr,
    );

/// A package from the system's own list, per traveller.
InvoiceItem packageLine({
  required String title,
  int nights = 0,
  String makkahHotel = '',
  String madinahHotel = '',
  int travellers = 1,
  String travellerNames = '',
  required num pricePerPersonPkr,
  List<LineTraveller> lineTravellers = const [],
}) =>
    InvoiceItem(
      travellers: lineTravellers,
      details: _facts([
        ('Package', title),
        ('Nights', nights > 0 ? '$nights' : ''),
        ('Makkah hotel', makkahHotel),
        ('Madinah hotel', madinahHotel),
        ('Travellers', '${travellers < 1 ? 1 : travellers}'),
        ..._travellerFacts(travellerNames),
      ]),
      title: _join([
        'Umrah package',
        title,
        if (nights > 0) '$nights nights',
        if (makkahHotel.trim().isNotEmpty) 'Makkah: ${makkahHotel.trim()}',
        if (madinahHotel.trim().isNotEmpty) 'Madinah: ${madinahHotel.trim()}',
      ]),
      qty: travellers < 1 ? 1 : travellers,
      unitPkr: pricePerPersonPkr,
    );


/// A per-person line split by age: one line each for the adults, the
/// children and the infants, each at its own price. The details are
/// printed once, under the first line. Empty when nobody is counted.
List<InvoiceItem> byAgeLines(
  InvoiceItem base, {
  int adults = 0,
  int children = 0,
  int infants = 0,
  num adultPkr = 0,
  num childPkr = 0,
  num infantPkr = 0,
}) {
  final groups = [
    (adults, adultPkr, 'adult', 'adults'),
    (children, childPkr, 'child', 'children'),
    (infants, infantPkr, 'infant', 'infants'),
  ];
  final who = [
    for (final (n, _, one, many) in groups)
      if (n > 0) '$n ${n == 1 ? one : many}',
  ].join(', ');
  final out = <InvoiceItem>[];
  for (final (n, price, one, many) in groups) {
    if (n <= 0) continue;
    out.add(InvoiceItem(
      title: '${base.title} · $n ${n == 1 ? one : many} (per $one)',
      qty: n,
      unitPkr: price,
      // Every age line bills the same travellers: their amounts are
      // added up per traveller when the invoice is saved.
      travellers: base.travellers,
      details: out.isNotEmpty
          ? const []
          : [
              for (final d in base.details)
                d.label == 'Travellers' ? ItemDetail(d.label, who) : d,
            ],
    ));
  }
  return out;
}
