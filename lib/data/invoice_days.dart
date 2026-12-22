/// The days an invoice is for, read off what was entered on it
/// (owner, 22 Dec): a small tag beside every invoice in Invoices &
/// Receipts — and on the invoice when it opens, and in Costs and
/// vendors — so costing can be added knowing how many days the visa
/// or the tour was for.
///
/// Nothing is invented. A stay comes from the two dates ONE line
/// carries (hotel check-in/out, flight departure/return, travel and
/// return date), joined where such stays meet, or from the nights
/// entered on a package/hotel line; the visa days come from the
/// duration entered on the visa line. The dates of different
/// travellers are never pooled: five on one agent invoice are five
/// trips. An invoice that carries none of those gets no tag at all.
library;

import 'models/cms_models.dart';

class InvoiceDaysTag {
  const InvoiceDaysTag(this.label, this.detail, this.days);
  final String label;
  final String detail;
  final int days;
}

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

DateTime? _date(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final iso = DateTime.tryParse(s);
  if (iso != null) return DateTime.utc(iso.year, iso.month, iso.day);
  // 5 Jan 2027 / 5 January 2027, the shape serviceDate writes.
  final m = RegExp(r'^(\d{1,2})\s+([A-Za-z]{3,9})\.?\s+(\d{4})$')
      .firstMatch(s);
  if (m != null) {
    final month = _months[m.group(2)!.toLowerCase().substring(0, 3)];
    if (month != null) {
      return DateTime.utc(int.parse(m.group(3)!), month,
          int.parse(m.group(1)!));
    }
  }
  // 05/01/2027 as the desk writes it: day first.
  final d = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(s);
  if (d != null) {
    final day = int.parse(d.group(1)!), month = int.parse(d.group(2)!);
    if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
      return DateTime.utc(int.parse(d.group(3)!), month, day);
    }
  }
  return null;
}

String _fmt(DateTime d) {
  const names = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${d.day} ${names[d.month - 1]} ${d.year}';
}

/// Days in a duration as entered: "30 days", "28d", "15-day",
/// "2 weeks". A month is not turned into days — its length was
/// never stated.
int? _durationDays(String raw) {
  final s = raw.toLowerCase();
  final weeks = RegExp(r'(\d{1,3})\s*(?:weeks?|wks?)\b').firstMatch(s);
  if (weeks != null) return int.parse(weeks.group(1)!) * 7;
  final days = RegExp(r'(\d{1,3})\s*(?:days?|d)\b').firstMatch(s);
  if (days != null) return int.parse(days.group(1)!);
  return null;
}

bool _isVisa(InvoiceItem i) =>
    i.heading.toLowerCase().contains('visa') ||
    i.details.any((d) => d.label == 'Visa type');

bool _isHotel(InvoiceItem i) => i.heading.toLowerCase().contains('hotel');

bool _isPackage(InvoiceItem i) =>
    i.heading.toLowerCase().contains('package') ||
    i.details.any((d) => d.label == 'Package');

int _nightsOf(InvoiceItem i) {
  for (final d in i.details) {
    if (d.label == 'Nights') {
      final n = int.tryParse(d.value.trim());
      if (n != null && n > 0) return n;
    }
  }
  final m = RegExp(r'(\d{1,3})\s*nights?\b')
      .firstMatch(i.title.toLowerCase());
  return m == null ? 0 : int.parse(m.group(1)!);
}

/// The nights [items] state. A package states the whole stay; hotel
/// lines are its stops, so theirs add up (the same hotel twice is one
/// stay entered twice, counted once).
int _nightsStated(List<InvoiceItem> items) {
  var nights = 0;
  for (final item in items) {
    if (_isPackage(item)) {
      nights = nights > _nightsOf(item) ? nights : _nightsOf(item);
    }
  }
  if (nights == 0) {
    final seen = <String>{};
    for (final item in items) {
      if (!_isHotel(item)) continue;
      final key = item.title.split(' · ').take(2).join(' · ');
      if (seen.add(key)) nights += _nightsOf(item);
    }
  }
  return nights;
}

/// A visa and nothing else: the day it was applied for, issued or runs
/// out never says how long someone stays, only his own travel and return
/// date together do. A package, a tour or a hotel that only has the word
/// in its name is not one.
bool _visaOnly(InvoiceItem i) =>
    _isVisa(i) &&
    !i.details.any((d) =>
        const {'Package', 'Destination', 'Check-in'}.contains(d.label));

final _nameFact = RegExp(
    r'^(lead )?(traveller|passenger|guest|pilgrim)( name| \d+)?$',
    caseSensitive: false);

