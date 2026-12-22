/// Words the desk typed, less what a vendor may not read.
///
/// The title of an invoice line is free text. It says the service, and
/// sometimes also a passport, a phone number, the customer or our own
/// price. This file takes those out piece by piece and leaves the rest.
/// What cannot be told apart stays in the house.
library;

import 'invoice_service_lines.dart' show kAirlines;

/// What stays in the house on ONE line, beside the patterns below: the
/// invoice's customer and booking, the facts held back, our own prices.
class InHouse {
  InHouse({
    Iterable<String> words = const [],
    Iterable<num> prices = const [],
    this.typed = false,
    this.person = false,
    this.visa = false,
    this.ticket = false,
    this.year = 0,
  })  : words = [
          for (final w in {for (final w in words) w.trim()})
            if (w.length > 2) _whole(w),
        ],
        prices = {
          for (final p in prices)
            if (p >= 100) _figure('$p'),
        };

  /// Taken out wherever they stand, the longest first.
  final List<RegExp> words;
  final Set<String> prices;

  /// Free words, as a title is, and no fact under a label of its own. A
  /// number in them goes out only when something says what it is.
  final bool typed;

  /// The line holds a person's facts, so "Male" on it is a gender and
  /// not the city.
  final bool person;
  final bool visa;
  final bool ticket;

  /// The year of the bill. A date far from it is somebody's birth or
  /// passport, not the service. 0 when it is not known.
  final int year;

  /// True for a number that is what we sell for.
  bool isOurPrice(String number) => prices.contains(_figure(number));
}

RegExp _whole(String w) => RegExp(
    '(?<![\\p{L}\\p{N}])${RegExp.escape(w)}(?![\\p{L}\\p{N}])',
    caseSensitive: false,
    unicode: true);

/// "45,000.00" and "45000" are the same figure.
String _figure(String s) {
  final n = num.tryParse(s.replaceAll(RegExp(r'[,\s]'), ''));
  if (n == null) return s;
  return n == n.roundToDouble() ? '${n.round()}' : '$n';
}

// The currencies, with the Urdu and Arabic words for rupee, riyal,
// dirham and dollar written by number: our PDF fonts do not draw them all.
const _cur = r'(?:PKR|SAR|SR|S\.\s?(?:A\.\s?)?R\b\.?|USD|AED|EUR|GBP|QAR|OMR|'
    r'KWD|BHD|MYR|Rs\.?|rupees?|(?:saudi\s+)?riyals?|dirhams?|dollars?|'
    r'(?:US\s?)?\$|£|€|'
    '\u20A8|\uFDFC|\u0631\u0648\u067E\u06D2|\u0631\u0648\u067E\u06CC\u06C1|'
    '\u0631\u0648\u067E\u0626\u06D2|\u0631[\u06CC\u064A]\u0627\u0644|'
    '\u062F\u0631[\u06C1\u0647]\u0645|\u0688\u0627\u0644\u0631)';

const _unit = r'(?:k|lakhs?|lacs?|thousand|hazaa?r)';

/// "per head" in Urdu.
const _urduEach = '\u0641\u06CC\\s+(?:\u06A9\u0633|\u0646\u0641\u0631)';
const _each = r'(?:each\b|per\s+(?:person|pax|head|adult|child|infant|'
    r'traveller|passenger|night|room|vehicle|visa|ticket)\b|'
    r'a\s+(?:person|head)\b)';

/// "/person".
const _slash =
    r'\s*/\s*(?:night|room|person|pax|head|day|vehicle|adult|child)\b';

