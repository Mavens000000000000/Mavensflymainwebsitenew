/// What a vendor may read about an entry of theirs.
///
/// A vendor's statement leaves the office: as a PDF, as an Excel file,
/// by email and on WhatsApp. Since 19 December those papers printed the
/// whole invoice line behind each bill, so a supplier could read the
/// customer's name, the booking number, our own selling price and rate,
/// passport numbers and the desk's notes.
///
/// Our screens keep all of that: staff need it. This file writes the
/// words for the paper only, and it works the safe way round. A fact
/// goes out when it is NAMED here; a fact that is added to the console
/// later stays in the house until somebody names it. Words the desk
/// typed go through the filter of vendor_words.dart.
library;

import '../core/utils/format.dart';
import 'airports.dart' show withCityNames;
import 'finance_providers.dart'
    show cosAccountFor, kFxDiffPrefix, statementVoucherLabel;
import 'invoice_service_lines.dart' show costUnitsOnInvoiceLine;
import 'invoice_costs.dart'
    show
        costChoicesForLine,
        costReversalRef,
        costStatementDetails,
        costWorkingWords,
        derivedCostWorking,
        invoiceOfCost,
        isCostWorking,
        kCostServices,
        kPackageParts,
        passengerNamesOnLine;
import 'models/cms_models.dart' show InvoiceDoc, InvoiceItem, ItemDetail;
import 'models/finance_models.dart';
import 'vendor_words.dart';

/// The facts of a service a vendor may read: what, where, when and for
/// whom. In small letters, as they are compared.
const _named = {
  // Who travels.
  'traveller', 'travellers', 'traveller name', 'lead traveller',
  'passenger', 'passengers', 'passenger name', 'guest', 'guests',
  'guest name', 'names', 'pilgrim name', 'lead pilgrim', 'pilgrims',
  'persons', 'people', 'adults', 'children', 'infants', 'group',
  // Visa.
  'visa type', 'visa country', 'country', 'category', 'duration',
  'visa duration', 'application date', 'submitted on', 'submitted',
  'issued on', 'visa issue date', 'visa expiry', 'visa valid until',
  'must enter by', 'visa number', 'visa no.', 'application / visa number',
  'nusuk masar reference',
  // Air ticket.
  'airline', 'route', 'sector', 'from', 'to', 'from (city or code)',
  'to (city or code)', 'trip type', 'flight', 'flight number',
  'return flight number', 'flight date', 'flight time', 'class',
  'cabin', 'fare basis / class', 'baggage', 'baggage allowance', 'pnr',
  'pnr / airline locator', 'ticket no.', 'ticket number',
  'ticket number(s)', 'ticketed on', 'departure', 'departs', 'return',
  'returns', 'arrives (local time)', 'transit / layover',
  // Hotel.
  'hotel', 'hotel name', 'hotels', 'city', 'makkah hotel', 'madinah hotel',
  'nights in makkah', 'nights in madinah', 'check-in', 'check-out',
  'check in', 'check out', 'nights', 'room', 'rooms', 'room type',
  'room category', 'meal plan', 'accommodation', 'confirmation number',
  'hotel confirmation number', 'hotel confirmation no.',
  'hotel confirmation no. (hcn)', 'hcn', 'booking reference',
  // Transport, package, tour, anything else.
  'vehicle', 'vehicles', 'vehicle type', 'vehicle or service',
  'pick-up', 'pickup', 'drop-off', 'pick-up point', 'drop-off point',
  'airport', 'terminal', 'transport', 'package', 'package level',
  'maktab or category', 'destination', 'date', 'service date',
  'travel date', 'departure date', 'return date', 'starts', 'ends',
  'time', 'operator reference', 'supplier reference', 'service',
  'quantity', 'what was booked',
};

/// Labels whose value is a person's name, a list of them, or a count.
final _personLabel = RegExp(
    r'^(?:(?:lead )?(?:traveller|passenger|guest|pilgrim)s?(?: name)?'
    r'(?: \d+)?|names|persons|people|adults|children|infants)$');

final _numbered = RegExp(r'^(traveller|passenger|guest|flight|sector) \d+$');

/// Facts that are a number, a date or a count. They are taken as they
/// stand; every other fact is words somebody typed.
final _exact = RegExp(
    r'\b(?:date|number|no\.|pnr|hcn|reference|flight|group|check|nights|'
    r'vehicles|quantity|time|departs|departure|returns?|arrives|submitted|'
    r'issued|ticketed|valid|expiry|starts|ends|enter)(?![\w])|^rooms?$');

/// True for a fact the paper may carry.
bool vendorMayRead(String label) {
  final l = label.trim().toLowerCase();
  return _named.contains(l) || _numbered.hasMatch(l);
}

const _short = {
  'Passport number': 'Passport',
  'Passenger name': 'Passenger',
  'Hotel confirmation number': 'Confirmation',
  'Hotel confirmation no. (HCN)': 'Confirmation',
};

/// Facts that say what WE sell for. They are on the invoice line, but
/// have no place beside a vendor's cost, on paper or on our screen.
bool _isPriceFact(String label) {
  final l = label.trim().toLowerCase();
  return l.startsWith('priced') ||
      l.startsWith('rupee price') ||
      const {
        'rate', 'rate basis', 'rate of exchange', 'roe', 'discount',
        'additional charges', 'calculation', 'this line', 'sale amount',
        'sale amount (pkr)', 'unit price', 'price', 'total',
      }.contains(l);
}

List<num> _pricesOf(InvoiceItem i) =>
    [i.unitPkr, i.totalPkr, i.unitFx, i.unitFx * i.qty];

/// The travellers a line names, without the record behind the names.
List<String> travellersOf(InvoiceItem item) => {
      for (final d in item.details)
        if (_personLabel.hasMatch(d.label.trim().toLowerCase()))
          ...namesIn(d.value),
    }.toList();

