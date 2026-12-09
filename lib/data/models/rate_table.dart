/// The rate table: what one riyal, dollar or dirham is worth in rupees.
///
/// Two numbers for each currency, each with one job:
///
///   market rate   what one unit costs us (the bank's rate sheet), for
///                 supplier costs and bills
///   agency ROE    what we charge customers: the market rate plus a
///                 cushion, rounded up to the next Rs 0.50, for prices
///
/// Each number carries since when and who set it, every save carries a
/// review stamp per currency, and every save adds one entry to the
/// history document (`settings/fxRatesLog`), oldest first.
///
/// ── RATES ARE COUNTED IN TEN-THOUSANDTHS ──────────────────────────────
///
/// A rate is typed with up to 4 decimals and parsed into integer
/// ten-thousandths ([parseRateUnits]); the stored double is the one those
/// units give back, so 76.5 typed is stored 76.5 and printed 76.50, and
/// 74.9235 is stored and printed 74.9235. Every comparison and the
/// suggested agency ROE work on the integer units, never on doubles:
/// 74.92 + 1.50 in doubles is 76.42000000000002, and "rounded up to the
/// next Rs 0.50" must not depend on that last digit.
///
/// ── THE SWITCH ────────────────────────────────────────────────────────
///
/// The table is LIVE once `firstRatesAt` is a non-empty string. The first
/// save sets it, in the same write as the first history entry, and must
/// carry all three currencies with both numbers, so no currency is ever
/// half-switched ([RateTable.isLive], [applyRateEdit]).
///
/// Pure: no Flutter, no Firebase. The Firestore side is
/// `lib/data/rate_table_repo.dart`.
library;

/// Decision 6: the currencies the table holds. PKR is the base and is
/// never stored: it is always 1.
const kRateCurrencies = ['SAR', 'USD', 'AED'];

/// Decision 2: a currency not reviewed for this many days is review due.
const kRateReviewDays = 7;

/// Decision 3: rupees added to the market rate for the suggested agency
/// ROE, until the owner types another cushion.
const kDefaultCushion = {'SAR': 1.5, 'USD': 5.5, 'AED': 1.5};

/// Ten-thousandths: 76.5 is 765000 units.
const kRateUnit = 10000;

/// Rs 0.50 in units: the agency ROE is rounded UP to a multiple of this.
const kRoeStepUnits = 5000;

/// The history document holds at most this many entries (about 300 bytes
/// each, so about 750 KB, under Firestore's 1 MiB document limit).
const kRateHistoryCap = 2500;

const kRateTablePath = 'settings/fxRates';
const kRateLogPath = 'settings/fxRatesLog';

/// The procurement desk's old table, kept as it is and read only.
const kLegacyDeskRatesPath = 'settings/currencyRates';

/// Pakistan time. No daylight saving, so a fixed offset is exact.
const kPkOffset = Duration(hours: 5);

// ── Numbers ──────────────────────────────────────────────────────────────

/// Digits, optionally a point and more digits. Signs, exponents and
/// letters are text, not a rate.
final RegExp _plainNumber = RegExp(r'^(\d*)(?:\.(\d*))?$');

/// Commas and spaces are ignored: "1,234.5" and " 280 " are numbers.
final RegExp _ignoredInNumbers = RegExp(r'[,\s]');

/// More whole digits than this cannot be counted exactly in
/// ten-thousandths on the web, where an int is a JavaScript number.
const int _maxWholeDigits = 11;

/// The largest number of units a rate may have: 11 whole digits and 4
/// decimals.
const int _maxUnits = 999999999999999;

/// [raw] as integer units, with at most [maxDecimals] decimals, or null.
int? _parseUnits(String raw, {required int maxDecimals}) {
  final s = raw.replaceAll(_ignoredInNumbers, '');
  final m = _plainNumber.firstMatch(s);
  if (m == null) return null;
  final whole = (m.group(1) ?? '').replaceFirst(RegExp(r'^0+'), '');
  final frac = m.group(2) ?? '';
  if ((m.group(1) ?? '').isEmpty && frac.isEmpty) return null;
  if (frac.length > maxDecimals) return null;
  if (whole.length > _maxWholeDigits) return null;
  final w = whole.isEmpty ? 0 : int.parse(whole);
  final f = frac.isEmpty ? 0 : int.parse(frac.padRight(4, '0'));
  return w * kRateUnit + f;
}

