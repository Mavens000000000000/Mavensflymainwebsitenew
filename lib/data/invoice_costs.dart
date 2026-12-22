/// The actual cost of an invoice: which vendor, how much, in which
/// currency. Each line is a Vendor Bill in the ledger (Dr cost of sales,
/// Cr payable, on the vendor's account) under the reference
/// `<invoice>-COST-<n>`. A line is never edited: a correction posts a
/// reversal (`…-REV`) and a new line.
library;

import '../core/utils/format.dart';
import 'finance_providers.dart';
import 'invoice_service_lines.dart'
    show HotelRateMode, isHotelLine, isTransportLine;
import 'models/cms_models.dart';
import 'models/finance_models.dart';

/// The services a cost can belong to, and their cost-of-sales account.
const kCostServices = <String, String>{
  'ticketing': 'Air ticket',
  'hotels': 'Hotel',
  'transport': 'Transport',
  'visas': 'Visa',
  'umrah': 'Umrah / Hajj package',
  'tours': 'Tour',
};

/// The one service a line names in its wording, or null.
String? _namedService(String title) {
  final t = title.toLowerCase();
  if (t.contains('hotel')) return 'hotels';
  if (t.contains('visa')) return 'visas';
  if (t.contains('transport') ||
      t.contains('ziyarat') ||
      t.contains('transfer')) {
    return 'transport';
  }
  if (t.contains('ticket') || t.contains('flight') || t.contains('airline')) {
    return 'ticketing';
  }
  return null;
}

/// The services a package is bought in, each from its own vendor.
const kPackageParts = ['hotels', 'visas', 'transport', 'ticketing'];

/// What a cost on an invoice line may be entered as.
///
/// A line that names its service (a hotel, a visa, transport, a
/// ticket) takes that service and no other. A package line is costed
/// service by service: its parts, or the whole package when one vendor
/// supplied all of it. A line that names nothing takes the invoice's
/// department ([fallback]); with no department either, any service.
({List<String> services, bool package}) costChoicesForLine(String title,
    {String fallback = ''}) {
  final named = _namedService(title);
  if (named != null) return (services: [named], package: false);
  final t = title.toLowerCase();
  final tour = t.contains('tour') || fallback == 'tours';
  if (tour ||
      fallback == 'umrah' ||
      t.contains('package') ||
      t.contains('umrah') ||
      t.contains('hajj')) {
    return (
      services: [...kPackageParts, tour ? 'tours' : 'umrah'],
      package: true,
    );
  }
  if (kCostServices.containsKey(fallback)) {
    return (services: [fallback], package: false);
  }
  return (services: kCostServices.keys.toList(), package: false);
}

/// The service of a line that takes exactly one, else ''.
String costServiceForLine(String title, {String fallback = ''}) {
  final c = costChoicesForLine(title, fallback: fallback);
  return c.services.length == 1 ? c.services.single : '';
}

/// How a service reads among a package's parts: the package itself is
/// the case of one vendor supplying everything.
String costChoiceLabel(String service, {bool package = false}) =>
    package && (service == 'umrah' || service == 'tours')
        ? 'Complete package (one vendor)'
        : kCostServices[service] ?? service;

/// The service of a quotation line, from the category Sales gave it
/// (and its wording for an uncategorised line), else ''. Mirrors
/// `serviceForLine` in functions/quotation-link.js, which enforces it.
String costServiceForCategory(String category, String title) =>
    switch (category.toUpperCase()) {
      'HOTEL' => 'hotels',
      'VISA' => 'visas',
      'TRANSPORT' || 'ZIYARAT' => 'transport',
      'FLIGHT' => 'ticketing',
      'TOUR' => 'tours',
      _ => _namedService(title) ?? '',
    };

/// The service a posted cost was entered as, from its cost account
/// (the credit side on its reversal). Never the invoice department:
/// a Dubai-visa cost on a ticketing-department invoice is a visa
/// cost, and every statement must say Visa, not Air ticket
/// (owner, 22 Dec — Shah Sheraz DXB Visas).
String costServiceOf(FinTxn bill) {
  for (final s in kCostServices.keys) {
    if (cosAccountFor(s) == bill.debitAccountId ||
        cosAccountFor(s) == bill.creditAccountId) {
      return s;
    }
  }
  return '';
}

/// The service label a statement row carries: a cost bill or its
/// reversal names its own service; anything else its department.
String statementServiceOf(FinTxn t, String deptLabel) {
  if (t.refNo.contains('-COST-')) {
    final service = costServiceOf(t);
    if (service.isNotEmpty) return kCostServices[service]!;
  }
  return deptLabel;
}

/// True for a cost bill that was reversed and for the reversal
/// itself: the pair nets to nothing, so a vendor statement shows
/// only the standing entries (the pair stays in the voucher
/// register for audit). Balance is unchanged either way.
///
/// [reversalRefs] names the reversals whose pair is whole; never by
/// the reference's look alone, for a reversal whose bill was voided
/// still counts in the ledger.
bool isReversedCostPair(FinTxn t, Set<String> reversalRefs) {
  if (t.voucher == VoucherType.journal) {
    return reversalRefs.contains(t.refNo);
  }
  return t.voucher == VoucherType.bill &&
      reversalRefs.contains(costReversalRef(t.refNo));
}

/// What a cost's note starts with when it is for line [index] (from 0)
/// of the invoice, so the cost can be shown under that line again.
String costLineTag(int index, String title) => 'Line ${index + 1}: $title';

