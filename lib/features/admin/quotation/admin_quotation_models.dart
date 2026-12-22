/// MavensFLY Quotation module — vocabulary models.
///
/// Source of truth: the live Google Sheets "MavensFLY Quotation & Booking
/// System" v3.6.0 (study: `~/workspace/mavensfly/QUOTATION-SCRIPT-STUDY-2026-10-30.md`).
/// This file mirrors that system's vocabulary EXACTLY — no new quotation
/// types, statuses, rules, or metrics are invented here. Anything the study
/// does not define is not present.
///
/// Conventions:
/// - `code` values (UMR, HTL, …) are the TYPECODEs the central web app uses
///   to issue `MFLY-<TYPE>-<YEAR>-<NNNN>` numbers. The UI never invents a
///   number — numbering stays with the deployed Apps Script web app.
/// - Display strings use the study's own wording (e.g. "Same as adult").
library;

/// The 8 quotation types shipped in the QUOTATION TYPES tab.
///
/// `sections` are the form blocks each type shows, keyed to the study:
/// H = Hotel block, V = Visa block, T = Transport & Ziyarat block,
/// O = Flights / Tours / Other services block.
///
/// Per-type section sets are a DERIVED mapping (the study lists the 8 types
/// and the H/V/T/O block grammar but does not publish a per-type matrix);
/// each type shows exactly the blocks its business line needs and OTH shows
/// all. Any correction belongs in the QUOTATION TYPES tab of the Admin
/// workbook, not here.
enum QuotationType {
  umrahFullPackage('UMR', 'Umrah Full Package', 'HVTO'),
  hajjPackage('HAJ', 'Hajj Package', 'HVTO'),
  hotel('HTL', 'Hotel', 'H'),
  umrahVisa('VSA', 'Umrah Visa', 'V'),
  transportZiyarat('TRN', 'Transport+Ziyarat', 'T'),
  tourPackage('TUR', 'Tour Package', 'O'),
  visitVisa('VIS', 'Visit Visa', 'V'),
  airTicket('TKT', 'Air Ticket', 'O'),
  groupTicket('GRP', 'Group Ticket', 'O'),
  customOther('OTH', 'Custom/Other', 'HVTO');

  const QuotationType(this.code, this.label, this.sections);

  /// TYPECODE used in `MFLY-<TYPE>-<YEAR>-<NNNN>`.
  final String code;

  /// Human label from the QUOTATION TYPES tab.
  final String label;

  /// Subset of 'H','V','T','O' — the blocks this type's form shows.
  final String sections;

  bool get showsHotels => sections.contains('H');
  bool get showsVisas => sections.contains('V');
  bool get showsTransport => sections.contains('T');
  bool get showsOther => sections.contains('O');

  /// The Service Rate Management category this type's service lines are
  /// picked from; empty = every service rate.
  String get serviceCategory => switch (this) {
        QuotationType.umrahFullPackage => 'Umrah Package',
        QuotationType.hajjPackage => 'Hajj Package',
        QuotationType.tourPackage => 'Tour',
        QuotationType.airTicket => 'Ticketing',
        QuotationType.groupTicket => 'Group Ticket',
        _ => '',
      };

  /// True when the service lines are flights (sector, class, date).
  bool get isFlight =>
      this == QuotationType.airTicket || this == QuotationType.groupTicket;
}

/// Client types on the quotation header.
enum QuotationClientType {
  b2c('B2C'),
  b2b('B2B');

  const QuotationClientType(this.label);
  final String label;
}

/// The status machine from the study. A daily job moves Sent/Follow-up
/// past "Valid Until" to Expired; validity defaults to 3 days.
enum QuotationStatus {
  draft('Draft'),
  sent('Shared', 'Sent'),
  followUp('Follow-up'),
  underDiscussion('Under Discussion'),
  revised('Revised'),
  confirmed('Confirmed'),
  partiallyPaid('Partially Paid'),
  fullyPaid('Fully Paid'),
  paidClosed('Paid Closed'),
  rejected('Rejected'),
  cancelled('Cancelled'),
  expired('Expired');

  const QuotationStatus(this.label, [this._wire]);

  /// What staff read.
  final String label;
  final String? _wire;

  /// What the server stores ("Sent" is shown as Shared).
  String get wire => _wire ?? label;

