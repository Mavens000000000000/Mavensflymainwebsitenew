/// What each service needs recorded, and what work it implies.
///
/// ── THE POINT OF THIS FILE ─────────────────────────────────────────────
///
/// Adding Hajj, ziyarat or a visit visa to the Booking CRM must not
/// touch the dashboard, the alert engine, the reports, the calendar or
/// the sheet mirror. It is an entry in [kBookingSpecs] and nothing else.
///
/// That only holds because every one of those readers works from the
/// COMMON fields on `BookingComponent` — kind, status, supplier
/// reference, start, end, pax, deadlines — and nothing outside a detail
/// view reaches into `fields`.
///
/// ── AND THE ESCAPE HATCH ───────────────────────────────────────────────
///
/// [kOtherSpec] exists so a service with no spec yet can still be
/// recorded properly today, the way GDS "passive segments" let things
/// booked elsewhere live inside the record for accounting and reporting.
/// A qurbani, a SIM card, a Nusuk permit: recorded with dates, a
/// supplier and a reference from day one, and promoted to its own spec
/// when it earns one. There is never a reason to keep a component out
/// of the system because its type was not anticipated.
library;

import 'booking_crm.dart';

/// What a field holds, so it can be typed on the way in and rendered
/// without a second table saying how.
enum BookingFieldKind { text, longText, integer, money, date, dateTime, choice, phone }

class BookingField {
  const BookingField(
    this.key,
    this.label, {
    this.kind = BookingFieldKind.text,
    this.choices = const [],
    this.hint = '',
    this.required = false,
    /// Shown on the list row and the sheet mirror, not just the detail
    /// page. Keep this to the two or three that identify the component.
    this.summary = false,
  });

  final String key;
  final String label;
  final BookingFieldKind kind;
  final List<String> choices;
  final String hint;
  final bool required;
  final bool summary;
}

/// A task the system creates by itself when a component of this kind is
/// added, with the rule that decides when it is due.
///
/// The due date is a RULE, not a date. When a group's flight moves three
/// days, every derived deadline moves with it — which is only possible
/// if the anchor was remembered rather than just the answer.
class TaskTemplate {
  const TaskTemplate(
    this.code,
    this.title, {
    this.blocking = false,
    this.anchor = 'serviceStart',
    this.offsetHours = -48,
  });

  final String code;
  final String title;

  /// Travel readiness waits on this one. Readiness is blocking-task
  /// based and never a percentage — a booking at 92% with an unissued
  /// ticket is not 92% fine.
  final bool blocking;

  /// `bookingCreated` | `serviceStart` | `serviceEnd` | a
  /// [DeadlineKind] id. Negative [offsetHours] means "before".
  final String anchor;
  final int offsetHours;

  /// Resolves the rule against this component. Returns null when the
  /// anchor does not exist yet — an undated task is honest, an invented
  /// date is not.
  DateTime? dueFor(BookingComponent c, DateTime createdAt) {
    DateTime? base;
    switch (anchor) {
      case 'bookingCreated':
        base = createdAt;
      case 'serviceStart':
        base = c.startAt;
      case 'serviceEnd':
        base = c.endAt;
      default:
        for (final d in c.deadlines) {
          if (d.kind.id == anchor) {
            base = d.at;
            break;
          }
        }
    }
    if (base == null) return null;
    return base.toUtc().add(Duration(hours: offsetHours));
  }
}

/// A document this service needs on file.
///
/// Named per service, because "documents" as one undifferentiated pile
/// is how a booking travels without the passport copy nobody noticed was
/// missing. A slot that is [required] and empty is a visible hole.
class BookingDocSlot {
  const BookingDocSlot(this.key, this.label,
      {this.required = true, this.hint = ''});

  final String key;
  final String label;

  /// False for something useful to keep and not worth blocking on.
  final bool required;

  /// Why it matters, for the operator who has not met this service yet.
  final String hint;
}