/// The invoice line (from 0) a posted cost was entered for, or null
/// for a cost entered against the invoice as a whole.
int? costLineIndexOf(String description) {
  final m = RegExp(r' — Line (\d+): ').firstMatch(description);
  final n = m == null ? null : int.tryParse(m.group(1)!);
  return n == null || n < 1 ? null : n - 1;
}

/// Every invoice line (from 0) a posted cost was entered for — one
/// bill normally covers one line, but a bill entered against several
/// lines of the same vendor carries a tag for each.
List<int> costLineIndexesOf(String description) => [
      for (final m in RegExp(r' — Line (\d+): ').allMatches(description))
        if (int.tryParse(m.group(1)!) case final int n when n >= 1) n - 1,
    ];

/// The invoice a ledger entry belongs to: a sale's own invoice, a
/// vendor bill's linked invoice (`<invoice>-COST-<n>`), or the
/// invoice named by [FinTxn.invoiceId]. Every click door (statement,
/// General Ledger, voucher popup, recent entries) resolves through
/// this one rule, so a vendor bill never opens as a bare entry with
/// only the selling side behind it (owner, 22 Dec).
InvoiceDoc? linkedInvoiceOf(FinTxn txn, Iterable<InvoiceDoc> invoices) {
  for (final d in invoices) {
    if (d.kind != 'invoice') continue;
    if ((txn.invoiceId ?? '').isNotEmpty && d.id == txn.invoiceId) return d;
    if (d.number.isNotEmpty &&
        (txn.refNo == d.number || txn.refNo.startsWith('${d.number}-COST-'))) {
      return d;
    }
  }
  return null;
}

// The words of an invoice line a vendor may read. A line's title is
// written for our customer: "Umrah visa · <name> · Passport <number>",
// "Visa: <name>, <passport>, <nationality>, <expiry>", "Visa: Umrah visa
// - Adult x 2 @ SAR 555", where 555 is what WE charge. None of that may
// stand on a vendor's paper. The stored titles stay as they are and the
// words are cleaned as they print. functions/booking-costs.js cleans the
// same words for the Vendor bills sheet and the Costing report; one
// table, tool/rules/fixtures/costed-line-words.json, pins both.

/// A fact whose value is private: it never stands in a title either.
final _privateLabel = RegExp(
    r'passport|national|birth|expiry|gender|dob|cnic',
    caseSensitive: false);

/// A part of a title that says what it is: "Passport ZZ1000001", "Male".
final _privatePart = RegExp(
    r'^(?:(?:passport|gender|dob|date of birth|nationality|cnic)\b'
    r'|(?:fe)?male$)',
    caseSensitive: false);

/// A part that is nothing but a passport number.
final _passportLike = RegExp(r'^[a-z]{1,3}\d{5,}$', caseSensitive: false);

/// A passport number typed inside a part, after a name: " - ZZ1000001",
/// " (Passport no. ZZ1000001)". One letter and five digits is a PNR.
final _passportInside = RegExp(
    r'[\s,\-–—(]*(?:\bpassport\b(?:\s*(?:no|number))?[\s.:#\-]*[a-z]{0,3}'
    r'\d{5,}|\b[a-z]\d{6,}|\b[a-z]{2,3}\d{5,})\b\)?',
    caseSensitive: false);

/// The Posting Center's visa entry: "Visa: " and then the name, passport,
/// nationality and expiry with commas between. Its order tells the parts
/// when the facts are gone (the invoice editor drops them when a title is
/// typed over).
final _visaEntry = RegExp(
    r'^(Visa: [^,·]+), [a-z]{0,3}\d{5,}, [^,·]+, \d{4}-\d{2}-\d{2}\b',
    caseSensitive: false);

/// The rate we sell at, as every line of a quotation carries it:
/// " @ SAR 555", " @ SAR 50/night".
final _ourRate = RegExp(r'\s*@\s*[A-Z]{3}\s*[\d,.]+(?:/night)?');

/// [item]'s title without what a vendor must not read: no passport,
/// birth date, nationality, gender or CNIC, and never our selling rate.
String costedLineWords(InvoiceItem item) {
  Set<String> values(bool Function(String label) wanted) => {
        for (final d in item.details)
          if (wanted(d.label) && d.value.trim().isNotEmpty)
            d.value.trim().toLowerCase(),
      };
  final private = values(_privateLabel.hasMatch);
  final public = values(
      (l) => !_privateLabel.hasMatch(l) && !_personLabel.hasMatch(l));
  // "<name> · Passport X · Male · DOB ... · Pakistani", a row picked from the
  // register, is the whole title of a billed traveller: what follows the
  // name is private too, unless another fact of the line says the same.
  final behind = {
    for (final row in _personRows(item))
      for (final part in row.split(' · ').skip(1)) part.trim().toLowerCase(),
  }.difference(public);
  bool hidden(String part) {
    final p = part.trim().toLowerCase();
    return p.isEmpty ||
        private.contains(p) ||
        _privatePart.hasMatch(p) ||
        _passportLike.hasMatch(p);
  }

  String open(String part) {
    final cut = part.replaceAll(_passportInside, '');
    return cut == part ? part : cut.replaceFirst(RegExp(r'[\s:]+$'), '');
  }

  // The end of a bracket goes with the passport: "(<name>, passport X)".
  String closed(String was, String now) {
    int left(String s) => '('.allMatches(s).length - ')'.allMatches(s).length;
    return left(now) > left(was) ? '$now)' : now;
  }

  var title = withoutOurRate(item.title)
      .replaceFirstMapped(_visaEntry, (m) => m[1]!);
  // What was typed with a name stands the same way in the title: "Umrah
  // visa · <name> - ZZ1000001".
  for (final typed in _typedNames(item)) {
    final name = _nameIn(typed);
    if (name.isEmpty ? _passportTail.hasMatch(typed) : name != typed) {
      title = title.replaceAll(typed, name);
    }
  }
  return [
    // The first part is the service itself.
    for (final (i, part) in title.split(' · ').indexed)
      if (!hidden(part) &&
          (i == 0 || !behind.contains(part.trim().toLowerCase())))
        closed(
            part,
            [
              for (final p in part.split(', '))
                if (!hidden(p)) open(p),
            ].where((p) => p.isNotEmpty).join(', ')),
  ].where((part) => part.isNotEmpty).join(' · ').trim();
}

