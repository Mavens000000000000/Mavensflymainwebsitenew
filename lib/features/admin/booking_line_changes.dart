/// What changed on a hotel stay, for the booking's history (D17).
///
/// The server writes the same keys for a change an invoice made
/// (functions/invoice-stays.js), so both read alike in the stay window:
/// one word for each fact, and every day a day in Pakistan.
///
/// Pure. A price is never one of the facts, and a guest's name is copied
/// without a passport number a clerk may have typed beside it.
library;

import '../../data/models/booking_crm.dart';
import 'ops/ops_time.dart';

/// The facts of a stay with the word each has on screen, in the order a
/// guest checks them.
const kStayFactWords = <String, String>{
  'hotelName': 'Hotel',
  'city': 'City',
  'country': 'Country',
  'roomType': 'Room type',
  'mealPlan': 'Meal plan',
  'checkIn': 'Check-in',
  'checkOut': 'Check-out',
  'rooms': 'Rooms',
  'adults': 'Adults',
  'children': 'Children',
  'infants': 'Infants',
  'pax': 'Guests',
  'hcn': 'Confirmation no.',
  'travellers': 'Guest names',
  'status': 'Status',
  'supplierName': 'Supplier',
};

const _counts = {'rooms', 'adults', 'children', 'infants', 'pax'};

/// One fact of [c] as the server reads it; '' when it is not there.
String stayFact(BookingComponent c, String field) => switch (field) {
      'checkIn' => _day(c.startAt),
      'checkOut' => _day(c.endAt),
      'hcn' => c.supplierRef.trim(),
      'pax' => c.pax > 0 ? '${c.pax}' : '',
      'status' => c.status.id,
      'supplierName' => c.supplierName.trim(),
      _ => _text(c.fields[field]),
    };

String _day(DateTime? at) =>
    at == null ? '' : OpsDay.ofInstant(at, OpsZone.pk.offsetHours).iso;

/// 3, 3.0 and "3" are one number of rooms.
String _text(Object? v) => switch (v) {
      null => '',
      final num n when n == n.truncate() => '${n.toInt()}',
      _ => '$v'.trim(),
    };

/// Whether [a] and [b] say the same about [field]. Nobody counted and
/// "0" are the same thing.
bool sameStayFact(String field, String a, String b) =>
    a == b || (_counts.contains(field) && _none(a) && _none(b));

bool _none(String v) => v.isEmpty || v == '0';

/// The facts of a stay that differ between [before] and [after], as the
/// history stores them. A stay that is new ([before] is null) has
/// nothing to compare with.
List<Map<String, String>> lineChanges(
    BookingComponent? before, BookingComponent after) {
  if (before == null) return const [];
  String fact(BookingComponent c, String k) => k == 'travellers'
      ? guestNamesIn(c.fields[k]).join('\n')
      : stayFact(c, k);
  return [
    for (final k in kStayFactWords.keys)
      if ((fact(before, k), fact(after, k)) case (final from, final to)
          when !sameStayFact(k, from, to))
        {'componentId': after.id, 'field': k, 'from': from, 'to': to},
  ];
}

// ── Names ───────────────────────────────────────────────────────────────

final _digit = RegExp(r'\p{Nd}', unicode: true);

/// The guest's name out of one typed line: what stands before a comma or
/// " · ", without a passport number. A word of six characters or more
/// that holds a digit is one, and so is any run of three digits.
String guestNameOnly(String typed) => typed
    .split(' · ')
    .first
    .split(',')
    .first
    .replaceAll(RegExp(r'\bpassport\b.*$', caseSensitive: false), '')
    .split(RegExp(r'\s+'))
    .where((w) {
      final digits = _digit.allMatches(w).length;
      return digits == 0 || (digits < 3 && w.length < 6);
    })
    .join(' ')
    .replaceAll(RegExp(r'[\s,;:·()-]+$'), '')
    .trim();

/// The names in a text that holds one name a line.
List<String> guestNamesIn(Object? typed) => [
      for (final line in '${typed ?? ''}'.split('\n'))
        if (guestNameOnly(line) case final name when name.isNotEmpty) name,
    ];

// ── Words ───────────────────────────────────────────────────────────────

/// `17 Jan 2027` for a stored day; anything else as it stands.
String stayDayWords(String iso) {
  final day = OpsDay.tryParse(iso);
  return day == null
      ? iso
      : '${shortDate(day, weekday: false)} ${day.year}';
}

/// A stored value of [field] as a person reads it.
String stayFactValue(String field, String value) => switch (field) {
      'checkIn' || 'checkOut' =>
        value.isEmpty ? 'not set' : stayDayWords(value),
      'travellers' => switch (guestNamesIn(value)) {
          [] => 'none',
          final names => names.join(', '),
        },
      'status' => value.isEmpty ? 'none' : ComponentStatus.byId(value).label,
      _ => value.isEmpty ? 'none' : value,
    };

/// `Check-out 15 Jan 2027 › 17 Jan 2027`; '' for a field unknown here.
String changeWords(String field, String from, String to) {
  final word = kStayFactWords[field];
  return word == null
      ? ''
      : '$word ${stayFactValue(field, from)} › ${stayFactValue(field, to)}';
}