/// "76.5" › 765000; "74.9235" › 749235; "1,234.5" › 12345000.
///
/// Null for blank, text, a number that is not above 0, more than 4
/// decimals, or more whole digits than can be counted exactly.
int? parseRateUnits(String raw) {
  final units = _parseUnits(raw, maxDecimals: 4);
  return units == null || units <= 0 ? null : units;
}

/// A cushion: 0 or more, in rupees, with at most 2 decimals. Null
/// otherwise.
int? _parseCushionUnits(String raw) => _parseUnits(raw, maxDecimals: 2);

/// `(rate * 10000).round()`. A non-finite rate (NaN or infinity, which a
/// document written outside the console could hold) is 0 units rather
/// than an exception.
int rateToUnits(double rate) => rate.isFinite ? (rate * kRateUnit).round() : 0;

double unitsToRate(int units) => units / kRateUnit;

/// [units] with at least [minDecimals] and at most 4 decimals, trailing
/// zeros dropped down to the minimum. No grouping.
String _formatUnits(int units, {required int minDecimals}) {
  final abs = units.abs();
  final whole = abs ~/ kRateUnit;
  var frac = (abs % kRateUnit).toString().padLeft(4, '0');
  while (frac.length > minDecimals && frac.endsWith('0')) {
    frac = frac.substring(0, frac.length - 1);
  }
  final body = frac.isEmpty ? '$whole' : '$whole.$frac';
  return units < 0 ? '-$body' : body;
}

/// 2 to 4 decimals, no grouping: 76.5 › "76.50", 280 › "280.00",
/// 74.9235 › "74.9235", 74.925 › "74.925".
///
/// Never more than 4 decimals. A stored rate with more (only an old
/// quotation's ROE can have them: the builder before step 1 took any
/// number of decimals) prints rounded to 4: 76.123456 › "76.1235". This
/// is the printed text only; the figures were worked out with the stored
/// rate and do not change.
String formatRate(double rate) =>
    _formatUnits(rateToUnits(rate), minDecimals: 2);

/// The documents' own text for a rate with at most 2 decimals — a whole
/// number without decimals, otherwise exactly 2 (`v.toStringAsFixed(v ==
/// v.roundToDouble() ? 0 : 2)`) — and a rate with 3 or 4 decimals as
/// typed: 77 › "77"; 76.5 › "76.50"; 74.9235 › "74.9235".
///
/// A stored rate with more than 4 decimals prints rounded to 4, as
/// [formatRate] prints it, so one document never shows one rate two ways:
/// 76.123456 › "76.1235".
String formatRateShort(double rate) {
  final units = rateToUnits(rate);
  return units % kRateUnit == 0
      ? _formatUnits(units, minDecimals: 0)
      : _formatUnits(units, minDecimals: 2);
}

/// A cushion as rupees to 2 decimals, no grouping: 1.5 › "1.50", 2 ›
/// "2.00", 5.5 › "5.50" (the activity line "SAR cushion 1.50 › 2.00",
/// design 10.2).
///
/// A typed cushion has at most 2 decimals. A stored one with more (only a
/// document written outside the console) prints rounded to the nearest
/// paisa: 1.555 › "1.56". This is the printed text only.
String formatCushion(double cushion) {
  final units = rateToUnits(cushion);
  final paisa = (units.abs() + 50) ~/ 100;
  final body = '${paisa ~/ 100}.${(paisa % 100).toString().padLeft(2, '0')}';
  return units < 0 && paisa > 0 ? '-$body' : body;
}

/// Decision 3: market + cushion, rounded UP to the next Rs 0.50, in units.
/// 74.92 + 1.50 › 76.50; 75.00 + 1.50 › 76.50 (already on the step).
double suggestedRoe(double market, double cushion) {
  final sum = rateToUnits(market) + rateToUnits(cushion);
  var steps = sum ~/ kRoeStepUnits;
  if (sum > 0 && sum % kRoeStepUnits != 0) steps += 1;
  return unitsToRate(steps * kRoeStepUnits);
}

// ── Review dates (decision 2) ────────────────────────────────────────────

/// Never reviewed, or reviewed more than 7 × 24 hours before [now].
/// Exactly 7 × 24 hours is not yet stale.
bool isRateStale(DateTime? reviewedAt, DateTime now) =>
    reviewedAt == null ||
    now.difference(reviewedAt) > const Duration(days: kRateReviewDays);