/// [words] of an invoice line without the rate we sell at.
String withoutOurRate(String words) => words.replaceAll(_ourRate, '');

/// True for a fact row of an invoice line that says what WE charge:
/// "Rate: SAR 700 per person ...", "Priced at: SAR 650 at ROE 77". "Rate
/// basis" and "Priced" say how a service is counted, not its price.
bool saysOurPrice(String row) => _ourPriceRow.hasMatch(row);

final _ourPriceRow = RegExp(
    r'^(calculation|rate|roe|rate of exchange|priced at|priced in [a-z]{3}'
    r'|additional charges|discount|rupee price[^:]*):',
    caseSensitive: false);

/// What a vendor's cost entry says of itself, for its voucher: as it was
/// written, but for the rate we sell at, which stands in the title of a
/// quotation's line ("Line 2: Visa: Umrah visa - Adult x 2 @ SAR 555").
/// The working of his own cost and what staff wrote after it stay.
String costEntryWords(FinTxn txn) {
  final words = txn.description;
  final tags = RegExp(r' — Line \d+: ').allMatches(words);
  if (tags.isEmpty || !txn.refNo.contains('-COST-')) return words;
  // The title ends where the working starts; in a bill from before the
  // working was written, at the next long dash.
  final working = costWorkingWords(txn);
  final end = working.isEmpty
      ? words.indexOf(' — ', tags.last.end)
      : words.indexOf(working);
  return end < 0
      ? withoutOurRate(words)
      : withoutOurRate(words.substring(0, end)) + words.substring(end);
}

/// A fact that says who a line is for.
final _personLabel = RegExp(r'traveller|passenger|pilgrim|guest|^\s*name\s*$',
    caseSensitive: false);

/// A passport typed after a name, in whatever form, and all that follows
/// it: " - ZZ1000001", " ZZ1000001", ", Passport no: ZZ1000001".
final _passportTail = RegExp(
    r'[\s,\-–—(]*(?:\bpassport\b(?:\s*(?:no|number))?[\s.:#\-]*)?'
    r'\b[a-z]{0,3}\d{5,}\b.*$',
    caseSensitive: false);

/// The number of a row in a pasted list: "1. Name", "2) Name".
final _rowNumber = RegExp(r'^\d{1,2}[.)]\s*');

/// A date typed after a name is a birth or an expiry date.
final _dateTail = RegExp(
    r'[\s,\-–—(]*(?:\b(?:dob|date of birth)\b[\s.:#\-]*)?'
    r'\b(?:\d{4}-\d{1,2}-\d{1,2}|\d{1,2}[/.\-]\d{1,2}[/.\-]\d{2,4}'
    r'|\d{1,2}[\s\-]?(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)'
    r'[a-z]*[\s,\-]*\d{2,4})\b.*$',
    caseSensitive: false);

/// What was typed or picked for each traveller of [item], a row for each (a
/// transport line keeps all its passengers in one fact).
List<String> _personRows(InvoiceItem item) => [
      for (final d in item.details)
        if (_personLabel.hasMatch(d.label)) ...d.value.split('\n'),
    ];

/// The part of each row that holds the name: up to the first dot.
List<String> _typedNames(InvoiceItem item) => [
      for (final row in _personRows(item)) row.split(' · ').first.trim(),
    ];

/// The name in what was typed for a traveller; '' for a passport alone and
/// for a count ("4 adults").
String _nameIn(String typed) {
  final name = typed.replaceFirst(_rowNumber, '');
  if (name.toLowerCase().startsWith(RegExp(r'passport\b'))) return '';
  final only = name
      .replaceFirst(_dateTail, '')
      .replaceFirst(_passportTail, '')
      .trim();
  return only.startsWith(RegExp(r'\d')) ? '' : only;
}

/// Passenger names written on one invoice line, in entered order.
/// A traveller fact is written "Name · Passport X · Gender" (the
/// service form and the import both do), so only its first part is
/// the name: a passport number or a gender is never a passenger, and
/// neither belongs on a vendor's statement. A passport typed with the
/// name in any other form is cut off as well.
List<String> passengerNamesOnLine(InvoiceItem item) {
  final names = <String>[];
  for (final typed in _typedNames(item)) {
    final name = _nameIn(typed);
    if (name.isNotEmpty && !names.contains(name)) names.add(name);
  }
  return names;
}

