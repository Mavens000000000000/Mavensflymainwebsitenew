/// Days, zones and clocks for the Transport dispatch and Hotel check-ins
/// boards (design section 3.1-3.3).
///
/// ── ONE CLOCK, THE VOUCHER'S ───────────────────────────────────────────
///
/// A trip's day and pick-up hour are what its transport voucher prints:
/// the clock text the desk picked when there is one, otherwise the
/// Pakistan date and clock of the stored instant. That wall clock is
/// then read in the pick-up place's zone to give a real moment, so a
/// Jeddah pick-up typed in Lahore counts down to the right minute.
///
/// The same rules exist in JavaScript (functions/ops-time.js) for the
/// server's bell alerts. Both read tool/rules/opstime.fixtures.json and
/// both suites must pass; a change here is a change there.
///
/// Everything in this file is pure: no Flutter widget, no Firestore. The
/// three zones have fixed offsets because none of them keeps daylight
/// saving.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../../data/models/booking_crm.dart';

/// The three clocks a trip can start in.
enum OpsZone {
  pk(5, 'Pakistan'),
  ae(4, 'UAE'),
  sa(3, 'Saudi');

  const OpsZone(this.offsetHours, this.word);

  /// Hours ahead of UTC. Fixed: none of the three uses daylight saving.
  final int offsetHours;

  /// The word the board writes before "time" (`Pakistan time`).
  final String word;
}

/// A calendar date with no time zone: `YYYY-MM-DD`.
@immutable
class OpsDay implements Comparable<OpsDay> {
  const OpsDay(this.year, this.month, this.day);

  final int year, month, day;

  static final RegExp _iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// `YYYY-MM-DD` naming a real calendar date, else null. Nothing else
  /// is accepted: no single-digit parts, no time, no surrounding space.
  static OpsDay? tryParse(String? iso) {
    if (iso == null) return null;
    final m = _iso.firstMatch(iso);
    if (m == null) return null;
    final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
    final back = DateTime.utc(y, mo, d);
    if (back.year != y || back.month != mo || back.day != d) return null;
    return OpsDay(y, mo, d);
  }

  /// The date an instant falls on in a zone [offsetHours] ahead of UTC.
  factory OpsDay.ofInstant(DateTime utc, int offsetHours) {
    final l = utc.toUtc().add(Duration(hours: offsetHours));
    return OpsDay(l.year, l.month, l.day);
  }

  /// `YYYY-MM-DD`.
  String get iso =>
      '${year.toString().padLeft(4, '0')}-${_two(month)}-${_two(day)}';

  OpsDay addDays(int days) {
    final d = DateTime.utc(year, month, day + days);
    return OpsDay(d.year, d.month, d.day);
  }

  /// [other] minus this, in whole days.
  int daysUntil(OpsDay other) => other.asUtcDate.difference(asUtcDate).inDays;

  /// 00:00 of this date in a zone [offsetHours] ahead of UTC, as a UTC
  /// instant.
  DateTime startUtc(int offsetHours) =>
      asUtcDate.subtract(Duration(hours: offsetHours));

  /// `DateTime.utc(y, m, d)`, for date arithmetic and formatting.
  DateTime get asUtcDate => DateTime.utc(year, month, day);

  bool operator <(OpsDay other) => compareTo(other) < 0;
  bool operator <=(OpsDay other) => compareTo(other) <= 0;
  bool operator >(OpsDay other) => compareTo(other) > 0;
  bool operator >=(OpsDay other) => compareTo(other) >= 0;

