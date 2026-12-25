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
  String gender = '',
  String dateOfBirth = '',
  String nationality = '',
  String passportExpiry = '',
  required num farePkr,
}) =>
    InvoiceItem(
      details: _facts([
        ('Passenger', passenger),
        ('Passport no.', passport.toUpperCase()),
        ('Gender', gender),
        ('Date of birth', dateOfBirth),
        ('Nationality', nationality),
        ('Passport expiry', passportExpiry),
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

/// The rupees of one line priced in a foreign currency: [unitFx] (two
/// decimals) × [qty] × [rate], rounded once to the paisa. Worked in
/// whole cents and millionths of the rate, as the server reads a rate,
/// so the same figures always give the same paisa. This is what the
/// line posts: the invoice's PKR total is these less the discount.
num fxLinePkr(num unitFx, int qty, num rate) {
  if (qty <= 0 || unitFx <= 0 || rate <= 0) return 0;
  final cents = BigInt.from((unitFx * 100).round());
  final micro = BigInt.from((rate * 1000000).round());
  final e8 = cents * BigInt.from(qty) * micro; // PKR × 10^8
  final paisa = (e8 + BigInt.from(500000)) ~/ BigInt.from(1000000);
  return money2(paisa.toInt() / 100);
}

/// A line priced in rupees and turned into the invoice's currency at
/// its rate: where its price came from, so that it can be turned again
/// at the rate in force when that changes. [pkr] is the rupee part of
/// one unit and [fx] a part already in the invoice's currency (charges
/// and margin added in it). Never saved or printed: the invoice editor
/// takes it off the line when the line is added.
const kRupeeSourceLabel = 'Rupee price (not printed)';

typedef RupeeSource = ({num pkr, num fx});

/// The price of one unit at [rate]: the rupees turned, then the part
/// already in the invoice's currency added.
num priceFromRupees(RupeeSource s, num rate) =>
    rate <= 0 ? 0 : money2(money2(s.pkr / rate) + s.fx);

/// [line] carrying where its price came from.
InvoiceItem withRupeeSource(InvoiceItem line, RupeeSource s) => InvoiceItem(
      title: line.title,
      qty: line.qty,
      unitPkr: line.unitPkr,
      unitFx: line.unitFx,
      rowId: line.rowId,
      details: [
        ...line.details.where((d) => d.label != kRupeeSourceLabel),
        ItemDetail(kRupeeSourceLabel, '${s.pkr}|${s.fx}'),
      ],
    );

/// Where [line]'s price came from, or null when it was typed.
RupeeSource? rupeeSourceOf(InvoiceItem line) {
  for (final d in line.details) {
    if (d.label != kRupeeSourceLabel) continue;
    final parts = d.value.split('|');
    final pkr = num.tryParse(parts.first);
    final fx = parts.length > 1 ? num.tryParse(parts[1]) ?? 0 : 0;
    return pkr == null ? null : (pkr: pkr, fx: fx);
  }
  return null;
}

/// [line] without the note of where its price came from.
InvoiceItem withoutRupeeSource(InvoiceItem line) =>
    line.details.every((d) => d.label != kRupeeSourceLabel)
        ? line
        : InvoiceItem(
            title: line.title,
            qty: line.qty,
            unitPkr: line.unitPkr,
            unitFx: line.unitFx,
            rowId: line.rowId,
            details: [
              for (final d in line.details)
                if (d.label != kRupeeSourceLabel) d,
            ],
          );

/// Nights between two dates, never less than one.
int hotelNights(DateTime checkIn, DateTime checkOut) {
  final n = DateTime.utc(checkOut.year, checkOut.month, checkOut.day)
      .difference(DateTime.utc(checkIn.year, checkIn.month, checkIn.day))
      .inDays;
  return n < 1 ? 1 : n;
}

/// The sum the customer checks on a hotel line: the rate × rooms ×
/// nights, in the invoice's currency.
String hotelCalculation(String currency, num rate, int rooms, int nights) =>
    '$currency ${MoneyFormat().format(rate)} × $rooms room${rooms == 1 ? '' : 's'} '
    '× $nights night${nights == 1 ? '' : 's'} = $currency '
    '${MoneyFormat().format(money2(rate * nights * rooms))}';

/// The [facts] of a line whose price is now [unit] in [currency]. The
/// sum the customer checks ('Calculation') is worked again from the
/// line's rooms and nights, so a line priced again at another rate never
/// prints the sum of its old price beside its new one (review RV-INV-1).
/// A sum that cannot be worked again is left off. Facts with no price
/// in them are returned as they are.
List<ItemDetail> factsAtPrice(
    List<ItemDetail> facts, num unit, String currency) {
  if (facts.every((d) => d.label != 'Calculation')) return facts;
  int? count(String label) {
    for (final d in facts) {
      if (d.label == label) return int.tryParse(d.value.trim());
    }
    return null;
  }

  final rooms = count('Rooms'), nights = count('Nights');
  final basis = facts
      .where((d) => d.label == 'Rate basis')
      .map((d) => d.value)
      .firstOrNull;
  // The old stored label ("Per person") reads as per person per night.
  final mode = basis == null ? null : hotelModeOfLabel(basis);
  final guestsFact = facts
      .where((d) => d.label == 'Guests')
      .map((d) => d.value)
      .firstOrNull;
  final persons = guestsFact == null
      ? 0
      : RegExp(r'(\d+)')
          .allMatches(guestsFact)
          .fold<int>(0, (s, m) => s + int.parse(m.group(1)!));
  final worked = rooms != null && nights != null && rooms > 0 && nights > 0;
  return [
    for (final d in facts)
      if (d.label != 'Calculation')
        d
      else if (worked)
        ItemDetail(
            'Calculation',
            hotelModeCalculation(
                mode ?? HotelRateMode.perRoomNight, currency, unit,
                persons: persons, rooms: rooms, nights: nights)),
  ];
}

/// How a hotel rate is entered (owner, 20 and 22 Dec): per person per
/// night (sharing), per person for the whole stay, per room per
/// night, or one total for the stay. All four are offered for selling
/// and for costing; the calculation working always shows which one
/// was used. [label] is what a form line stores in its "Rate basis"
/// fact; lines stored before 22 Dec say "Per person" for the first
/// one, which [hotelModeOfLabel] still reads.
enum HotelRateMode {
  perPerson('Per person per night'),
  perPersonStay('Per person for the stay'),
  perRoomNight('Per room per night'),
  total('Total');

  const HotelRateMode(this.label);
  final String label;
}

/// The hotel sum for [mode]: sharing multiplies per person × persons
/// × nights; per person for the stay multiplies per person × persons;
/// a room rate multiplies rate × rooms × nights; a total stands as
/// entered.
num hotelModeTotal(HotelRateMode mode, num rate,
        {required int persons, required int rooms, required int nights}) =>
    money2(switch (mode) {
      HotelRateMode.perPerson => rate * persons * nights,
      HotelRateMode.perPersonStay => rate * persons,
      HotelRateMode.perRoomNight => rate * rooms * nights,
      HotelRateMode.total => rate,
    });

String _roomsWord(int rooms) => '$rooms room${rooms == 1 ? '' : 's'}';
String _nightsWord(int nights) => '$nights night${nights == 1 ? '' : 's'}';
String _personsWord(int persons) =>
    '$persons person${persons == 1 ? '' : 's'}';

/// The sentence the customer checks, the vendor bill carries and the
/// costing windows preview, in the mode the figure was entered. The
/// factors the mode does not multiply by are said in brackets AFTER
/// the sum (a per-person price still names the rooms), so the readers
/// that recover a bill's working (`invoice_costs.dart`) keep matching
/// on everything up to "= ". A count of 0 is left out of the brackets.
/// [then] is what a foreign bill says after its sum (` at 75 = PKR
/// 562,500`): it goes before the brackets, so they end the sentence
/// instead of landing between the riyal sum and its rupees.
String hotelModeCalculation(HotelRateMode mode, String currency, num rate,
    {required int persons,
    required int rooms,
    required int nights,
    String then = ''}) {
  final money = MoneyFormat();
  final total = hotelModeTotal(mode, rate,
      persons: persons, rooms: rooms, nights: nights);
  String also(List<String> parts) =>
      parts.isEmpty ? '' : ' (${parts.join(', ')})';
  // What a total covers: the stay's size (nights × rooms), then the
  // persons — each only when the line states it, so a booking priced
  // as a total before its dates are known never says "0 nights".
  final size = [
    if (nights > 0) _nightsWord(nights),
    if (rooms > 0) _roomsWord(rooms),
  ].join(' × ');
  return switch (mode) {
    HotelRateMode.perPerson =>
      '$currency ${money.format(rate)} per person × ${_personsWord(persons)} '
          '× ${_nightsWord(nights)} = $currency ${money.format(total)}$then'
          '${also([if (rooms > 0) _roomsWord(rooms)])}',
    HotelRateMode.perPersonStay =>
      '$currency ${money.format(rate)} per person for the stay × '
          '${_personsWord(persons)} = $currency ${money.format(total)}$then'
          '${also([
            if (rooms > 0) _roomsWord(rooms),
            if (nights > 0) _nightsWord(nights),
          ])}',
    HotelRateMode.perRoomNight =>
      '${hotelCalculation(currency, rate, rooms, nights)}$then',
    HotelRateMode.total =>
      'Total for the stay: $currency ${money.format(total)}$then'
          '${also([
            if (size.isNotEmpty) size,
            if (persons > 0) _personsWord(persons),
          ])}',
  };
}