/// An amount of money that says it is one: a currency, "45k", "/-",
/// "each", "@ 600" (not the time "@ 14:30") or "price 45000", with the
/// words that hang on it.
final _amount = RegExp(
    '(?:@\\s*)?(?:$_urduEach\\s*)?(?:'
    '(?<![A-Za-z])$_cur\\s*[:.-]?\\s*\\d[\\d,]*(?:\\.\\d+)?'
    '(?:\\s?$_unit\\b)?'
    // "600 SAR", but in "3 SAR 600" the amount is the second number.
    '|(?<![\\w.,/-])\\d[\\d,]*(?:\\.\\d+)?\\s?$_unit?\\s*$_cur'
    '(?![A-Za-z])(?!\\s*[:.-]?\\s*\\d)'
    '|(?<![\\w.,/-])\\d+(?:\\.\\d+)?\\s?$_unit\\b'
    '|(?<![\\w.,/-])\\d[\\d,]*(?=\\s*/[=-])'
    '|(?<![\\w.,/-])\\d[\\d,]{2,}(?=$_slash)'
    '|(?<![\\w.,/-])\\d[\\d,]+(?:\\.\\d+)?(?=\\s*$_each)'
    '|\\b(?:price|rate|fare|fees?|cost|sale|sold|selling|total|amount)'
    '\\s*(?:is|of|for|at)?'
    '\\s*[:=-]?\\s*\\d[\\d,]{2,}'
    '|(?<=@\\s*)\\d[\\d,]*(?:\\.\\d+)?(?![\\d:])(?!\\s*(?:am|pm|hrs?)\\b))'
    '(?:\\s*/[=-])?'
    '(?:$_slash)?'
    '(?:\\s*(?:$_each|per\\s+\\w+|a\\s+(?:night|room)\\b|$_urduEach))*',
    caseSensitive: false);

/// 45,000 and 1,25,000; not the days "24,25".
final _thousands =
    RegExp(r'(?<![\w.,/-])\d{1,3}(?:,\d{2})*,\d{3}(?:\.\d+)?(?![\d,\w])');
final _number = RegExp(r'(?<![\w.,/:-])\d[\d,]*(?:\.\d+)?(?![\w/:-])');

/// A figure with all that is joined to it: "45000", "45 000", "3x600",
/// "45000/=", "45000/pax", "300-0000003".
final _figures = RegExp(
    r'(?<![\p{L}\p{N}])(?:[x×*=]\s*)?(?:\d{1,3}(?: \d{3})+(?!\d)|\d+)'
    r'(?:[.,/:x×*=+-]+\d+)*(?:/[=-]|/(?=\p{L}))?[\p{L}\p{N}]*',
    caseSensitive: false,
    unicode: true);

/// What a long number can be besides a price: a date, a year, a time, or
/// a count of days, hours or metres.
final _explained = RegExp(
    r'(?<![\w.,/])(?:(?:\d{4}-\d{1,2}-\d{1,2}|'
    r'\d{1,2}([./-])\d{1,2}\1(?:20)?\d{2}|(20[1-4]\d)|0\d[0-5]\d)'
    r'(?![\w:]|[.,]\d)|14\d\d\s?(?:ah|h)\b|'
    r'\d{1,2}\.\d{2}(?=\s*(?:am|pm|hrs?|hours?)\b)|'
    r'\d{3,4}(?=\s*(?:hrs?|hours?|days?|m|met(?:er|re)s?|km|gb)\b))',
    caseSensitive: false);

/// Words that only stand in our own pricing, with the customer, or in a
/// passport. They and what follows them stay in the house.
final _private = RegExp(
    r'\b(?:price|priced|pricing|rates?|roe|sales?|selling|sells?|sold|'
    r'discount|charge[ds]?|margin|profit|commission|calculation|'
    r'per (?:person|pax|head|vehicle|room|night|traveller|adult|child|'
    r'infant)|passports?|ppt|pp|p/p|nationality|birth|dob|d\.o\.b|born|'
    r'gender|sex|aged?|exp(?:ir(?:y|es?|ing))?|cnic|id card|iqama|'
    r'customers?|clients?|agents?|agency|paid|unpaid|pays?|paying|payment|'
    r'cash|deposit(?:ed)?|dues?|owes?|owed|refund(?:ed)?|advance|balance|'
    r'our|we)\b'
    // …up to the next number set aside for the vendor.
    '[^\uE000-\uEFFF]*',
    caseSensitive: false);

/// Words of our own pricing alone, for our own screens.
final _pricing = RegExp(
    r'\b(?:price|priced|rate|roe|discount)\b|^\(?per \w+(?: per \w+)?\)?$',
    caseSensitive: false);

/// A phone number in the forms the desk types it, with its label.
final _phone = RegExp(
    r'(?:\b(?:phone|mobile|mob|cell|contact|whatsapp)\b\.?\s*(?:no\.?|#)?'
    r'\s*[:.-]?\s*)?'
    r'(?:(?:\+|\b00)\d[\d ()-]{7,15}\d'
    r'|\b92[ -]?3\d{2}[ -]?\d{3}[ -]?\d{4}\b'
    r'|\b0\d{2,3}[ -]?\d{3}[ -]?\d{4,5}\b)',
    caseSensitive: false);