/// One service's contribution to a booking.
class BookingSpec {
  const BookingSpec({
    required this.kind,
    required this.label,
    required this.fields,
    this.tasks = const [],
    this.startLabel = 'Starts',
    this.endLabel = 'Ends',
    this.refLabel = 'Supplier reference',
    this.wantsEnd = true,
    this.travelDefining = true,
    this.docs = const [],
  });

  /// Matches `ServiceCategory` ids so a booking's component and a
  /// request's service are the same word. A third vocabulary is how
  /// these things drift.
  final String kind;
  final String label;
  final List<BookingField> fields;
  final List<TaskTemplate> tasks;

  /// What "start" and "end" are CALLED for this service. A hotel does
  /// not depart and a flight does not check out; labelling both
  /// "Starts" is how a screen stops being read.
  final String startLabel;
  final String endLabel;
  final String refLabel;

  /// False for a service that happens at a single moment.
  final bool wantsEnd;

  /// Whether this service's dates are TRAVEL.
  ///
  /// False for a visa: its start is the day the application went in,
  /// which is often six weeks before anybody flies. Counted as travel it
  /// makes `travelStartAt` the submission date — and then "Departing
  /// today" shows a booking whose visa is merely being filed, which is
  /// the fastest way to teach a desk to ignore that tile.
  final bool travelDefining;

  /// The paperwork this service needs on file.
  final List<BookingDocSlot> docs;

  List<BookingField> get summaryFields =>
      [for (final f in fields) if (f.summary) f];

  List<BookingDocSlot> get requiredDocs =>
      [for (final d in docs) if (d.required) d];
}

// ── AIR TICKET ─────────────────────────────────────────────────────────
//
// The ticketing time limit is the highest-value field in this whole
// module: it is the one deadline that destroys a confirmed sale in
// silence. The airline cancels the segments and the customer finds out
// at the airport.
//
// The void window is its sibling — in a BSP market a ticket issued in
// error can only be voided the SAME DAY. Missing it turns a free
// correction into a refund with fees.
const kFlightSpec = BookingSpec(
  kind: 'flight',
  label: 'Air ticket',
  startLabel: 'Departs',
  endLabel: 'Returns',
  refLabel: 'PNR / airline locator',
  fields: [
    BookingField('airline', 'Airline', summary: true, required: true),
    BookingField('tripType', 'Trip type',
        kind: BookingFieldKind.choice, summary: true,
        choices: ['One way', 'Return', 'Multi-city']),
    BookingField('flightNo', 'Flight number', summary: true),
    BookingField('from', 'From', summary: true, required: true),
    BookingField('to', 'To', summary: true, required: true),
    // Departure is the component's own `startAt` and the return is its
    // `endAt`; ARRIVAL is neither, and a pilgrim's family meeting them
    // at Jeddah needs it more than the desk does.
    BookingField('arriveAt', 'Arrives (local time)',
        kind: BookingFieldKind.dateTime),
    BookingField('ticketNumbers', 'Ticket number(s)',
        kind: BookingFieldKind.longText,
        hint: 'One per passenger. The 13-digit e-ticket number.'),
    BookingField('cabin', 'Cabin', kind: BookingFieldKind.choice, choices: [
      'Economy',
      'Premium economy',
      'Business',
      'First',
    ]),
    BookingField('fareBasis', 'Fare basis / class'),
    BookingField('baggage', 'Baggage allowance',
        hint: 'Checked and cabin. The commonest airport dispute.'),
    BookingField('adults', 'Adults', kind: BookingFieldKind.integer),
    BookingField('children', 'Children', kind: BookingFieldKind.integer),
    BookingField('infants', 'Infants', kind: BookingFieldKind.integer),
    BookingField('returnFlightNo', 'Return flight number'),
    BookingField('transit', 'Transit / layover'),
    BookingField('issuedAt', 'Ticketed on', kind: BookingFieldKind.date),
    BookingField('travellers', 'Travellers',
        kind: BookingFieldKind.longText,
        hint: 'Names only, one per line, as printed in the passport.'),
    BookingField('ssr', 'Special requests (meals, wheelchair)',
        kind: BookingFieldKind.longText,
        hint: 'Requested AND reconfirmed — elderly pilgrims depend on it.'),
  ],
  docs: [
    BookingDocSlot('passport', 'Passport copy — every passenger',
        hint: 'APIS is filed from it, and an airline will not board a '
            'name that does not match.'),
    BookingDocSlot('eticket', 'Issued e-ticket'),
    BookingDocSlot('itinerary', 'Itinerary sent to the customer',
        required: false),
  ],
  tasks: [
    TaskTemplate('fare_held', 'Fare held and PNR received', blocking: true,
        anchor: 'ticketing', offsetHours: -48),
    TaskTemplate('apis', 'Passport details filed for every passenger',
        blocking: true, anchor: 'ticketing', offsetHours: -48),
    TaskTemplate('issue', 'Ticket issued', blocking: true,
        anchor: 'ticketing', offsetHours: -6),
    TaskTemplate('sent', 'Ticket sent to the customer',
        anchor: 'serviceStart', offsetHours: -168),
    TaskTemplate('reconfirm', 'Schedule reconfirmed before departure',
        anchor: 'serviceStart', offsetHours: -48),
  ],
);

