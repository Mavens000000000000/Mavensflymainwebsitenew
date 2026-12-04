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

/// Defensive readers for stored form specs: a saved form is data, and
/// a value of the wrong stored type must degrade to the default
/// rather than throw the whole spec (and the page asking it) away.
List<dynamic> _listOf(Object? v) => v is List ? v : const [];

int _intOf(Object? v, int fallback) =>
    v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? fallback);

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

/// When a question is worth asking at all.
///
/// A One Way flight asked for a return date. Not a cosmetic problem: an
/// empty "Return date" on the vendor row is indistinguishable from one
/// the customer forgot, so a supplier either quotes a return leg that
/// was never wanted or writes back to ask.
///
/// Deliberately one dependency and one comparison. A rule engine on a
/// lead form is a thing nobody can predict the behaviour of from
/// looking at it, and the admin editing this is a marketer, not a
/// programmer.
class FieldCondition {
  const FieldCondition(this.field, this.equalsAny, {this.negate = false});

  /// The key of the field this one depends on.
  final String field;

  /// Show when that field's answer is one of these.
  final List<String> equalsAny;

  /// Invert: show when it is NOT one of these.
  final bool negate;

  /// An unanswered dependency counts as no match. For the positive form
  /// that hides this field, which is the safe direction: a question
  /// whose premise is unestablished should not be asked yet.
  bool test(Map<String, String> answers) {
    final v = (answers[field] ?? '').trim();
    final hit = equalsAny.any((c) => c.trim() == v);
    return negate ? !hit : hit;
  }

  Map<String, dynamic> toMap() => {
        'field': field,
        'equalsAny': equalsAny,
        if (negate) 'negate': true,
      };

  static FieldCondition? fromMap(Object? m) {
    if (m is! Map) return null;
    final field = '${m['field'] ?? ''}'.trim();
    if (field.isEmpty) return null;
    final values = [
      for (final v in _listOf(m['equalsAny'])) '$v',
    ];
    if (values.isEmpty) return null;
    return FieldCondition(field, values, negate: m['negate'] == true);
  }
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
    this.showIf,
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

  /// Null means always ask.
  final FieldCondition? showIf;

  bool get isContact =>
      key == 'name' || key == 'phone' || key == 'email';

  /// Whether this question applies given what has been answered so far.
  bool visible(Map<String, String> answers) =>
      showIf == null || showIf!.test(answers);

  FormFieldSpec copyWith({
    String? key,
    String? label,
    FieldKind? kind,
    bool? required,
    String? hint,
    List<String>? choices,
    int? min,
    int? max,
    String? help,
    FieldCondition? showIf,
    bool clearShowIf = false,
  }) =>
      FormFieldSpec(
        key ?? this.key,
        label ?? this.label,
        kind: kind ?? this.kind,
        required: required ?? this.required,
        hint: hint ?? this.hint,
        choices: choices ?? this.choices,
        min: min ?? this.min,
        max: max ?? this.max,
        help: help ?? this.help,
        showIf: clearShowIf ? null : (showIf ?? this.showIf),
      );

  Map<String, dynamic> toMap() => {
        'key': key,
        'label': label,
        'kind': kind.name,
        if (required) 'required': true,
        if (hint.isNotEmpty) 'hint': hint,
        if (choices.isNotEmpty) 'choices': choices,
        if (kind == FieldKind.integer) 'min': min,
        if (kind == FieldKind.integer) 'max': max,
        if (help.isNotEmpty) 'help': help,
        if (showIf != null) 'showIf': showIf!.toMap(),
      };