/// [costStatementDetails] for the windows of our own staff. Nothing while
/// the bill's invoice is not loaded: they then show its own text, which
/// names the customer, the booking and the traveller.
List<String> staffCostDetails(FinTxn txn, Iterable<InvoiceDoc> invoices) =>
    linkedInvoiceOf(txn, invoices) == null
        ? const []
        : costStatementDetails(txn, invoices);

/// The clean vendor-statement narration of a cost bill (owner,
/// 22 Dec): vendor bill number, linked invoice number, the costed
/// service with its passengers, and the per-service per-pax costing
/// in the vendor currency beside the actual PKR. Nothing else — no
/// "Cost of invoice … vendor name … Line 4:" machinery, no other
/// service of the invoice, no selling price.
///
/// The screens hold the newest 250 invoices and receipts. A cost bill of
/// an older one is told from the bill alone (its number, the service of
/// its cost account, the cost): its own text names our customer, and the
/// line's title with a passport or the rate we sell at.
List<String> costStatementDetails(
    FinTxn txn, Iterable<InvoiceDoc> invoices) {
  if (txn.voucher != VoucherType.bill && !txn.refNo.contains('-COST-')) {
    return const [];
  }
  final invoice = linkedInvoiceOf(txn, invoices);
  final costAt = txn.refNo.lastIndexOf('-COST-');
  if (invoice == null && costAt <= 0) return const [];
  final number = invoice?.number ?? txn.refNo.substring(0, costAt);
  final items = invoice?.items ?? const <InvoiceItem>[];
  final money = MoneyFormat();
  final indexes = [
    for (final i in costLineIndexesOf(txn.description))
      if (i < items.length) i,
  ];
  final working = costWorkingWords(txn);
  String costLine() {
    if (working.isNotEmpty) return 'Cost: $working';
    // An old total-only bill: derive the per-pax figure from the
    // costed line so Riyal and PKR still stand together.
    final persons = indexes.fold<int>(
        0, (sum, i) => sum + _personsSharing(items[i]));
    if (txn.currency != 'PKR' && txn.amountFx > 0) {
      final per = persons > 1
          ? '${txn.currency} ${money.format(txn.amountFx / persons)} '
              'per person × $persons persons = '
          : '';
      return 'Cost: $per${txn.currency} ${money.format(txn.amountFx)} '
          'at ${costRateWords(txn.fxRate)} = PKR ${money.format(txn.amountPkr)}';
    }
    final per = persons > 1
        ? 'PKR ${money.format(txn.amountPkr / persons)} per person '
            '× $persons persons = '
        : '';
    return 'Cost: ${per}PKR ${money.format(txn.amountPkr)}';
  }

  final service = kCostServices[costServiceOf(txn)] ?? 'Service';
  // The entry that takes a bill back is not a bill.
  final entry = txn.refNo.endsWith('-REV')
      ? 'Reversal of vendor bill '
          '${txn.refNo.substring(0, txn.refNo.length - 4)}'
      : 'Vendor bill ${txn.refNo}';
  return [
    '$entry · Against invoice $number',
    if (indexes.isEmpty)
      // A bill against the invoice as a whole: name its service
      // from the cost account, passengers from every line.
      '$service'
          '${_namesSuffix([
            for (final item in items) ...passengerNamesOnLine(item),
          ])}'
    else
      for (final i in indexes) _costedServiceLine(items, i, service),
    costLine(),
  ];
}

/// One costed service as the vendor reads it: the line's name with
/// what distinguishes it ("Visa — Umrah Visa · Saudia", "Hotel —
/// Badar Al Maasa, Makkah · Double"), then the passengers it is for.
/// The bare heading alone ("Visa") told a visa vendor nothing about
/// which visa it was paid for. A title with nothing left to say reads
/// as the [service] of the cost.
String _costedServiceLine(List<InvoiceItem> items, int i, String service) {
  final item = items[i];
  final words = costedLineWords(InvoiceItem(
      title: item.title, unitPkr: 0, details: _factsBehind(items, i)));
  final label = words.isEmpty
      ? service
      : InvoiceItem(title: words, unitPkr: 0).calculationLabel;
  final said = label.toLowerCase();
  return '$label${_namesSuffix([
    for (final n in passengerNamesOnLine(item))
      if (!said.contains(n.toLowerCase())) n,
  ])}';
}

/// The facts behind line [i]. A service priced by age is one line for the
/// adults and one for the children, and only the first carries the facts.
List<ItemDetail> _factsBehind(List<InvoiceItem> items, int i) {
  String sold(InvoiceItem x) => x.title.split(' · ').take(2).join(' · ');
  for (var k = i; k >= 0 && sold(items[k]) == sold(items[i]); k--) {
    if (items[k].details.isNotEmpty) return items[k].details;
  }
  return const [];
}

/// The persons a cost posted as a total is shared over: the travellers
/// [item] names, else its quantity. A transfer is charged for its vehicle
/// and a hotel line's quantity is its room nights: 0, no share is told.
int _personsSharing(InvoiceItem item) {
  if (isTransportLine(item)) return 0;
  final named = passengerNamesOnLine(item).length;
  if (named > 0) return named;
  return isHotelLine(item) ? 0 : item.qty;
}

String _namesSuffix(List<String> names) {
  final unique = <String>[];
  for (final n in names) {
    if (!unique.contains(n)) unique.add(n);
  }
  return unique.isEmpty ? '' : ' — ${unique.join(', ')}';
}