/// The rate basis a label stands for: the four button labels, the
/// stored labels (new and old), and the "/" shorthand of the buttons.
/// Null for a basis the hotel ways do not have ("Per room", "Per
/// night", "Per adult / child / infant").
HotelRateMode? hotelModeOfLabel(String text) {
  var t = text.trim().toLowerCase().replaceAll(' / ', ' per ');
  t = t.replaceAll(RegExp(r'\s*\(sharing\)$'), '').trim();
  return switch (t) {
    'per person per night' ||
    'per person' ||
    'per person sharing' =>
      HotelRateMode.perPerson,
    'per person for the stay' ||
    'per person per stay' =>
      HotelRateMode.perPersonStay,
    'per room per night' => HotelRateMode.perRoomNight,
    'total' || 'total for the stay' || 'total amount' => HotelRateMode.total,
    _ => null,
  };
}

String? _factValue(InvoiceItem item, String label) {
  for (final d in item.details) {
    if (d.label == label && d.value.trim().isNotEmpty) return d.value.trim();
  }
  return null;
}

/// The basis a stored hotel line was priced in, read from whatever the
/// line carries: its "Rate basis" fact (form lines, Service Rates
/// lines, booking lines made after 22 Dec), a booking's "Priced" fact,
/// a Service Rates "Rate" fact, the form's title tag, or a booking
/// total's calculation. Null when the line does not say: the costing
/// windows then open as they always did, per person per night.
HotelRateMode? hotelModeOfInvoiceLine(InvoiceItem item) {
  final basis = _factValue(item, 'Rate basis');
  if (basis != null) {
    final m = hotelModeOfLabel(basis);
    if (m != null) return m;
  }
  final priced = _factValue(item, 'Priced')?.toLowerCase();
  if (priced != null) {
    if (priced.endsWith(', per room per night')) return HotelRateMode.perRoomNight;
    if (priced.endsWith(', per person per night')) return HotelRateMode.perPerson;
    if (priced.endsWith(', per person')) return HotelRateMode.perPersonStay;
    return null;
  }
  final rate = _factValue(item, 'Rate')?.toLowerCase();
  if (rate != null) {
    if (rate.endsWith('(per room per night)')) return HotelRateMode.perRoomNight;
    if (rate.endsWith('(per person per night)')) return HotelRateMode.perPerson;
    if (rate.endsWith('(per person)')) return HotelRateMode.perPersonStay;
  }
  final title = item.title.toLowerCase();
  if (title.contains('(per person sharing)') ||
      title.contains('(per person per night)')) {
    return HotelRateMode.perPerson;
  }
  if (title.contains('(per person for the stay)')) {
    return HotelRateMode.perPersonStay;
  }
  if (title.contains('(total for the stay)')) return HotelRateMode.total;
  if (title.contains('(per room per night)')) return HotelRateMode.perRoomNight;
  final calc = _factValue(item, 'Calculation') ?? '';
  if (RegExp(r'^[A-Z]{3} [\d,.]+ for the whole stay').hasMatch(calc)) {
    return HotelRateMode.total;
  }
  return _factsLost(item) ? _modeOfStaySize(item) : null;
}