/// The travellers a line names, empty when it names nobody. Only the
/// words of the name count: "Test Traveller One · Passport ZZ1000001"
/// is the "Test Traveller One" of the next line.
Set<String> _travellersOn(InvoiceItem i) => {
      for (final d in i.details)
        if (_nameFact.hasMatch(d.label))
          d.value
              .toLowerCase()
              .split(RegExp(r'[\s,;:()·/–—-]+'))
              .takeWhile((w) => w != 'passport' && !w.contains(RegExp(r'\d')))
              .join(' ')
              .trim(),
    }..remove('');

DateTime? _dateOn(InvoiceItem i, String label) {
  for (final d in i.details) {
    if (d.label != label) continue;
    final day = _date(d.value);
    if (day != null) return day;
  }
  return null;
}

/// First and last day of a stay, whose it is ('' when no line says),
/// and whether it holds a flight or travel date, not hotels alone.
class _Stay {
  const _Stay(this.first, this.last, this.who, this.flown);

  /// [parts] as one stay, from the earliest day to the latest.
  _Stay.over(List<_Stay> parts, this.who)
      : first = parts
            .map((p) => p.first)
            .reduce((a, b) => b.isBefore(a) ? b : a),
        last =
            parts.map((p) => p.last).reduce((a, b) => b.isAfter(a) ? b : a),
        flown = parts.any((p) => p.flown);

  final DateTime first, last;
  final String who;
  final bool flown;

  int get days => last.difference(first).inDays + 1;

  /// They share a day, or one begins the day after the other ends.
  bool touches(_Stay o) =>
      o.first.difference(last).inDays <= 1 &&
      first.difference(o.last).inDays <= 1;

  /// [o] lies wholly inside this stay.
  bool holds(_Stay o) => !o.first.isBefore(first) && !o.last.isAfter(last);
}

/// The stays entered as dates on [doc], earliest first.
///
/// Two dates on one line are a stay. Stays that touch or overlap
/// (Makkah, then Madinah) are one, unless their lines name different
/// travellers: those are different trips. A line that names nobody
/// belongs to the stay around it, else to every stay it touches, and
/// hotels inside somebody's flights are that trip, however the names
/// are spelled. A flight or transfer date alone makes no stay; it
/// lengthens one it is within two days of.
List<_Stay> _staysFromDates(InvoiceDoc doc) {
  final pairs = <_Stay>[], single = <_Stay>[];
  void read(DateTime? from, DateTime? to, Set<String> who,
      {bool hotel = false}) {
    final people = who.isEmpty ? const {''} : who;
    if (from != null && to != null) {
      // A last day before the first, or over a year on, is a typing
      // mistake and says nothing.
      if (!to.isAfter(from) || to.difference(from).inDays > 365) return;
      pairs.addAll([for (final w in people) _Stay(from, to, w, !hotel)]);
    } else if (!hotel) {
      final day = from ?? to;
      if (day == null) return;
      single.addAll([for (final w in people) _Stay(day, day, w, true)]);
    }
  }

  for (final item in doc.items) {
    final who = _travellersOn(item);
    if (_visaOnly(item)) {
      final out = _dateOn(item, 'Travel date');
      final back = _dateOn(item, 'Return date');
      if (out != null && back != null) read(out, back, who);
      continue;
    }
    read(_dateOn(item, 'Check-in'), _dateOn(item, 'Check-out'), who,
        hotel: true);
    read(_dateOn(item, 'Departure'), _dateOn(item, 'Return'), who);
    read(_dateOn(item, 'Travel date'), _dateOn(item, 'Return date'), who);
    read(_dateOn(item, 'Service date'), null, who);
  }
  // The Umrah travel details kept on the invoice itself.
  for (final (kind, from, to) in const [
    ('hotels', 'checkIn', 'checkOut'),
    ('flights', 'departOn', 'returnOn'),
    ('transport', 'date', ''),
  ]) {
    for (final row in (doc.travel[kind] as List? ?? const [])) {
      if (row is! Map) continue;
      read(_date('${row[from] ?? ''}'), _date('${row[to] ?? ''}'), const {},
          hotel: kind == 'hotels');
    }
  }

  // Lines that name a traveller first, then the others, by date.
  pairs.sort((a, b) => a.who.isEmpty == b.who.isEmpty
      ? a.first.compareTo(b.first)
      : (a.who.isEmpty ? 1 : -1));
  final stays = <_Stay>[];
  for (final p in pairs) {
    if (p.who.isEmpty && stays.any((s) => s.holds(p))) continue;
    final met = [
      for (final s in stays)
        if ((p.who.isEmpty || s.who == p.who) && s.touches(p)) s,
    ];
    final whose = {p.who, for (final s in met) s.who};
    if (whose.length > 1) whose.remove('');
    stays.removeWhere(met.contains);
    for (final who in whose) {
      stays.add(_Stay.over([
        p,
        for (final s in met)
          if (s.who.isEmpty || s.who == who) s,
      ], who));
    }
  }
  return [
    for (final s in stays)
      if (s.flown || !stays.any((o) => o.flown && o.holds(s)))
        _Stay.over([
          s,
          for (final d in single)
            if ((d.who.isEmpty || s.who.isEmpty || d.who == s.who) &&
                s.first.difference(d.first).inDays <= 2 &&
                d.first.difference(s.last).inDays <= 2)
              d,
        ], s.who),
  ]..sort((a, b) => a.first.compareTo(b.first));
}