/// What of [item] stays in the house wherever it is typed: the customer of
/// its [invoice] unless he travels himself, our prices, and the facts held
/// back, which the title repeats. In a fact that goes out only the
/// personal numbers are looked for again: a remark "24 Dec" must not cut
/// the day out of the check-in.
({InHouse title, InHouse facts}) _inHouse(
    InvoiceItem item, InvoiceDoc? invoice, int year) {
  final travels = [for (final n in travellersOf(item)) ' ${n.toLowerCase()} '];
  final title = item.title.toLowerCase();
  final pieces = {for (final s in item.title.split(' · ')) s.trim()};
  final named = {
    for (final d in item.details)
      if (vendorMayRead(d.label)) d.value.trim().toLowerCase(),
  };
  bool held(ItemDetail d) {
    final v = d.value.trim();
    if (vendorMayRead(d.label) ||
        v.length < 4 ||
        named.contains(v.toLowerCase()) ||
        // A booking writes these itself, from the words of the title.
        d.label.trim() == 'Details' &&
            v.split(' · ').every((s) => pieces.contains(s.trim()))) {
      return false;
    }
    final l = d.label.toLowerCase();
    // The supplier's name is often the name of the hotel. "Per person" is
    // said by every line; the filter knows those words.
    if (RegExp('supplier|vendor').hasMatch(l) ||
        _isPriceFact(d.label) && !v.contains(RegExp(r'\d'))) {
      return false;
    }
    return RegExp(r'[\d\s]').hasMatch(v) ||
        RegExp('gender|national|customer|agent|driver').hasMatch(l);
  }

  InHouse less(Iterable<ItemDetail> facts, {bool typed = false}) => InHouse(
        typed: typed,
        words: [
          for (final d in facts) d.value,
          if (invoice != null)
            for (final w in [
              invoice.customerName, invoice.agencyName, invoice.payerName,
              invoice.phone, invoice.email, invoice.bookingNumber,
              invoice.quotationNumber, //
            ])
              // A customer "Ali" stays part of the traveller "Ali Raza".
              if (!travels.any((n) => n.contains(' ${w.trim().toLowerCase()} ')))
                w,
        ],
        prices: [
          ..._pricesOf(item),
          if (invoice != null) ...[
            invoice.totalPkr,
            for (final i in invoice.items) ..._pricesOf(i),
          ],
        ],
        person: speaksOfPerson(item.title) ||
            item.details.any((d) =>
                RegExp('passport|gender|birth|national')
                    .hasMatch(d.label.toLowerCase()) ||
                _personLabel.hasMatch(d.label.trim().toLowerCase()) &&
                    speaksOfPerson(d.value)),
        visa: title.contains('visa'),
        ticket: RegExp(r'ticket|flight|\bair\b').hasMatch(title),
        year: year,
      );
  final back = item.details.where(held).toList();
  return (
    title: less(back, typed: true),
    facts: less(back.where((d) =>
        RegExp('passport|cnic|card|birth|phone|mobile|contact')
            .hasMatch(d.label.toLowerCase()))),
  );
}

/// The trip a line stands for, '' for a single service.
String _tripOf(String title) {
  final t = title.toLowerCase();
  if (RegExp('visa|ticket|flight|hotel|transport|ziyarat|transfer')
          .hasMatch(t) &&
      !t.contains('package')) {
    return '';
  }
  return t.contains('hajj')
      ? 'a Hajj package'
      : t.contains('umrah')
          ? 'an Umrah package'
          : t.contains('tour')
              ? 'a tour'
              : t.contains('package')
                  ? 'a package'
                  : '';
}

/// What the supplier of ONE part of a package reads of the line: who
/// travels and when, and the facts of the part itself.
final _whoAndWhen = RegExp(r'^(?:travel date|departure date|departure|departs|'
    r'return date|returns?|starts|ends|date|group)$');
final _ofPart = {
  'visas': RegExp('visa|country|duration|application|submitted|issued|'
      'nusuk|enter by|flight date'),
  'hotels': RegExp('hotel|city|check|nights|room|meal|confirmation|hcn|'
      'accommodation'),
  'transport': RegExp('route|sector|vehicle|pick|drop|airport|terminal|'
      'flight|time'),
  'ticketing': RegExp('airline|route|sector|trip|flight|class|cabin|fare|'
      'baggage|pnr|ticket|transit|arrives'),
};

/// The fact that names a hotel of a trip.
final _hotelName = RegExp(r'^(?:hotels?|hotel name|makkah hotel|madinah hotel|'
    r'accommodation|nights in \w+)$');

/// Two hotels on one trip: nothing says which of them the supplier is,
/// and one does not read the other's name.
bool _oneHotel(InvoiceItem item) {
  final hotels = [
    for (final d in item.details)
      if (_hotelName.hasMatch(d.label.trim().toLowerCase()) &&
          !d.label.toLowerCase().startsWith('nights'))
        d.value,
  ];
  return hotels.length == 1 &&
      hotels.single
              .split(RegExp(r'[,;/&+\n]'))
              .where((s) => !RegExp(r'^\s*(?:\d+ \w+)?\s*$').hasMatch(s))
              .length ==
          1;
}

/// The console writes some titles itself, as "Visa: Ali Raza, ZZ1000001,
/// Pakistani, …" (Posting Center) or "Hotel: Sample Inn (Makkah) - …" (a
/// quotation). The facts stand under it by name, so of the title only
/// the word before the colon is taken. A bill whose line is gone
/// ([sure] is false) has no facts to name: there too.
String _titleLabel(InvoiceItem item, bool sure) {
  final at = item.title.indexOf(': ');
  if (at < 1) return '';
  final label = item.title.substring(0, at).trim();
  if (label.length > 40 || label.contains(RegExp(r'\d|·|—'))) return '';
  final values = item.title.substring(at + 2).trim().toLowerCase();
  final first = item.details.isEmpty
      ? ''
      : item.details.first.value.trim().toLowerCase();
  return !sure || (first.isNotEmpty && values.startsWith(first)) ? label : '';
}