/// Whether only the words of a line are left: the invoice editor drops the
/// facts of a line whose description somebody typed anew.
bool _factsLost(InvoiceItem item) =>
    item.details.every((d) => d.label == kRupeeSourceLabel);

/// The two ways to price that the console's own titles name with no words of
/// their own, told by the quantity: `10 nights × 15 rooms` (the form) or
/// `15 rooms × 10 nights` (a booking) behind the dates is a price per room per
/// night when that is the quantity, and the price of the whole stay when the
/// quantity is 1. Null for a line typed by hand.
HotelRateMode? _modeOfStaySize(InvoiceItem item) {
  final m = RegExp(
          r'^hotel · .*\d{4} (?:›|\u2192|to) \d{1,2} [a-z]{3} \d{4} · '
          r'(\d+) (?:nights? × (\d+) rooms?|rooms? × (\d+) nights?)\b')
      .firstMatch(item.title.toLowerCase());
  if (m == null) return null;
  final size = int.parse(m[1]!) * int.parse(m[2] ?? m[3]!);
  if (item.qty == size) return HotelRateMode.perRoomNight;
  return item.qty == 1 ? HotelRateMode.total : null;
}

/// The rooms, nights and persons of a hotel line as every costing
/// surface says them: `Rooms 15 · Nights 10 · Persons 60`. A count the
/// line does not state (0) is said so, with the 1 the sums use instead
/// — the nights too, so a hand line never shows "Nights 1" as a fact.
String hotelStayFacts(
        {required int rooms, required int nights, required int persons}) =>
    [
      rooms > 0 ? 'Rooms $rooms' : 'Rooms not stated (1 used)',
      nights > 0 ? 'Nights $nights' : 'Nights not stated (1 used)',
      persons > 0 ? 'Persons $persons' : 'Persons not stated (1 used)',
    ].join(' · ');

