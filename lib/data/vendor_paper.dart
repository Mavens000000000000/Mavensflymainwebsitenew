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
/// later stays in the house until somebody names it.
library;

import 'airports.dart' show withCityNames;
import 'invoice_costs.dart' show costLineIndexesOf, costWorkingWords;
import 'models/cms_models.dart' show InvoiceDoc, InvoiceItem;
import 'models/finance_models.dart';

/// The facts of a service a vendor may read: what, where, when and for
/// whom. In small letters, as they are compared.
const _named = {
  // Who travels.
  'traveller', 'travellers', 'traveller name', 'passenger', 'passengers',
  'passenger name', 'guest', 'guests', 'guest name', 'pilgrim name',
  'persons', 'people', 'adults', 'children', 'infants', 'group',
  // Visa.
  'visa', 'visa type', 'visa country', 'country', 'duration',
  'visa duration', 'application date', 'submitted on', 'issued on',
  'visa issue date', 'visa expiry', 'visa valid until', 'visa number',
  'visa no.', 'application / visa number', 'nusuk masar reference',
  // Air ticket.
  'airline', 'route', 'sector', 'from', 'to', 'trip type', 'flight',
  'flight number', 'return flight number', 'flight time', 'class',
  'cabin', 'fare basis / class', 'baggage', 'baggage allowance', 'pnr',
  'pnr / airline locator', 'ticket no.', 'ticket number',
  'ticket number(s)', 'ticketed on', 'departure', 'departs', 'return',
  'returns', 'arrives (local time)', 'transit / layover',
  // Hotel.
  'hotel', 'hotel name', 'city', 'makkah hotel', 'madinah hotel',
  'nights in makkah', 'nights in madinah', 'check-in', 'check-out',
  'check in', 'check out', 'nights', 'room', 'rooms', 'room type',
  'room category', 'meal plan', 'accommodation', 'confirmation number',
  'hotel confirmation number', 'hotel confirmation no.', 'hcn',
  // Transport, package, tour, anything else.
  'vehicle', 'vehicles', 'vehicle type', 'vehicle or service',
  'pick-up', 'pickup', 'drop-off', 'pick-up point', 'drop-off point',
  'airport', 'terminal', 'transport', 'package', 'package level',
  'destination', 'date', 'service date', 'travel date', 'return date',
  'time', 'operator reference', 'supplier reference', 'what was booked',
  'details',
};

/// Labels whose value is a person's name, or a list of them.
final _personLabel = RegExp(
    r'^(traveller|travellers|traveller name|traveller \d+|passenger|'
    r'passengers|passenger name|passenger \d+|guest|guests|guest name|'
    r'guest \d+|pilgrim name)$');

final _numbered = RegExp(r'^(traveller|passenger|guest|flight|sector) \d+$');

/// True for a fact the paper may carry.
bool vendorMayRead(String label) {
  final l = label.trim().toLowerCase();
  return _named.contains(l) || _numbered.hasMatch(l);
}

// (U+20A8 is the rupee sign, written by number: our fonts do not draw it.)
const _cur = r'(?:PKR|SAR|USD|AED|EUR|GBP|QAR|Rs\.?|\u20A8|\$|£|€)';

/// An amount of money, with the words that hang on it ("each",
/// "per person", "/-"). A number with thousands commas, one after "@"
/// and one before "/-" are amounts also without a currency.
final _money = RegExp(
    '(?:@\\s*)?(?:'
    '(?<![A-Za-z])$_cur\\s*\\d[\\d,.]*'
    '|\\b\\d[\\d,.]*\\s*(?:$_cur(?![A-Za-z])|rupees?\\b|riyals?\\b)'
    '|\\b\\d{1,3}(?:,\\d{2,3})+\\b'
    '|\\b\\d+(?=\\s*/-)'
    '|(?<=@\\s*)\\d[\\d,.]*)'
    '(?:\\s*/-)?'
    '(?:\\s*(?:each|per\\s+\\w+|a\\s+(?:person|head|night|room)))?',
    caseSensitive: false);