// ── HOTEL ──────────────────────────────────────────────────────────────
//
// The free-cancellation deadline is the only deadline in the system that
// SAVES money rather than protecting revenue, and its timezone is
// load-bearing: it is quoted in the destination's clock, and Makkah is
// two hours behind Lahore.
const kHotelSpec = BookingSpec(
  kind: 'hotel',
  label: 'Hotel',
  startLabel: 'Check-in',
  endLabel: 'Check-out',
  refLabel: 'Hotel confirmation number',
  fields: [
    BookingField('hotelName', 'Hotel', summary: true, required: true),
    BookingField('city', 'City', summary: true, required: true),
    BookingField('country', 'Country'),
    BookingField('roomType', 'Room type', summary: true),
    BookingField('rooms', 'Rooms', kind: BookingFieldKind.integer),
    BookingField('adults', 'Adults', kind: BookingFieldKind.integer),
    BookingField('children', 'Children', kind: BookingFieldKind.integer),
    BookingField('infants', 'Infants', kind: BookingFieldKind.integer),
    BookingField('mealPlan', 'Meal plan', kind: BookingFieldKind.choice,
        choices: ['Room only', 'Breakfast', 'Half board', 'Full board']),
    BookingField('nusukRef', 'Nusuk Masar reference',
        hint: 'Since June 2025 an Umrah visa is not issued unless the '
            'housing contract is documented on Nusuk in a licensed hotel.'),
    BookingField('cancellationPolicy', 'Cancellation policy',
        kind: BookingFieldKind.longText),
    BookingField('travellers', 'Travellers',
        kind: BookingFieldKind.longText,
        hint: 'Names only, one per line, as printed in the passport.'),
    BookingField('specialRequests', 'Special requests',
        kind: BookingFieldKind.longText),
  ],
  docs: [
    BookingDocSlot('hotelConfirmation', 'Hotel confirmation'),
    BookingDocSlot('voucher', 'Voucher given to the traveller'),
    BookingDocSlot('nusuk', 'Nusuk Masar housing record', required: false,
        hint: 'Since June 2025 an Umrah visa is not issued unless the '
            'housing contract is documented on Nusuk.'),
  ],
  tasks: [
    TaskTemplate('confirm', 'Confirmation number received', blocking: true,
        anchor: 'serviceStart', offsetHours: -336),
    TaskTemplate('cancel_deadline', 'Free-cancellation deadline recorded',
        anchor: 'serviceStart', offsetHours: -336),
    TaskTemplate('nusuk', 'Housing documented on Nusuk Masar',
        blocking: true, anchor: 'serviceStart', offsetHours: -336),
    TaskTemplate('voucher', 'Voucher issued', blocking: true,
        anchor: 'serviceStart', offsetHours: -72),
    TaskTemplate('voucher_sent', 'Voucher sent to the customer',
        anchor: 'serviceStart', offsetHours: -48),
  ],
);