/// Rooms a party needs in rooms of [roomType], or null when the type
/// says nothing about how many people share one (then the clerk is
/// asked). 60 in Quad › 15; 7 in Triple › 3; 5 in Double › 3; 60 in
/// "Deluxe" › null. A suggestion only: nothing writes it by itself.
int? roomsNeeded(int persons, String roomType) {
  if (persons < 1) return null;
  final t = roomType.trim().toLowerCase();
  final occupancy = t.startsWith('sing')
      ? 1
      : t.startsWith('doub') || t.startsWith('twin')
          ? 2
          : t.startsWith('trip')
              ? 3
              : t.startsWith('quad')
                  ? 4
                  : t.startsWith('quin')
                      ? 5
                      : 0;
  if (occupancy == 0) return null;
  return (persons + occupancy - 1) ~/ occupancy;
}

/// A hotel line priced by [mode]. [ratePerNightPkr] is the entered
/// rate in the mode's own unit: per person per night (sharing), per
/// room per night, or the stay total.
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
  HotelRateMode mode = HotelRateMode.perRoomNight,

  /// The currency [ratePerNightPkr] is in: the invoice's own.
  String currency = 'PKR',
}) {
  final nights = hotelNights(checkIn, checkOut);
  final r = rooms < 1 ? 1 : rooms;
  final persons = guests + children + infants;
  return InvoiceItem(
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
      ('Rate basis', mode.label),
      // The sum the customer can check, in the mode it was entered.
      (
        'Calculation',
        hotelModeCalculation(mode, currency, ratePerNightPkr,
            persons: persons, rooms: r, nights: nights)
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
      if (mode == HotelRateMode.perPerson) '(per person sharing)',
      if (mode == HotelRateMode.perPersonStay) '(per person for the stay)',
      if (mode == HotelRateMode.total) '(total for the stay)',
    ]),
    // qty × unit is the line total in every mode: person-nights,
    // persons, room-nights, or one stay.
    qty: switch (mode) {
      HotelRateMode.perPerson => (persons < 1 ? 1 : persons) * nights,
      HotelRateMode.perPersonStay => persons < 1 ? 1 : persons,
      HotelRateMode.perRoomNight => nights * r,
      HotelRateMode.total => 1,
    },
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
}) =>
    InvoiceItem(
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
  int persons = 0,
  required num ratePkr,
}) =>
    InvoiceItem(
      details: _facts([
        ('Route', route),
        ('Vehicle', vehicle),
        ('Service date', date == null ? '' : serviceDate(date)),
        ('Vehicles', '${vehicles < 1 ? 1 : vehicles}'),
        if (persons > 0) ('Persons', '$persons'),
        ('Passengers', passengers),
      ]),
      title: _join([
        'Transport',
        route,
        vehicle,
        if (date != null) serviceDate(date),
        if (persons > 0) '$persons person${persons == 1 ? '' : 's'}',
      ]),
      // Owner rule (corrected 19 Dec): transport has no per-person
      // rate. The rate is per vehicle for the route — 2, 3 or 4
      // people in the vehicle, the rate is the same; a bigger
      // vehicle is a different rate. Persons are information only,
      // never multiplied.
      qty: vehicles < 1 ? 1 : vehicles,
      unitPkr: ratePkr,
    );