/// Pakistan wall-clock fields, carried in a UTC DateTime so that nothing
/// below depends on the time zone of the machine running it.
DateTime _pk(DateTime t) => t.toUtc().add(kPkOffset);

/// Midnight of the Pakistan date of [t], as Pakistan wall-clock fields.
DateTime _pkMidnight(DateTime t) {
  final p = _pk(t);
  return DateTime.utc(p.year, p.month, p.day);
}

/// The first Monday 00:00 Pakistan time strictly after the Pakistan date
/// of [lastReview], as a UTC instant. Mon 7 Dec 10:05 › Mon 14 Dec 00:00
/// (2026-12-13T19:00:00Z); Mon 14 Dec 00:30 › Mon 21 Dec.
DateTime nextWeeklyReview(DateTime lastReview) {
  final day = _pkMidnight(lastReview);
  return day.add(Duration(days: 8 - day.weekday)).subtract(kPkOffset);
}

/// This week's Monday 00:00 Pakistan time (on or before [now]), as
/// Pakistan wall-clock fields.
DateTime _pkWeekMonday(DateTime now) {
  final day = _pkMidnight(now);
  return day.subtract(Duration(days: day.weekday - 1));
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _weekdaysLong = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
  'Sunday',
];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct',
  'Nov', 'Dec',
];
const _monthsLong = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December',
];

String _two(int n) => n.toString().padLeft(2, '0');
String _hm(DateTime p) => '${_two(p.hour)}:${_two(p.minute)}';

/// "Mon 7 Dec", Pakistan time.
String pkDay(DateTime utc) {
  final p = _pk(utc);
  return '${_weekdays[p.weekday - 1]} ${p.day} ${_months[p.month - 1]}';
}

/// "Mon 7 Dec 2026 · 10:05", Pakistan time.
String pkDayTime(DateTime utc) {
  final p = _pk(utc);
  return '${pkDay(utc)} ${p.year} · ${_hm(p)}';
}

/// "Tuesday, 8 December 2026", Pakistan time.
String pkLongDate(DateTime utc) {
  final p = _pk(utc);
  return '${_weekdaysLong[p.weekday - 1]}, ${p.day} '
      '${_monthsLong[p.month - 1]} ${p.year}';
}

/// "14 Dec", Pakistan time.
String pkDayMonth(DateTime utc) {
  final p = _pk(utc);
  return '${p.day} ${_months[p.month - 1]}';
}

/// "Mon 7 Dec, 10:05", Pakistan time.
String pkDayTimeShort(DateTime utc) => '${pkDay(utc)}, ${_hm(_pk(utc))}';

// ── Reading stored values (never throws) ─────────────────────────────────

Map<Object?, Object?> _map(Object? v) =>
    v is Map ? Map<Object?, Object?>.from(v) : const {};

String _str(Object? v) => v is String ? v : '';

int _int(Object? v) {
  if (v is int) return v;
  if (v is double && v.isFinite && v.abs() < 1e15) return v.toInt();
  return 0;
}

/// A stored rate as its ten-thousandths, or null when it is not a number
/// above 0 that can be counted exactly. A number written as text is not a
/// rate: the console always writes numbers, so text means the document
/// was written some other way.
int? _storedUnits(Object? v) {
  if (v is! num) return null;
  final units = rateToUnits(v.toDouble());
  return units > 0 && units <= _maxUnits ? units : null;
}

/// A stored cushion, to the nearest ten-thousandth, or null when it is not
/// a number of 0 or more.
double? _storedCushion(Object? v) => v is num && v.isFinite && v >= 0
    ? unitsToRate(rateToUnits(v.toDouble()))
    : null;

String _code(String raw) => raw.trim().toUpperCase();

// ── The table ────────────────────────────────────────────────────────────

/// When, by whom, and that person's name. [by] is the login address: it
/// is stored so a later rule can check it, and is never shown or logged.
class RateStamp {
  const RateStamp({this.at = '', this.by = '', this.byName = ''});

  static const none = RateStamp();

  /// ISO 8601, UTC.
  final String at;
  final String by;
  final String byName;

  DateTime? get when => at.isEmpty ? null : DateTime.tryParse(at)?.toUtc();

  factory RateStamp.fromMap(Object? m) {
    final map = _map(m);
    return RateStamp(
        at: _str(map['at']), by: _str(map['by']), byName: _str(map['byName']));
  }

  Map<String, String> toMap() => {'at': at, 'by': by, 'byName': byName};
}