// ── VISA ───────────────────────────────────────────────────────────────
//
// An issued Umrah visa auto-cancels thirty days after issuance if the
// pilgrim has not entered. `mustEnterBy` is a real cliff, not a note.
const kVisaSpec = BookingSpec(
  kind: 'visa',
  label: 'Visa',
  startLabel: 'Submitted',
  endLabel: 'Decision expected',
  refLabel: 'Application / visa number',
  wantsEnd: false,
  // Filing an application is not travelling. See [travelDefining].
  travelDefining: false,
  fields: [
    BookingField('visaType', 'Visa type', summary: true, required: true,
        kind: BookingFieldKind.choice,
        choices: ['Umrah', 'Visit', 'Business', 'Transit', 'Hajj', 'Other']),
    BookingField('country', 'Visa country', summary: true, required: true),
    BookingField('nationality', 'Nationality', summary: true, required: true),
    BookingField('passportNumber', 'Passport number', required: true),
    BookingField('passportExpiry', 'Passport expiry',
        kind: BookingFieldKind.date, required: true,
        hint: 'Must be at least six months beyond travel.'),
    BookingField('duration', 'Visa duration'),
    BookingField('submittedAt', 'Submitted on', kind: BookingFieldKind.date),
    BookingField('issuedAt', 'Issued on', kind: BookingFieldKind.date),
    BookingField('visaNumber', 'Visa number'),
    BookingField('visaExpiry', 'Visa valid until',
        kind: BookingFieldKind.date),
    BookingField('mustEnterBy', 'Must enter by', kind: BookingFieldKind.date,
        hint: 'An Umrah visa is void thirty days after issuance if the '
            'pilgrim has not entered.'),
    BookingField('flightDate', 'Flight date', kind: BookingFieldKind.date),
    BookingField('returnDate', 'Return date', kind: BookingFieldKind.date),
    BookingField('adults', 'Adults', kind: BookingFieldKind.integer),
    BookingField('children', 'Children', kind: BookingFieldKind.integer),
    BookingField('infants', 'Infants', kind: BookingFieldKind.integer),
    BookingField('travellers', 'Travellers',
        kind: BookingFieldKind.longText,
        hint: 'Names only, one per line, as printed in the passport.'),
    BookingField('missingDocs', 'Documents still missing',
        kind: BookingFieldKind.longText),
  ],
  docs: [
    BookingDocSlot('passport', 'Passport — bio page'),
    BookingDocSlot('photo', 'Photograph to specification',
        hint: 'A rejected photo is the commonest reason an application '
            'comes back, and it costs the whole processing window.'),
    BookingDocSlot('application', 'Completed application form'),
    BookingDocSlot('visa', 'Issued visa',
        hint: 'Uploaded once it is granted — this is what the traveller '
            'shows at the counter.'),
    BookingDocSlot('supporting', 'Supporting documents', required: false),
  ],
  tasks: [
    TaskTemplate('passport_in', 'Passport received', blocking: true,
        anchor: 'visaSubmit', offsetHours: -168),
    TaskTemplate('docs', 'Documents complete', blocking: true,
        anchor: 'visaSubmit', offsetHours: -72),
    TaskTemplate('submit', 'Application submitted', blocking: true,
        anchor: 'visaSubmit', offsetHours: 0),
    TaskTemplate('issued', 'Visa issued', blocking: true,
        anchor: 'visaEnter', offsetHours: -168),
    TaskTemplate('sent', 'Visa sent to the customer',
        anchor: 'visaEnter', offsetHours: -120),
    TaskTemplate('passport_out', 'Passport returned to the customer',
        anchor: 'serviceEnd', offsetHours: 168),
  ],
);