  /// Null for anything that cannot be a question: no key, or no label.
  ///
  /// Returned rather than thrown, and dropped by the caller. One bad
  /// entry in a saved form must not take the whole landing page down —
  /// a page that renders five of its six questions still converts, and
  /// a page that throws converts nobody.
  static FormFieldSpec? fromMap(Object? m) {
    if (m is! Map) return null;
    final key = '${m['key'] ?? ''}'.trim();
    final label = '${m['label'] ?? ''}'.trim();
    if (key.isEmpty || label.isEmpty) return null;
    final kindName = '${m['kind'] ?? 'text'}';
    final kind = FieldKind.values.firstWhere((k) => k.name == kindName,
        orElse: () => FieldKind.text);
    final choices = [
      for (final c in _listOf(m['choices']))
        if ('$c'.trim().isNotEmpty) '$c'.trim(),
    ];
    // A choice field with nothing to choose renders an empty dropdown
    // the visitor cannot get past. Text is a worse question and a
    // working one.
    return FormFieldSpec(
      key,
      label,
      kind: kind == FieldKind.choice && choices.isEmpty
          ? FieldKind.text
          : kind,
      required: m['required'] == true,
      hint: '${m['hint'] ?? ''}',
      choices: choices,
      min: _intOf(m['min'], 0),
      max: _intOf(m['max'], 99),
      help: '${m['help'] ?? ''}',
      showIf: FieldCondition.fromMap(m['showIf']),
    );
  }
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

  /// The questions to actually render, given what has been answered.
  ///
  /// Contact fields are never conditional — a lead with no way to reach
  /// it is not a lead — so they are appended unfiltered.
  List<FormFieldSpec> visibleFields(Map<String, String> answers) => [
        for (final f in fields)
          if (f.visible(answers)) f,
        ...kContactFields,
      ];

  /// Whether a required answer is missing.
  ///
  /// Reads [visibleFields], not [allFields], and that is the whole
  /// point: a required field hidden by its own condition must not block
  /// the submit button. A form that refuses to send and will not say
  /// which question is unanswered — because the question is not on
  /// screen — is a form the visitor abandons, and this is the shape
  /// that produces it.
  List<FormFieldSpec> missingRequired(Map<String, String> answers) => [
        for (final f in visibleFields(answers))
          if (f.required && (answers[f.key] ?? '').trim().isEmpty) f,
      ];

  /// The answers worth keeping: everything the visitor could actually
  /// see when they pressed send.
  ///
  /// A field answered and then hidden by a later change of mind — a
  /// return date typed before switching to One Way — must not travel to
  /// a supplier. They would quote the leg that was abandoned.
  Map<String, String> prune(Map<String, String> answers) {
    final keep = {for (final f in visibleFields(answers)) f.key};
    return {
      for (final e in answers.entries)
        if (keep.contains(e.key)) e.key: e.value,
    };
  }

  Map<String, dynamic> toMap() => {
        'serviceKey': serviceKey,
        'serviceLabel': serviceLabel,
        'submitLabel': submitLabel,
        'fields': [for (final f in fields) f.toMap()],
      };