/// The package and hotel lines that state nights, by traveller: each
/// one's own with those that name nobody, all of them together when no
/// line names anyone.
List<List<InvoiceItem>> _nightLines(InvoiceDoc doc) {
  final lines = [
    for (final i in doc.items)
      if ((_isPackage(i) || _isHotel(i)) && _nightsOf(i) > 0)
        (i, _travellersOn(i)),
  ];
  final people = {for (final (_, who) in lines) ...who};
  return [
    for (final p in people.isEmpty ? const {''} : people)
      [
        for (final (i, who) in lines)
          if (who.isEmpty || who.contains(p)) i,
      ],
  ];
}

/// More different stays than this are said in one tag, "3–14-day
/// stays": with a tag for each, the row of a bulk agent invoice stood
/// a dozen lines tall in the list.
const _maxStayTags = 3;

/// Every day-tag [doc] has earned from its own entered data: the
/// stay first (separate trips of different lengths each have theirs),
/// then the visa when its days differ from the stay. Empty for a
/// receipt, and empty when nothing on the invoice says how many days
/// it was for.
///
/// Read once per invoice: the list asks again for every comparison of
/// a sort and every row of a search.
List<InvoiceDaysTag> invoiceDaysTags(InvoiceDoc doc) =>
    _known[doc] ??= List.unmodifiable(_readTags(doc));

final _known = Expando<List<InvoiceDaysTag>>();

List<InvoiceDaysTag> _readTags(InvoiceDoc doc) {
  if (doc.kind == 'receipt') return const [];

  // ── The stays, each length with what it was read from ─────────
  final stays = <int, String>{};
  final byLength = <int, Set<String>>{};
  for (final s in _staysFromDates(doc)) {
    if (s.days > 366) continue;
    (byLength[s.days] ??= {}).add('${_fmt(s.first)} to ${_fmt(s.last)}');
  }
  byLength.forEach((days, when) => stays[days] = when.length == 1
      ? 'Stay ${when.single} — $days days, from the dates entered on '
          'this invoice.'
      : 'Stays of $days days: ${when.take(4).join(', ')}'
          '${when.length > 4 ? ' and ${when.length - 4} more' : ''}, '
          'from the dates entered on this invoice.');
  if (stays.isEmpty) {
    // No stay in the dates: the nights entered. Days are nights + 1,
    // the tour's own counting.
    for (final lines in _nightLines(doc)) {
      final nights = _nightsStated(lines);
      if (nights > 0 && nights <= 365) {
        stays[nights + 1] = '$nights night${nights == 1 ? '' : 's'} entered '
            'on this invoice — a ${nights + 1}-day stay.';
      }
    }
  }

  // ── The visa, from the duration entered ───────────────────────
  final visaDays = <int>{};
  for (final item in doc.items) {
    if (!_isVisa(item)) continue;
    int? days;
    for (final d in item.details) {
      if (d.label == 'Duration') days = _durationDays(d.value);
    }
    days ??= _durationDays(item.title);
    if (days != null && days > 0 && days <= 366) visaDays.add(days);
  }

  final lengths = stays.keys.toList()..sort();
  final many = lengths.length > _maxStayTags;
  final tags = <InvoiceDaysTag>[
    if (many)
      InvoiceDaysTag('${lengths.first}–${lengths.last}-day stays',
          'Stays of ${lengths.join(', ')} days entered on this invoice.',
          lengths.first)
    else
      for (final days in lengths)
        InvoiceDaysTag('$days-day stay', stays[days]!, days),
  ];
  for (final days in visaDays.toList()..sort()) {
    if (!many && stays.containsKey(days)) continue;
    tags.add(InvoiceDaysTag('$days-day visa',
        'Visa duration entered on this invoice: $days days.', days));
  }
  // One figure said once: a stay that is exactly the visa's length
  // is just "15 days", with both facts in its detail.
  if (tags.length == 1 && stays.length == 1) {
    final days = stays.keys.single;
    if (visaDays.contains(days)) {
      return [
        InvoiceDaysTag('$days days',
            '${stays[days]} Visa duration entered: $days days.', days),
      ];
    }
  }
  return tags;
}