/// Words that only stand in our own pricing, or that belong to a
/// passport. A piece of a title that holds one stays in the house.
final _private = RegExp(
    r'\b(price|priced|pricing|rate|rates|roe|sale|selling|sold|discount|'
    r'charges?|margin|profit|commission|calculation|per person|per pax|'
    r'per vehicle|per room|per night|per traveller|passport|pp no|'
    r'nationality|date of birth|dob|gender|expiry|expires|cnic)\b',
    caseSensitive: false);

/// A mobile number, in the forms the desk types it.
final _phone = RegExp(r'(?:\+?92|\b0)[ -]?3\d{2}[ -]?\d{3}[ -]?\d{4}\b');

/// A passport number standing by itself: letters then six to nine
/// digits, or nine digits.
final _passportNo =
    RegExp(r'\b(?:[A-Z]{1,3}[ -]?\d{6,9}|\d{9})\b', caseSensitive: false);

/// "Passport no. AB1234567", "PP: AB1234567", "(P/P AB1234567)".
final _passportWords = RegExp(
    r'\(?\b(?:passport|ppt|pp|p/p)\b\.?\s*(?:number|no\.?|#)?\s*[:#-]?\s*'
    r'[A-Z]{0,3}[ -]?\d{5,9}\b\)?',
    caseSensitive: false);

/// Words that say a number is a reference the vendor needs.
final _reference = RegExp(
    r'\b(pnr|ticket|confirmation|conf|hcn|voucher|booking ref|ref|group|'
    r'flight|bill|visa (?:no|number))\b',
    caseSensitive: false);

String _tidy(String s) => s
    .replaceAll(RegExp(r'\(\s*\)'), ' ')
    .replaceAllMapped(RegExp(r'\s+([,.;:)])'), (m) => m[1]!)
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .replaceAll(RegExp(r'^[\s,;:·—–-]+|[\s,;:·—–-]+$'), '')
    .trim();

/// Free text (a name, a payment's note) without passport numbers.
/// [bare] also takes out a number that only looks like one; not used
/// on a payment, whose bank reference can look exactly the same.
String withoutPassports(String text, {bool bare = false}) {
  var out = text.replaceAll(_passportWords, ' ');
  if (bare) out = out.replaceAll(_passportNo, ' ');
  return out == text ? text : _tidy(out);
}

/// One piece of a line's title, or '' when it is not for the vendor.
String _titlePiece(String piece) {
  final s = piece.trim();
  if (s.isEmpty ||
      _money.hasMatch(s) ||
      _private.hasMatch(s) ||
      _phone.hasMatch(s)) {
    return '';
  }
  if (RegExp(r'^(male|female|m|f)$', caseSensitive: false).hasMatch(s)) {
    return '';
  }
  return withoutPassports(s, bare: !_reference.hasMatch(s));
}

/// The first words of a line ("Umrah Visa — Test Traveller"), without an
/// amount or a passport typed into them.
String _heading(String heading) {
  final s = _tidy(withoutPassports(heading.replaceAll(_money, ' '), bare: true));
  return s.isEmpty ? 'Service' : s;
}

const _short = {
  'Passport number': 'Passport',
  'Passenger name': 'Passenger',
  'Hotel confirmation number': 'Confirmation',
};

/// A piece of a line's title that says what we sell for.
bool _ourPrice(String s) =>
    _money.hasMatch(s) ||
    RegExp(r'\b(price|priced|rate|roe|discount)\b', caseSensitive: false)
        .hasMatch(s);

/// Facts that say what WE sell for. They are on the invoice line, but
/// have no place beside a vendor's cost, on paper or on our screen.
bool _isPriceFact(String label, String value) {
  final l = label.trim().toLowerCase();
  return l.startsWith('priced') ||
      l.startsWith('rupee price') ||
      const {
        'rate', 'rate basis', 'rate of exchange', 'roe', 'discount',
        'additional charges', 'calculation', 'this line', 'sale amount',
        'sale amount (pkr)', 'unit price', 'price', 'total',
      }.contains(l) ||
      _money.hasMatch(value);
}

/// One service line of the invoice as the vendor reads it: the service,
/// then its facts, in the form the statement lays out.
String vendorServiceLine(InvoiceItem item) => _serviceLine(
      item,
      piece: _titlePiece,
      heading: _heading,
      fact: (label, value) {
        if (!vendorMayRead(label) ||
            _money.hasMatch(value) ||
            _phone.hasMatch(value)) {
          return '';
        }
        final l = label.trim().toLowerCase();
        return withoutPassports(value,
            bare: _personLabel.hasMatch(l) || l == 'details');
      },
    );