final _written = RegExp(
    r'\+\d[\d ()-]{8,}\d|\b0\d{3}[ -]\d{3}[ -]?\d{4}\b');
final _email = RegExp(r'\S+@\S+\.\w+');
final _idCard = RegExp(r'\b\d{5}-\d{7}-\d\b');

/// A passport number standing by itself: letters then six to nine
/// digits, or nine digits.
final _passportNo =
    RegExp(r'\b(?:[A-Z]{1,3}[ -]?\d{6,9}|\d{9})\b', caseSensitive: false);

/// "Passport no. AB1234567", "PP: AB1234567", "(P/P AB1234567)", "P#
/// AB1234567".
final _passportWords = RegExp(
    r'\(?\b(?:passport|ppt|p[./]?p|p(?=\s*#))\b\.?\s*(?:number|no\.?|#)?'
    r'\s*[:#-]?\s*'
    r'[A-Z]{0,3}[ -]?\d{5,9}\b\)?',
    caseSensitive: false);

/// Our own numbers. The invoice's is on the vendor's paper and a hotel
/// request's was sent to him; a booking's, a quotation's and a receipt's
/// are the customer's.
final _ours = RegExp(
    r'(?:\b(?:booking|bkg|quotation|receipt)\b\s*(?:no\.?|number|#)?\s*:?\s*)?'
    r'\bMF(?!-INV|-REQ)[A-Z]*-[A-Z]{2,}[\w-]*',
    caseSensitive: false);
final _oursForVendor = RegExp(r'\bMF-(?:INV|REQ)[\w-]*');

final _female = RegExp(r'\bfemale\b', caseSensitive: false);
final _male = RegExp(
    r'\bmale\b(?!\s+(?:airport|city|island|atoll|maldives))',
    caseSensitive: false);

/// A nationality standing alone. "Indian" in a longer piece may be an
/// airline or an ocean.
final _nationality = RegExp(
    r'^(?:pakistani|afghani?|indian|bangladeshi|iranian|iraqi|british|'
    r'american|canadian|emirati|egyptian|nepal(?:i|ese)|sri lankan|'
    r'filipin[oa]|indonesian|malaysian|yemeni|syrian|sudanese|somali|'
    r'nigerian|kenyan|uzbek|tajik)(?: national)?$',
    caseSensitive: false);

/// A number the vendor gave us or needs: the word that says so, then the
/// code behind it, and only that.
final _reference = RegExp(
    r'\b(pnr|e-?tickets?|tickets?|tkt|confirmation|conf|hcn|brn|voucher|'
    r'booking ref(?:erence)?|reservation|ref(?:erence)?|groups?|grp|'
    r'flights?|flt|rooms?|rm|bill|invoice|inv|visa|nusuk|masar|mofa|'
    r'application|contract|maktab|terminal|gate)\b'
    r'(\.?\s*(?:nos?\b\.?|numbers?\b|#)?\s*[:.#-]?\s*)'
    r'((?:[A-Z]{1,6}[-/]?|[A-Z][A-Z\d] )?\d[\w/-]*(?:,\d{1,4}\b)*)',
    caseSensitive: false);
final _hcn = RegExp(r'\bHCN[-/ ]?\d[\w-]*', caseSensitive: false);

/// Flight numbers with their airline: "SV 739", "PK 741,742". ("AT" is
/// left out, because it is also a word.)
final _flight = RegExp('\\b(?:'
    '(?:${[for (final (c, _) in kAirlines) if (c != 'AT') c].join('|')})[ -]?'
    r'(?!\d+,000)(?:\d{4}(?:,\d{4})*|\d{3}(?:,\d{3})*|\d{2}(?:,\d{2})*)'
    r'|RS \d{3,4})\b(?![,.]\d)');

