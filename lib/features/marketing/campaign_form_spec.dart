/// What a marketing landing page ASKS, per service — as data.
///
/// ── WHY THIS EXISTS ────────────────────────────────────────────────────
///
/// Every campaign landing page in this project shows the same form: the
/// FLIGHT itinerary form (`flight_inquiry_section.dart`), mounted from
/// `campaign_screen.dart` whatever the campaign is about. A hotel
/// campaign asks the customer for trip type, flight segments and cabin
/// class; an Umrah campaign does the same.
///
/// `CampaignRouting.serviceKey` has carried nine service categories
/// since campaign routing shipped — but it only ever reached the VENDOR
/// SHEET columns. It never reached the question the customer is asked.
/// This file is that missing half: one entry per service, and adding a
/// service is an entry here rather than a new screen.
///
/// ── WHY THE SPEC IS PURE DATA ──────────────────────────────────────────
///
/// The composer below turns answers into the three shapes the rest of
/// the system already expects — a procurement request, a CRM lead, and
/// the vendor-facing detail map. Keeping it free of Flutter means the
/// mapping that decides which department a paid click lands in can be
/// asserted directly, rather than by pumping a widget.
library;

import '../../data/models/cms_models.dart';

/// How a field is rendered and validated.
///
/// Deliberately small. Every entry here costs a branch in the renderer,
/// and a landing page that asks fifteen kinds of question converts worse
/// than one that asks six kinds well.
enum FieldKind {
  text,
  phone,
  email,
  date,
  integer,
  choice,
  longText,
}

/// One question on a marketing form.
class FormFieldSpec {
  const FormFieldSpec(
    this.key,
    this.label, {
    this.kind = FieldKind.text,
    this.required = false,
    this.hint = '',
    this.choices = const [],
    this.min = 0,
    this.max = 99,
    this.help = '',
  });

  final String key;
  final String label;
  final FieldKind kind;
  final bool required;
  final String hint;

  /// For [FieldKind.choice]. First entry is the default.
  final List<String> choices;

  /// For [FieldKind.integer].
  final int min;
  final int max;

  /// Shown under the field. Use it to prevent a wrong answer, never to
  /// restate the label.
  final String help;

  bool get isContact =>
      key == 'name' || key == 'phone' || key == 'email';
}

/// The questions every service asks, in the order a person answers them.
///
/// Contact last, deliberately: a visitor from an ad will describe what
/// they want before they will hand over a phone number, and a form that
/// demands the number first loses the ones who were still deciding.
const List<FormFieldSpec> kContactFields = [
  FormFieldSpec('name', 'Full name',
      required: true, hint: 'Muhammad Abdullah'),
  FormFieldSpec('phone', 'WhatsApp number',
      kind: FieldKind.phone,
      required: true,
      hint: '0300 1234567',
      help: 'We send your quotation here.'),
  FormFieldSpec('email', 'Email (optional)', kind: FieldKind.email),
];

/// A complete public form for one service.
class MarketingFormSpec {
  const MarketingFormSpec({
    required this.serviceKey,
    required this.serviceLabel,
    required this.submitLabel,
    required this.fields,
  });

  /// Matches `CampaignRouting.serviceKey` and the vendor sheet registry,
  /// so one campaign has one service identity end to end.
  final String serviceKey;

  /// What the CRM lead's free-text `service` reads as. This is the
  /// string `departmentForService` matches on, so it must contain a word
  /// that map knows.
  final String serviceLabel;

  final String submitLabel;

  /// Service questions. Contact fields are appended by [allFields].
  final List<FormFieldSpec> fields;

  List<FormFieldSpec> get allFields => [...fields, ...kContactFields];

  /// The department this form's leads belong to.
  ///
  /// Routed through `departmentForService` rather than a second table.
  /// There are already two service→department maps in this codebase —
  /// `kServiceDepartments` in Dart and `deptFor` in request-fanout.js —
  /// and a third would be the one that drifts.
  Department get department =>
      departmentForService(serviceLabel) ?? kUnroutedDepartment;
}

// ── The three services this ships with ─────────────────────────────────
//
// Air tickets, hotels and Umrah. Visas, transport, tours, Hajj, ziyarat
// and airline promotions are entries in the same map when they are
// wanted — no new screen, no new submit path.

const MarketingFormSpec kAirTicketForm = MarketingFormSpec(
  serviceKey: 'flight',
  serviceLabel: 'Air Ticketing',
  submitLabel: 'Get my fare',
  fields: [
    FormFieldSpec('tripType', 'Trip type',
        kind: FieldKind.choice,
        required: true,
        choices: ['Return', 'One way', 'Multi city']),
    FormFieldSpec('from', 'Flying from',
        required: true, hint: 'Lahore'),
    FormFieldSpec('to', 'Flying to', required: true, hint: 'Jeddah'),
    FormFieldSpec('departDate', 'Departure date',
        kind: FieldKind.date, required: true),
    FormFieldSpec('returnDate', 'Return date', kind: FieldKind.date),
    FormFieldSpec('adults', 'Adults',
        kind: FieldKind.integer, required: true, min: 1, max: 20),
    FormFieldSpec('children', 'Children (2–11)',
        kind: FieldKind.integer, max: 20),
    FormFieldSpec('infants', 'Infants (under 2)',
        kind: FieldKind.integer, max: 10),
    FormFieldSpec('cabin', 'Cabin',
        kind: FieldKind.choice,
        choices: ['Economy', 'Premium economy', 'Business', 'First']),
    FormFieldSpec('preferredAirline', 'Preferred airline (optional)',
        hint: 'Saudia'),
    FormFieldSpec('flexibleDates', 'Dates flexible?',
        kind: FieldKind.choice,
        choices: ['No', 'Yes, ±3 days', 'Yes, ±1 week'],
        help: 'Flexible dates often find a materially cheaper fare.'),
    FormFieldSpec('baggage', 'Baggage needed (optional)',
        hint: '30kg'),
    FormFieldSpec('notes', 'Anything else?', kind: FieldKind.longText),
  ],
);