/// The cost working written on a bill — `SAR 470 per person × 3
/// persons = SAR 1,410 at 77 = PKR 108,570` — recovered from its
/// description, or '' when the bill carries none (an old total-only
/// bill; callers derive the per-pax figure from the line instead).
String costWorkingWords(FinTxn bill) {
  for (final part in bill.description.split(' — ')) {
    final p = part.trim();
    if (p.contains(' per person × ') ||
        p.contains(' per vehicle × ') ||
        p.contains(' per room per night × ') ||
        _roomNights.hasMatch(p) ||
        p.startsWith('Total for the stay') ||
        p.startsWith('Total cost')) {
      return p;
    }
  }
  return '';
}

/// The working [bill] was entered with, for its voucher. '' when it has
/// none, and when the words no longer come to the rupees posted: the
/// voucher editor changes the amount and leaves the words.
String enteredCostWorking(FinTxn bill) {
  final money = MoneyFormat();
  // The Posting Center writes its figures without commas.
  final words = costWorkingWords(bill).replaceAllMapped(
      RegExp(r'([A-Z]{3}) (\d{4,}(?:\.\d+)?)'),
      (m) => '${m[1]} ${money.format(num.parse(m[2]!))}');
  final rupees = RegExp(r'PKR (\d[\d,]*(?:\.\d+)?)').allMatches(words);
  if (rupees.isEmpty) return '';
  final posts = num.parse(rupees.last[1]!.replaceAll(',', ''));
  return (posts - bill.amountPkr).abs() < 1 ? words : '';
}

/// `PKR 9,000 × 1 room × 4 nights = `, as "Costs and vendors" writes a
/// cost entered per room per night.
final _roomNights = RegExp(
    r'^[A-Z]{3} ([\d,.]+) × \d+ rooms? × \d+ nights? = ');

final _personNights = RegExp(
    r'^[A-Z]{3} ([\d,.]+) per person × \d+ persons? × \d+ nights? = ');

/// How a hotel cost was entered, read back from its bill; null for a
/// total and for a bill from before the hotel ways.
({HotelRateMode mode, num rate})? hotelEntryOf(FinTxn bill) {
  for (final part in bill.description.split(' — ')) {
    final p = part.trim();
    for (final (mode, words) in [
      (HotelRateMode.perRoomNight, _roomNights),
      (HotelRateMode.perPerson, _personNights),
    ]) {
      final rate = num.tryParse(
          words.firstMatch(p)?.group(1)?.replaceAll(',', '') ?? '');
      if (rate != null) return (mode: mode, rate: rate);
    }
  }
  return null;
}

/// The one costing of one service line, wherever it was entered:
/// the standing vendor bill tagged for that line and service. Every
/// surface (invoice form, Costs and vendors, Booking CRM, posting)
/// reads this same state, so a service costed in one place shows
/// costed — vendor, per-pax cost and total — in every other place,
/// and entering it again edits this bill instead of duplicating it.
class LineCosting {
  const LineCosting(this.bill, this.vendorName, this.persons);
  final FinTxn bill;
  final String vendorName;

  /// Persons the cost covers (vehicles for transport), from the
  /// line; 0 when the line does not say.
  final int persons;

  String get vendorId => bill.partyId ?? '';
  num get totalPkr => bill.amountPkr;
  String get currency => bill.currency;

  /// Cost for one person, in rupees: the entered working when the
  /// bill carries it, else the total shared over the persons.
  num get perPersonPkr =>
      persons > 0 ? money2(bill.amountPkr / persons) : bill.amountPkr;

  /// `kashif MTTL · SAR 470 per person × 3 persons = SAR 1,410 at 77
  /// = PKR 108,570` — vendor, per-pax working and total in one line,
  /// the same words on every surface.
  String get summary {
    final working = costWorkingWords(bill);
    final money = MoneyFormat();
    final body = working.isNotEmpty
        ? working
        : persons > 0
            ? 'PKR ${money.format(perPersonPkr)} per person × $persons '
                'person${persons == 1 ? '' : 's'} = PKR '
                '${money.format(totalPkr)}'
            : 'PKR ${money.format(totalPkr)}';
    return vendorName.isEmpty ? body : '$vendorName · $body';
  }
}

/// The standing costing of line [lineIndex] (and [service], when
/// given — a package line is costed part by part) on [invoice], or
/// null when that service has no cost yet. [personsOf] reads the
/// person count of a line.
LineCosting? costingForLine(
  InvoiceDoc invoice,
  int lineIndex,
  Iterable<FinTxn> txns, {
  String service = '',
  required String Function(String vendorId) vendorNameOf,
  required int Function(InvoiceItem item) personsOf,
}) {
  final reversed = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.endsWith('-REV'))
        t.refNo,
  };
  for (final t in txns) {
    if (t.voucher != VoucherType.bill || t.voided) continue;
    if (!t.refNo.startsWith('${invoice.number}-COST-')) continue;
    if (reversed.contains(costReversalRef(t.refNo))) continue;
    if (!costLineIndexesOf(t.description).contains(lineIndex)) continue;
    if (service.isNotEmpty && costServiceOf(t) != service) continue;
    return LineCosting(
      t,
      vendorNameOf(t.partyId ?? ''),
      lineIndex < invoice.items.length
          ? personsOf(invoice.items[lineIndex])
          : 0,
    );
  }
  return null;
}