/// True when [m] of [_reference] is a number of the vendor's and not a
/// price that happens to stand behind such a word ("ticket 45000").
bool _isReference(Match m, String after, InHouse h) {
  final word = m[1]!.toLowerCase(), code = m[3]!;
  final said = RegExp(r'no|number|#').hasMatch(m[2]!.toLowerCase());
  final letters = RegExp(r'^[A-Za-z]+').firstMatch(code)?[0] ?? '';
  final digits = code.replaceAll(RegExp(r'\D'), '').length;
  if (letters != letters.toUpperCase() ||
      RegExp('^$_cur\$', caseSensitive: false).hasMatch(letters)) {
    return false;
  }
  // The code is in two parts only for a flight: "flight SV 739".
  if (code.contains(' ') && !RegExp(r'^[A-Z][A-Z\d] \d{1,4}\b').hasMatch(code)) {
    return false;
  }
  if (h.prices.contains(_figure(code)) ||
      RegExp('[/-]\$|$_slash', caseSensitive: false).hasMatch(code) ||
      RegExp('^\\s*$_each', caseSensitive: false).hasMatch(after) ||
      after.startsWith(RegExp(r',\d'))) {
    return false;
  }
  // "rooms 204,205" are two numbers of one length; "45,000" is money.
  if (_thousands.hasMatch(code)) {
    final parts = code.split(',');
    if (parts.last == '000' || parts.any((p) => p.length != 3)) return false;
  }
  // A flight has four digits at the most, and a round number behind a
  // room ("double room 350") is a price before it is a door.
  if (word.startsWith('fl') &&
      code.split(RegExp(r'[,/-]')).any((p) => RegExp(r'\d{5}').hasMatch(p))) {
    return false;
  }
  if (RegExp(r'^(?:rooms?|rm)$').hasMatch(word) &&
      !said &&
      RegExp(r'^\d+0$|\d{5}').hasMatch(code)) {
    return false;
  }
  if (word == 'visa') {
    return said ||
        digits >= 10 && !RegExp(r'^(?:0|92)?3\d{2}-?\d{7}$').hasMatch(code);
  }
  if (word.contains('ticket') || word == 'tkt') {
    return said || digits >= 8 || letters.isNotEmpty;
  }
  return true;
}

/// True for text that holds somebody's passport, birth or nationality.
bool speaksOfPerson(String text) {
  final s = text.replaceAll(_reference, ' ').replaceAll(_hcn, ' ');
  return _passportNo.hasMatch(s) ||
      _idCard.hasMatch(s) ||
      RegExp(r'\b(?:passport|ppt|pp|p/p|birth|dob|nationality|gender|cnic)\b',
              caseSensitive: false)
          .hasMatch(s) ||
      s.split(_between).any((p) => _nationality.hasMatch(p.trim()));
}

/// Dates far from [year] ("1984-02-09", "18 Apr 2031"): a birth or a
/// passport's last day.
String _withoutFarDates(String s, int year) => year == 0
    ? s
    : s.replaceAllMapped(
        RegExp(r'\b(?:(\d{4})-\d{1,2}-\d{1,2}|\d{1,2}[-/.]\d{1,2}[-/.](\d{4})|'
            r'\d{1,2}[ -][A-Za-z]{3,9}\.?,?[ -](\d{4}))\b'),
        (m) {
          final y = int.parse(m[1] ?? m[2] ?? m[3]!);
          return y < year - 1 || y > year + 1 ? _cut : m[0]!;
        });

const _cut = '\u0002';

String _tidy(String s) => s
    // "SAR 600 per person × 3 persons" leaves "3 persons", and "3 pax x
    // 45000 = 135000" leaves "3 pax".
    .replaceAll(RegExp('$_cut\\s*[x×*=]\\s*(?=[\\d$_cut])'), _cut)
    .replaceAll(RegExp('(?<=[\\s$_cut])[x×*=]\\s*$_cut|[-/:=]$_cut'), ' ')
    .replaceAll(_cut, ' ')
    .replaceAll(RegExp(r'\(\s*\)'), ' ')
    .replaceAllMapped(RegExp(r'\s+([,.;:)])'), (m) => m[1]!)
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .replaceAll(RegExp(r'^[\s,;:·—–/+&-]+|[\s,;:·—–/+&@-]+$'), '')
    .trim();

/// Latin digits for Urdu and Arabic ones, so one pattern reads both.
String _latin(String s) => s.replaceAllMapped(
    RegExp('[\u0660-\u0669\u06F0-\u06F9]'),
    (m) => '${m[0]!.codeUnitAt(0) & 0xF}');

/// Free text without passport numbers. [bare] also takes out a number
/// that only looks like one.
String withoutPassports(String text, {bool bare = false}) {
  var out = text.replaceAll(_passportWords, _cut);
  if (bare) out = out.replaceAll(_passportNo, _cut);
  return out == text ? text : _tidy(out);
}

/// Text of an invoice line's title without the amounts in it, for our own
/// screens: an amount in a title is what we sell for.
String withoutAmounts(String text) {
  final out = text.replaceAll(_amount, _cut).replaceAll(_thousands, _cut);
  return out == text ? text.trim() : _tidy(out);
}