String _fact(ItemDetail d, InHouse h) {
  final l = d.label.trim().toLowerCase();
  if (_personLabel.hasMatch(l)) return vendorNames(d.value, h);
  return vendorWords(d.value.replaceAll(RegExp(r'\s*\n\s*'), ', '), h,
      exact: _exact.hasMatch(l));
}

Set<String> _wordsOf(String s) => {
      for (final w in s
          .toLowerCase()
          .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)))
        if (w.isNotEmpty) w,
    };

/// True when [heading] already says [value], as whole words. A bare
/// number never counts: "2" also stands in "2 rooms" and in a date.
bool _says(String heading, String value) =>
    !RegExp(r'^\d+$').hasMatch(value) &&
    RegExp('(?<![\\p{L}\\p{N}])${RegExp.escape(value)}(?![\\p{L}\\p{N}])',
            caseSensitive: false, unicode: true)
        .hasMatch(heading);

/// One service line as the vendor reads it: the service, then its facts,
/// in the form the statement lays out. [service] is what the bill was
/// entered for, [year] the year of the bill.
String vendorServiceLine(InvoiceItem item,
    {InvoiceDoc? invoice,
    String service = '',
    int year = 0,
    bool sure = true}) {
  final h = _inHouse(item, invoice, year);
  final label = _titleLabel(item, sure);
  final trip = _tripOf(item.heading);
  // A trip is bought part by part, each part from its own supplier. The
  // cost window offers the parts unless the title names one service.
  final part = kPackageParts.contains(service) &&
      (trip.isNotEmpty || label.isEmpty) &&
      costChoicesForLine(item.title, fallback: invoice?.dept ?? '').package;
  // With a hotel's name in its title a trip can only be entered as Hotel.
  final forced = !part && trip.isNotEmpty && kPackageParts.contains(service);
  final hotels = !(part || forced) || _oneHotel(item);
  bool isMine(String label) {
    final l = label.trim().toLowerCase();
    if (_hotelName.hasMatch(l) && !hotels) return false;
    return !part ||
        _personLabel.hasMatch(l) ||
        _whoAndWhen.hasMatch(l) ||
        _ofPart[service]!.hasMatch(l);
  }

  final said = <String>{};
  final facts = [
    for (final d in item.details)
      if (vendorMayRead(d.label) && isMine(d.label))
        if (_fact(d, h.facts) case final String v
            // One number under two names is said once.
            when v.isNotEmpty && (v.length < 6 || said.add(v)))
          (label: _short[d.label] ?? d.label, value: withCityNames(v)),
  ];
  var name = label.isEmpty ? vendorWords(item.cleanHeading, h.title) : label;
  if (part) {
    name = '${kCostServices[service]}'
        '${trip.isEmpty ? '' : ', part of $trip'}';
  }
  if (name.isEmpty) name = kCostServices[service] ?? 'Service';

  // The wording of the title no fact says: a hand-typed line has only
  // that.
  final known = {
    ..._wordsOf(name),
    for (final f in facts) ..._wordsOf('${f.label} ${f.value}'),
    'then', 'to', 'and', 'of', 'the', 'for', //
  };
  final entered = [
    if (part ? trip.isEmpty : !forced)
      for (final s in item.title.split(' · ').skip(part ? 0 : 1))
        if (vendorWords(s, h.title) case final String p
            when p.isNotEmpty && !_wordsOf(p).every(known.contains))
          withCityNames(p),
  ];
  // A hotel's quantity is its rooms times its nights, or its guests times
  // its nights: no number a hotel knows. It reads the rooms and nights.
  final hotel = service == 'hotels' || name.toLowerCase().contains('hotel');
  final stay = !hotel || facts.any((f) => f.label == 'Nights')
      ? null
      : RegExp(r'\d+ rooms? × \d+ nights?').firstMatch(
          [for (final d in item.details) d.value].join('\n'));
  return _lay(
    item,
    name,
    [
      if (item.details.isEmpty)
        ...entered
      else if (entered.isNotEmpty)
        'Details: ${entered.join(' · ')}',
      if (stay != null) stay[0]!,
      for (final f in facts)
        if (!_says(name, f.value)) '${f.label}: ${f.value}',
    ],
    count: !part && !hotel,
  );
}

/// The same line on our own screen: everything the invoice says, less
/// what we sell for. [names] are the passengers the line is for
/// (`passengerNamesOnLine`, 22 Dec): the ones its heading does not say
/// stand right after it, and a fact that only repeats one of them is
/// not said twice.
String vendorScreenLine(InvoiceItem item, {List<String> names = const []}) {
  final prices = _pricesOf(item);
  final name = _withoutPrice(item.cleanHeading, prices);
  final said = name.toLowerCase();
  final more = <String>[];
  for (final n in names) {
    final t = n.trim();
    if (t.isNotEmpty && !said.contains(t.toLowerCase()) && !more.contains(t)) {
      more.add(t);
    }
  }
  final head = name.isEmpty ? 'Service' : name;
  final entered = [
    for (final s in item.details.isEmpty
        ? item.title.split(' · ').skip(1)
        : item.enteredDetailSegments)
      if (_screenPiece(s, prices) case final String p when p.isNotEmpty)
        withCityNames(p),
  ];
  return _lay(item, more.isEmpty ? head : '$head — ${more.join(', ')}', [
    if (item.details.isEmpty)
      ...entered
    else if (entered.isNotEmpty)
      'Details: ${entered.join(' · ')}',
    for (final (l, v) in _screenFacts(item, item.cleanDetails))
      if (!more.contains(v.trim())) '${_short[l] ?? l}: $v',
  ]);
}

/// Words of a title on our own screen: an amount in them is what we sell
/// for, and so is a bare number that equals the price of the line.
String _withoutPrice(String s, Iterable<num> prices) =>
    withoutThesePrices(withoutAmounts(s), prices).trim();