/// The vendors offered for a cost of [service]: those marked as
/// supplying it, and only those (owner, 22 Dec: a Dubai-visa vendor
/// must not show under Air Ticket, nor a ticket vendor under Visa).
/// Every vendor is offered while none is marked for this service, so
/// that the list is never a dead end, or when [all] is asked for.
/// [keep] (the vendor already chosen) is never dropped.
List<T> vendorsForService<T>(List<T> vendors, String service,
    {required List<String> Function(T) servicesOf,
    bool all = false,
    bool Function(T)? keep}) {
  if (all || service.isEmpty) return vendors;
  final marked = [
    for (final v in vendors)
      if (servicesOf(v).contains(service) || (keep?.call(v) ?? false)) v,
  ];
  return marked.any((v) => servicesOf(v).contains(service)) ? marked : vendors;
}

/// How many lines of [invoice] have a cost still standing, of how many.
/// A package counts once, as soon as any of its parts is costed.
({int done, int of}) costProgress(
    InvoiceDoc invoice, Iterable<FinTxn> standingBills) {
  final lines = <int>{
    for (final b in standingBills)
      if (costLineIndexOf(b.description) case final int i
          when i < invoice.items.length)
        i,
  };
  return (done: lines.length, of: invoice.items.length);
}

/// The cost bills still standing (not voided, not reversed), by invoice
/// number.
Map<String, List<FinTxn>> standingCostBills(List<FinTxn> txns) {
  final reversed = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.endsWith('-REV'))
        t.refNo,
  };
  final out = <String, List<FinTxn>>{};
  for (final t in txns) {
    if (t.voucher != VoucherType.bill || t.voided) continue;
    final at = t.refNo.lastIndexOf('-COST-');
    if (at <= 0 || reversed.contains(costReversalRef(t.refNo))) continue;
    (out[t.refNo.substring(0, at)] ??= []).add(t);
  }
  return out;
}

String costRef(String invoiceNumber, int n) => '$invoiceNumber-COST-$n';

/// A vendor cost entered with a service line while the invoice is
/// being made: the vendor chosen in the COST AND MARGIN box, the
/// actual cost in the vendor's currency and its rupee value. It
/// becomes a Vendor Bill when the invoice saves; left unchosen
/// (no link), nothing posts, exactly as before.
typedef ServiceCostLink = ({
  String vendorId,
  String vendorName,
  String service,
  String currency,
  num fxAmount,
  double fxRate,
  num amountPkr,

  /// Owner rule: costing is entered per person, never as a lump-sum
  /// total — except transport, whose rate is per vehicle for the
  /// route (persons never multiply it). [fxAmount]/[amountPkr] are
  /// the bill totals the ledger posts; these carry the working
  /// behind them: [persons] is the unit count (persons, or vehicles
  /// when [perVehicle]), [perPersonFx]/[perPersonPkr] the unit cost.
  int persons,
  num perPersonFx,
  num perPersonPkr,
  bool perVehicle,

  /// The working in the mode it was entered, when that is not plain
  /// per-person/per-vehicle (a hotel cost per room per night, or a
  /// hotel total): written on the vendor bill exactly as entered.
  String working,
});

/// A rate of exchange in the words of a bill. Cut to two decimals the
/// working does not multiply out: SAR 32,000 "at 76.35" is not PKR
/// 2,443,356.80. A rate with more decimals is written with all of them
/// (six at most, as the server takes them); every other one reads as on
/// the bills already posted.
String costRateWords(num rate) {
  final all = rate.toStringAsFixed(6).replaceFirst(RegExp(r'0+$'), '');
  return all.length - all.indexOf('.') > 3 ? all : MoneyFormat().format(rate);
}

/// The per-person cost working as it is written on the vendor bill:
/// `SAR 470 per person × 3 persons = SAR 1,410 at 77 = PKR 108,570`.
String perPersonCostWords({
  required String currency,
  required num perPersonFx,
  required int persons,
  required num fxAmount,
  required double fxRate,
  required num amountPkr,
}) {
  final money = MoneyFormat();
  final who = '$persons person${persons == 1 ? '' : 's'}';
  if (currency == 'PKR') {
    return 'PKR ${money.format(perPersonFx)} per person × $who '
        '= PKR ${money.format(amountPkr)}';
  }
  return '$currency ${money.format(perPersonFx)} per person × $who '
      '= $currency ${money.format(fxAmount)} '
      'at ${costRateWords(fxRate)} = PKR ${money.format(amountPkr)}';
}

/// The per-vehicle cost working of a transport vendor bill:
/// `PKR 20,000 per vehicle × 1 vehicle = PKR 20,000`. The route
/// rate stands however many people ride in the vehicle.
String perVehicleCostWords({
  required String currency,
  required num perVehicleFx,
  required int vehicles,
  required num fxAmount,
  required double fxRate,
  required num amountPkr,
}) {
  final money = MoneyFormat();
  final who = '$vehicles vehicle${vehicles == 1 ? '' : 's'}';
  if (currency == 'PKR') {
    return 'PKR ${money.format(perVehicleFx)} per vehicle × $who '
        '= PKR ${money.format(amountPkr)}';
  }
  return '$currency ${money.format(perVehicleFx)} per vehicle × $who '
      '= $currency ${money.format(fxAmount)} '
      'at ${costRateWords(fxRate)} = PKR ${money.format(amountPkr)}';
}