/// True for a piece of a title that only speaks of our price
/// ("sheet rate", "(per person)").
bool speaksOfPrice(String piece) => _pricing.hasMatch(piece.trim());

/// Text without the amounts that are the line's own [prices], however
/// they are written ("45000", "45000x3"). "Free until 20 Dec, then SAR 200
/// per night" stays whole.
String withoutThesePrices(String text, Iterable<num> prices) {
  final own = InHouse(prices: prices);
  String less(Match m) => RegExp(r'\d[\d,]*(?:\.\d+)?')
          .allMatches(m[0]!)
          .any((n) => own.isOurPrice(n[0]!))
      ? _cut
      : m[0]!;
  final out = text
      .replaceAllMapped(_amount, less)
      .replaceAllMapped(_figures, less);
  return out == text ? text : _tidy(out);
}

/// What a vendor may read of [text], '' when nothing is left.
///
/// [exact] is for a fact that is a number, a date or a count: it is
/// taken as it stands, less our own names, numbers and amounts: a visa
/// number can look exactly like a phone.
String vendorWords(String text, InHouse h, {bool exact = false}) {
  final aside = <String>[];
  // A number of the vendor's is set aside as a character from E000 on:
  // what is cut out ends before it. A date or a count is one from F000
  // on, and is cut with the words around it.
  String hold(String s, [int from = 0xE000]) {
    if (aside.length >= 0x800) return _cut;
    aside.add(s);
    return String.fromCharCode(from + aside.length - 1);
  }

  // Word pastes its bullets as such characters too.
  var s = _latin(text.replaceAll(RegExp('[\uE000-\uF8FF$_cut]'), ' '))
      .replaceAllMapped(_oursForVendor, (m) => hold(m[0]!))
      .replaceAll(_ours, _cut);
  for (final w in h.words) {
    s = s.replaceAll(w, _cut);
  }
  s = s.replaceAll(_email, _cut);
  if (exact) {
    s = _tidy(s
        .replaceAll(_passportWords, _cut)
        .replaceAll(_written, _cut)
        .replaceAll(_amount, _cut));
  } else {
    // The vendor's own numbers are set aside before anything is cut.
    s = s.replaceAllMapped(_reference,
        (m) => _isReference(m, s.substring(m.end), h) ? hold(m[0]!) : m[0]!);
    s = s.replaceAllMapped(_hcn, (m) => hold(m[0]!));
    if (h.ticket) {
      s = s.replaceAllMapped(_flight, (m) => hold(m[0]!));
    }
    s = s
        .replaceAll(_amount, _cut)
        .replaceAll(_thousands, _cut)
        .replaceAll(_phone, _cut)
        .replaceAll(_idCard, _cut)
        .replaceAll(_passportWords, _cut)
        .replaceAll(_passportNo, _cut);
    s = _withoutFarDates(s, h.year).replaceAllMapped(_explained, (m) {
      final year = int.tryParse(m[2] ?? '');
      // A year by itself is this trip's, or somebody's birth or passport.
      final far = year != null &&
          (h.isOurPrice(m[2]!) ||
              h.typed && h.year > 0 && (year - h.year).abs() > 1);
      return far ? m[0]! : hold(m[0]!, 0xF000);
    });
    // Any other long number may be a price or a paper of the traveller's.
    s = s.replaceAllMapped(h.typed ? _figures : _number, (m) {
      final run = m[0]!;
      // The days "24,25" are two small numbers, not one long one.
      if (RegExp(r'^\d{1,2}(?:,\d{1,2})+$').hasMatch(run)) return run;
      final long = run.split(RegExp(r'[^\d., ]+')).any((n) =>
          h.isOurPrice(n) ||
          n.replaceAll(RegExp(r'\D'), '').length > (h.typed ? 2 : 3));
      return long ? _cut : run;
    });
    s = s.replaceAllMapped(RegExp(r'\(([^()]*)\)'), (m) {
      final inside = _clauses(m[1]!, h);
      return inside.isEmpty ? _cut : '($inside)';
    });
    s = _clauses(s, h);
  }
  return s.replaceAllMapped(RegExp('[\uE000-\uF8FF]'),
      (m) => aside[m[0]!.codeUnitAt(0) & 0xFFF]);
}

final _between = RegExp(r'\s+[·|–—-]\s+|\s*[,;\n]\s*');