// ── UMRAH PACKAGE ──────────────────────────────────────────────────────
//
// A package is a component in its own right rather than a bag of other
// components, because it is sold, priced and cancelled as one thing.
// Its hotels and flights are added ALONGSIDE it when they are booked
// separately.
const kUmrahSpec = BookingSpec(
  kind: 'umrah',
  label: 'Umrah package',
  startLabel: 'Travel date',
  endLabel: 'Return date',
  refLabel: 'Operator reference',
  fields: [
    BookingField('packageName', 'Package', summary: true, required: true),
    BookingField('tier', 'Package level', kind: BookingFieldKind.choice,
        choices: ['Economy', 'Standard', 'Premium', 'VIP'], summary: true),
    BookingField('adults', 'Adults', kind: BookingFieldKind.integer),
    BookingField('children', 'Children', kind: BookingFieldKind.integer),
    BookingField('infants', 'Infants', kind: BookingFieldKind.integer),
    BookingField('makkahHotel', 'Makkah hotel', summary: true),
    BookingField('makkahNights', 'Nights in Makkah',
        kind: BookingFieldKind.integer),
    BookingField('madinahHotel', 'Madinah hotel', summary: true),
    BookingField('madinahNights', 'Nights in Madinah',
        kind: BookingFieldKind.integer),
    BookingField('roomCategory', 'Room category'),
    BookingField('mealPlan', 'Meal plan'),
    BookingField('transportIncluded', 'Transport included',
        kind: BookingFieldKind.choice, choices: ['Yes', 'No']),
    BookingField('visaIncluded', 'Visa included',
        kind: BookingFieldKind.choice, choices: ['Yes', 'No']),
    BookingField('flightsIncluded', 'Flights included',
        kind: BookingFieldKind.choice, choices: ['Yes', 'No']),
    BookingField('ziyaratIncluded', 'Ziyarat included',
        kind: BookingFieldKind.choice, choices: ['Yes', 'No']),
    BookingField('travellers', 'Travellers',
        kind: BookingFieldKind.longText,
        hint: 'Names only, one per line, as printed in the passport. '
            'This list prints on the voucher.'),
    BookingField('inclusions', 'Inclusions',
        kind: BookingFieldKind.longText),
    BookingField('exclusions', 'Exclusions',
        kind: BookingFieldKind.longText),
  ],
  docs: [
    BookingDocSlot('passport', 'Passport copy — every pilgrim'),
    BookingDocSlot('visa', 'Umrah visa'),
    BookingDocSlot('hotelVouchers', 'Hotel vouchers, both cities'),
    BookingDocSlot('tickets', 'Air tickets'),
    BookingDocSlot('mahram', 'Mahram / relationship proof', required: false,
        hint: 'Asked for when a woman under 45 travels without one.'),
  ],
  tasks: [
    TaskTemplate('confirm', 'Package confirmed with the operator',
        blocking: true, anchor: 'serviceStart', offsetHours: -504),
    TaskTemplate('hotels', 'Both hotels confirmed', blocking: true,
        anchor: 'serviceStart', offsetHours: -336),
    TaskTemplate('visa', 'Visa issued for every traveller', blocking: true,
        anchor: 'serviceStart', offsetHours: -240),
    TaskTemplate('tickets', 'Tickets issued', blocking: true,
        anchor: 'serviceStart', offsetHours: -240),
    TaskTemplate('transport', 'Transport arranged',
        anchor: 'serviceStart', offsetHours: -168),
    TaskTemplate('pack', 'Travel pack sent to the customer',
        anchor: 'serviceStart', offsetHours: -72),
  ],
);