/// Is [link]'s bill for line [lineIndex] already standing in [txns]?
/// The same vendor, the same amount, tagged for the same line: a
/// re-save must never post it twice.
bool serviceCostAlreadyPosted(
    String invoiceNumber, ServiceCostLink link, int lineIndex,
    Iterable<FinTxn> txns) {
  final tag = ' — Line ${lineIndex + 1}: ';
  final reversed = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.endsWith('-REV'))
        t.refNo,
  };
  return txns.any((t) =>
      t.voucher == VoucherType.bill &&
      !t.voided &&
      t.refNo.startsWith('$invoiceNumber-COST-') &&
      !reversed.contains(costReversalRef(t.refNo)) &&
      t.partyId == link.vendorId &&
      t.amountPkr == link.amountPkr &&
      t.description.contains(tag));
}
String costReversalRef(String billRef) => '$billRef-REV';

/// The ledger document id for a reference: one document per reference,
/// so the same line can never be posted twice.
String costDocId(String ref) => ref.replaceAll('/', '_');

class InvoiceCostLine {
  const InvoiceCostLine(this.bill, this.reversal);
  final FinTxn bill;
  final FinTxn? reversal;

  bool get reversed => reversal != null || bill.voided;

  /// Posted but waiting for a finance approver: not yet a cost.
  bool get awaitingApproval => !reversed && !bill.approved;
  bool get counts => !reversed && bill.approved;
}

/// The cost lines of [invoiceNumber], in the order they were posted.
List<InvoiceCostLine> invoiceCostLines(
    String invoiceNumber, List<FinTxn> txns) {
  final prefix = '$invoiceNumber-COST-';
  final reversals = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.startsWith(prefix) &&
          t.refNo.endsWith('-REV'))
        t.refNo: t,
  };
  // A posted entry whose cost was changed in the Posting Center has a
  // new bill numbered by its moment, `…-COST-E…`: it comes after the
  // numbered ones and counts like them.
  int n(FinTxn t) => t.refNo.startsWith('${prefix}E')
      ? 1 << 30
      : int.tryParse(t.refNo.substring(prefix.length)) ?? 0;
  return [
    for (final t in txns)
      if (t.voucher == VoucherType.bill &&
          t.refNo.startsWith(prefix) &&
          n(t) > 0)
        InvoiceCostLine(t, reversals[costReversalRef(t.refNo)]),
  ]..sort((a, b) => n(a.bill).compareTo(n(b.bill)));
}

int nextCostNumber(String invoiceNumber, List<FinTxn> txns) {
  final prefix = '$invoiceNumber-COST-';
  var max = 0;
  for (final t in txns) {
    if (t.voucher != VoucherType.bill || !t.refNo.startsWith(prefix)) continue;
    final n = int.tryParse(t.refNo.substring(prefix.length)) ?? 0;
    if (n > max) max = n;
  }
  return max + 1;
}

class InvoiceCostTotals {
  InvoiceCostTotals(InvoiceDoc invoice, List<InvoiceCostLine> lines)
      : salePkr = invoice.revenuePkr,
        costPkr =
            lines.where((l) => l.counts).fold(0, (s, l) => s + l.bill.amountPkr),
        awaitingPkr = lines
            .where((l) => l.awaitingApproval)
            .fold(0, (s, l) => s + l.bill.amountPkr),
        hasCost = lines.any((l) => l.counts);

  final num salePkr;
  final num costPkr;
  final num awaitingPkr;

  /// False until at least one approved, unreversed cost exists: until
  /// then there is no profit figure, not a profit equal to the sale.
  final bool hasCost;
  num get profitPkr => salePkr - costPkr;
}

/// Confirmed cost per invoice number, for every invoice that has one.
Map<String, num> ledgerCostByInvoice(List<FinTxn> txns) {
  final reversed = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.endsWith('-REV'))
        t.refNo,
  };
  final out = <String, num>{};
  for (final t in txns) {
    if (t.voucher != VoucherType.bill || !isLiveTxn(t)) continue;
    final at = t.refNo.lastIndexOf('-COST-');
    if (at <= 0 || reversed.contains(costReversalRef(t.refNo))) continue;
    final number = t.refNo.substring(0, at);
    out[number] = (out[number] ?? 0) + t.amountPkr;
  }
  return out;
}

/// Sale less posted vendor cost, or null when no cost is posted.
/// [partial] is true while some service line has no cost yet.
({num pkr, double percent, bool partial})? invoiceProfit(InvoiceDoc d,
    Map<String, num> costTotals, Map<String, List<FinTxn>>? costBills) {
  final cost = costTotals[d.number];
  if (d.kind != 'invoice' || cost == null) return null;
  final pkr = d.revenuePkr - cost;
  final p = d.items.isEmpty
      ? null
      : costProgress(d, costBills?[d.number] ?? const []);
  return (
    pkr: pkr,
    percent: d.revenuePkr == 0 ? 0 : pkr * 100 / d.revenuePkr,
    partial: p != null && p.done < p.of,
  );
}

/// Where an invoice stands with its cost.
enum InvoiceCostState {
  waiting('WAITING', 'No cost posted yet'),
  awaitingApproval('TO APPROVE', 'A cost is waiting for a finance approver'),
  posted('POSTED', 'Cost posted to the vendor ledger');

  const InvoiceCostState(this.label, this.meaning);
  final String label;
  final String meaning;
}

