/// Per-service request intake for the Procurement Desk (Task 5a).
///
/// One request model for every desk. The service picks which fields the
/// operator is asked for (Appendix A of the brief); what is STORED is
/// universal — the structured `details` map in Firestore, and three
/// composed strings for the vendor sheet: `serviceType`, `destination`
/// and a one-line `requirements` summary. A vendor reads a clean
/// sentence; the admin keeps the structured data. No new sheet columns
/// per service — one contract, not eight.
///
/// Composition is pure and lives here so it can be tested without a
/// widget tree — see test/request_intake_test.dart.
library;

/// One field the operator fills for a given service.
class IntakeField {
  const IntakeField(this.key, this.label, {this.hint = '', this.date = false});
  final String key;
  final String label;
  final String hint;

  /// A single calendar date. The dialog offers a picker for these and
  /// stores ISO, because a date the operator types as "15 Sept" parses
  /// as nothing: `composeTypedFields` drops it silently while the raw
  /// string still rides to the vendor, so the desk shows no dates and
  /// every SLA and reminder view goes blind to the request.
  final bool date;
}

/// Appendix A, as data. The dialog renders these; the composers below
/// read them. Adding a service is one entry here, no new code paths.
const Map<String, List<IntakeField>> intakeFields = {
  'hotel': [
    IntakeField('city', 'City', hint: 'Makkah'),
    // The vendor sheet has always had an "Area / Hotel name" column and
    // the desk had no field to fill it, so the column took whatever the
    // composed subtype label happened to be — a meal plan, on
    // MF-REQ-20260816-9457. A column a vendor reads needs a field an
    // operator can type into.
    IntakeField('hotelName', 'Area / Hotel name',
        hint: 'Swissotel Al Maqam, or Ajyad'),
    IntakeField('hotelCategory', 'Hotel category', hint: '5-star or by name'),
    IntakeField('checkIn', 'Check-in', hint: '2026-09-01', date: true),
    IntakeField('checkOut', 'Check-out', hint: '2026-09-06', date: true),
    IntakeField('roomType', 'Room type', hint: 'Quad'),
    IntakeField('mealPlan', 'Meal plan', hint: 'Room + breakfast'),
    IntakeField('rooms', 'Rooms', hint: '2'),
    IntakeField('pax', 'Adults', hint: 'adults only — children below'),
    IntakeField('children', 'Children', hint: '2'),
    IntakeField('maxDistance', 'Max distance from Haram',
        hint: '300 m'),
    IntakeField('specialRequests', 'Special requests'),
  ],
  'flight': [
    IntakeField('origin', 'From', hint: 'Lahore'),
    IntakeField('destination', 'To', hint: 'Jeddah'),
    IntakeField('tripType', 'Trip type', hint: 'one-way / return / multi'),
    IntakeField('departDate', 'Departure', hint: '2026-09-01', date: true),
    IntakeField('returnDate', 'Return (if any)', date: true),
    IntakeField('cabin', 'Cabin', hint: 'Economy'),
    IntakeField('pax', 'Adults', hint: 'adults only — children below'),
    IntakeField('children', 'Children', hint: '1'),
    IntakeField('infants', 'Infants', hint: '0'),
    IntakeField('airlinePref', 'Airline preference'),
    IntakeField('baggageNeeds', 'Baggage needs'),
    IntakeField('refundable', 'Refundable?', hint: 'yes / no'),
    // The one field where an operator says what the structured
    // columns cannot. Every service tab carries it now (it was
    // Hotels only), so a desk request and a campaign lead reach a
    // supplier with the same free text in the same column.
    IntakeField('specialRequests', 'Special requests'),
  ],
  'transport': [
    IntakeField('route', 'City / route', hint: 'Jeddah › Makkah'),
    IntakeField('vehicleType', 'Vehicle', hint: 'HiAce'),
    IntakeField('dates', 'Date(s)', hint: '2026-09-01'),
    IntakeField('pickupTime', 'Pickup time', hint: '09:30'),
    IntakeField('pax', 'Passengers', hint: '7'),
    IntakeField('hoursOrTransfers', 'Hours / transfers'),
    IntakeField('ziyaratStops', 'Ziyarat stops'),
    // The one field where an operator says what the structured
    // columns cannot. Every service tab carries it now (it was
    // Hotels only), so a desk request and a campaign lead reach a
    // supplier with the same free text in the same column.
    IntakeField('specialRequests', 'Special requests'),
  ],
  'umrah': [
    IntakeField('departureCity', 'Departure city', hint: 'Lahore'),
    IntakeField('packageTier', 'Package tier', hint: 'Economy / Executive'),
    IntakeField('makkahNights', 'Makkah nights', hint: '7'),
    IntakeField('madinahNights', 'Madinah nights', hint: '7'),
    IntakeField('hotelCategory', 'Hotel category', hint: '4-star'),
    IntakeField('travelMonth', 'Travel month', hint: 'Ramadan 2026'),
    // A real date beside the soft one. `travelMonth` is how Umrah is
    // actually discussed ("Ramadan 2026") and stays, but it parses as
    // nothing — so the request carried NO checkIn at all and dropped out
    // of every date view. The Umrah tab's "Travel dates" column already
    // reads this key, so it costs no sheet change.
    IntakeField('travelDate', 'Travel date (if fixed)',
        hint: '2026-03-01', date: true),
    IntakeField('pax', 'Adult pilgrims',
        hint: 'adults only — children below'),
    IntakeField('children', 'Children', hint: '2'),
    // The public Umrah form has always asked; the tab had no column, so
    // the answer reached nobody. The desk needs the same field or the
    // column it now has can only ever be filled from the website.
    IntakeField('infants', 'Infants (under 2)', hint: '1'),
    IntakeField('mealPlan', 'Meal plan', hint: 'Half board'),
    IntakeField('visaIncluded', 'Visa included?', hint: 'yes / no'),
    IntakeField('transportIncluded', 'Transport included?', hint: 'yes / no'),
    // The one field where an operator says what the structured
    // columns cannot. Every service tab carries it now (it was
    // Hotels only), so a desk request and a campaign lead reach a
    // supplier with the same free text in the same column.
    IntakeField('specialRequests', 'Special requests'),
  ],
  'hajj': [
    IntakeField('packageTier', 'Package tier'),
    IntakeField('year', 'Year', hint: '2027'),
    IntakeField('makkahNights', 'Makkah nights', hint: '10'),
    IntakeField('madinahNights', 'Madinah nights', hint: '5'),
    IntakeField('hotelCategory', 'Hotel category'),
    IntakeField('minaCategory', 'Mina / Arafat category',
        hint: 'Standard / VIP'),
    IntakeField('maktabPref', 'Maktab preference'),
    // Hajj carried a YEAR and no date. `year` reads as "2027" and parses
    // as nothing, so a Hajj request fell out of every date view and
    // reached the supplier with no departure at all — the same hole
    // Umrah had before `travelDate` was added beside `travelMonth`.
    IntakeField('travelDate', 'Departure date (if fixed)',
        hint: '2027-05-20', date: true),
    IntakeField('pax', 'Pilgrims'),
    // The one field where an operator says what the structured
    // columns cannot. Every service tab carries it now (it was
    // Hotels only), so a desk request and a campaign lead reach a
    // supplier with the same free text in the same column.
    IntakeField('specialRequests', 'Special requests'),
  ],
  'visa': [
    IntakeField('country', 'Country', hint: 'UAE'),
    IntakeField('visaType', 'Visa type', hint: 'visit / business / transit'),
    IntakeField('nationality', 'Nationality', hint: 'Pakistani'),
    IntakeField('pax', 'Applicants', hint: '3'),
    IntakeField('entryType', 'Entry type', hint: 'single / multiple'),
    IntakeField('durationRequested', 'Duration', hint: '30 days'),
    IntakeField('urgency', 'Urgency', hint: 'normal / urgent'),
    // A visa has a deadline, and the deadline is the travel date. The
    // form collected `urgency` ("urgent") and `durationRequested`
    // ("30 days") and never asked WHEN — so the one fact that decides
    // whether a normal application is enough never reached the embassy
    // desk or the supplier.
    IntakeField('travelDate', 'Travel date', hint: '2026-09-01',
        date: true),
    IntakeField('documentsReady', 'Documents ready?', hint: 'yes / no'),
    // The one field where an operator says what the structured
    // columns cannot. Every service tab carries it now (it was
    // Hotels only), so a desk request and a campaign lead reach a
    // supplier with the same free text in the same column.
    IntakeField('specialRequests', 'Special requests'),
  ],
  'tour': [
    IntakeField('destination', 'Destination', hint: 'Baku'),
    IntakeField('packageOrCustom', 'Package or custom'),
    IntakeField('startDate', 'Start date', date: true),
    IntakeField('nights', 'Nights', hint: '5'),
    IntakeField('pax', 'Adult travellers',
        hint: 'adults only — children below'),
    IntakeField('children', 'Children', hint: '1'),
    IntakeField('hotelCategory', 'Hotel category', hint: '4-star'),
    IntakeField('mealPlan', 'Meals', hint: 'Breakfast'),
    IntakeField('transfers', 'Transfers', hint: 'Airport + intercity'),
    IntakeField('visaIncluded', 'Visa included?', hint: 'yes / no'),
    IntakeField('inclusions', 'Inclusions', hint: 'flights, transfers, tours'),
    // The one field where an operator says what the structured
    // columns cannot. Every service tab carries it now (it was
    // Hotels only), so a desk request and a campaign lead reach a
    // supplier with the same free text in the same column.
    IntakeField('specialRequests', 'Special requests'),
  ],
  'groupTicket': [
    IntakeField('airline', 'Airline', hint: 'Saudia'),
    IntakeField('route', 'Route', hint: 'LHE › JED'),
    IntakeField('travelDate', 'Travel date', date: true),
    IntakeField('seatsNeeded', 'Seats needed', hint: '35'),
    IntakeField('returnDate', 'Return date', date: true),
    IntakeField('cabin', 'Cabin', hint: 'Economy'),
    IntakeField('baggage', 'Baggage', hint: '30 kg'),
    IntakeField('fareType', 'Fare type', hint: 'group block'),
    IntakeField('depositTerms', 'Deposit terms', hint: '20% on block'),
    IntakeField('nameChangePolicy', 'Name-change policy'),
    IntakeField('namesDeadline', 'Names deadline', hint: '2026-08-20'),
    // The one field where an operator says what the structured
    // columns cannot. Every service tab carries it now (it was
    // Hotels only), so a desk request and a campaign lead reach a
    // supplier with the same free text in the same column.
    IntakeField('specialRequests', 'Special requests'),
  ],
};