/// One currency's two numbers, its cushion and its three stamps.
class RateRow {
  const RateRow({
    required this.code,
    required this.market,
    required this.agency,
    required this.cushion,
    this.marketSet = RateStamp.none,
    this.agencySet = RateStamp.none,
    this.reviewed = RateStamp.none,
  });

  final String code;

  /// PKR for one unit, for costs.
  final double market;

  /// PKR for one unit, for prices.
  final double agency;

  /// Rupees added to [market] for the suggested agency ROE.
  final double cushion;

  /// When and by whom [market] was last changed. A save that keeps the
  /// number does not touch it.
  final RateStamp marketSet;

  /// As [marketSet], for [agency].
  final RateStamp agencySet;

  /// Every save that includes this currency, changed or not. Drives the
  /// 7-day state ([isRateStale]).
  final RateStamp reviewed;

  int get gapUnits => rateToUnits(agency) - rateToUnits(market);

  /// Agency ROE minus market rate: 1.58 for SAR 74.92 / 76.50.
  double get gap => unitsToRate(gapUnits);

  /// The gap as a percentage of the market rate, to one decimal: 2.1 for
  /// SAR 74.92 / 76.50.
  double get gapPercent {
    final m = rateToUnits(market);
    if (m <= 0) return 0;
    return (gapUnits * 1000 / m).round() / 10;
  }
}

/// `settings/fxRates`: the rates in force.
class RateTable {
  const RateTable({
    this.version = 0,
    this.firstRatesAt = '',
    this.updatedAt = '',
    this.updatedBy = '',
    this.updatedByName = '',
    this.rows = const {},
  });

  /// No document, or one with nothing in it: not live.
  static const empty = RateTable();

  /// 1 after the first save, +1 on every save. A save refuses when it
  /// changed since the form was opened.
  final int version;

  /// Set by the first save, never changed. The switch: see [isLive].
  final String firstRatesAt;

  final String updatedAt;

  /// The saver's login address: stored, never shown or logged.
  final String updatedBy;
  final String updatedByName;

  /// By currency code. A currency whose market rate or agency ROE is not
  /// a number above 0 in the document is absent.
  final Map<String, RateRow> rows;

  /// True once the owner has saved the first rates. Until then new
  /// quotations, the desk and the server use what they used before.
  bool get isLive => firstRatesAt.isNotEmpty;

  /// PKR for one unit, for costs; 1 for PKR; null when the table has no
  /// such currency.
  double? marketFor(String code) {
    final c = _code(code);
    return c == 'PKR' ? 1 : rows[c]?.market;
  }

  /// PKR for one unit, for prices; 1 for PKR; null when the table has no
  /// such currency.
  double? agencyFor(String code) {
    final c = _code(code);
    return c == 'PKR' ? 1 : rows[c]?.agency;
  }

  /// Tolerant: never throws.
  ///
  /// A table edited by hand is read as every reader reads it (design
  /// 10.2; the `tableRead` cases of tool/rules/fxrates.fixtures.json,
  /// which the server's reader meets too):
  ///   - a rate stored as text leaves that currency out;
  ///   - a pair with either number at 0 or below leaves that currency out;
  ///   - a rate with more than 4 decimals is read rounded to 4, so one
  ///     that rounds to 0 is at 0 and leaves its currency out.
  /// A currency left out is "no rate yet", exactly as one never typed:
  /// no hidden rate. A missing map, or a currency outside
  /// [kRateCurrencies], is left out too. A missing or bad cushion reads
  /// as the default one.
  factory RateTable.fromMap(Map<String, dynamic>? m) {
    if (m == null) return empty;
    final market = _map(m['market']);
    final agency = _map(m['agency']);
    final cushion = _map(m['cushion']);
    final marketSet = _map(m['marketSet']);
    final agencySet = _map(m['agencySet']);
    final reviewed = _map(m['reviewed']);
    final rows = <String, RateRow>{};
    for (final code in kRateCurrencies) {
      final mk = _storedUnits(market[code]);
      final ag = _storedUnits(agency[code]);
      if (mk == null || ag == null) continue;
      rows[code] = RateRow(
        code: code,
        market: unitsToRate(mk),
        agency: unitsToRate(ag),
        cushion: _storedCushion(cushion[code]) ?? kDefaultCushion[code] ?? 0,
        marketSet: RateStamp.fromMap(marketSet[code]),
        agencySet: RateStamp.fromMap(agencySet[code]),
        reviewed: RateStamp.fromMap(reviewed[code]),
      );
    }
    return RateTable(
      version: _int(m['version']),
      firstRatesAt: _str(m['firstRatesAt']),
      updatedAt: _str(m['updatedAt']),
      updatedBy: _str(m['updatedBy']),
      updatedByName: _str(m['updatedByName']),
      rows: rows,
    );
  }