/// The cost state of every invoice that has a cost line still standing.
/// An invoice that is not in the map is waiting.
Map<String, InvoiceCostState> costStateByInvoice(List<FinTxn> txns) {
  final reversed = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.endsWith('-REV'))
        t.refNo,
  };
  final out = <String, InvoiceCostState>{};
  for (final t in txns) {
    if (t.voucher != VoucherType.bill || t.voided) continue;
    final at = t.refNo.lastIndexOf('-COST-');
    if (at <= 0 || reversed.contains(costReversalRef(t.refNo))) continue;
    final number = t.refNo.substring(0, at);
    if (t.approved) {
      out[number] = InvoiceCostState.posted;
    } else {
      out[number] ??= InvoiceCostState.awaitingApproval;
    }
  }
  return out;
}

/// The cost state of [d], or null for a receipt or a cancelled invoice,
/// which take no cost.
InvoiceCostState? invoiceCostState(
        InvoiceDoc d, Map<String, InvoiceCostState> states) =>
    d.kind != 'invoice' || d.status == 'cancelled'
        ? null
        : states[d.number] ?? InvoiceCostState.waiting;

/// Why a cost line cannot be posted, or null.
String? costLineProblem({
  required InvoiceDoc invoice,
  required String vendorId,
  required String service,
  required num amountPkr,
  required String currency,
  required num fxAmount,
  required double fxRate,
}) {
  if (invoice.kind != 'invoice' || invoice.status == 'cancelled') {
    return 'A cancelled invoice cannot take a cost.';
  }
  if (vendorId.isEmpty) return 'Choose the vendor.';
  if (!kCostServices.containsKey(service)) return 'Choose the service.';
  if (currency != 'PKR') {
    if (fxAmount <= 0) return 'Write the amount in $currency.';
    if (fxRate <= 0) {
      return 'Write the rate: how many rupees for 1 $currency.';
    }
  }
  if (amountPkr <= 0) return 'Write the cost.';
  return null;
}

/// The Vendor Bill for one cost line.
FinTxn buildCostBill({
  required InvoiceDoc invoice,
  required int n,
  required String vendorId,
  required String vendorName,
  required String service,
  required num amountPkr,
  required String by,
  required bool approved,
  required DateTime now,
  String note = '',
  String currency = 'PKR',
  num fxAmount = 0,
  double fxRate = 1,
  String invoiceId = '',
}) =>
    FinTxn(
      voucher: VoucherType.bill,
      date: now,
      debitAccountId: cosAccountFor(service),
      creditAccountId: kAccountsPayableId,
      amountPkr: amountPkr,
      partyId: vendorId,
      // The rules require a voucher tied to an invoice to carry that
      // invoice's department.
      dept: invoice.dept,
      service: service,
      serviceLabel: kCostServices[service] ?? '',
      invoiceId: invoiceId.isEmpty ? invoice.id : invoiceId,
      description: [
        'Cost of invoice ${invoice.number}',
        kCostServices[service]!,
        vendorName,
        if (note.trim().isNotEmpty) note.trim(),
      ].join(' — '),
      refNo: costRef(invoice.number, n),
      currency: currency,
      fxRate: currency == 'PKR' ? 1 : fxRate,
      amountFx: currency == 'PKR' ? 0 : fxAmount,
      createdBy: by,
      approved: approved,
    );

/// The entry that takes [bill] back out: Dr payable, Cr the same cost
/// account, same vendor, same amount and currency.
FinTxn buildCostReversal(FinTxn bill,
        {required String by,
        required bool approved,
        required DateTime now,
        String reason = ''}) =>
    FinTxn(
      voucher: VoucherType.journal,
      date: now,
      debitAccountId: kAccountsPayableId,
      creditAccountId: bill.debitAccountId,
      amountPkr: bill.amountPkr,
      partyId: bill.partyId,
      dept: bill.dept,
      invoiceId: bill.invoiceId,
      // Carry the bill's own words (invoice, service, vendor, the
      // entered line) so the reversal voucher shows what it reverses,
      // not only the reference it takes back.
      description: [
        'Reversal of ${bill.refNo}',
        if (bill.description.trim().isNotEmpty) bill.description.trim(),
        if (reason.trim().isNotEmpty) reason.trim(),
      ].join(' — '),
      refNo: costReversalRef(bill.refNo),
      currency: bill.currency,
      fxRate: bill.fxRate,
      amountFx: bill.amountFx,
      createdBy: by,
      approved: approved,
    );

/// PKR for a foreign amount at a rate, to the whole rupee.
num pkrFor(num fxAmount, double fxRate) => money2(fxAmount * fxRate);

/// Shares [total] over [weights] (each line's sale price): whole
/// rupees that add up to [total] exactly. Equal shares when no line
/// carries a weight.
List<num> splitCostTotal(num total, List<num> weights) {
  final n = weights.length;
  final paisa = (total * 100).round();
  if (n == 0 || paisa <= 0) return List<num>.filled(n, 0);
  final sum = weights.fold<num>(0, (a, w) => a + (w > 0 ? w : 0));
  final w = sum == 0
      ? List<num>.filled(n, 1)
      : <num>[for (final x in weights) x > 0 ? x : 0];
  final all = sum == 0 ? n : sum;
  final out = [for (final x in w) (paisa * x / all).floor()];
  var left = paisa - out.fold<int>(0, (a, b) => a + b);
  for (var i = 0; left > 0; i = (i + 1) % n) {
    if (w[i] > 0) {
      out[i]++;
      left--;
    }
  }
  return [for (final v in out) money2(v / 100)];
}