  @override
  int compareTo(OpsDay other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  @override
  bool operator ==(Object other) =>
      other is OpsDay &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => iso;
}

/// The transport board's "today": the Saudi calendar.
OpsDay saudiToday(DateTime nowUtc) => OpsDay.ofInstant(nowUtc, 3);

/// The hotel board's "today" and the server's stay check: the Pakistan
/// calendar.
OpsDay pakistanToday(DateTime nowUtc) => OpsDay.ofInstant(nowUtc, 5);

/// The day before which a stay that nobody marked turns amber: the
/// Pakistan date three hours ago, so the flag and the dark button arrive
/// at 03:00 PKT and not at midnight, when it is still 22:00 in Makkah
/// and a late guest may not have arrived yet (design 3.6.3, data C9).
OpsDay alarmDay(DateTime nowUtc) =>
    pakistanToday(nowUtc.toUtc().subtract(const Duration(hours: 3)));

/// Place words, lower case (design 3.1.2). Identical to the JavaScript
/// table and to the shared fixture; a new word goes into all three.
const Map<OpsZone, List<String>> kOpsZoneWords = {
  OpsZone.pk: [
    'lahore', 'karachi', 'islamabad', 'rawalpindi', 'peshawar', 'multan',
    'sialkot', 'faisalabad', 'quetta', 'gwadar', 'sukkur', 'gujranwala',
    'bahawalpur', 'abbottabad', 'murree', 'gilgit', 'skardu', 'sahiwal',
    'sargodha', 'mardan', 'jhelum', 'gujrat', 'okara', 'kasur',
    'sheikhupura', 'rahim yar khan', 'dera ghazi khan', 'dera ismail khan',
    'hyderabad', 'larkana', 'nawabshah', 'mirpur', 'muzaffarabad',
    'chiniot', 'jhang', 'khanewal', 'vehari', 'attock', 'chakwal',
    'mianwali', 'kohat', 'bannu', 'swat', 'mingora', 'nowshera',
    'mandi bahauddin', 'hafizabad', 'wazirabad', 'kharian', 'pakpattan',
    'taxila', 'allama iqbal', 'jinnah international', 'dha', 'gulberg',
    'johar town', 'bahria town', 'model town', 'clifton', 'cantt',
  ],
  OpsZone.ae: [
    'dubai', 'abu dhabi', 'sharjah', 'ajman', 'ras al khaimah', 'fujairah',
    'al ain', 'deira', 'bur dubai', 'jumeirah',
  ],
  OpsZone.sa: [
    'jeddah', 'jedda', 'makkah', 'mecca', 'makka', 'madinah', 'medina',
    'madina', 'taif', 'riyadh', 'dammam', 'khobar', 'abha', 'yanbu',
    'tabuk', 'alula', 'al ula', 'aziziyah', 'aziziya', 'ajyad', 'misfalah',
    'al haram', 'nabawi', 'quba',
  ],
};

/// Airport codes, capitals (design 3.1.2). Outside the Airport field a
/// code counts only in capitals, so "med center" is not Madinah.
const Map<OpsZone, List<String>> kOpsZoneCodes = {
  OpsZone.pk: [
    'LHE', 'KHI', 'ISB', 'PEW', 'MUX', 'SKT', 'LYP', 'UET', 'GWD', 'SKZ',
    'RYK', 'BHV', 'DEA', 'GIL', 'KDU', 'TUK', 'WNS', 'DSK', 'CJL', 'PJG',
    'MJD',
  ],
  OpsZone.ae: ['DXB', 'DWC', 'AUH', 'SHJ', 'RKT', 'FJR', 'AAN'],
  OpsZone.sa: ['JED', 'MED', 'TIF', 'RUH', 'DMM', 'AHB', 'YNB', 'TUU', 'ULH',
    'ELQ'],
};

/// The texts read for a trip's zone, in order. The Airport field comes
/// first: it is the one place the form promises decides the clock (S6).
const _zoneTexts = ['airport', 'pickupPoint', 'route', 'dropPoint'];

/// The zone a trip's clock is read in, and which text decided it
/// (`airport`, `pickupPoint`, `route`, `dropPoint`, or `default` when
/// nothing was recognised and Saudi time is a guess).
({OpsZone zone, String source}) zoneOf(Map<String, dynamic> fields) {
  for (final key in _zoneTexts) {
    final t = _collapse('${fields[key] ?? ''}');
    if (t.isEmpty) continue;
    final hit = _bestPlace(t, codesInAnyCase: key == 'airport');
    if (hit != null) return (zone: hit, source: key);
  }
  return (zone: OpsZone.sa, source: 'default');
}

/// The place [t] names. A Pakistani or UAE place beats a Saudi word in
/// the same text ("Madina Town, Faisalabad"); otherwise the earliest
/// place wins, ties broken Pakistan, UAE, Saudi.
OpsZone? _bestPlace(String t, {required bool codesInAnyCase}) {
  final lower = t.toLowerCase();
  final codeHay = codesInAnyCase ? t.toUpperCase() : t;
  final hits = <(int, OpsZone)>[];
  for (final zone in OpsZone.values) {
    for (final w in kOpsZoneWords[zone]!) {
      final i = boundedIndexOf(lower, w);
      if (i >= 0) hits.add((i, zone));
    }
    for (final c in kOpsZoneCodes[zone]!) {
      final i = boundedIndexOf(codeHay, c);
      if (i >= 0) hits.add((i, zone));
    }
  }
  if (hits.isEmpty) return null;
  final away = [for (final h in hits) if (h.$2 != OpsZone.sa) h];
  final pool = away.isEmpty ? hits : away;
  pool.sort((a, b) =>
      a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.index.compareTo(b.$2.index));
  return pool.first.$2;
}

bool _isAsciiLetter(int c) =>
    (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a);

/// The first index of [needle] in [hay] with no ASCII letter directly
/// before or after it, else -1: `dha` is not found in `Abu Dhabi`.
int boundedIndexOf(String hay, String needle) {
  var from = 0;
  while (true) {
    final i = hay.indexOf(needle, from);
    if (i < 0) return -1;
    final end = i + needle.length;
    final beforeOk = i == 0 || !_isAsciiLetter(hay.codeUnitAt(i - 1));
    final afterOk = end == hay.length || !_isAsciiLetter(hay.codeUnitAt(end));
    if (beforeOk && afterOk) return i;
    from = i + 1;
  }
}

String _collapse(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

final _clockRe = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
final _dayClockRe =
    RegExp(r'^(\d{4}-\d{2}-\d{2}) (([01]\d|2[0-3]):[0-5]\d)$');

/// The pick-up date and hour exactly as the transport voucher prints
/// them (design 3.1.3), with text that does not parse ignored (C2).
///
/// `fromText` is false for a line saved before the clock text was kept
/// (8 Dec 2026): its voucher prints the Pakistan date and clock of
/// `startAt`. A null `clock` is "Time not set".
({OpsDay? day, String? clock, bool fromText}) voucherPickup(
    BookingComponent line) {
  final f = line.fields;
  final sd = OpsDay.tryParse('${f['serviceDate'] ?? ''}'.trim());
  if (sd != null) {
    final pt = '${f['pickupTime'] ?? ''}'.trim();
    return (day: sd, clock: _clockRe.hasMatch(pt) ? pt : null, fromText: true);
  }
  final s = line.startAt;
  if (s != null) {
    final hhmm = clockOf(s, 5);
    return (
      day: OpsDay.ofInstant(s, 5),
      clock: hhmm == '00:00' ? null : hhmm,
      fromText: false,
    );
  }
  return (day: null, clock: null, fromText: false);
}

/// The instant a wall clock `HH:MM` on [day] means in [zone].
DateTime instantAt(OpsDay day, String clock, OpsZone zone) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(clock.trim());
  final hh = m == null ? 0 : int.parse(m[1]!);
  final mm = m == null ? 0 : int.parse(m[2]!);
  return DateTime.utc(day.year, day.month, day.day, hh, mm)
      .subtract(Duration(hours: zone.offsetHours));
}

/// The drop-off as the voucher prints it (design 3.1.5): `text` is
/// `17:30`, or `9 Dec, 02:15` when it falls on another day. Null when
/// no drop-off hour can be read.
({OpsDay day, String clock, String text})? voucherDropoff(
    BookingComponent line, ({OpsDay? day, String? clock, bool fromText}) pick) {
  final f = line.fields;
  if (pick.fromText) {
    final dt = '${f['dropoffTime'] ?? ''}'.trim();
    final pickDay = pick.day;
    if (_clockRe.hasMatch(dt) && pickDay != null) {
      return (day: pickDay, clock: dt, text: dt);
    }
    final m = _dayClockRe.firstMatch(dt);
    if (m != null) {
      final d = OpsDay.tryParse(m[1]);
      if (d != null) {
        return (day: d, clock: m[2]!, text: '${shortDate(d, weekday: false)}, ${m[2]}');
      }
    }
    return null;
  }
  final e = line.endAt;
  if (e == null) return null;
  final d = OpsDay.ofInstant(e, 5);
  final hh = clockOf(e, 5);
  if (hh == '00:00') return null;
  return (
    day: d,
    clock: hh,
    text: d == pick.day ? hh : '${shortDate(d, weekday: false)}, $hh',
  );
}

/// A stay's check-in and check-out days: the Pakistan dates of `startAt`
/// and `endAt`, as the voucher and the register print them. A check-out
/// before the check-in is ignored.
({OpsDay? checkIn, OpsDay? checkOut}) stayDays(BookingComponent line) {
  final s = line.startAt, e = line.endAt;
  final checkIn = s == null ? null : OpsDay.ofInstant(s, 5);
  var checkOut = e == null ? null : OpsDay.ofInstant(e, 5);
  if (checkIn != null && checkOut != null && checkOut < checkIn) {
    checkOut = null;
  }
  return (checkIn: checkIn, checkOut: checkOut);
}

String _two(int n) => n.toString().padLeft(2, '0');

/// `HH:MM` of an instant in a zone [offsetHours] ahead of UTC.
String clockOf(DateTime utc, int offsetHours) {
  final l = utc.toUtc().add(Duration(hours: offsetHours));
  return '${_two(l.hour)}:${_two(l.minute)}';
}

/// Whole minutes from the current minute to [at]; negative once [at]
/// has passed. `now` is truncated to its minute so the countdown agrees
/// with the clock pill.
int minutesUntil(DateTime at, DateTime nowUtc) {
  final n = nowUtc.toUtc();
  final minute = DateTime.utc(n.year, n.month, n.day, n.hour, n.minute);
  final micros = at.toUtc().difference(minute).inMicroseconds;
  return (micros / Duration.microsecondsPerMinute).floor();
}

/// `less than 1 min`, `40 min`, `1 h 05 min`.
String durationWords(int minutes) {
  if (minutes == 0) return 'less than 1 min';
  if (minutes < 60) return '$minutes min';
  return '${minutes ~/ 60} h ${_two(minutes % 60)} min';
}

/// The spoken form of [durationWords], for screen readers, in plain
/// English (lead decision L3): `less than a minute`, `1 minute`,
/// `40 minutes`, `1 hour`, `1 hour 1 minute`, `6 hours 5 minutes`. The
/// minutes after the hours are left out when there are none, and never
/// take a leading zero.
String durationSpoken(int minutes) {
  if (minutes == 0) return 'less than a minute';
  String mins(int m) => m == 1 ? '1 minute' : '$m minutes';
  if (minutes < 60) return mins(minutes);
  final h = minutes ~/ 60, m = minutes % 60;
  final hours = h == 1 ? '1 hour' : '$h hours';
  return m == 0 ? hours : '$hours ${mins(m)}';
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
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December',
];

/// `today`, `tomorrow`, `yesterday` or `on 10 Dec`, for labels such as
/// `Trips tomorrow` and `Leaving on 10 Dec`.
String dayWords(OpsDay day, OpsDay today) => switch (today.daysUntil(day)) {
      0 => 'today',
      1 => 'tomorrow',
      -1 => 'yesterday',
      _ => 'on ${shortDate(day, weekday: false)}',
    };

/// `Tuesday, 8 December 2026`.
String longDate(OpsDay day) {
  final d = day.asUtcDate;
  return '${_weekdaysLong[d.weekday - 1]}, ${d.day} ${_monthsLong[d.month - 1]} '
      '${d.year}';
}

/// `Mon 7 Dec`, or `7 Dec` without the weekday.
String shortDate(OpsDay day, {bool weekday = true}) {
  final d = day.asUtcDate;
  final date = '${d.day} ${_months[d.month - 1]}';
  return weekday ? '${_weekdays[d.weekday - 1]} $date' : date;
}

/// A stamp's time: `14:10` on the same day as [nowUtc] in [zone], else
/// `7 Dec, 18:15`.
String stampWhen(DateTime at, DateTime nowUtc, OpsZone zone) {
  final day = OpsDay.ofInstant(at, zone.offsetHours);
  final clock = clockOf(at, zone.offsetHours);
  if (day == OpsDay.ofInstant(nowUtc, zone.offsetHours)) return clock;
  return '${shortDate(day, weekday: false)}, $clock';
}

/// A stamp's tooltip, the full form of 1.9:
/// `Tue 8 Dec 2026, 14:15 Saudi time (16:15 Lahore)`. A Pakistan stamp
/// leaves out the bracketed Lahore part, which would only repeat its
/// clock (lead decision L3): `Tue 8 Dec 2026, 16:15 Pakistan time`.
String fullStamp(DateTime at, OpsZone zone) {
  final day = OpsDay.ofInstant(at, zone.offsetHours);
  final head = '${shortDate(day)} ${day.year}, '
      '${clockOf(at, zone.offsetHours)} ${zone.word} time';
  return zone == OpsZone.pk ? head : '$head (${clockOf(at, 5)} Lahore)';
}

/// The at sign, as a code unit: no text in the board code holds any
/// part of an address (design 6.4 item 10).
const _atSign = 0x40;

/// `Sana K.` for two or more words, the word itself for one (`CEO`), the
/// part of [email] before the at sign for no name, `someone` for neither.
String shortName(String name, String email) {
  final words = _collapse(name).split(' ').where((w) => w.isNotEmpty).toList();
  if (words.length >= 2) {
    final last = words.last;
    final initial = String.fromCharCode(last.runes.first).toUpperCase();
    return '${words.first} $initial.';
  }
  if (words.length == 1) return words.single;
  final e = email.trim();
  if (e.isEmpty) return 'someone';
  final at = e.codeUnits.indexOf(_atSign);
  final local = at < 0 ? e : e.substring(0, at);
  return local.isEmpty ? 'someone' : local;
}

/// A name for comparing: lower case, trimmed, inner spaces collapsed.
String normName(String name) => _collapse(name).toLowerCase();

/// The characters `0`-`9` of a phone, nothing else.
String phoneDigits(Object? phone) =>
    '${phone ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');

/// A driver phone holds at least 7 digits; `N/A` and `-` are no driver
/// (C9). It is also the one phone rule of a driver the boards put on a
/// trip or save (2.6, 3.9.4), so a phone already stored on a line, such
/// as two numbers with a slash between them, can be chosen again as it
/// is.
bool hasDriverPhone(Object? phone) => phoneDigits(phone).length >= 7;

/// A driver name the boards accept: 2-60 characters once trimmed (1.10).
/// The Assign dialog's list, `planOps` and the saved drivers share it, so
/// a driver the board offers is never refused.
bool isDriverName(String name) {
  final n = name.trim();
  return n.length >= 2 && n.length <= 60;
}

/// The driver a screen showed, for the conflict check:
/// `<normName(name)>|<phone digits>`.
String driverKey(String name, Object? phone) =>
    '${normName(name)}|${phoneDigits(phone)}';