/// True for a transport service line (route + vehicle rate).
bool isTransportLine(InvoiceItem item) =>
    item.heading.toLowerCase().contains('transport');

/// A transport line written in the short-lived per-person form
/// (qty = persons, title says "(per person)"). Its total stands;
/// it displays as the vehicle rate it always was in substance.
bool isLegacyPerPersonTransport(InvoiceItem item) =>
    isTransportLine(item) &&
    item.title.toLowerCase().contains('(per person)');

/// Vehicles a transport line is for, from its Vehicles fact; a
/// current line's quantity already is its vehicles.
int vehiclesOnInvoiceLine(InvoiceItem item) {
  for (final d in item.details) {
    if (d.label == 'Vehicles') {
      final n = int.tryParse(d.value.trim());
      if (n != null && n > 0) return n;
    }
  }
  return isLegacyPerPersonTransport(item) ? 1 : (item.qty < 1 ? 1 : item.qty);
}

/// The units a line's cost is entered by: vehicles for transport,
/// persons for every other service.
int costUnitsOnInvoiceLine(InvoiceItem item) =>
    isTransportLine(item) ? vehiclesOnInvoiceLine(item) : personsOnInvoiceLine(item);

/// True for a hotel service line: it carries a stay (check-in and
/// check-out), it says Hotel first, or — a line priced from Service
/// Rates, whose title is the rate's own ("ZZ Test Hotel Quad") and
/// which has no dates — it carries a hotel rate basis, or its Rooms
/// with its Nights. A transfer to a hotel, and a package with the word
/// in its name, are not hotel lines.
bool isHotelLine(InvoiceItem item) {
  if (isTransportLine(item)) return false;
  final labels = {for (final d in item.details) d.label};
  if (labels.containsAll(const {'Check-in', 'Check-out'}) ||
      item.heading.toLowerCase().startsWith('hotel')) {
    return true;
  }
  final basis = _factValue(item, 'Rate basis');
  if (basis != null && hotelModeOfLabel(basis) != null) return true;
  return labels.containsAll(const {'Rooms', 'Nights'});
}