// ── TRANSPORT ──────────────────────────────────────────────────────────
const kTransportSpec = BookingSpec(
  kind: 'transport',
  label: 'Transport',
  startLabel: 'Pick-up',
  endLabel: 'Drop-off',
  refLabel: 'Operator reference',
  fields: [
    BookingField('vehicle', 'Vehicle', summary: true, required: true),
    BookingField('route', 'Route', summary: true, required: true),
    BookingField('pax', 'Passengers', kind: BookingFieldKind.integer),
    BookingField('adults', 'Adults', kind: BookingFieldKind.integer),
    BookingField('children', 'Children', kind: BookingFieldKind.integer),
    BookingField('infants', 'Infants', kind: BookingFieldKind.integer),
    BookingField('travellers', 'Travellers',
        kind: BookingFieldKind.longText,
        hint: 'Names only, one per line, as printed in the passport.'),
    BookingField('pickupPoint', 'Pick-up point'),
    BookingField('dropPoint', 'Drop-off point'),
    BookingField('driverContact', 'Driver contact',
        kind: BookingFieldKind.phone),
    // The Transport dispatch board's items (owner approval 2026-12-08).
    // Appended AFTER the six above so every existing column of the
    // Transport report keeps its position. Plain text, never `choice`:
    // the editor would stamp a choice's first option on older lines.
    BookingField('driverName', 'Driver name',
        hint: 'Prints on the transport voucher.'),
    BookingField('airport', 'Airport',
        hint: 'Name or code, for example JED or Jeddah. The board uses it '
            'to know which clock the pick-up time is in.'),
    BookingField('terminal', 'Terminal', hint: 'For example 1, or North.'),
    BookingField('flightNo', 'Flight number', hint: 'For example SV 9739.'),
    BookingField('flightTime', 'Flight time',
        hint: 'HH:MM, local time at the airport, when the flight lands or '
            'leaves.'),
  ],
  docs: [
    BookingDocSlot('voucher', 'Transport voucher'),
    BookingDocSlot('driver', 'Driver and vehicle details sent',
        required: false),
  ],
  tasks: [
    TaskTemplate('confirm', 'Transport confirmed', blocking: true,
        anchor: 'serviceStart', offsetHours: -72),
    TaskTemplate('voucher', 'Voucher issued',
        anchor: 'serviceStart', offsetHours: -48),
    TaskTemplate('driver', 'Driver details sent to the customer',
        anchor: 'serviceStart', offsetHours: -24),
  ],
);

// ── INTERNATIONAL TOURS ────────────────────────────────────────────────
//
// Sold as one package the way an Umrah package is, but the questions are
// different: nobody asks an Umrah pilgrim which cities they want, and
// nobody asks a Baku traveller about a mahram. Until now a tour was
// recorded through the `other` escape hatch as free text, which is why
// no tour has ever appeared in a report with its destination in a
// column.
const kTourSpec = BookingSpec(
  kind: 'tour',
  label: 'Tour',
  startLabel: 'Travel date',
  endLabel: 'Return date',
  refLabel: 'Operator reference',
  fields: [
    BookingField('destination', 'Destination', summary: true,
        required: true, hint: 'Country, or the cities in order.'),
    BookingField('packageName', 'Package', summary: true),
    BookingField('adults', 'Adults', kind: BookingFieldKind.integer),
    BookingField('children', 'Children', kind: BookingFieldKind.integer),
    BookingField('infants', 'Infants', kind: BookingFieldKind.integer),
    BookingField('nights', 'Nights', kind: BookingFieldKind.integer),
    BookingField('accommodation', 'Accommodation',
        kind: BookingFieldKind.longText, summary: true,
        hint: 'Hotel, city and nights for each stop.'),
    BookingField('roomType', 'Room type'),
    BookingField('mealPlan', 'Meal plan', kind: BookingFieldKind.choice,
        choices: ['Room only', 'Breakfast', 'Half board', 'Full board']),
    BookingField('transport', 'Transport',
        kind: BookingFieldKind.longText,
        hint: 'Transfers, intercity travel, day tours.'),
    BookingField('flightsIncluded', 'Flights included',
        kind: BookingFieldKind.choice, choices: ['Yes', 'No']),
    BookingField('visaIncluded', 'Visa included',
        kind: BookingFieldKind.choice, choices: ['Yes', 'No']),
    BookingField('travellers', 'Travellers',
        kind: BookingFieldKind.longText,
        hint: 'Names only, one per line, as printed in the passport. '
            'This list prints on the voucher.'),
    BookingField('inclusions', 'Inclusions',
        kind: BookingFieldKind.longText),
    BookingField('exclusions', 'Exclusions',
        kind: BookingFieldKind.longText),
  ],
  docs: [
    BookingDocSlot('passport', 'Passport copy — every traveller'),
    BookingDocSlot('visa', 'Visa for the destination', required: false,
        hint: 'Not every destination needs one; the ones that do refuse '
            'boarding without it.'),
    BookingDocSlot('itinerary', 'Itinerary sent to the customer'),
    BookingDocSlot('vouchers', 'Hotel and transfer vouchers'),
  ],
  tasks: [
    TaskTemplate('confirm', 'Package confirmed with the operator',
        blocking: true, anchor: 'serviceStart', offsetHours: -504),
    TaskTemplate('visa', 'Visas issued where the destination needs one',
        blocking: true, anchor: 'serviceStart', offsetHours: -336),
    TaskTemplate('hotels', 'Accommodation confirmed for every stop',
        blocking: true, anchor: 'serviceStart', offsetHours: -336),
    TaskTemplate('tickets', 'Tickets issued', blocking: true,
        anchor: 'serviceStart', offsetHours: -240),
    TaskTemplate('transfers', 'Transfers and day tours arranged',
        anchor: 'serviceStart', offsetHours: -168),
    TaskTemplate('pack', 'Travel pack sent to the customer',
        anchor: 'serviceStart', offsetHours: -72),
  ],
);