  /// What staff may set by hand. Confirmed is reached only through
  /// Confirm quotation (it raises the invoice); Expired is set by the
  /// system; the paid words belong to the invoice, not the quotation.
  static const lifecycle = [
    draft, sent, followUp, underDiscussion, revised, rejected, cancelled,
  ];

  /// The confirmed/paid family is what creates a booking when set.
  bool get isConfirmedFamily =>
      this == confirmed ||
      this == partiallyPaid ||
      this == fullyPaid ||
      this == paidClosed;
}

/// The four child/infant pricing rules. "Same as adult" is an explicit
/// decision, never a silent fallback.
enum ChildInfantRule {
  ownRate('Own rate'),
  sameAsAdult('Same as adult'),
  free('Free'),
  notAvailable('Not available');

  const ChildInfantRule(this.label);
  final String label;
}

/// Rate bases from the study — the unit a rate is quoted in.
enum RateBasis {
  perPerson('Per Person'),
  perAdult('Per Adult'),
  perChild('Per Child'),
  perInfant('Per Infant'),
  perRoom('Per Room'),
  perNight('Per Night'),
  perVehicle('Per Vehicle'),
  perTrip('Per Trip'),
  perGroup('Per Group'),
  perTicket('Per Ticket'),
  perService('Per Service');

  const RateBasis(this.label);
  final String label;
}

/// Discount types applied after GROSS TOTAL (PKR).
enum DiscountType {
  none('None'),
  percentage('Percentage'),
  sarAmount('SAR Amount'),
  pkrAmount('PKR Amount'),
  roundToTotal('Round To Total');

  const DiscountType(this.label);
  final String label;
}

/// Voucher scopes. Vouchers are PRICE-FREE by design — enforced in code
/// (any amount in the view-model is refused before a number is issued).
enum VoucherScope {
  full('FULL'),
  hotel('HOTEL'),
  transport('TRANSPORT'),
  ziyarat('ZIYARAT'),
  visa('VISA'),
  flight('FLIGHT'),
  tour('TOUR');

  const VoucherScope(this.label);
  final String label;
}

/// Actions on the MavensFLY menu of the QUOTATION tab, in the study's order.
/// "Prepare for Print" and "Export PDF" are document actions; PDF output
/// goes to Drive (no email-sending step exists in the real system).
enum QuotationAction {
  newQuotation('New'),
  save('Save'),
  open('Open'),
  duplicate('Duplicate'),
  updateStatus('Update Status'),
  prepareForPrint('Prepare for Print'),
  exportPdf('Export PDF'),
  addServiceFromCatalog('Add service from catalog'),
  printVoucher('Print voucher'),
  bookingsAndSearch('Bookings & search');

  const QuotationAction(this.label);
  final String label;
}

/// Number series patterns. Central numbering is issued by the deployed
/// Apps Script web app under a script lock; these are PATTERNS ONLY for
/// display/validation — the UI never allocates a number itself.
class QuotationNumbering {
  const QuotationNumbering._();

  /// `MFLY-<TYPE>-<YEAR>-<NNNN>`, e.g. MFLY-UMR-2026-0315.
  static const quotationPattern = 'MFLY-<TYPE>-<YEAR>-<NNNN>';

  /// `MFLY-BKG-YYYY-NNNN` — created when a quotation reaches a confirmed
  /// status. Bookings carry NO money columns by design.
  static const bookingPattern = 'MFLY-BKG-YYYY-NNNN';

  /// `MFLY-VCH-YYYY-NNNN` — price-free, 7 scopes, APPROVED stamp.
  static const voucherPattern = 'MFLY-VCH-YYYY-NNNN';
}

/// Header of the QUOTATION tab — customer & trip fields, in the study's
/// wording and grouping.
class QuotationHeader {
  const QuotationHeader({
    this.clientType = QuotationClientType.b2c,
    this.quotationNo = '',
    this.status = QuotationStatus.draft,
    this.documentTitle = '',
    this.customer = '',
    this.contact = '',
    this.whatsapp = '',
    this.email = '',
    this.nationality = '',
    this.city = '',
    this.adults = 0,
    this.children = 0,
    this.infants = 0,
    this.takeOff,
    this.returnDate,
    this.preparedBy = '',
    this.validUntil,
    this.remarks = '',
    this.agentOrAgency = '',
    this.agentCode = '',
    this.agentId = '',
  });