String _screenPiece(String piece, Iterable<num> prices) {
  final s = _withoutPrice(piece, prices);
  return speaksOfPrice(s) ? '' : s;
}

/// Every fact but our price. An amount in another fact ("Extra bed SAR
/// 50 at the desk") stays, unless it is what the line itself is sold for.
List<(String, String)> _screenFacts(
        InvoiceItem item, List<ItemDetail> details) =>
    [
      for (final d in details)
        if (!_isPriceFact(d.label))
          if (withoutThesePrices(d.value, _pricesOf(item)).trim()
              case final String v when v.isNotEmpty)
            (d.label, withCityNames(v)),
    ];

/// The rows of a vendor bill's OWN voucher (owner, 19 Dec): the service
/// line in full, passengers and every fact, at the vendor's cost. Only
/// what we sell for is not on it.
List<String> vendorVoucherRows(InvoiceItem item) {
  final prices = _pricesOf(item);
  final pieces = [
    for (final s in item.title.split(' · '))
      if (_screenPiece(s, prices) case final String p when p.isNotEmpty) p,
  ];
  final entered = [
    for (final s in item.details.isEmpty
        ? const <String>[]
        : item.enteredDetailSegments)
      if (_screenPiece(s, prices) case final String p when p.isNotEmpty)
        withCityNames(p),
  ];
  return [
    pieces.isEmpty ? withoutAmounts(item.heading) : pieces.join(' · '),
    if (entered.isNotEmpty) '   Details: ${entered.join(' · ')}',
    if (item.details.isEmpty)
      for (final p in pieces.skip(1)) '   ${withCityNames(p)}',
    for (final (l, v) in _screenFacts(item, item.details)) '   $l: $v',
  ];
}

String _lay(InvoiceItem item, String name, List<String> facts,
    {bool count = true}) {
  // A legacy per-person transport line's qty is its persons, not its
  // vehicles, so it is not said as "3 × Transport".
  final perPerson = name.toLowerCase().contains('transport') &&
      item.title.toLowerCase().contains('(per person)');
  final head =
      '${count && item.qty > 1 && !perPerson ? '${item.qty} × ' : ''}$name';
  if (facts.isEmpty) return head;
  final all = facts.join(' · ');
  return head.length + all.length <= 78 ? '$head · $all' : '$head\n   $all';
}

/// True for a cost bill (or its reversal) raised for an invoice line.
bool isCostEntry(FinTxn t) =>
    t.refNo.contains('-COST-') || t.description.contains('Cost of invoice ');

/// The service a cost entry is for: the cost account of the bill, on the
/// other side in its reversal. '' when it is none of ours.
String _serviceOf(FinTxn t) => kCostServices.keys.firstWhere(
    (s) =>
        cosAccountFor(s) == t.debitAccountId ||
        cosAccountFor(s) == t.creditAccountId,
    orElse: () => '');

/// A cost bill's note, taken apart. Three hands write one:
///   the console     Cost of invoice N — Visa — VENDOR — Line 1: TITLE —
///                   WORKING — notes
///   Posting Center  Cost of invoice N — Line 1: TITLE — VENDOR — WORKING —
///                   Bill X
///   its correction  Cost of invoice N — TITLE — VENDOR — WORKING — Bill X
/// A title can hold " — " itself ("Umrah visa — Ali Raza"), so it ends
/// where the working begins. Without a working nothing says where it
/// ends ([open]); only its first words are sure then.
typedef _Title = ({int line, String text, bool open, int from, int to});

class _Note {
  _Note(FinTxn t) : parts = t.description.split(' — ') {
    final start = parts.indexWhere((p) => p.startsWith('Cost of invoice ')) + 1;
    if (start < 1) return;
    final work = parts.lastIndexWhere(isCostWorking);
    console = start < parts.length && kCostServices.containsValue(parts[start]);
    final tag = RegExp(r'^Line (\d+): ');
    final tags = [
      for (var i = start; i < parts.length; i++)
        if (tag.hasMatch(parts[i])) i,
    ];
    // The vendor stands before the working unless the console wrote it.
    final end = work < 0 ? -1 : work - (console ? 0 : 1);
    if (tags.isEmpty && !console && end > start) {
      _add(0, start, end, open: false);
    }
    for (final (n, at) in tags.indexed) {
      final next = n + 1 < tags.length ? tags[n + 1] : end;
      _add(int.parse(tag.firstMatch(parts[at])![1]!), at,
          next > at ? next : parts.length,
          open: next <= at);
    }
    final last = titles.isEmpty
        ? start + (console ? 2 : 0)
        : titles.last.open
            ? titles.last.from + 1
            : titles.last.to;
    notes = [
      for (var i = work < 0 ? last : work + 1; i < parts.length; i++) parts[i],
    ];
  }

  final List<String> parts;

  /// True when the console wrote the note (the service stands before the
  /// vendor); the Posting Center's and a correction's notes are otherwise.
  bool console = false;

  /// The lines of the invoice the bill names, line 0 when it gives no
  /// number.
  final titles = <_Title>[];

  /// What the desk wrote behind the working.
  List<String> notes = const [];

  /// Taken apart once: on a group's invoice every bill asks for all.
  static final _read = Expando<_Note>();
  static _Note of(FinTxn t) => _read[t] ??= _Note(t);

  void _add(int line, int from, int to, {required bool open}) => titles.add((
        line: line,
        text: parts
            .sublist(from, to)
            .join(' — ')
            .replaceFirst(RegExp(r'^Line \d+: '), ''),
        open: open,
        from: from,
        to: to,
      ));
}

/// A line a cost was entered for. [sure] is false when the invoice no
/// longer says which line that is: then it holds only the bill's own
/// words, and nobody else's traveller.
typedef BilledLine = ({InvoiceItem item, bool sure});