  /// Exactly the stored shape: every key, the currencies in the order
  /// SAR, USD, AED.
  Map<String, dynamic> toMap() {
    final ordered = [for (final code in kRateCurrencies) ?rows[code]];
    return {
      'schema': 1,
      'version': version,
      'firstRatesAt': firstRatesAt,
      'updatedAt': updatedAt,
      'updatedBy': updatedBy,
      'updatedByName': updatedByName,
      'market': {for (final r in ordered) r.code: r.market},
      'marketSet': {for (final r in ordered) r.code: r.marketSet.toMap()},
      'agency': {for (final r in ordered) r.code: r.agency},
      'agencySet': {for (final r in ordered) r.code: r.agencySet.toMap()},
      'cushion': {for (final r in ordered) r.code: r.cushion},
      'reviewed': {for (final r in ordered) r.code: r.reviewed.toMap()},
    };
  }
}

// ── The history ──────────────────────────────────────────────────────────

/// One currency in one save. The `...From` numbers are what the table
/// held before the save, null on the first save.
class RateChange {
  const RateChange({
    required this.code,
    this.marketFrom,
    required this.marketTo,
    this.agencyFrom,
    required this.agencyTo,
    this.cushionFrom,
    required this.cushion,
  });

  final String code;
  final double? marketFrom;
  final double marketTo;
  final double? agencyFrom;
  final double agencyTo;

  /// The cushion before the save (design 10.2).
  final double? cushionFrom;

  /// The cushion the save stored.
  final double cushion;

  /// The save set the market rate: a first rate, or a new number.
  bool get marketMoved => _numberMoved(marketFrom, marketTo);

  /// The save set the agency ROE: a first rate, or a new number.
  bool get agencyMoved => _numberMoved(agencyFrom, agencyTo);

  /// The save changed the cushion. Never on a first rate: there was no
  /// cushion before it.
  bool get cushionMoved {
    final from = cushionFrom;
    return from != null && rateToUnits(from) != rateToUnits(cushion);
  }

  /// Null when [m] is not a change (no code, or a rate that is not a
  /// number above 0): a history line that cannot be read is skipped, not
  /// shown as zero. A cushion that is not a number of 0 or more reads as
  /// 0, and as no cushion before.
  static RateChange? fromMap(Object? m) {
    final map = _map(m);
    final code = _code(_str(map['code']));
    final to = _storedUnits(map['marketTo']);
    final agencyTo = _storedUnits(map['agencyTo']);
    if (code.isEmpty || to == null || agencyTo == null) return null;
    final from = _storedUnits(map['marketFrom']);
    final agencyFrom = _storedUnits(map['agencyFrom']);
    return RateChange(
      code: code,
      marketFrom: from == null ? null : unitsToRate(from),
      marketTo: unitsToRate(to),
      agencyFrom: agencyFrom == null ? null : unitsToRate(agencyFrom),
      agencyTo: unitsToRate(agencyTo),
      cushionFrom: _storedCushion(map['cushionFrom']),
      cushion: _storedCushion(map['cushion']) ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'code': code,
        'marketFrom': marketFrom,
        'marketTo': marketTo,
        'agencyFrom': agencyFrom,
        'agencyTo': agencyTo,
        'cushionFrom': cushionFrom,
        'cushion': cushion,
      };
}

bool _numberMoved(double? from, double to) =>
    from == null || rateToUnits(from) != rateToUnits(to);

/// One save, as one element of `settings/fxRatesLog.entries`.
class RateLogEntry {
  const RateLogEntry({
    required this.id,
    required this.version,
    required this.at,
    required this.by,
    required this.byName,
    required this.kind,
    required this.reason,
    this.note = '',
    this.changes = const [],
  });

  /// "r" + [version], at least 4 digits: "r0042".
  final String id;

  /// The table version this save produced.
  final int version;

  /// ISO 8601, UTC.
  final String at;

  /// The saver's login address: stored, never shown or logged.
  final String by;
  final String byName;