  final QuotationClientType clientType;

  /// Issued by the web app. Empty until saved — the UI shows
  /// "Issued on save by the web app" and never invents one.
  final String quotationNo;
  final QuotationStatus status;

  /// Per quotation type (from QUOTATION TYPES tab).
  final String documentTitle;

  final String customer;
  final String contact;
  final String whatsapp;
  final String email;
  final String nationality;
  final String city;
  final int adults;
  final int children;
  final int infants;
  final DateTime? takeOff;
  final DateTime? returnDate;
  final String preparedBy;

  /// Defaults to 3 days from date in the real system.
  final DateTime? validUntil;
  final String remarks;

  /// B2B only.
  final String agentOrAgency;
  final String agentCode;

  /// The agent's account in Agent Management (B2B). The relationship
  /// is this id, never the typed name.
  final String agentId;

  int get totalPax => adults + children + infants;

  /// Counted by calendar date (QA-14), as [HotelLine.nights] is.
  int? get tripDays => takeOff != null && returnDate != null
      ? calendarDaysBetween(takeOff!, returnDate!)
      : null;

  /// Phase 1 (wizard wiring): headers are edited in place by the builder.
  QuotationHeader copyWith({
    QuotationClientType? clientType,
    String? quotationNo,
    QuotationStatus? status,
    String? documentTitle,
    String? customer,
    String? contact,
    String? whatsapp,
    String? email,
    String? nationality,
    String? city,
    int? adults,
    int? children,
    int? infants,
    DateTime? takeOff,
    DateTime? returnDate,
    String? preparedBy,
    DateTime? validUntil,
    String? remarks,
    String? agentOrAgency,
    String? agentCode,
    String? agentId,
    bool clearValidUntil = false,
  }) {
    return QuotationHeader(
      clientType: clientType ?? this.clientType,
      quotationNo: quotationNo ?? this.quotationNo,
      status: status ?? this.status,
      documentTitle: documentTitle ?? this.documentTitle,
      customer: customer ?? this.customer,
      contact: contact ?? this.contact,
      whatsapp: whatsapp ?? this.whatsapp,
      email: email ?? this.email,
      nationality: nationality ?? this.nationality,
      city: city ?? this.city,
      adults: adults ?? this.adults,
      children: children ?? this.children,
      infants: infants ?? this.infants,
      takeOff: takeOff ?? this.takeOff,
      returnDate: returnDate ?? this.returnDate,
      preparedBy: preparedBy ?? this.preparedBy,
      validUntil: clearValidUntil ? null : validUntil ?? this.validUntil,
      remarks: remarks ?? this.remarks,
      agentOrAgency: agentOrAgency ?? this.agentOrAgency,
      agentCode: agentCode ?? this.agentCode,
      agentId: agentId ?? this.agentId,
    );
  }
}

/// One hotel line — columns from the study's Hotel block.
class HotelLine {
  const HotelLine({
    this.city = '',
    this.hotel = '',
    this.stars = '',
    this.metersFromHaram = '',
    this.mealPlan = '',
    this.roomType = '',
    this.rooms = 0,
    this.pax = 0,
    this.checkIn,
    this.checkOut,
    this.rateSar = 0,
    this.basis = RateBasis.perRoom,
    this.extraBeds = 0,
    this.extraBedRatePerNightSar = 0,
    this.confirmationNo = '',
    this.currency = 'SAR',
  });

  /// The hotel's own confirmation number (HCN), typed once it is allotted.
  final String confirmationNo;

  /// The currency the rate (and the extra-bed rate) is in: 'SAR', or
  /// 'PKR' for a hotel priced in rupees (QA-03). A line saved before
  /// hotels had a currency reads 'SAR', as it always priced.
  final String currency;

  /// True when this hotel is priced in rupees.
  bool get inPkr => currency.trim().toUpperCase() == 'PKR';
  final String city;
  final String hotel;
  final String stars;
  final String metersFromHaram;

  /// Room only, Breakfast, Half board, Full board.
  final String mealPlan;
  final String roomType;
  final int rooms;
  final int pax;
  final DateTime? checkIn;
  final DateTime? checkOut;