/// The lines of [invoice] that the cost [t] was entered for.
///
/// The bill names its line by number and by title. The number alone is
/// not enough: once a line has been taken off the invoice, the numbers
/// after it point at somebody else's service. Nor is a title that says
/// only "Visa · Umrah Visa · 15 Days" when two families have it: [costs],
/// the cost entries of the invoice, tell how many bills claim it, and a
/// bill since 22 December keeps the travellers it was entered for.
///
/// One reading for the vendor's paper, our own screen and the bill's own
/// voucher.
List<BilledLine> billedLinesOf(FinTxn t, InvoiceDoc? invoice,
    {Iterable<FinTxn> costs = const []}) => [
      for (final said in _Note.of(t).titles)
        switch (_lineOf(t, said, invoice?.items ?? const [], costs)) {
          final InvoiceItem i => (item: i, sure: true),
          null => (
              item: InvoiceItem(
                title: said.open ? said.text.split(' — ').first : said.text,
                unitPkr: 0,
                details: [
                  if (t.billedFor.isNotEmpty)
                    ItemDetail('Travellers', t.billedFor),
                ],
              ),
              sure: false,
            ),
        },
    ];

List<InvoiceItem> billedLines(FinTxn t, InvoiceDoc? invoice,
        {Iterable<FinTxn> costs = const []}) =>
    [for (final l in billedLinesOf(t, invoice, costs: costs)) l.item];

/// The first word of a title: "Hotel", "Umrah visa".
String _kind(String title) =>
    title.split(RegExp(r' · | — |: ')).first.trim().toLowerCase();

/// What tells a line from others of its kind: the hotel, the traveller,
/// the route. '' when the title only names the sort of service.
String _own(String title) {
  final pieces = title.split(RegExp(r' · | — '));
  if (pieces.length < 2) return '';
  final own = pieces[1].trim().toLowerCase();
  return _wordsOf(own).any(_tells) ? own : '';
}

/// Words that say only the sort of a service, never which one.
const _sort = {
  'umrah', 'hajj', 'visa', 'visit', 'work', 'family', 'business',
  'student', 'tourist', 'transit', 'package', 'adult', 'adults', 'child',
  'children', 'infant', 'infants', 'day', 'days', 'night', 'nights', //
  'single', 'multiple', 'entry', 'saudi', 'arabia', 'uae', 'dubai',
};

bool _tells(String w) => !_sort.contains(w) && !RegExp(r'^\d+$').hasMatch(w);

/// True when two names of a hotel, a traveller or a route are one: the
/// same, or one the start of the other ("sample inn" and "sample inn
/// makkah"). "sample traveller one" and "sample traveller nine" are two,
/// and so are "sample inn makkah" and "other inn makkah".
bool _sameOwn(String a, String b) =>
    a.isNotEmpty &&
    b.isNotEmpty &&
    (a == b || a.startsWith('$b ') || b.startsWith('$a '));

/// The persons a title says are paid for: "3 adults + infant" pays for
/// three, the infant travels free; "2 adults, 1 child" for three. Null
/// when the title gives no count.
int? _payingIn(String title) {
  final low = title.toLowerCase();
  final adults = RegExp(r'(\d+)\s*adults?\b').firstMatch(low);
  if (adults == null) return null;
  final children = RegExp(r'(\d+)\s*child(?:ren)?\b').firstMatch(low);
  return int.parse(adults[1]!) + int.parse(children?[1] ?? '0');
}

InvoiceItem? _lineOf(
    FinTxn t, _Title said, List<InvoiceItem> items, Iterable<FinTxn> costs) {
  final at = said.line >= 1 && said.line <= items.length
      ? items[said.line - 1]
      : null;
  bool reads(InvoiceItem i) =>
      i.title.isNotEmpty &&
      (i.title == said.text ||
          said.open && said.text.startsWith('${i.title} — '));
  if (t.billedFor.isNotEmpty) {
    final who = {for (final n in t.billedFor.split(', ')) n.toLowerCase()};
    final mine = [
      for (final i in items)
        if (_kind(i.title) == _kind(said.text) &&
            travellersOf(i).any((n) => who.contains(n.toLowerCase())))
          i,
    ];
    final same = mine.where(reads).toList();
    if (same.length == 1) return same.single;
    if (mine.length == 1) return mine.single;
    return mine.contains(at) ? at : null;
  }
  // The longest title wins: "Umrah Visa" also begins "Umrah Visa — Test
  // Traveller", and is another line.
  final same = items.where(reads).toList();
  if (same.isNotEmpty) {
    final longest = same
        .map((i) => i.title.length)
        .reduce((a, b) => a > b ? a : b);
    same.removeWhere((i) => i.title.length < longest);
    if (_claims(t, said, costs) > same.length) return null;
    // One bill for several lines of the same words ("Line 1: Visa · Umrah
    // Visa — Line 2: Visa · Umrah Visa — PKR 10,000 per person × 4
    // persons"): its count is the lines' together.
    final named =
        _Note.of(t).titles.where((x) => x.text == said.text).length;
    final together =
        named > 1 && named == same.length ? same : const <InvoiceItem>[];
    // "Visa · Umrah Visa · 15 Days" is another family's as well; a title
    // that names its traveller finds its line wherever it stands now.
    if (at != null && same.contains(at)) {
      return _namesNoOther(at) || _sameSize(t, at, together: together)
          ? at
          : null;
    }
    return same.length == 1 && _namesNoOther(same.single) ? same.single : null;
  }
  // The title was corrected after the cost was entered: still this line
  // when it names the same hotel, traveller or route ("Sample Inn" was
  // completed to "Sample Inn Makkah").
  final own = _own(said.text);
  if (at == null || own.isEmpty) return null;
  return _kind(at.title) == _kind(said.text) &&
          _sameOwn(_own(at.title), own) &&
          (_namesNoOther(at) || _sameSize(t, at)) &&
          !_standing(t, costs)
              .any((c) => _Note.of(c).titles.any((x) => x.text == at.title))
      ? at
      : null;
}