  /// Null when the map describes no usable form, so the caller can fall
  /// back to the built-in spec for the service rather than render a
  /// page with no questions on it.
  static MarketingFormSpec? fromMap(Object? m) {
    if (m is! Map) return null;
    final serviceKey = '${m['serviceKey'] ?? ''}'.trim();
    if (serviceKey.isEmpty) return null;
    final fields = [
      for (final f in _listOf(m['fields'])) ?FormFieldSpec.fromMap(f),
    ];
    if (fields.isEmpty) return null;
    final fallback = kMarketingForms[serviceKey];
    return MarketingFormSpec(
      serviceKey: serviceKey,
      // The label is what `departmentForService` matches on, so an
      // empty one silently routes every lead to triage. Fall back to
      // the built-in rather than accept a blank.
      serviceLabel: '${m['serviceLabel'] ?? ''}'.trim().isNotEmpty
          ? '${m['serviceLabel']}'.trim()
          : (fallback?.serviceLabel ?? serviceKey),
      submitLabel: '${m['submitLabel'] ?? ''}'.trim().isNotEmpty
          ? '${m['submitLabel']}'.trim()
          : (fallback?.submitLabel ?? 'Send my request'),
      fields: fields,
    );
  }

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
// ── The five services that had no form at all ──────────────────────────
//
// Six of the nine selectable services fell through to `_NoFormYet` — an
// honest amber "NO FORM — WHATSAPP ONLY" pill and a WhatsApp button. The
// pill was right and the coverage was not: a paid click that has to open
// WhatsApp and type the question again converts a fraction of one that
// answers six boxes, and the lead that does arrive carries none of the
// fields a supplier needs to quote.
//
// WHERE THESE QUESTIONS COME FROM. Not invented: each list is the
// service's own vendor sheet columns (functions/sheet-model.js) reduced
// to what a CUSTOMER can answer. That is the only source that makes the
// row fillable, and check_campaign_fields.mjs now enforces the join in
// both directions — every key here must be read by that service's row
// builder, carried by VENDOR_FIELDS, or declared customer-only.
//
// What is deliberately NOT asked: deposit terms, name-change policy and
// the names deadline on a group ticket, maktab preference on Hajj. Those
// are the SUPPLIER's answer, not the buyer's, and a form that asks the
// customer to specify them reads as a form written by somebody who has
// not sold the product.

const MarketingFormSpec kVisaForm = MarketingFormSpec(
  serviceKey: 'visa',
  serviceLabel: 'Visa',
  submitLabel: 'Get my visa quote',
  fields: [
    FormFieldSpec('country', 'Which country', required: true,
        hint: 'Saudi Arabia'),
    FormFieldSpec('visaType', 'Visa type',
        kind: FieldKind.choice,
        required: true,
        choices: ['Visit / Tourist', 'Umrah', 'Business', 'Work', 'Study',
          'Transit']),
    FormFieldSpec('nationality', 'Passport nationality',
        required: true, hint: 'Pakistani'),
    FormFieldSpec('pax', 'How many applicants',
        kind: FieldKind.integer, required: true, min: 1, max: 60),
    FormFieldSpec('entryType', 'Entry type',
        kind: FieldKind.choice,
        choices: ['Single entry', 'Multiple entry', 'Not sure']),
    FormFieldSpec('durationRequested', 'How long do you need to stay',
        hint: '30 days'),
    FormFieldSpec('travelDate', 'Intended travel date',
        kind: FieldKind.date,
        help: 'An approximate date is fine — it decides the processing '
            'speed you need.'),
    FormFieldSpec('urgency', 'How soon do you need it',
        kind: FieldKind.choice,
        choices: ['Standard', 'Urgent', 'Same week']),
    FormFieldSpec('documentsReady', 'Do you have your documents ready',
        kind: FieldKind.choice,
        choices: ['Yes, all of them', 'Some of them', 'Not yet'],
        help: 'Passport, photographs and any supporting letters.'),
    FormFieldSpec('notes', 'Anything we should know',
        kind: FieldKind.longText,
        help: 'Previous refusals, urgent deadlines, family applying '
            'together.'),
  ],
);

const MarketingFormSpec kTransportForm = MarketingFormSpec(
  serviceKey: 'transport',
  serviceLabel: 'Transport',
  submitLabel: 'Get my transport quote',
  fields: [
    FormFieldSpec('city', 'City or sector', required: true,
        hint: 'Jeddah – Makkah'),
    FormFieldSpec('from', 'Pick-up from', required: true,
        hint: 'Jeddah airport'),
    FormFieldSpec('to', 'Drop-off at', required: true, hint: 'Makkah hotel'),
    FormFieldSpec('vehicleType', 'Vehicle',
        kind: FieldKind.choice,
        required: true,
        choices: ['Car (up to 4)', 'GMC / SUV (up to 6)',
          'Hiace (up to 11)', 'Coaster (up to 22)', 'Bus (40+)',
          'Not sure — advise me']),
    FormFieldSpec('pax', 'How many passengers',
        kind: FieldKind.integer, required: true, min: 1, max: 60),
    FormFieldSpec('travelDate', 'Pick-up date',
        kind: FieldKind.date, required: true),
    FormFieldSpec('pickupTime', 'Pick-up time', hint: '14:30'),
    FormFieldSpec('days', 'How many days do you need it',
        kind: FieldKind.integer,
        min: 0,
        max: 60,
        help: 'Leave blank for a single transfer.'),
    FormFieldSpec('ziyaratStops', 'Ziyarat stops needed',
        kind: FieldKind.choice, choices: ['No', 'Makkah', 'Madinah',
          'Both']),
    FormFieldSpec('notes', 'Anything else', kind: FieldKind.longText,
        help: 'Luggage, wheelchair, a child seat, an overnight wait.'),
  ],
);

const MarketingFormSpec kTourForm = MarketingFormSpec(
  serviceKey: 'tour',
  serviceLabel: 'Tour',
  submitLabel: 'Plan my tour',
  fields: [
    FormFieldSpec('destination', 'Where do you want to go',
        required: true, hint: 'Baku · Istanbul'),
    FormFieldSpec('packageOrCustom', 'A ready package or your own plan',
        kind: FieldKind.choice,
        choices: ['A ready package', 'Build it around us', 'Not sure yet']),
    FormFieldSpec('travelDate', 'Departure date', kind: FieldKind.date),
    FormFieldSpec('nights', 'How many nights',
        kind: FieldKind.integer, min: 1, max: 60),
    FormFieldSpec('adults', 'Adults',
        kind: FieldKind.integer, required: true, min: 1, max: 30),
    FormFieldSpec('children', 'Children',
        kind: FieldKind.integer, min: 0, max: 20),
    FormFieldSpec('hotelCategory', 'Hotel standard',
        kind: FieldKind.choice,
        choices: ['3-star', '4-star', '5-star', 'Best value']),
    FormFieldSpec('mealPlan', 'Meals',
        kind: FieldKind.choice,
        choices: ['Breakfast only', 'Half board', 'Full board',
          'Room only']),
    FormFieldSpec('transfers', 'Airport transfers',
        kind: FieldKind.choice, choices: ['Yes, include them', 'No']),
    FormFieldSpec('sightseeing', 'Sightseeing you already have in mind',
        help: 'Name the places that matter — it changes the itinerary '
            'more than anything else here.'),
    FormFieldSpec('visaIncluded', 'Do you need the visa too',
        kind: FieldKind.choice, choices: ['Yes', 'No', 'Already have it']),
    FormFieldSpec('notes', 'Anything else', kind: FieldKind.longText),
  ],
);

const MarketingFormSpec kHajjForm = MarketingFormSpec(
  serviceKey: 'hajj',
  serviceLabel: 'Hajj package',
  submitLabel: 'Get my Hajj quote',
  fields: [
    FormFieldSpec('year', 'Which Hajj season', required: true,
        hint: '2027'),
    FormFieldSpec('packageTier', 'Package level',
        kind: FieldKind.choice,
        required: true,
        choices: ['Economy', 'Standard', 'Executive', 'Shifting',
          'Non-shifting']),
    FormFieldSpec('pax', 'How many pilgrims',
        kind: FieldKind.integer, required: true, min: 1, max: 60),
    FormFieldSpec('travelDate', 'Preferred departure date',
        kind: FieldKind.date,
        help: 'Approximate is fine — Hajj dates move with the lunar '
            'calendar.'),
    FormFieldSpec('makkahNights', 'Nights in Makkah',
        kind: FieldKind.integer, min: 0, max: 60),
    FormFieldSpec('madinahNights', 'Nights in Madinah',
        kind: FieldKind.integer, min: 0, max: 60),
    FormFieldSpec('hotelCategory', 'Hotel standard',
        kind: FieldKind.choice,
        choices: ['Economy', '3-star', '4-star', '5-star',
          'Closest to Haram']),
    FormFieldSpec('minaCategory', 'Mina and Arafat camp',
        kind: FieldKind.choice,
        choices: ['Standard', 'VIP', 'Not sure — advise me'],
        help: 'This is the single biggest difference between Hajj '
            'packages at the same headline price.'),
    FormFieldSpec('notes', 'Anything we should know',
        kind: FieldKind.longText,
        help: 'Elderly pilgrims, wheelchair needs, travelling as a '
            'family or a group.'),
  ],
);

const MarketingFormSpec kGroupTicketForm = MarketingFormSpec(
  serviceKey: 'groupTicket',
  serviceLabel: 'Group ticket',
  submitLabel: 'Get my group fare',
  fields: [
    FormFieldSpec('from', 'Flying from', required: true, hint: 'Lahore'),
    FormFieldSpec('to', 'Flying to', required: true, hint: 'Jeddah'),
    FormFieldSpec('tripType', 'Trip type',
        kind: FieldKind.choice,
        required: true,
        choices: ['Round Trip', 'One Way']),
    FormFieldSpec('seatsNeeded', 'How many seats',
        kind: FieldKind.integer,
        required: true,
        min: 10,
        max: 400,
        help: 'Group fares normally start at ten seats.'),
    FormFieldSpec('travelDate', 'Departure date',
        kind: FieldKind.date, required: true),
    // The one condition that matters on this form: a One Way group
    // block has no return leg, and an empty Return date on the vendor
    // row is indistinguishable from one somebody forgot to fill in.
    FormFieldSpec('returnDate', 'Return date',
        kind: FieldKind.date,
        showIf: FieldCondition('tripType', ['Round Trip'])),
    FormFieldSpec('cabin', 'Cabin',
        kind: FieldKind.choice, choices: ['Economy', 'Business']),
    FormFieldSpec('airline', 'Preferred airline (optional)',
        hint: 'Saudia'),
    FormFieldSpec('fareType', 'Fare type',
        kind: FieldKind.choice,
        choices: ['Group block', 'Series fare', 'Not sure — advise me']),
    FormFieldSpec('baggage', 'Baggage needed (optional)', hint: '30kg'),
    FormFieldSpec('notes', 'Anything else', kind: FieldKind.longText,
        help: 'When you need the names by, and whether the group is '
            'confirmed.'),
  ],
);

/// Every service a campaign can sell, and the questions it asks.
///
/// `_NoFormYet` still exists for a service that reaches this map without
/// an entry — `other` and `groundHandling`, neither of which a landing
/// page has ever sold — and it stays honest rather than falling back to
/// the flight form. A wrong form loses the lead more quietly than no
/// form does.
const Map<String, MarketingFormSpec> kMarketingForms = {
  'flight': kAirTicketForm,
  'hotel': kHotelForm,
  'umrah': kUmrahForm,
  'visa': kVisaForm,
  'transport': kTransportForm,
  'tour': kTourForm,
  'hajj': kHajjForm,
  'groupTicket': kGroupTicketForm,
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

/// The form ONE campaign asks — its own if it has been edited, the
/// service's built-in otherwise.
///
/// One function so the public page, the admin preview and the form
/// builder cannot disagree about which spec is in force. `saved` comes
/// from `MarketingPage.form`; null means the campaign has never been
/// through the builder and still tracks the default.
///
/// A saved form whose serviceKey no longer matches the campaign's is
/// IGNORED. Changing the service changes what the supplier is asked to
/// quote, and carrying over the previous service's questions produces a
/// hotel row asking for a cabin class — the exact defect this whole file
/// was written to remove.
MarketingFormSpec? campaignForm(
  MarketingFormSpec? saved,
  String? serviceKey,
) {
  final key = (serviceKey ?? '').trim();
  if (saved != null && (key.isEmpty || saved.serviceKey == key)) {
    return saved;
  }
  return marketingFormFor(key);
}