// ── THE ESCAPE HATCH ───────────────────────────────────────────────────
//
// Everything a spec has not been written for. Ziyarat, a Nusuk permit,
// qurbani, insurance, a SIM card. It carries the common fields — dates,
// supplier, reference, money, deadlines — so the dashboard, the alert
// engine and the reports treat it exactly like anything else.
const kOtherSpec = BookingSpec(
  kind: 'other',
  label: 'Other service',
  refLabel: 'Supplier reference',
  fields: [
    BookingField('description', 'What was booked',
        summary: true, required: true),
    BookingField('detail', 'Details', kind: BookingFieldKind.longText),
    BookingField('travellers', 'Travellers',
        kind: BookingFieldKind.longText,
        hint: 'Names only, one per line, as printed in the passport.'),
    BookingField('pax', 'People', kind: BookingFieldKind.integer),
    BookingField('adults', 'Adults', kind: BookingFieldKind.integer),
    BookingField('children', 'Children', kind: BookingFieldKind.integer),
    BookingField('infants', 'Infants', kind: BookingFieldKind.integer),
  ],
  docs: [
    BookingDocSlot('confirmation', "The supplier's confirmation"),
  ],
  tasks: [
    TaskTemplate('confirm', 'Confirmed with the supplier', blocking: true,
        anchor: 'serviceStart', offsetHours: -72),
  ],
);

/// Every service the Booking CRM understands.
///
/// Hajj deliberately reuses the Umrah shape: operationally they are the
/// same booking with a different season and a different visa, and a
/// near-identical copy would be the one that drifts.
///
/// The keys are `ServiceCategory` ids, so a booking's component and a
/// request's service are the same word. Three of those ids used to fall
/// through to the escape hatch:
///
///   `tour`            now has its own spec — a tour recorded as free
///                     text is a tour that never appears in a report
///                     with its destination in a column.
///   `groupTicket`     reuses the air-ticket shape. It IS an air ticket;
///                     what differs is who is buying, and that is the
///                     department, not the service.
///   `groundHandling`  stays on the escape hatch on purpose. Meet-and-
///                     greet has no dates of its own and no reference to
///                     chase, and inventing five fields for it would be
///                     five empty cells on every report.
const kBookingSpecs = <String, BookingSpec>{
  'flight': kFlightSpec,
  'groupTicket': kFlightSpec,
  'hotel': kHotelSpec,
  'visa': kVisaSpec,
  'umrah': kUmrahSpec,
  'hajj': kUmrahSpec,
  'tour': kTourSpec,
  'transport': kTransportSpec,
  'other': kOtherSpec,
};