/// True when the title of [i] names a traveller of it, or when it has none
/// that could be another customer's.
bool _namesNoOther(InvoiceItem i) {
  final who = travellersOf(i);
  final title = i.title.toLowerCase();
  return who.isEmpty || who.any((n) => title.contains(n.toLowerCase()));
}

/// False when the cost was worked out for more or fewer persons than [i]
/// has: then it is another family's line with the same wording. The
/// persons the title says are paid for count too ("3 adults + infant":
/// the infant travels free), and, for one bill of several lines of the
/// same words, the lines [together].
bool _sameSize(FinTxn t, InvoiceItem i,
    {Iterable<InvoiceItem> together = const []}) {
  final n = RegExp(r' per (?:person|vehicle) × (\d+) ')
      .firstMatch(costWorkingWords(t))?[1];
  if (n == null) return true;
  // The Posting Center writes "× 1 person" for every cost, whatever the
  // line's persons: it says nothing of the size. The console's count is
  // real.
  if (n == '1' && !_Note.of(t).console) return true;
  final count = int.parse(n);
  int units(InvoiceItem x) {
    final u = costUnitsOnInvoiceLine(x);
    return u < 1 ? 1 : u;
  }

  if (count == units(i) || count == _payingIn(i.title)) return true;
  return together.length > 1 &&
      count == together.fold<int>(0, (s, x) => s + units(x));
}

/// The bills of the same service that still stand, without [t] itself.
Iterable<FinTxn> _standing(FinTxn t, Iterable<FinTxn> costs) {
  final reversed = {
    for (final c in costs)
      if (c.refNo.endsWith('-REV') && !c.voided) c.refNo,
  };
  return costs.where((c) =>
      c.voucher == VoucherType.bill &&
      !c.voided &&
      c.refNo != t.refNo &&
      costReversalRef(c.refNo) != t.refNo &&
      !reversed.contains(costReversalRef(c.refNo)) &&
      _serviceOf(c) == _serviceOf(t));
}

/// How many bills say they are for a line with this title. A bill that
/// was changed shares the claim of the one that took its place.
int _claims(FinTxn t, _Title said, Iterable<FinTxn> costs) {
  final others = [
    for (final c in _standing(t, costs))
      for (final x in _Note.of(c).titles)
        if (x.text == said.text) x.line,
  ];
  final stands = t.voucher == VoucherType.bill &&
      !t.voided &&
      !costs.any((c) => c.refNo == costReversalRef(t.refNo) && !c.voided);
  return others.length + (!stands && others.contains(said.line) ? 0 : 1);
}

/// A cost entry's own note for its voucher and our screen: the same
/// words, less an amount of OURS that stands in the title of the invoice
/// line. The vendor's working and the desk's own words stay. With its
/// invoice among [docs] a price is known by its value too.
String costNarration(FinTxn t, {Iterable<InvoiceDoc> docs = const []}) {
  if (!isCostEntry(t)) return t.description;
  final note = _Note.of(t);
  final prices = [
    for (final i in invoiceOfCost(t, docs)?.items ?? const <InvoiceItem>[])
      ..._pricesOf(i),
  ];
  bool inTitle(int i) => note.titles.any((x) => i >= x.from && i < x.to);
  return [
    for (final (i, part) in note.parts.indexed)
      if (!inTitle(i))
        part
      else if ([
        for (final (n, s) in part.split(' · ').indexed)
          if ((n == 0 ? _withoutPrice(s, prices) : _screenPiece(s, prices))
              case final String p when p.isNotEmpty)
            p,
      ].join(' · ')
          case final String kept when kept.isNotEmpty)
        kept,
  ].join(' — ');
}

/// The books as a vendor's account reads them: the invoice a cost stands
/// on, and the other costs on that invoice. Built once for an account,
/// for every line of it asks, and used by every screen, paper and file
/// of one, so that they cannot say different things.
class VendorBook {
  VendorBook(Iterable<InvoiceDoc> docs, Iterable<FinTxn> txns,
      {this.parties = const []})
      : _docs = [for (final d in docs) if (d.kind == 'invoice') d] {
    for (final d in _docs) {
      _byId[d.id] = d;
      if (d.number.isNotEmpty) _byNumber[d.number] ??= d;
    }
    for (final t in txns) {
      if (!isCostEntry(t)) continue;
      (_costs[_key(t)] ??= []).add(t);
    }
  }

  final Iterable<Party> parties;
  final List<InvoiceDoc> _docs;
  final _byId = <String, InvoiceDoc>{};
  final _byNumber = <String, InvoiceDoc>{};
  final _costs = <String, List<FinTxn>>{};

  static String _numberOf(FinTxn t) => t.refNo.split('-COST-').first;
  String _key(FinTxn t) => invoiceOf(t)?.number ?? _numberOf(t);

  /// By its id first: a posting moved to another account keeps the
  /// reference of the invoice it was first on.
  InvoiceDoc? invoiceOf(FinTxn t) =>
      isCostEntry(t) ? _byId[t.invoiceId ?? ''] ?? _byNumber[_numberOf(t)] : null;

  /// The names of the customers and agents we sell to.
  late final Set<String> _ourNames = {
    for (final p in parties)
      if (p.type != 'vendor') p.name.trim(),
    for (final d in _docs) ...[d.customerName.trim(), d.agencyName.trim()],
  }..remove('');

  /// Our own screen: the note of an entry.
  String narration(FinTxn t) =>
      costNarration(t, docs: [if (invoiceOf(t) case final InvoiceDoc d) d]);

  /// Our own screen: the service of a cost entry, whole.
  List<String> screenWords(FinTxn t) => costStatementDetails(
      t, [if (invoiceOf(t) case final InvoiceDoc d) d],
      costs: _costs[_key(t)] ?? const []);