/// [s] piece by piece, each with the mark that stood before it: a piece
/// that is taken out leaves no ", ," behind.
String _clauses(String s, InHouse h) {
  final out = StringBuffer();
  var from = 0;
  var mark = '';
  void piece(String p) {
    final kept = _clause(p, h);
    if (kept.isEmpty) return;
    if (out.isNotEmpty) out.write(mark);
    out.write(kept);
  }

  for (final m in _between.allMatches(s)) {
    piece(s.substring(from, m.start));
    mark = m[0]!;
    from = m.end;
  }
  piece(s.substring(from));
  return out.toString();
}

String _clause(String piece, InHouse h) {
  var s = piece.replaceAll(_private, _cut).replaceAll(_female, _cut);
  if (h.person) s = s.replaceAll(_male, _cut);
  final touched = s.contains(_cut);
  if (touched) {
    // "two visas for Mr (the customer)" is "two visas".
    s = s.replaceAll(
        RegExp(
            '(?:\\b(?:for|of|to|by|from|with|at|and|in|on|via|ref|c/o|mrs?|ms)'
            '\\b\\.?\\s*)+$_cut',
            caseSensitive: false),
        _cut);
  }
  s = _tidy(s);
  if (touched && !RegExp('\\p{L}{3}|[\uE000-\uF8FF]', unicode: true).hasMatch(s)) {
    return '';
  }
  if (_nationality.hasMatch(s) ||
      (h.visa || h.person) &&
          RegExp(r'^(?:male|m|f)$', caseSensitive: false).hasMatch(s)) {
    return '';
  }
  return RegExp('[\\p{L}\\p{N}\uE000-\uF8FF]', unicode: true).hasMatch(s)
      ? s
      : '';
}

final _count = RegExp(
    r'^\d+(?:\s+(?:adults?|child(?:ren)?|infants?|persons?|people|pax|guests?|'
    r'travellers?|passengers?|pilgrims?))?'
    r'(?:\s*,\s*\d+\s+(?:adults?|child(?:ren)?|infants?))*'
    r'(?:\s*\(\d+ in all\))?$',
    caseSensitive: false);

/// A fact about persons: a count ("2 adults, 1 child"), or the names and
/// nothing else of the record that stands behind them ("Ali Raza ·
/// Passport … · Male · DOB …", "Ali Raza, ZZ1000001, Male, 3 Feb 1991").
String vendorNames(String value, InHouse h) {
  final whole = value.trim();
  if (_count.hasMatch(whole)) return whole;
  return namesIn(value, h).join(', ');
}

List<String> namesIn(String value, [InHouse? h]) {
  if (_count.hasMatch(value.trim())) return const [];
  final out = <String>[];
  for (final row in value.split('\n')) {
    var first = row.split(RegExp(r'\s+[·|–—-]\s+|[;\t]')).first;
    for (final w in h?.words ?? const <RegExp>[]) {
      first = first.replaceAll(w, _cut);
    }
    final pieces = [
      for (final p in first
          .replaceAll(_passportWords, _cut)
          .replaceAll(_passportNo, _cut)
          .split(','))
        p.trim(),
    ];
    // Names behind each other, or one name and his record behind it?
    final record = pieces.skip(1).any((p) =>
        !RegExp(r'\p{L}', unicode: true).hasMatch(p) ||
        RegExp(r'\d').hasMatch(p) ||
        RegExp(r'^(?:male|female|m|f)$', caseSensitive: false).hasMatch(p) ||
        _private.hasMatch(p) ||
        _nationality.hasMatch(p));
    for (final p in record ? pieces.take(1) : pieces) {
      final name = _name(p);
      if (name.isNotEmpty && !out.contains(name)) out.add(name);
    }
  }
  return out;
}

/// One name: its words up to the first that is a number or a fact.
String _name(String s) {
  final kept = <String>[];
  for (final w in s.replaceAll(_cut, ' ').split(RegExp(r'\s+'))) {
    final bare = w.replaceAll(RegExp(r'^\(+|[).,:]+$'), '');
    if (RegExp(r'\d').hasMatch(w) ||
        RegExp(r'^(?:(?:fe)?male|\([mf]\))$', caseSensitive: false)
            .hasMatch(w.startsWith('(') && w.length == 3 ? w : bare) ||
        _private.matchAsPrefix(bare)?.end == bare.length && bare.isNotEmpty) {
      break;
    }
    kept.add(w);
  }
  final name = _tidy(kept.join(' '));
  return _nationality.hasMatch(name) ? '' : name;
}