/// Field keys that read as dates on a sheet row.
const _dateish = {'checkIn', 'checkOut', 'departDate', 'travelDate',
    'startDate', 'dates'};

String _clean(String? v) => (v ?? '').trim();

/// The vendor-facing destination for this service — where the work IS,
/// never where the customer lives.
String composeDestination(String service, Map<String, String> d) {
  switch (service) {
    case 'flight':
      final o = _clean(d['origin']), t = _clean(d['destination']);
      return o.isNotEmpty && t.isNotEmpty ? '$o › $t' : (t.isNotEmpty ? t : o);
    case 'transport':
    case 'groupTicket':
      return _clean(d['route']);
    case 'hotel':
      return _clean(d['city']);
    case 'visa':
      return _clean(d['country']);
    case 'umrah':
      return 'Makkah · Madinah';
    case 'hajj':
      return 'Makkah';
    default:
      return _clean(d['destination']);
  }
}

/// The sub-type label — "Return · Economy", "5★ · Room + breakfast".
String composeServiceType(String service, Map<String, String> d) {
  final parts = switch (service) {
    'flight' => [_clean(d['tripType']), _clean(d['cabin'])],
    'hotel' => [_clean(d['hotelCategory']), _clean(d['mealPlan'])],
    'transport' => [_clean(d['vehicleType'])],
    'umrah' => [_clean(d['packageTier']), _clean(d['travelMonth'])],
    'hajj' => [_clean(d['packageTier']), _clean(d['year'])],
    'visa' => [_clean(d['visaType']), _clean(d['durationRequested'])],
    'tour' => [_clean(d['packageOrCustom']), _clean(d['hotelCategory'])],
    'groupTicket' => [_clean(d['airline']), _clean(d['fareType'])],
    _ => <String>[],
  };
  final joined = parts.where((p) => p.isNotEmpty).join(' · ');
  return joined.isEmpty ? service : joined;
}