/// The same line on our own screen: everything the invoice says, less
/// what we sell for.
String vendorScreenLine(InvoiceItem item) => _serviceLine(
      item,
      piece: (s) => _ourPrice(s) ? '' : s.trim(),
      heading: (s) {
        final out = _tidy(s.replaceAll(_money, ' '));
        return out.isEmpty ? 'Service' : out;
      },
      fact: (label, value) => _isPriceFact(label, value) ? '' : value,
    );

/// The rows of a vendor bill's OWN voucher (owner, 19 Dec): the service
/// line in full, passengers and every fact, at the vendor's cost. Two
/// things are not the vendor's: what we sell for, and the note the desk
/// wrote for the customer.
List<String> vendorVoucherRows(InvoiceItem item) {
  final title = [
    for (final s in item.title.split(' · '))
      if (s.trim().isNotEmpty && !_ourPrice(s)) s.trim(),
  ].join(' · ');
  final entered = [
    for (final s in item.details.isEmpty
        ? const <String>[]
        : item.enteredDetailSegments)
      if (!_ourPrice(s)) withCityNames(s),
  ];
  return [
    title.isEmpty ? _tidy(item.heading.replaceAll(_money, ' ')) : title,
    if (entered.isNotEmpty) '   Details: ${entered.join(' · ')}',
    if (item.details.isEmpty)
      for (final s in item.title.split(' · ').skip(1))
        if (s.trim().isNotEmpty && !_ourPrice(s)) '   ${withCityNames(s.trim())}',
    for (final d in item.details)
      if (!_isPriceFact(d.label, d.value) &&
          !const {'description', 'note', 'agent'}
              .contains(d.label.trim().toLowerCase()))
        '   ${d.label}: ${withCityNames(d.value)}',
  ];
}

/// The vendor's own working on a cost note: "SAR 470 per person × 3
/// persons = SAR 1,410 at 77 = PKR 108,570", "Total cost …".
bool _isWorking(String part) {
  final p = part.trim();
  return RegExp(r' per (person|vehicle|room per night) × ').hasMatch(p) ||
      p.startsWith('Total cost');
}

/// A cost entry's own note for its voucher: the same words, less an
/// amount or a rate of OURS that stands in the title of the invoice
/// line. The vendor's working and the desk's own words stay.
String costNarration(FinTxn t) {
  if (!isCostEntry(t)) return t.description;
  var inTitle = false;
  final out = <String>[];
  for (final part in t.description.split(' — ')) {
    if (RegExp(r'^\s*Line \d+: ').hasMatch(part)) inTitle = true;
    if (_isWorking(part)) inTitle = false;
    if (!inTitle) {
      out.add(part);
      continue;
    }
    final kept = [
      for (final s in part.split(' · '))
        if (!_ourPrice(s)) s,
    ].join(' · ');
    if (kept.trim().isNotEmpty) out.add(kept);
  }
  return out.join(' — ');
}

String _serviceLine(
  InvoiceItem item, {
  required String Function(String piece) piece,
  required String Function(String heading) heading,
  required String Function(String label, String value) fact,
}) {
  final facts = <String>[];
  // Worked out on the WHOLE line first: a wording of the title that only
  // repeats a fact we keep back must not come out again as "Details".
  final entered = [
    for (final s in item.details.isEmpty
        ? item.title.split(' · ').skip(1)
        : item.enteredDetailSegments)
      if (piece(s) case final String p when p.isNotEmpty) withCityNames(p),
  ];
  if (item.details.isEmpty) {
    facts.addAll(entered);
  } else {
    if (entered.isNotEmpty) facts.add('Details: ${entered.join(' · ')}');
    for (final d in item.cleanDetails) {
      final value = fact(d.label, d.value).trim();
      if (value.isEmpty) continue;
      facts.add('${_short[d.label] ?? d.label}: ${withCityNames(value)}');
    }
  }
  final name = heading(item.cleanHeading);
  // A legacy per-person transport line's qty is its persons, not its
  // vehicles, so it is not said as "3 × Transport".
  final perPerson = name.toLowerCase().contains('transport') &&
      item.title.toLowerCase().contains('(per person)');
  final head = '${item.qty > 1 && !perPerson ? '${item.qty} × ' : ''}$name';
  if (facts.isEmpty) return head;
  final all = facts.join(' · ');
  return head.length + all.length <= 78 ? '$head · $all' : '$head\n   $all';
}