/// The travellers named on a line, in order: the Traveller N facts
/// a service form stored, or the one Passenger of a ticket line.
/// Empty when the line was typed by hand with no names.
List<String> travellerNamesOnInvoiceLine(InvoiceItem item) {
  final named = <(int, String)>[];
  for (final d in item.details) {
    final m = RegExp(r'^Traveller (\d+)$').firstMatch(d.label.trim());
    if (m != null && d.value.trim().isNotEmpty) {
      named.add((int.parse(m.group(1)!), d.value.trim()));
    }
  }
  if (named.isNotEmpty) {
    named.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final n in named) n.$2];
  }
  for (final d in item.details) {
    if (d.label == 'Passenger' && d.value.trim().isNotEmpty) {
      return [d.value.trim()];
    }
  }
  return const [];
}

/// One whole-number fact of a line (Rooms, Nights), 0 when absent.
int _factCount(InvoiceItem item, String label) {
  for (final d in item.details) {
    if (d.label == label) {
      final n = int.tryParse(d.value.trim());
      if (n != null && n > 0) return n;
    }
  }
  return 0;
}

/// The first `N room(s)` or `N night(s)` phrase in the line's words
/// (its Rate, Calculation and Priced facts, then its title), or 0. The
/// number must come first, so "Room type: Quad" never counts.
int _countInWords(InvoiceItem item, String noun) {
  final re = RegExp('(\\d+)\\s*$noun\\b', caseSensitive: false);
  for (final text in [
    for (final label in const ['Rate', 'Calculation', 'Priced'])
      _factValue(item, label) ?? '',
    item.title,
  ]) {
    final m = re.firstMatch(text);
    if (m != null) {
      final n = int.parse(m.group(1)!);
      if (n > 0) return n;
    }
  }
  return 0;
}

/// Rooms a hotel line states: its Rooms fact, else a `N rooms` phrase
/// in its words (a Service Rates line says `SAR 350 × 2 rooms × 6
/// nights`; a hand-typed line may say `2 rooms`); 0 when nowhere.
int roomsStatedOnInvoiceLine(InvoiceItem item) {
  final n = _factCount(item, 'Rooms');
  return n > 0 ? n : _countInWords(item, 'rooms?');
}

/// Rooms a hotel line is for (1 when not stated).
int roomsOnInvoiceLine(InvoiceItem item) {
  final n = roomsStatedOnInvoiceLine(item);
  return n < 1 ? 1 : n;
}