/// The one line a desk operator scans, in the vocabulary of the SERVICE.
///
/// Pure and here rather than inside the desk widget, so every service
/// can be asserted against a known request — see
/// test/request_summary_test.dart. It lived in the widget and rendered
/// "BB · 1 Jan · 1 room" for a Makkah request with 2 rooms checking in
/// on 20 September, and nothing could catch that.
///
/// Rules it now follows, which are the ones that were broken:
///  - lead with WHERE. A hotel line that opens with a meal plan and
///    never names the city is unusable for triage.
///  - never render a date that was not given. An unset date used to
///    fall through to the epoch and print "1 Jan", which reads as a
///    fact rather than as an absence.
///  - never render a count that was not given.
String requestSummaryLine({
  required String service,
  required String city,
  required String subtitle,
  DateTime? checkIn,
  DateTime? checkOut,
  int? rooms,
  int? adults,
  int? children,
  String Function(DateTime)? fmt,
}) {
  final f = fmt ?? _shortDate;
  final parts = <String>[];

  void add(String v) {
    if (v.trim().isNotEmpty) parts.add(v.trim());
  }

  String? dates() {
    if (checkIn == null) return null;
    if (checkOut == null || checkOut == checkIn) return f(checkIn);
    return '${f(checkIn)} › ${f(checkOut)}';
  }

  final pax = (adults ?? 0) + (children ?? 0);

  add(city);
  add(subtitle);
  switch (service) {
    case 'hotel':
      final d = dates();
      if (d != null) add(d);
      if (rooms != null) add('$rooms room${rooms == 1 ? '' : 's'}');
      if (pax > 0) add('$pax guest${pax == 1 ? '' : 's'}');
    case 'visa':
      if (adults != null) {
        add('$adults applicant${adults == 1 ? '' : 's'}');
      }
    default:
      final d = dates();
      if (d != null) add(d);
      if (pax > 0) add('$pax pax');
  }
  // A request with nothing filled in is still a request; say so rather
  // than rendering an empty line.
  return parts.isEmpty ? 'No details yet' : parts.join(' · ');
}