/// True for a cost bill (or its reversal) raised for an invoice line.
bool isCostEntry(FinTxn t) =>
    t.refNo.contains('-COST-') || t.description.contains('Cost of invoice ');

/// The lines of [invoice] that the cost [t] was entered for.
///
/// The bill names its line by number and by title. The number alone is
/// not enough: once a line has been taken off the invoice, the numbers
/// after it point at somebody else's service.
List<InvoiceItem> _billedItems(FinTxn t, InvoiceDoc? invoice) {
  if (invoice == null) return const [];
  final items = invoice.items;
  final out = <InvoiceItem>[];
  void add(InvoiceItem i) {
    if (!out.contains(i)) out.add(i);
  }

  for (final n in costLineIndexesOf(t.description)) {
    final tag = 'Line ${n + 1}: ';
    final said =
        t.description.substring(t.description.indexOf(tag) + tag.length);
    // The longest title wins: "Umrah Visa" also begins "Umrah Visa —
    // Test Traveller", and is another line.
    var best = 0;
    for (final i in items) {
      if (i.title.length > best && said.startsWith(i.title)) {
        best = i.title.length;
      }
    }
    if (best > 0) {
      final same = [
        for (final i in items)
          if (i.title.length == best && said.startsWith(i.title)) i,
      ];
      if (n < items.length && same.contains(items[n])) {
        add(items[n]);
      } else if (same.length == 1) {
        add(same.single);
      }
    } else if (n < items.length &&
        items[n].heading.isNotEmpty &&
        said.startsWith(items[n].heading)) {
      // The title was corrected after the cost was entered.
      add(items[n]);
    }
  }
  if (out.isEmpty) {
    // A bill from the Posting Center's correction names the title only.
    final named = [
      for (final i in items)
        if (i.title.isNotEmpty && t.description.contains(' — ${i.title} — ')) i,
    ];
    if (named.length == 1) add(named.single);
  }
  return out;
}

/// The words of [t] on a paper the vendor receives, in the form of the
/// statement's own details: the first line is the entry, the lines after
/// it the service.
String vendorPaperDetails(
  FinTxn t, {
  required String voucherLabel,
  InvoiceDoc? invoice,
}) {
  if (!isCostEntry(t)) {
    final text = withoutPassports(t.description.trim());
    return text.isEmpty ? voucherLabel : text;
  }
  final reversal = t.refNo.endsWith('-REV');
  final number = invoice?.number ??
      RegExp(r'Cost of invoice (\S+)').firstMatch(t.description)?.group(1) ??
      t.refNo.split('-COST-').first;
  final items = _billedItems(t, invoice);
  final working = costWorkingWords(t);
  // The vendor's own bill number, when the desk wrote it down.
  final bill = RegExp(r' — (Bill [^—]+?)\s*(?: — |$)')
      .firstMatch(t.description)
      ?.group(1);
  return [
    voucherLabel,
    if (reversal) 'Reversal of ${t.refNo.substring(0, t.refNo.length - 4)}',
    if (number.isNotEmpty) 'Against invoice $number',
    for (final i in items) vendorServiceLine(i),
    // The invoice is not at hand (deleted, or its line is gone): the
    // service as the bill itself names it.
    if (items.isEmpty) ..._serviceFromNote(t.description),
    if (working.isNotEmpty) 'Cost: $working',
    ?bill,
  ].join('\n');
}

/// The service a cost bill names in its own note, heading only.
List<String> _serviceFromNote(String note) {
  final tagged = [
    for (final m in RegExp(r'Line \d+: ([^—·]+)').allMatches(note))
      _heading(m.group(1)!),
  ];
  if (tagged.isNotEmpty) return tagged;
  final m = RegExp(r'Cost of invoice \S+ — ([^—·]+)').firstMatch(note);
  return m == null ? const [] : [_heading(m.group(1)!)];
}