  /// "first" for the first save; "review" when the save changed no number
  /// of any currency in it (market rate, agency ROE or cushion); "change"
  /// otherwise. A new cushion alone is a change (design 10.2).
  final String kind;

  /// 1-80 characters.
  final String reason;

  /// 0-200 characters.
  final String note;
  final List<RateChange> changes;

  /// For a save in which only cushions changed (no market rate and no
  /// agency ROE moved): the currencies whose cushion it changed, in the
  /// order SAR, USD, AED. Empty for any other save: the first save, a
  /// review, or a save that set a rate. The rates screen's snack for such
  /// a save says one sentence for each (design 10.2).
  List<String> get cushionOnlyCodes {
    if (changes.any((c) => c.marketMoved || c.agencyMoved)) return const [];
    return [
      for (final code in kRateCurrencies)
        if (changes.any((c) => c.code == code && c.cushionMoved)) code,
    ];
  }

  /// A save in which only cushions changed: [cushionOnlyCodes] is not
  /// empty.
  bool get isCushionOnly => cushionOnlyCodes.isNotEmpty;

  /// Tolerant: never throws.
  factory RateLogEntry.fromMap(Map<String, dynamic> m) => RateLogEntry(
        id: _str(m['id']),
        version: _int(m['version']),
        at: _str(m['at']),
        by: _str(m['by']),
        byName: _str(m['byName']),
        kind: _str(m['kind']),
        reason: _str(m['reason']),
        note: _str(m['note']),
        changes: [
          for (final c in m['changes'] is List ? m['changes'] as List : const [])
            ?RateChange.fromMap(c),
        ],
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'version': version,
        'at': at,
        'by': by,
        'byName': byName,
        'kind': kind,
        'reason': reason,
        'note': note,
        'changes': [for (final c in changes) c.toMap()],
      };
}

// ── A save ───────────────────────────────────────────────────────────────

/// One currency as typed: every field is the raw text of its box.
class RateEditLine {
  const RateEditLine({
    required this.code,
    required this.market,
    required this.agency,
    required this.cushion,
  });

  final String code;
  final String market;
  final String agency;
  final String cushion;

  @override
  bool operator ==(Object other) =>
      other is RateEditLine &&
      other.code == code &&
      other.market == market &&
      other.agency == agency &&
      other.cushion == cushion;

  @override
  int get hashCode => Object.hash(code, market, agency, cushion);

  @override
  String toString() =>
      'RateEditLine($code, market: $market, agency: $agency, '
      'cushion: $cushion)';
}

/// What the owner typed, and the table version the form was opened on.
class RateEdit {
  const RateEdit({
    required this.lines,
    required this.reason,
    this.note = '',
    required this.openedVersion,
    required this.first,
  });

  final List<RateEditLine> lines;
  final String reason;
  final String note;

  /// [RateTable.version] when the form was opened.
  final int openedVersion;

  /// The first-rates form (true) or Change rates (false).
  final bool first;