/// The spec for a component kind. NEVER null — an unknown kind gets the
/// escape hatch, because refusing to display a component the system
/// already stores is worse than displaying it generically.
BookingSpec bookingSpecFor(String? kind) =>
    kBookingSpecs[(kind ?? '').trim()] ?? kOtherSpec;

/// The service a component actually is, for its chip/label.
///
/// A booking made from an invoice line carries the entered line in
/// fields['title'] ("Hotel · Badar Al Maasa", "Umrah Visa · ..."), and
/// older bookings were stamped with the invoice DEPARTMENT's kind on
/// every leg — Gill Travel's Quick view showed ten AIR TICKET chips for
/// a mixed booking (owner, 20 Dec). The entered wording names the real
/// service, so it wins over a stamped kind; a component with no entered
/// title keeps its own kind exactly as before.
String componentServiceKind(BookingComponent c) {
  final title = '${c.fields['title'] ?? ''}'.trim().toLowerCase();
  if (title.isNotEmpty) {
    final head = title.split(RegExp(r'[·—-]')).first.trim();
    if (RegExp(r'^(air ticket|flight|ticket)').hasMatch(head)) {
      return 'flight';
    }
    if (head.startsWith('group ticket')) return 'groupTicket';
    if (head.startsWith('hotel')) return 'hotel';
    if (RegExp(r'^(umrah |hajj )?visa').hasMatch(head)) return 'visa';
    if (head.startsWith('transport')) return 'transport';
    if (head.startsWith('umrah')) return 'umrah';
    if (head.startsWith('hajj')) return 'hajj';
    if (head.startsWith('tour')) return 'tour';
  }
  return c.kind;
}

/// The chip label for a component: its own service, never the
/// department's. See [componentServiceKind].
String componentServiceLabel(BookingComponent c) =>
    bookingSpecFor(componentServiceKind(c)).label;

/// The tasks a freshly added component starts with.
List<BookingTask> tasksForComponent(
  BookingComponent c, {
  required DateTime createdAt,
  String owner = '',
}) {
  final spec = bookingSpecFor(c.kind);
  return [
    for (final t in spec.tasks)
      BookingTask(
        code: '${c.id}:${t.code}',
        title: t.title,
        componentId: c.id,
        owner: owner,
        blocking: t.blocking,
        anchor: t.anchor,
        offsetHours: t.offsetHours,
        dueAt: t.dueFor(c, createdAt),
      ),
  ];
}

/// Recomputes every non-overridden due date from its rule.
///
/// Called whenever a component's dates move. This is the half that makes
/// "due dates are rules" true rather than aspirational: without it, a
/// flight that shifts three days leaves thirty tasks pointing at the old
/// week and the desk works to a schedule that no longer exists.
///
/// A date a human typed is left alone — that is what [dueOverridden]
/// records, and silently recomputing it away would be worse than a
/// stale date, because nobody would know it had happened.
List<BookingTask> recomputeDueDates(
  List<BookingTask> tasks,
  List<BookingComponent> components, {
  required DateTime createdAt,
}) {
  final byId = {for (final c in components) c.id: c};
  return [
    for (final t in tasks)
      if (t.dueOverridden || t.componentId.isEmpty)
        t
      else if (byId[t.componentId] case final c?)
        () {
          final spec = bookingSpecFor(c.kind);
          final code = t.code.split(':').last;
          for (final tpl in spec.tasks) {
            if (tpl.code == code) {
              return t.copyWith(dueAt: tpl.dueFor(c, createdAt));
            }
          }
          return t;
        }()
      else
        t,
  ];
}