String _shortDate(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[d.month - 1]}';
}

/// The TYPED fields of a request, from the intake map.
///
/// ── WHAT WAS ACTUALLY WRONG ────────────────────────────────────────────
///
/// The desk dialog wrote three composed display strings and a `details`
/// map, and nothing else. `checkIn`, `checkOut`, `rooms`, `adults` and
/// `children` were never written at all, so every desk request carried
/// the model's defaults: an epoch date and one room. The Procurement
/// Desk read those back and rendered "1 Jan · 1 room" for a request that
/// was correctly stored as 20 Sep, 2 rooms — in `details`, which the
/// summary does not read.
///
/// The vendor sheet looked right the whole time because the row builder
/// reads `details`. So the sheet and the desk disagreed about the same
/// request, and only one of them was reading the field the operator
/// filled.
///
/// Returns a map to merge into the request document. Every value is
/// derived from the operator's own input — nothing is invented, and a
/// field left blank stays blank rather than becoming a default that
/// reads as a fact.
Map<String, dynamic> composeTypedFields(
    String service, Map<String, String> d) {
  final out = <String, dynamic>{};

  void putDate(String key, String? raw) {
    final v = _clean(raw);
    if (v.isEmpty) return;
    final parsed = DateTime.tryParse(v);
    if (parsed != null) out[key] = parsed.toIso8601String();
  }

  void putInt(String key, String? raw) {
    final v = _clean(raw);
    if (v.isEmpty) return;
    // "2 adults, 1 child" is a legitimate thing to type into a free-text
    // pax field; take the first number rather than refusing the value.
    final m = RegExp(r'\d+').firstMatch(v);
    if (m != null) out[key] = int.parse(m.group(0)!);
  }

  void putText(String key, String? raw) {
    final v = _clean(raw);
    if (v.isNotEmpty) out[key] = v;
  }

  switch (service) {
    case 'hotel':
      putDate('checkIn', d['checkIn']);
      putDate('checkOut', d['checkOut']);
      putInt('rooms', d['rooms']);
      putInt('adults', d['pax']);
      putInt('children', d['children']);
      putText('roomType', d['roomType']);
      putText('mealPlan', d['mealPlan']);
      putText('hotelName', d['hotelName']);
    case 'flight':
    case 'groupTicket':
      putDate('checkIn', d['departDate'] ?? d['travelDate']);
      putDate('checkOut', d['returnDate']);
      putInt('adults', d['pax'] ?? d['seatsNeeded']);
      putInt('children', d['children']);
    case 'transport':
      putDate('checkIn', d['dates']);
      putInt('adults', d['pax']);
    case 'umrah':
    case 'hajj':
    case 'tour':
      // `travelDates` was never an intake key for ANY service, and
      // neither umrah nor hajj has `startDate` — so this read nothing
      // and the request stored no date at all. hasCheckIn was false, the
      // desk card showed no dates, and every date sort, reminder and SLA
      // view was blind to Umrah and Hajj. `travelDate` is the umrah
      // field added above; `startDate` is tour's.
      putDate('checkIn', d['travelDate'] ?? d['startDate']);
      putInt('adults', d['pax'] ?? d['adults']);
      putInt('children', d['children']);
    case 'visa':
      // A visa has a deadline and the deadline is the travel date, but
      // the branch stored no date at all — so a visa request had
      // hasCheckIn false and dropped out of every date sort, reminder
      // and SLA view, exactly as Umrah and Hajj did before their own
      // `travelDate` fields. `urgency` said "urgent" and nothing said
      // by when.
      putDate('checkIn', d['travelDate']);
      // `applicants` is a key no form produces — harmless only because
      // of the `??`. The intake key is `pax`.
      putInt('adults', d['pax']);
  }
  return out;
}

/// The one-line human summary a vendor reads. Everything the operator
/// typed, labelled, in the order the fields are declared — and by
/// construction nothing else, which is what keeps customer PII out of
/// it: the intake never asks for a name, phone or email.
String composeRequirements(String service, Map<String, String> d) {
  final fields = intakeFields[service] ?? const [];
  final parts = <String>[];
  for (final f in fields) {
    final v = _clean(d[f.key]);
    if (v.isEmpty) continue;
    parts.add('${f.label}: $v');
  }
  return parts.join(' | ');
}

/// The travel date column for the sheet row.
String composeTravelDate(String service, Map<String, String> d) {
  for (final f in intakeFields[service] ?? const <IntakeField>[]) {
    if (_dateish.contains(f.key) && _clean(d[f.key]).isNotEmpty) {
      return _clean(d[f.key]);
    }
  }
  return '';
}