  /// Nights are auto-derived from check-in/out in the real system.
  /// H1 clamp (2026-12-06): a reversed stay (check-out before
  /// check-in) clamps to 0 nights, never negative — the pricing
  /// formula multiplies nights straight through, so a negative
  /// span priced a negative line total that subtracted from the
  /// quotation gross. The formula itself is unchanged; Save is
  /// separately blocked while any stay is reversed (see
  /// hotelLineDatesInvalid in document_wiring).
  ///
  /// QA-14: nights are counted by calendar date, not by 24-hour
  /// spans: a stay across a daylight-saving change in the browser's
  /// time zone is 47 or 49 hours long and still two nights, as the
  /// server's nightsBetween counts it.
  int? get nights {
    final inDate = checkIn;
    final outDate = checkOut;
    if (inDate == null || outDate == null) return null;
    final days = calendarDaysBetween(inDate, outDate);
    return days < 0 ? 0 : days;
  }

  /// Master rate pre-fills; editable per quotation (override recorded in
  /// LINE ITEMS + AUDIT LOG, never propagated to the master). Despite
  /// the name it is in [currency] (SAR for every line saved before
  /// hotels had a currency); the stored key stays `rateSar`.
  final double rateSar;

  /// Per Person / Per Room from the master; editable per line.
  final RateBasis basis;
  final int extraBeds;
  final double extraBedRatePerNightSar;

  /// Phase 1 (wizard wiring): lines are edited in place by the builder.
  HotelLine copyWith({
    String? city,
    String? hotel,
    String? stars,
    String? metersFromHaram,
    String? mealPlan,
    String? roomType,
    int? rooms,
    int? pax,
    DateTime? checkIn,
    DateTime? checkOut,
    double? rateSar,
    RateBasis? basis,
    int? extraBeds,
    double? extraBedRatePerNightSar,
    String? confirmationNo,
    String? currency,
  }) {
    return HotelLine(
      confirmationNo: confirmationNo ?? this.confirmationNo,
      currency: currency ?? this.currency,
      city: city ?? this.city,
      hotel: hotel ?? this.hotel,
      stars: stars ?? this.stars,
      metersFromHaram: metersFromHaram ?? this.metersFromHaram,
      mealPlan: mealPlan ?? this.mealPlan,
      roomType: roomType ?? this.roomType,
      rooms: rooms ?? this.rooms,
      pax: pax ?? this.pax,
      checkIn: checkIn ?? this.checkIn,
      checkOut: checkOut ?? this.checkOut,
      rateSar: rateSar ?? this.rateSar,
      basis: basis ?? this.basis,
      extraBeds: extraBeds ?? this.extraBeds,
      extraBedRatePerNightSar:
          extraBedRatePerNightSar ?? this.extraBedRatePerNightSar,
    );
  }
}

/// One visa line — one line PER CATEGORY (Adult/Child/Infant).
class VisaLine {
  const VisaLine({
    this.visaType = '',
    this.duration = '',
    this.category = 'Adult',
    this.pax = 0,
    this.rateSar = 0,
  });

  final String visaType;
  final String duration;

  /// 'Adult' | 'Child' | 'Infant' — one line per category.
  final String category;
  final int pax;
  final double rateSar;

  /// Phase 1 (wizard wiring).
  VisaLine copyWith({
    String? visaType,
    String? duration,
    String? category,
    int? pax,
    double? rateSar,
  }) {
    return VisaLine(
      visaType: visaType ?? this.visaType,
      duration: duration ?? this.duration,
      category: category ?? this.category,
      pax: pax ?? this.pax,
      rateSar: rateSar ?? this.rateSar,
    );
  }
}

/// One transport / ziyarat line.
class TransportLine {
  const TransportLine({
    this.service = '',
    this.route = '',
    this.vehicle = '',
    this.date,
    this.basis = RateBasis.perVehicle,
    this.qty = 0,
    this.rate = 0,
    this.currency = 'SAR',
    this.category = '',
  });

  final String service;
  final String route;
  final String vehicle;
  final DateTime? date;
  final RateBasis basis;
  final int qty;
  final double rate;
  final String currency;
  final String category;