  @override
  bool operator ==(Object other) {
    if (other is! RateEdit ||
        other.reason != reason ||
        other.note != note ||
        other.openedVersion != openedVersion ||
        other.first != first ||
        other.lines.length != lines.length) {
      return false;
    }
    for (var i = 0; i < lines.length; i++) {
      if (other.lines[i] != lines[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(lines), reason, note, openedVersion, first);

  @override
  String toString() => 'RateEdit(first: $first, openedVersion: '
      '$openedVersion, reason: $reason, note: $note, lines: $lines)';
}

sealed class RateEditOutcome {
  const RateEditOutcome();
}

/// The table to write and the history entry to append.
class RateEditApplied extends RateEditOutcome {
  const RateEditApplied({required this.next, required this.entry});

  final RateTable next;
  final RateLogEntry entry;
}

/// Nothing to write, and why, in words for the person who typed it.
class RateEditRefused extends RateEditOutcome {
  const RateEditRefused(this.message);

  final String message;
}

const _staleForm = 'Someone saved the rates while you were typing. Nothing '
    'was saved. Close this and open Change rates again to see the new '
    'numbers.';
const _firstNeedsAll = 'Type both numbers for SAR, USD and AED. The first '
    'save sets all three.';
const _noReason = 'Type a reason, for example Weekly review.';

/// The example figures of refusals 4, 5 and 6 for each currency: its
/// sample market rate, agency ROE and cushion, the figures of the rates
/// screen (design 4.2, 6.1 and 10.2).
const _refusalExamples = {
  'SAR': (market: '74.92', agency: '76.50', cushion: '1.50'),
  'USD': (market: '280.95', agency: '286.50', cushion: '5.50'),
  'AED': (market: '76.50', agency: '78.00', cushion: '1.50'),
};

const _reasonMaxChars = 80;
const _noteMaxChars = 200;

/// [s] trimmed and cut to [max] characters (code points), so a stored
/// entry keeps the size the history's cap was worked out for.
String _clip(String s, int max) {
  final t = s.trim();
  final runes = t.runes;
  return runes.length <= max
      ? t
      : String.fromCharCodes(runes.take(max)).trimRight();
}

bool _blank(String raw) => raw.replaceAll(_ignoredInNumbers, '').isEmpty;

/// The next table and its history entry, or the reason there are none.
///
/// Never throws. Refusals, checked in this order (each across the
/// currencies in the order SAR, USD, AED):
///   1. the table's version moved since the form was opened;
///   2. a first save on a live table, or a change on a table that is not
///      live (both read as 1: the form is out of date);
///   3. a first save without both numbers for each of SAR, USD and AED;
///   4. a market rate [parseRateUnits] refuses;
///   5. an agency ROE [parseRateUnits] refuses;
///   6. a cushion that is not 0 or more with at most 2 decimals;
///   7. an agency ROE below the market rate;
///   8. no reason.
/// Refusals 4-6 give the currency's own figures as their example: SAR
/// 74.92 / 76.50 / 1.50, USD 280.95 / 286.50 / 5.50, AED 76.50 / 78.00 /
/// 1.50 (design 10.2).
///
/// A line whose code is not SAR, USD or AED is ignored, and only the first
/// line of each code is read.
///
/// The entry is `first` on the first save; `change` when any number of a
/// currency in the save moved, a new cushion alone included (design 10.2);
/// `review` when none did. Each change carries the numbers before the
/// save (`marketFrom`, `agencyFrom`, `cushionFrom`; null on the first
/// save).
RateEditOutcome applyRateEdit(
  RateTable current,
  RateEdit edit, {
  required String by,
  required String byName,
  required DateTime now,
}) {
  if (edit.openedVersion != current.version) {
    return const RateEditRefused(_staleForm);
  }
  if (edit.first == current.isLive) {
    return const RateEditRefused(_staleForm);
  }

  final lines = <String, RateEditLine>{};
  for (final l in edit.lines) {
    final code = _code(l.code);
    if (kRateCurrencies.contains(code)) lines.putIfAbsent(code, () => l);
  }
  final codes = [
    for (final c in kRateCurrencies)
      if (lines.containsKey(c)) c,
  ];

  bool typedBoth(String c) {
    final l = lines[c];
    return l != null && !_blank(l.market) && !_blank(l.agency);
  }

  if (edit.first && !kRateCurrencies.every(typedBoth)) {
    return const RateEditRefused(_firstNeedsAll);
  }
  for (final c in codes) {
    if (parseRateUnits(lines[c]!.market) == null) {
      return RateEditRefused('Type the $c market rate as a number above 0, '
          'with up to 4 decimals, for example '
          '${_refusalExamples[c]!.market}.');
    }
  }
  for (final c in codes) {
    if (parseRateUnits(lines[c]!.agency) == null) {
      return RateEditRefused('Type the $c agency ROE as a number above 0, '
          'with up to 4 decimals, for example '
          '${_refusalExamples[c]!.agency}.');
    }
  }
  for (final c in codes) {
    if (_parseCushionUnits(lines[c]!.cushion) == null) {
      return RateEditRefused('Type the $c cushion in rupees, for example '
          '${_refusalExamples[c]!.cushion}.');
    }
  }
  for (final c in codes) {
    final market = parseRateUnits(lines[c]!.market)!;
    final agency = parseRateUnits(lines[c]!.agency)!;
    if (agency < market) {
      return RateEditRefused('The $c agency ROE '
          '(${formatRate(unitsToRate(agency))}) cannot be below the market '
          'rate (${formatRate(unitsToRate(market))}).');
    }
  }
  final reason = _clip(edit.reason, _reasonMaxChars);
  if (reason.isEmpty) return const RateEditRefused(_noReason);

  // Milliseconds, as the web and Firestore keep them.
  final at = DateTime.fromMillisecondsSinceEpoch(now.millisecondsSinceEpoch,
          isUtc: true)
      .toIso8601String();
  final stamp = RateStamp(at: at, by: by, byName: byName);
  final version = current.version + 1;
  final rows = Map<String, RateRow>.of(current.rows);
  final changes = <RateChange>[];
  var anyNumberMoved = false;
  for (final c in codes) {
    final line = lines[c]!;
    final market = parseRateUnits(line.market)!;
    final agency = parseRateUnits(line.agency)!;
    final cushion = _parseCushionUnits(line.cushion)!;
    final prev = edit.first ? null : current.rows[c];
    final marketMoved = prev == null || rateToUnits(prev.market) != market;
    final agencyMoved = prev == null || rateToUnits(prev.agency) != agency;
    // A new cushion alone is a change, not a review (design 10.2). It has
    // no stamp of its own: the market and agency stamps stay.
    final cushionMoved = prev != null && rateToUnits(prev.cushion) != cushion;
    if (marketMoved || agencyMoved || cushionMoved) anyNumberMoved = true;
    rows[c] = RateRow(
      code: c,
      market: unitsToRate(market),
      agency: unitsToRate(agency),
      cushion: unitsToRate(cushion),
      marketSet: prev == null || marketMoved ? stamp : prev.marketSet,
      agencySet: prev == null || agencyMoved ? stamp : prev.agencySet,
      reviewed: stamp,
    );
    changes.add(RateChange(
      code: c,
      marketFrom: prev?.market,
      marketTo: unitsToRate(market),
      agencyFrom: prev?.agency,
      agencyTo: unitsToRate(agency),
      cushionFrom: prev?.cushion,
      cushion: unitsToRate(cushion),
    ));
  }

  return RateEditApplied(
    next: RateTable(
      version: version,
      firstRatesAt: edit.first ? at : current.firstRatesAt,
      updatedAt: at,
      updatedBy: by,
      updatedByName: byName,
      rows: rows,
    ),
    entry: RateLogEntry(
      id: 'r${version.toString().padLeft(4, '0')}',
      version: version,
      at: at,
      by: by,
      byName: byName,
      kind: edit.first
          ? 'first'
          : anyNumberMoved
              ? 'change'
              : 'review',
      reason: reason,
      note: _clip(edit.note, _noteMaxChars),
      changes: changes,
    ),
  );
}

/// Where the rates come from, for a reader that is not the rates screen.
abstract interface class RateTableSource {
  Future<RateTable> readRateTable();
}

// ── The weekly reminder (decision 2) ─────────────────────────────────────

/// The in-app bell item for a live table with at least one currency
/// review due, or null.
///
/// Every value is a function of the table and the week only, so every
/// console that writes it writes the same document: the id names this
/// week's Monday (Pakistan time) and the currencies due; `at` is the
/// later of that Monday 00:00 and the moment the most recently reviewed
/// of them became due. No `readBy` key, so writing it again never clears
/// a read mark.
({String id, Map<String, Object?> data})? rateReminderFor(
    RateTable table, DateTime now) {
  if (!table.isLive) return null;
  final due = [
    for (final c in kRateCurrencies)
      if (isRateStale(table.rows[c]?.reviewed.when, now)) c,
  ];
  if (due.isEmpty) return null;

  final mondayPk = _pkWeekMonday(now);
  var at = mondayPk.subtract(kPkOffset);
  DateTime? latest;
  for (final c in due) {
    final w = table.rows[c]?.reviewed.when;
    if (w != null && (latest == null || w.isAfter(latest))) latest = w;
  }
  if (latest != null) {
    final dueSince = latest.add(const Duration(days: kRateReviewDays));
    if (dueSince.isAfter(at)) at = dueSince;
  }
  final monday = '${mondayPk.year.toString().padLeft(4, '0')}'
      '${_two(mondayPk.month)}${_two(mondayPk.day)}';
  String lastReview(String code) {
    final w = table.rows[code]?.reviewed.when;
    return w == null ? '$code —' : '$code ${pkDay(w)}';
  }

  final lastReviewed = due.map(lastReview).join(', ');
  return (
    id: 'fxReview_${monday}_${due.join('-')}',
    data: {
      'title': 'Currency rates due for review',
      'body': 'Last reviewed: $lastReviewed. Open Settings › Currencies and '
          'rates.',
      'type': 'system',
      'dept': 'super',
      'toEmail': '',
      'byEmail': '',
      'at': at.toUtc().toIso8601String(),
      'event': 'admin.action',
      'priority': 'low',
    },
  );
}