const MarketingFormSpec kHotelForm = MarketingFormSpec(
  serviceKey: 'hotel',
  serviceLabel: 'Hotel Booking',
  submitLabel: 'Get hotel rates',
  fields: [
    FormFieldSpec('city', 'Destination',
        required: true, hint: 'Makkah'),
    FormFieldSpec('checkIn', 'Check-in',
        kind: FieldKind.date, required: true),
    FormFieldSpec('checkOut', 'Check-out',
        kind: FieldKind.date, required: true),
    FormFieldSpec('rooms', 'Rooms',
        kind: FieldKind.integer, required: true, min: 1, max: 30),
    FormFieldSpec('adults', 'Adults',
        kind: FieldKind.integer, required: true, min: 1, max: 60),
    FormFieldSpec('children', 'Children',
        kind: FieldKind.integer, max: 40),
    FormFieldSpec('stars', 'Hotel category',
        kind: FieldKind.choice,
        choices: ['Any', '3-star', '4-star', '5-star']),
    FormFieldSpec('hotelName', 'Preferred hotel (optional)',
        hint: 'Swissotel Al Maqam'),
    FormFieldSpec('roomType', 'Room type',
        kind: FieldKind.choice,
        choices: ['Any', 'Double', 'Triple', 'Quad', 'Family']),
    FormFieldSpec('mealPlan', 'Meals',
        kind: FieldKind.choice,
        choices: ['Room only', 'Breakfast', 'Half board', 'Full board']),
    FormFieldSpec('notes', 'Special requirements',
        kind: FieldKind.longText,
        hint: 'Close to Haram, high floor, adjoining rooms'),
  ],
);

const MarketingFormSpec kUmrahForm = MarketingFormSpec(
  serviceKey: 'umrah',
  serviceLabel: 'Umrah Package',
  submitLabel: 'Get my Umrah quote',
  fields: [
    FormFieldSpec('packageTier', 'Package level',
        kind: FieldKind.choice,
        required: true,
        choices: ['Economy', 'Standard', 'Premium', 'VIP']),
    FormFieldSpec('travelDate', 'Preferred travel date',
        kind: FieldKind.date,
        required: true,
        help: 'Approximate is fine — we will confirm availability.'),
    FormFieldSpec('days', 'Total days',
        kind: FieldKind.integer, min: 5, max: 60),
    FormFieldSpec('makkahNights', 'Nights in Makkah',
        kind: FieldKind.integer, max: 40),
    FormFieldSpec('madinahNights', 'Nights in Madinah',
        kind: FieldKind.integer, max: 40),
    FormFieldSpec('adults', 'Adults',
        kind: FieldKind.integer, required: true, min: 1, max: 60),
    FormFieldSpec('children', 'Children',
        kind: FieldKind.integer, max: 40),
    FormFieldSpec('infants', 'Infants (under 2)',
        kind: FieldKind.integer, max: 20),
    FormFieldSpec('hotelCategory', 'Hotel preference',
        kind: FieldKind.choice,
        choices: ['Any', '3-star', '4-star', '5-star', 'Close to Haram']),
    FormFieldSpec('visaIncluded', 'Visa needed?',
        kind: FieldKind.choice, choices: ['Yes', 'No']),
    FormFieldSpec('transportIncluded', 'Transport needed?',
        kind: FieldKind.choice, choices: ['Yes', 'No']),
    FormFieldSpec('notes', 'Special requirements',
        kind: FieldKind.longText,
        hint: 'Wheelchair, elderly travellers, dietary needs'),
  ],
);

/// Every public marketing form, by service key.
///
/// Adding visas, transport, tours, Hajj or an airline promotion is one
/// entry here. The admin page picks a service; the renderer, the
/// composer, the department and the vendor registry all follow from it.
const Map<String, MarketingFormSpec> kMarketingForms = {
  'flight': kAirTicketForm,
  'hotel': kHotelForm,
  'umrah': kUmrahForm,
};

/// The form for a campaign's service, or null when that service has no
/// public form yet.
///
/// Null rather than a flight-form fallback. Showing an Umrah visitor a
/// cabin-class dropdown is how this system got here; a campaign whose
/// service has no form should say so in the admin editor and refuse to
/// publish, not quietly ask the wrong questions.
MarketingFormSpec? marketingFormFor(String? serviceKey) =>
    kMarketingForms[(serviceKey ?? '').trim()];
