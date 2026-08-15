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
  const IntakeField(this.key, this.label, {this.hint = ''});
  final String key;
  final String label;
  final String hint;
}

/// Appendix A, as data. The dialog renders these; the composers below
/// read them. Adding a service is one entry here, no new code paths.
const Map<String, List<IntakeField>> intakeFields = {
  'hotel': [
    IntakeField('city', 'City', hint: 'Makkah'),
    IntakeField('hotelCategory', 'Hotel category', hint: '5-star or by name'),
    IntakeField('checkIn', 'Check-in', hint: '2026-09-01'),
    IntakeField('checkOut', 'Check-out', hint: '2026-09-06'),
    IntakeField('roomType', 'Room type', hint: 'Quad'),
    IntakeField('mealPlan', 'Meal plan', hint: 'Room + breakfast'),
    IntakeField('rooms', 'Rooms', hint: '2'),
    IntakeField('pax', 'Guests', hint: '6'),
    IntakeField('children', 'Children', hint: '2'),
    IntakeField('maxDistance', 'Max distance from Haram',
        hint: '300 m'),
    IntakeField('specialRequests', 'Special requests'),
  ],
  'flight': [
    IntakeField('origin', 'From', hint: 'Lahore'),
    IntakeField('destination', 'To', hint: 'Jeddah'),
    IntakeField('tripType', 'Trip type', hint: 'one-way / return / multi'),
    IntakeField('departDate', 'Departure', hint: '2026-09-01'),
    IntakeField('returnDate', 'Return (if any)'),
    IntakeField('cabin', 'Cabin', hint: 'Economy'),
    IntakeField('pax', 'Passengers', hint: '2 adults, 1 child'),
    IntakeField('children', 'Children', hint: '1'),
    IntakeField('infants', 'Infants', hint: '0'),
    IntakeField('airlinePref', 'Airline preference'),
    IntakeField('baggageNeeds', 'Baggage needs'),
    IntakeField('refundable', 'Refundable?', hint: 'yes / no'),
  ],
  'transport': [
    IntakeField('route', 'City / route', hint: 'Jeddah → Makkah'),
    IntakeField('vehicleType', 'Vehicle', hint: 'HiAce'),
    IntakeField('dates', 'Date(s)', hint: '2026-09-01'),
    IntakeField('pickupTime', 'Pickup time', hint: '09:30'),
    IntakeField('pax', 'Passengers', hint: '7'),
    IntakeField('hoursOrTransfers', 'Hours / transfers'),
    IntakeField('ziyaratStops', 'Ziyarat stops'),
  ],
  'umrah': [
    IntakeField('departureCity', 'Departure city', hint: 'Lahore'),
    IntakeField('packageTier', 'Package tier', hint: 'Economy / Executive'),
    IntakeField('makkahNights', 'Makkah nights', hint: '7'),
    IntakeField('madinahNights', 'Madinah nights', hint: '7'),
    IntakeField('hotelCategory', 'Hotel category', hint: '4-star'),
    IntakeField('travelMonth', 'Travel month', hint: 'Ramadan 2026'),
    IntakeField('pax', 'Pilgrims', hint: '4'),
    IntakeField('children', 'Children', hint: '2'),
    IntakeField('mealPlan', 'Meal plan', hint: 'Half board'),
    IntakeField('visaIncluded', 'Visa included?', hint: 'yes / no'),
    IntakeField('transportIncluded', 'Transport included?', hint: 'yes / no'),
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
    IntakeField('pax', 'Pilgrims'),
  ],
  'visa': [
    IntakeField('country', 'Country', hint: 'UAE'),
    IntakeField('visaType', 'Visa type', hint: 'visit / business / transit'),
    IntakeField('nationality', 'Nationality', hint: 'Pakistani'),
    IntakeField('pax', 'Applicants', hint: '3'),
    IntakeField('entryType', 'Entry type', hint: 'single / multiple'),
    IntakeField('durationRequested', 'Duration', hint: '30 days'),
    IntakeField('urgency', 'Urgency', hint: 'normal / urgent'),
    IntakeField('documentsReady', 'Documents ready?', hint: 'yes / no'),
  ],
  'tour': [
    IntakeField('destination', 'Destination', hint: 'Baku'),
    IntakeField('packageOrCustom', 'Package or custom'),
    IntakeField('startDate', 'Start date'),
    IntakeField('nights', 'Nights', hint: '5'),
    IntakeField('pax', 'Travellers', hint: '2'),
    IntakeField('children', 'Children', hint: '1'),
    IntakeField('hotelCategory', 'Hotel category', hint: '4-star'),
    IntakeField('mealPlan', 'Meals', hint: 'Breakfast'),
    IntakeField('transfers', 'Transfers', hint: 'Airport + intercity'),
    IntakeField('visaIncluded', 'Visa included?', hint: 'yes / no'),
    IntakeField('inclusions', 'Inclusions', hint: 'flights, transfers, tours'),
  ],
  'groupTicket': [
    IntakeField('airline', 'Airline', hint: 'Saudia'),
    IntakeField('route', 'Route', hint: 'LHE → JED'),
    IntakeField('travelDate', 'Travel date'),
    IntakeField('seatsNeeded', 'Seats needed', hint: '35'),
    IntakeField('returnDate', 'Return date'),
    IntakeField('cabin', 'Cabin', hint: 'Economy'),
    IntakeField('baggage', 'Baggage', hint: '30 kg'),
    IntakeField('fareType', 'Fare type', hint: 'group block'),
    IntakeField('depositTerms', 'Deposit terms', hint: '20% on block'),
    IntakeField('nameChangePolicy', 'Name-change policy'),
    IntakeField('namesDeadline', 'Names deadline', hint: '2026-08-20'),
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
      return o.isNotEmpty && t.isNotEmpty ? '$o → $t' : (t.isNotEmpty ? t : o);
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