  /// Our own screen's Passenger column of a cost entry: the travellers
  /// of the lines the bill was entered for, read as the details are
  /// (`billedLines`), never by the line's number alone — once a line was
  /// taken off the invoice the number points at another family.
  String passengers(FinTxn t) {
    if (!isCostEntry(t)) return '';
    final names = <String>[];
    void add(String n) {
      final name = n.trim();
      if (name.isNotEmpty && !names.contains(name)) names.add(name);
    }

    final invoice = invoiceOf(t);
    final lines = billedLinesOf(t, invoice, costs: _costs[_key(t)] ?? const []);
    if (lines.isEmpty) {
      // A bill against the invoice as a whole: everybody on it.
      for (final i in invoice?.items ?? const <InvoiceItem>[]) {
        passengerNamesOnLine(i).forEach(add);
      }
    }
    for (final l in lines) {
      if (l.sure) {
        passengerNamesOnLine(l.item).forEach(add);
      } else {
        t.billedFor.split(', ').forEach(add);
      }
    }
    return names.join(', ');
  }

  /// The paper that leaves the office.
  String paperWords(Party vendor, FinTxn t) => vendorPaperDetails(
        t,
        voucherLabel: statementVoucherLabel(vendor, t),
        invoice: invoiceOf(t),
        costs: _costs[_key(t)] ?? const [],
        vendor: vendor.name,
        ourNames: _ourNames,
      );
}

/// The words of [t] on a paper the vendor receives, in the form of the
/// statement's own details: the first line is the entry, the lines after
/// it the service.
///
/// [costs] are the cost entries of the invoice, [vendor] the name of the
/// account, [ourNames] the customers and agents of ours, whose names
/// are taken out of a bill typed by hand.
String vendorPaperDetails(
  FinTxn t, {
  required String voucherLabel,
  InvoiceDoc? invoice,
  Iterable<FinTxn> costs = const [],
  String vendor = '',
  Iterable<String> ourNames = const [],
}) {
  if (!isCostEntry(t)) {
    return switch (t.voucher) {
      VoucherType.bill => _typedBill(t, voucherLabel, vendor, ourNames),
      VoucherType.payment ||
      VoucherType.receipt =>
        _payment(t, voucherLabel, vendor, ourNames),
      _ => _journal(t, voucherLabel),
    };
  }
  final reversal = t.refNo.endsWith('-REV');
  final number = invoice?.number ??
      RegExp(r'Cost of invoice (\S+)').firstMatch(t.description)?.group(1) ??
      t.refNo.split('-COST-').first;
  final service = _serviceOf(t);
  final lines = billedLinesOf(t, invoice, costs: costs);
  // Without a working on the bill (a Posting Center bill, an old total)
  // the vendor reads the per-person figure our own screen derives, once
  // every line it stands on is sure.
  final working = costWorkingWords(t).isNotEmpty
      ? costWorkingWords(t)
      : lines.isNotEmpty && lines.every((l) => l.sure)
          ? derivedCostWorking(t, [for (final l in lines) l.item])
          : '';
  final bill = _billNumber(t, invoice, lines);
  return [
    voucherLabel,
    if (reversal) 'Reversal of ${t.refNo.substring(0, t.refNo.length - 4)}',
    if (number.isNotEmpty) 'Against invoice $number',
    for (final l in lines)
      vendorServiceLine(l.item,
          invoice: invoice,
          service: service,
          year: t.date.year,
          sure: l.sure),
    // A cost against the invoice as a whole names its service only.
    if (lines.isEmpty && service.isNotEmpty) kCostServices[service]!,
    if (working.isNotEmpty) 'Cost: $working',
    if (bill.isNotEmpty) bill,
  ].join('\n');
}

/// The vendor's own bill number, when the desk wrote it in the note:
/// "4521", "INV-4521", "Bill ZED-889, customer …". The code and nothing
/// else: the rest of the note is ours.
String _billNumber(FinTxn t, InvoiceDoc? invoice, List<BilledLine> lines) {
  final prices = InHouse(prices: [
    if (invoice != null) ...[
      invoice.totalPkr,
      for (final i in invoice.items) ..._pricesOf(i),
    ],
  ]);
  bool ours(String code) =>
      code.toUpperCase().startsWith('MF-') ||
      prices.isOurPrice(code) ||
      withoutAmounts(code) != code;
  final note = _Note.of(t);
  var behind = note.notes;
  var sure = true;
  if (note.titles.isNotEmpty && note.titles.last.open) {
    // Without a working the note begins where the line's title ends.
    final said = note.titles.last.text, own = lines.last.item.title;
    sure = lines.last.sure && (said == own || said.startsWith('$own — '));
    if (sure) behind = said.substring(own.length).split(' — ');
  }
  for (final n in behind) {
    final pieces = [for (final s in n.split(' · ')) s.trim()];
    for (final s in pieces) {
      if (sure &&
          RegExp(r'^(?=.*\d)[A-Za-z\d][\w/-]*$').hasMatch(s) &&
          withoutPassports(s, bare: true) == s &&
          !RegExp(r'^(?:0|92)?3\d{9}$').hasMatch(s) &&
          !ours(s)) {
        // Behind our booking number stands the supplier's reference.
        return '${pieces.length == 1 ? 'Bill' : 'Ref'} $s';
      }
    }
    final m = RegExp(
            r'\b(bill|invoice|inv|ref(?:erence)?)\b'
            r'(\.?\s*(?:nos?\b\.?|numbers?\b|#)?\s*[:.#/-]?\s*)'
            r'([A-Za-z]{0,6}[-/]?\d[\w/-]*)(?![\w/-]|[.,]\d)',
            caseSensitive: false)
        .firstMatch(n);
    if (m == null || ours(m[3]!)) continue;
    // "INV-4521" is the number as the vendor writes it.
    final code = m[2] == '-' || m[2] == '/' ? m[0]! : m[3]!;
    return '${m[1]!.toLowerCase().startsWith('ref') ? 'Ref' : 'Bill'} $code';
  }
  return '';
}