  /// Phase 1 (wizard wiring).
  TransportLine copyWith({
    String? service,
    String? route,
    String? vehicle,
    DateTime? date,
    RateBasis? basis,
    int? qty,
    double? rate,
    String? currency,
    String? category,
  }) {
    return TransportLine(
      service: service ?? this.service,
      route: route ?? this.route,
      vehicle: vehicle ?? this.vehicle,
      date: date ?? this.date,
      basis: basis ?? this.basis,
      qty: qty ?? this.qty,
      rate: rate ?? this.rate,
      currency: currency ?? this.currency,
      category: category ?? this.category,
    );
  }
}

/// One flights / tours / other-services line (from the SERVICE CATALOG).
class ServiceLine {
  const ServiceLine({
    this.service = '',
    this.route = '',
    this.details = '',
    this.travelClass = '',
    this.type = '',
    this.date,
    this.basis = RateBasis.perPerson,
    this.qty = 0,
    this.rate = 0,
    this.currency = 'SAR',
    this.category = '',
  });

  final String service;
  final String route;
  final String details;
  final String travelClass;
  final String type;
  final DateTime? date;
  final RateBasis basis;
  final int qty;
  final double rate;
  final String currency;
  final String category;

  /// Phase 1 (wizard wiring).
  ServiceLine copyWith({
    String? service,
    String? route,
    String? details,
    String? travelClass,
    String? type,
    DateTime? date,
    RateBasis? basis,
    int? qty,
    double? rate,
    String? currency,
    String? category,
  }) {
    return ServiceLine(
      service: service ?? this.service,
      route: route ?? this.route,
      details: details ?? this.details,
      travelClass: travelClass ?? this.travelClass,
      type: type ?? this.type,
      date: date ?? this.date,
      basis: basis ?? this.basis,
      qty: qty ?? this.qty,
      rate: rate ?? this.rate,
      currency: currency ?? this.currency,
      category: category ?? this.category,
    );
  }
}

/// Price-summary grammar from the study.
///
/// SAR is the calculation currency. PKR lines convert at the quotation's
/// own ROE. A saved quotation FREEZES its rates + ROE (snapshot semantics —
/// later master changes never re-price old quotes).
class QuotationPricing {
  const QuotationPricing({
    this.hotelSubtotalSar = 0,
    this.visaSubtotalSar = 0,
    this.transportSubtotalSar = 0,
    this.otherSubtotalSar = 0,
    this.pkrItems = 0,
    this.roe = defaultRoe,
    this.discountType = DiscountType.none,
    this.discountValue,
  });

  /// Per-quotation ROE: 1 SAR = PKR. Default 77.
  static const double defaultRoe = 77;

  final double hotelSubtotalSar;
  final double visaSubtotalSar;
  final double transportSubtotalSar;
  final double otherSubtotalSar;

  /// Line items already priced in PKR.
  final double pkrItems;
  final double roe;
  final DiscountType discountType;

  /// The discount value as typed, or null while the field is BLANK.
  /// Blank means NO discount at all — the sheet engine's `discBlank`
  /// guard (V-19 D1): picking "Round To Total" before typing a target
  /// must never read as a target of 0 (that produced NET 0). A typed
  /// 0 is a real value and behaves like the sheet's typed 0.
  final double? discountValue;

  double get grossTotalSar =>
      hotelSubtotalSar +
      visaSubtotalSar +
      transportSubtotalSar +
      otherSubtotalSar;

  double get sarInPkr => grossTotalSar * roe;
  double get grossTotalPkr => sarInPkr + pkrItems;

  /// The discount exactly as the typed value computes it, BEFORE
  /// the M3 bound below. The formula itself is unchanged.
  double get _rawDiscountPkr {
    final dv = discountValue;
    if (dv == null) return 0; // blank value → no discount (sheet discBlank)
    switch (discountType) {
      case DiscountType.none:
        return 0;
      case DiscountType.percentage:
        return grossTotalPkr * dv / 100;
      case DiscountType.sarAmount:
        return dv * roe;
      case DiscountType.pkrAmount:
        return dv;
      case DiscountType.roundToTotal:
        // "Round To Total": the NET is the stated total; the discount is
        // whatever bridges gross → that total. discountValue carries the
        // target NET TOTAL (PKR) in that mode.
        return grossTotalPkr - dv;
    }
  }

  /// M3 (2026-12-06): true when the typed discount does not fit
  /// the gross — a percentage over 100, an amount over the gross,
  /// or a Round To Total target above the gross (which makes the
  /// raw discount negative) — so [discountPkr] had to be bounded.
  /// The builder shows an inline note when this is true.
  bool get discountWasClamped {
    if (discountValue == null || discountType == DiscountType.none) {
      return false;
    }
    final raw = _rawDiscountPkr;
    return raw < 0 || raw > grossTotalPkr;
  }