/// Nights a hotel line states: its Nights, else the days between its
/// Check-in and Check-out (a Posting Center line writes only those),
/// else a `N nights` phrase in its words; 0 when nowhere (the costing
/// surfaces then say "Nights not stated (1 used)").
int nightsStatedOnInvoiceLine(InvoiceItem item) {
  final n = _factCount(item, 'Nights');
  if (n > 0) return n;
  DateTime? day(String label) {
    for (final d in item.details) {
      if (d.label != label) continue;
      final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(d.value.trim());
      if (m != null) {
        return DateTime.utc(
            int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
      }
    }
    return null;
  }

  final from = day('Check-in'), to = day('Check-out');
  if (from == null || to == null) return _countInWords(item, 'nights?');
  final days = to.difference(from).inDays;
  return days < 1 ? 1 : days;
}

/// Nights a hotel line is for (1 when not stated).
int nightsOnInvoiceLine(InvoiceItem item) {
  final n = nightsStatedOnInvoiceLine(item);
  return n < 1 ? 1 : n;
}

/// The vehicle working of a transport line:
/// `PKR 20,000 per vehicle × 1 vehicle = PKR 20,000`. A legacy
/// per-person line shows its total as the vehicle rate, unchanged.
String transportCalculation(InvoiceItem item,
    {String currency = 'PKR', num? total, num? unit}) {
  final money = MoneyFormat();
  final lineTotal = money2(total ?? item.totalPkr);
  final vehicles = vehiclesOnInvoiceLine(item);
  final perVehicle = isLegacyPerPersonTransport(item)
      ? money2(lineTotal / vehicles)
      : money2(unit ?? item.unitPkr);
  final product = money2(perVehicle * vehicles);
  final remainder = money2(lineTotal - product);
  final base = '$currency ${money.format(perVehicle)} per vehicle '
      '× $vehicles vehicle${vehicles == 1 ? '' : 's'} '
      '= $currency ${money.format(product)}';
  if (remainder == 0) return base;
  return '$base ${remainder > 0 ? '+' : '−'} rounding '
      '$currency ${money.format(remainder.abs())} '
      '= $currency ${money.format(lineTotal)}';
}

/// A package from the system's own list, per traveller.
InvoiceItem packageLine({
  required String title,
  int nights = 0,
  String makkahHotel = '',
  String madinahHotel = '',
  int travellers = 1,
  String travellerNames = '',
  required num pricePerPersonPkr,
}) =>
    InvoiceItem(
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


/// Persons a service line is for, from what the line itself carries:
/// its Travellers/Guests/Persons fact, its named travellers, or — for
/// a line already priced per person — its quantity. 0 when the line
/// does not say (a hotel with no guest count, a hand-typed line).
int personsOnInvoiceLine(InvoiceItem item) {
  // A by-age line is for its own age group only, though its facts
  // name the whole party: its quantity is its persons.
  if (RegExp(r'\(per (adult|child|infant)\)')
      .hasMatch(item.title.toLowerCase())) {
    return item.qty;
  }
  // An Add entry hotel line counts its party by age — Adults,
  // Children, Infants as separate facts (owner sample, 25 Dec:
  // Adults 4 read as no persons, so the per-person share never
  // showed). Their sum is the party.
  var byAge = 0;
  for (final d in item.details) {
    if ({'Adults', 'Children', 'Infants'}.contains(d.label)) {
      byAge += int.tryParse(d.value.trim()) ?? 0;
    }
  }
  if (byAge > 0) return byAge;
  for (final d in item.details) {
    if (!{'Travellers', 'Guests', 'Persons', 'Passengers'}
        .contains(d.label)) {
      continue;
    }
    final all = RegExp(r'\((\d+) in all\)').firstMatch(d.value);
    if (all != null) return int.parse(all.group(1)!);
    final ages = RegExp(r'(\d+)\s+(?:adults?|children|child|infants?|guests?|travellers?|persons?|passengers?)')
        .allMatches(d.value.toLowerCase())
        .fold<int>(0, (s, m) => s + int.parse(m.group(1)!));
    if (ages > 0) return ages;
    final plain = int.tryParse(d.value.trim());
    if (plain != null && plain > 0) return plain;
    if (d.label == 'Passengers' && d.value.contains(',')) {
      return d.value.split(',').where((x) => x.trim().isNotEmpty).length;
    }
  }
  final named = item.details
      .where((d) => RegExp(r'^Traveller \d+$').hasMatch(d.label))
      .length;
  if (named > 0) return named;
  if (isHotelLine(item)) return _personsInHotelWords(item);
  final head = item.heading.toLowerCase();
  if (head.contains('air ticket')) return 1;
  if (head.contains('visa') ||
      head.contains('package') ||
      item.title.toLowerCase().contains('(per ')) {
    return item.qty;
  }
  return 0;
}

/// The persons of a hotel line that has no fact of them. Its quantity is
/// persons × nights when it is priced per person per night, and the persons
/// when per person for the stay; every other title counts them ("60 guests",
/// "5 pax"). 0 when it does not say: rooms and nights are never persons.
int _personsInHotelWords(InvoiceItem item) {
  final title = item.title.toLowerCase();
  final told =
      RegExp(r'(\d+) (?:guests?|persons?|travellers?|pax)\b').firstMatch(title);
  final said = told == null ? 0 : int.parse(told[1]!);
  if (title.contains('(per person sharing)') ||
      title.contains('(per person per night)')) {
    final nights = nightsStatedOnInvoiceLine(item);
    if (nights < 1) return item.qty;
    return item.qty % nights == 0 ? item.qty ~/ nights : said;
  }
  return title.contains('(per person') ? item.qty : said;
}

/// True when [item]'s unit price already is its per-person price.
bool unitIsPerPerson(InvoiceItem item) {
  final head = item.heading.toLowerCase();
  // Transport is priced per vehicle for the route, never per person.
  if (head.contains('transport')) return false;
  // A hotel priced per person (sharing) says so in its title; a
  // room-based hotel line does not.
  if (head.contains('hotel')) {
    return item.title.toLowerCase().contains('(per person');
  }
  if (head.contains('air ticket') ||
      head.contains('visa') ||
      head.contains('package')) {
    return true;
  }
  if (item.title.toLowerCase().contains('(per person') ||
      item.title.toLowerCase().contains('(per adult') ||
      item.title.toLowerCase().contains('(per child') ||
      item.title.toLowerCase().contains('(per infant')) {
    return true;
  }
  return item.details.any((d) => d.label == 'Persons');
}

/// The per-person working of one service line, per-person rate first:
/// `PKR 37,730 per person × 3 persons = PKR 113,190`. A room-based
/// hotel line keeps its room total; its per-person figure is the
/// share of that total, labelled as such, and any paisa of rounding
/// is shown so the working always lands on the line amount exactly.
String perPersonCalculation(InvoiceItem item,
    {String currency = 'PKR', num? total, num? unit}) {
  // Transport is the one service with no per-person rate: its
  // working is per vehicle for the route.
  if (isTransportLine(item)) {
    return transportCalculation(item,
        currency: currency, total: total, unit: unit);
  }
  final money = MoneyFormat();
  final lineTotal = money2(total ?? item.totalPkr);
  final persons = personsOnInvoiceLine(item);
  // A hotel line priced in a named mode shows that mode's working:
  // sharing per person × persons × nights, room rate × rooms ×
  // nights, or the stay total.
  final basis = item.details
      .where((d) => d.label == 'Rate basis')
      .map((d) => d.value)
      .firstOrNull;
  // The old stored label ("Per person") reads as per person per night. A line
  // that lost its facts says its basis, rooms and nights in its title.
  final typed = isHotelLine(item) && _factsLost(item);
  final hotelMode = typed
      ? hotelModeOfInvoiceLine(item)
      : basis == null
          ? null
          : hotelModeOfLabel(basis);
  final asItStands = '$currency ${money.format(unit ?? item.unitPkr)} × '
      '${item.qty} = $currency ${money.format(lineTotal)}';
  if (hotelMode != null && hotelMode != HotelRateMode.perRoomNight) {
    int fact(String label) =>
        int.tryParse(item.details
                .where((d) => d.label == label)
                .map((d) => d.value.trim())
                .firstOrNull ??
            '') ??
        0;
    final rate = money2(unit ?? item.unitPkr);
    final rooms = typed ? roomsStatedOnInvoiceLine(item) : fact('Rooms');
    final nights = typed ? nightsStatedOnInvoiceLine(item) : fact('Nights');
    // A quantity typed over the words: their sum would not be the line's.
    if (typed &&
        (hotelModeTotal(hotelMode, rate,
                        persons: persons, rooms: rooms, nights: nights) -
                    lineTotal)
                .abs() >=
            0.01) {
      return asItStands;
    }
    return hotelModeCalculation(hotelMode, currency, rate,
        persons: persons, rooms: rooms, nights: nights);
  }
  if (persons <= 0) return asItStands;
  final derived = !unitIsPerPerson(item);
  final perPerson =
      derived ? money2(lineTotal / persons) : money2(unit ?? item.unitPkr);
  final product = money2(perPerson * persons);
  final remainder = money2(lineTotal - product);
  final who = '$persons person${persons == 1 ? '' : 's'}';
  final base = '${derived ? 'Per-person share: ' : ''}'
      '$currency ${money.format(perPerson)} per person × $who '
      '= $currency ${money.format(product)}';
  if (remainder == 0) return base;
  return '$base ${remainder > 0 ? '+' : '−'} rounding '
      '$currency ${money.format(remainder.abs())} '
      '= $currency ${money.format(lineTotal)}';
}