/// The reference behind "Ref": the first word with a number in it, and a
/// word like "cheque" before it. A name typed after it stays here.
String _refOf(String text) {
  final m = RegExp(
          r'\bRef(?:erence)?\b[:.]?\s*((?:(?:cheque|chq|ibft|online|no\.?)\s+)*'
          r'(?:[A-Z]{1,3} )?[A-Za-z]*[-/]?\d[\w/-]*)')
      .allMatches(text)
      .lastOrNull;
  final code = m?[1] ?? '';
  return code.isEmpty || code.toUpperCase().startsWith('MF-BKG')
      ? ''
      : 'Ref: $code';
}

/// A payment to the vendor, or money back from him: which bill, how
/// much, how and under what reference. The remark typed with it is ours.
String _payment(
    FinTxn t, String label, String vendor, Iterable<String> ourNames) {
  final money = MoneyFormat();
  String amount(String s) =>
      money.format(num.tryParse(s.replaceAll(',', '')) ?? 0);
  var head = '';
  final said = <String>[];
  for (final p in t.description.split(' · ').map((s) => s.trim())) {
    if (RegExp(r'^Payment to (.+) against ([A-Z]{2}[\w/-]*\d)$').firstMatch(p)
        case final RegExpMatch m when head.isEmpty) {
      final to = m[1]!.toLowerCase() == vendor.trim().toLowerCase();
      head = 'Payment${to ? ' to ${m[1]}' : ''} against ${m[2]}';
    } else if (RegExp(r'^([A-Z]{3}) ([\d.,]+) at ROE ([\d.]+)$').firstMatch(p)
        case final RegExpMatch m) {
      said.add('${m[1]} ${amount(m[2]!)} at ${amount(m[3]!)}');
    } else if (RegExp(r'^([A-Z]{3}) ([\d.,]+) still outstanding$').firstMatch(p)
        case final RegExpMatch m) {
      said.add('${m[1]} ${amount(m[2]!)} still outstanding');
    } else if (p == 'settled' || _isMethod(p, ourNames)) {
      said.add(p);
    } else if (p.startsWith(RegExp(r'Ref(?:erence)?\b'))) {
      if (_refOf(p) case final String r when r.isNotEmpty) said.add(r);
    }
  }
  final rest = {...said}.join(' · ');
  if (head.isNotEmpty) return [head, if (rest.isNotEmpty) rest].join(' · ');
  return [label, if (rest.isNotEmpty) rest].join('\n');
}

/// `via …`: how the vendor was paid, whatever the words (Bank transfer,
/// JazzCash, a bank's name), as long as they hold no number (an
/// account or a cheque number is ours) and none of our customers' names.
bool _isMethod(String p, Iterable<String> ourNames) {
  if (!RegExp(r'^via \S', caseSensitive: false).hasMatch(p)) return false;
  if (RegExp(r'\d').hasMatch(p)) return false;
  final low = p.toLowerCase();
  return !ourNames.any(
      (n) => n.trim().isNotEmpty && low.contains(n.trim().toLowerCase()));
}

/// A journal on the vendor's account: its kind, its number and its
/// reference. What was typed as the reason is ours.
String _journal(FinTxn t, String label) {
  final d = t.description;
  final fx = RegExp(r'^Exchange (?:gain|loss)').hasMatch(d) ||
      t.refNo.startsWith(kFxDiffPrefix);
  if (fx) {
    // The rupee balance moves by it, so it stands on the statement. That
    // it was our gain or loss, and at which rates, does not.
    final pay = RegExp(r' on (MF-[A-Z]+-[\w-]+)').firstMatch(d)?[1];
    final days =
        RegExp(r'(\d{4}-\d\d-\d\d) to (\d{4}-\d\d-\d\d)').firstMatch(d)?[0];
    return 'Exchange rate difference'
        '${pay != null ? ' on payment $pay' : days != null ? ', $days' : ''}';
  }
  final note = RegExp(r'^(?:Credit|Debit) note \S+').firstMatch(d)?[0];
  final ref = _refOf(d.replaceAll(' — (compound', ' · (compound'));
  return [note ?? label, if (ref.isNotEmpty) ref].join('\n');
}

/// A bill typed by hand, or posted from a hotel request: what was typed
/// for the service, less our customers, our numbers and every amount
/// (the entry's own stands beside it).
String _typedBill(
    FinTxn t, String label, String vendor, Iterable<String> ourNames) {
  final d = t.description.trim();
  final desk = RegExp(r' — (MF-REQ-[\w-]+) \(([^()]*)\)'
          r'(?: — ([A-Z]{3}) ([\d.]+)(?: @ ([\d.]+))?)?$')
      .firstMatch(d);
  final money = MoneyFormat();
  String amount(String s) => money.format(num.tryParse(s) ?? 0);
  final low = d.toLowerCase();
  final h = InHouse(
    words: [
      for (final n in ourNames)
        if (low.contains(n.toLowerCase()) &&
            n.toLowerCase() != vendor.trim().toLowerCase())
          n,
    ],
    typed: true,
    person: speaksOfPerson(d),
    visa: low.contains('visa'),
    ticket: RegExp(r'ticket|flight').hasMatch(low),
    year: t.date.year,
  );
  if (desk != null) {
    final city = vendorWords(desk[2]!, h);
    return [
      label,
      'Request ${desk[1]}${city.isEmpty ? '' : ' ($city)'}',
      if (desk[3] != null)
        'Cost: ${desk[3]} ${amount(desk[4]!)}'
            '${desk[5] == null ? '' : ' at ${amount(desk[5]!)}'}',
    ].join('\n');
  }
  final words = vendorWords(
      [
        for (final p in d.split(' · '))
          if (!p.trim().startsWith(RegExp(r'Ref(?:erence)?:'))) p,
      ].join(' · '),
      h);
  final ref = _refOf(d);
  return [
    label,
    if (words.isNotEmpty) words,
    if (ref.isNotEmpty) ref,
  ].join('\n');
}