  /// M3 clamp (2026-12-06): a BOUND, not a formula change. The
  /// discount never exceeds the gross and never goes negative, so
  /// NET = gross - discount can never go below Rs 0 (and a Round
  /// To Total target above the gross can no longer push NET above
  /// the gross via a negative discount). Every currently-valid
  /// discount already sits inside [0, gross] and is untouched;
  /// only previously-invalid inputs change.
  double get discountPkr {
    final raw = _rawDiscountPkr;
    final gross = grossTotalPkr;
    final cap = gross < 0 ? 0.0 : gross;
    if (raw < 0) return 0;
    if (raw > cap) return cap;
    return raw;
  }

  double get netTotalPkr => grossTotalPkr - discountPkr;
  double get netTotalSar => roe == 0 ? 0 : netTotalPkr / roe;
}

/// One payment row — Date / Method / Reference / Amount (PKR) / Recorded By.
class QuotationPayment {
  const QuotationPayment({
    this.date,
    this.method = '',
    this.reference = '',
    this.amountPkr = 0,
    this.recordedBy = '',
  });

  final DateTime? date;
  final String method;
  final String reference;
  final double amountPkr;
  final String recordedBy;

  /// Phase 1 (wizard wiring).
  QuotationPayment copyWith({
    DateTime? date,
    String? method,
    String? reference,
    double? amountPkr,
    String? recordedBy,
  }) {
    return QuotationPayment(
      date: date ?? this.date,
      method: method ?? this.method,
      reference: reference ?? this.reference,
      amountPkr: amountPkr ?? this.amountPkr,
      recordedBy: recordedBy ?? this.recordedBy,
    );
  }
}

/// Masters vocabulary. Masters are the single source of truth, edited ONLY
/// in the Admin workbook; the backend UI shows them admin-only with the
/// rate-change log. Column lists below mirror the study's master tabs.
class QuotationMasters {
  const QuotationMasters._();

  /// HOTEL master columns.
  static const hotelColumns = <String>[
    'Name',
    'City',
    'Stars',
    'Meters from Haram',
    'Room Type',
    'Meal',
    'Season',
    'B2B Adult',
    'B2B Child',
    'B2B Infant',
    'B2C Adult',
    'B2C Child',
    'B2C Infant',
    'Child/Infant Rule',
    'Extra-bed Rate',
    'Validity',
  ];

  /// VISA master columns.
  static const visaColumns = <String>[
    'Visa Type',
    'Duration',
    'BRN',
    'B2B Adult',
    'B2B Child',
    'B2B Infant',
    'B2C Adult',
    'B2C Child',
    'B2C Infant',
    'Currency',
    'Validity',
  ];

  /// TRANSPORT + ZIYARAT master columns.
  static const transportColumns = <String>[
    'Service',
    'Route',
    'Vehicle',
    'Capacity',
    'B2B Adult',
    'B2B Child',
    'B2B Infant',
    'B2C Adult',
    'B2C Child',
    'B2C Infant',
    'Child/Infant Rule',
  ];

  /// SERVICE CATALOG columns.
  static const catalogColumns = <String>[
    'Service',
    'Section',
    'Category',
    'Voucher Category',
    'B2B Adult',
    'B2B Child',
    'B2B Infant',
    'B2C Adult',
    'B2C Child',
    'B2C Infant',
    'Child/Infant Rule',
  ];
}

/// Does a B2B quotation name its agent? An agent chosen from Agent
/// Management is enough: an agent code is not required (most agent
/// accounts have none). A quotation saved before agents were chosen
/// from the list is still good with its typed agency and code.
bool quotationAgentReady(QuotationHeader header) =>
    header.agentId.trim().isNotEmpty ||
    (header.agentOrAgency.trim().isNotEmpty &&
        header.agentCode.trim().isNotEmpty);

/// Whole days from [from] to [to] by calendar date (QA-14): the two
/// dates' year, month and day only, counted in UTC, so a daylight-
/// saving change in the browser's time zone never adds or loses a day.
/// Negative when [to] is before [from].
int calendarDaysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;
