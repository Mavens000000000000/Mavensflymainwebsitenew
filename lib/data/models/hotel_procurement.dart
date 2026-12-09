/// Procurement core: customer requests, vendors (each with their own
/// connected Google Sheet), vendor quotations, and the request timeline.
///
/// The lifecycle itself now lives in `procurement.dart` as [RequestStatus]
/// — it is shared by every service, so it cannot live in a file named
/// after one of them.
library;

import 'procurement.dart';

/// Firestore dates arrive in three shapes (Timestamp, ISO string,
/// millis int): the web console and `FieldValue.serverTimestamp()`
/// both write real Timestamps, while `toMap()` writes ISO strings.
/// Never cast a date field to String first — a Timestamp cast throws
/// `type 'Timestamp' is not a subtype of type 'String?'` and kills
/// the whole list that maps through `fromMap` (same class as the
/// staff-list crash, web admin, 2026-11-16). Same shape as the `_dt`
/// helper in the staff app (`lib/models/staff_member.dart`, REG-015,
/// 2026-11-11) and in `cms_models.dart` / `booking.dart`. Uses dynamic
/// dispatch on `millisecondsSinceEpoch` so this file needs no
/// `cloud_firestore` import.
DateTime? _dt(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v.toLocal();
  try {
    final ms = (v as dynamic).millisecondsSinceEpoch as int;
    return DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  } catch (_) {}
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v).toLocal();
  return null;
}

/// One step in a request's status history.
class StatusEvent {
  const StatusEvent({required this.status, required this.at, this.note = ''});
  final String status;
  final DateTime at;
  final String note;

  Map<String, dynamic> toMap() => {
        'status': status,
        'at': at.toUtc().toIso8601String(),
        'note': note,
      };

  factory StatusEvent.fromMap(Map<String, dynamic> m) => StatusEvent(
        status: m['status'] as String? ?? '',
        at: _dt(m['at']) ?? DateTime(2000),
        note: m['note'] as String? ?? '',
      );
}

/// A customer availability request. Despite the historical name, this
/// powers the WHOLE procurement engine: service = 'hotel' | 'transport'
/// | 'flight' — same lifecycle, same vendor network, same tracking.
class HotelRequest {
  const HotelRequest({
    this.id = '',
    this.fanoutDone = false,
    this.fanoutDelivered = 0,
    this.fanoutFailed = false,
    this.fanoutHeld = '',
    this.fanoutNoVendor = false,
    this.fanoutMissing = const [],
    this.service = 'hotel',
    this.campaignId = '',
    required this.number,
    required this.customerName,
    required this.phone,
    this.email = '',
    this.country = 'Saudi Arabia',
    required this.city,
    this.hotelName = '',
    this.serviceType = '',
    this.hasCheckIn = true,
    this.hasCheckOut = true,
    this.hasRooms = true,
    this.hasPax = true,
    required this.checkIn,
    required this.checkOut,
    this.rooms = 1,
    this.adults = 2,
    this.children = 0,
    this.stars = 0,
    this.mealPlan = '',
    this.maxDistance = '',
    this.budgetPkr = 0,
    this.notes = '',
    this.status = RequestStatus.newRequest,
    this.timeline = const [],
    this.selectedQuoteId = '',
    this.internalNotes = '',
    this.emailStatus = const {},
    this.waStatus = const {},
    this.vendorBooking = const {},
    this.issuedDocument = const {},
    this.voucherNumber = '',
    this.sellingPkr = 0,
    this.createdAt,
  });

  final String id;

  /// 'hotel' | 'transport' | 'flight'.
  final String service;

  /// The campaign slug this request came from, empty for ordinary site
  /// traffic. Written by campaign landing pages and read by the desk so
  /// promotional demand can be told apart from service demand — a promo
  /// request routed to two hand-picked suppliers should never be judged
  /// against the same "why is nobody quoting?" instincts as a normal
  /// request sent to the full panel.
  final String campaignId;

  /// Delivery truth from the fan-out record the server writes back onto
  /// this document. `fanoutDone` = the fan-out ran; `fanoutDelivered` =
  /// how many supplier sheets accepted the row; `fanoutFailed` = it ran
  /// and NOTHING landed. "0 quotes" and "never delivered" are different
  /// facts, and the desk must be able to show which one is true.
  final bool fanoutDone;
  final int fanoutDelivered;
  final bool fanoutFailed;

  /// Why the fan-out is holding this request instead of sending it —
  /// 'pipeline off', 'awaiting manual send', 'missing required fields'.
  /// Empty = not held. The desk's Send button releases it.
  final String fanoutHeld;

  /// True when the fan-out ran and NOT ONE configured vendor matched
  /// this request's service. A distinct state on purpose: a hole in the
  /// pipeline must never look like "waiting".
  final bool fanoutNoVendor;

  /// The required intake fields (service registry) this request is
  /// missing, when held for that reason.
  final List<String> fanoutMissing;

  /// The customer-facing reference, e.g. MF-REQ-260810-4821, issued by
  /// [newRequestRef] the instant the form is submitted.
  ///
  /// Requests filed before this change carry the old per-service scheme
  /// (HR-/TR-/FR-). Both are looked up the same way — the reference is
  /// the document key in the public mirror — so old numbers keep working
  /// and nothing needs rewriting.
  final String number;
  final String customerName;
  final String phone;
  final String email;

  /// Global directory: any country, any city — never Umrah-only.
  final String country;
  final String city;
  final String hotelName;

  /// The composed subtype label — "5-star · BB", "Return · Economy".
  ///
  /// Separate from [hotelName] because for a HOTEL the two are different
  /// facts: the property or area on one side, the grade and board on the
  /// other. Writing the label into [hotelName] is how a vendor sheet's
  /// "Area / Hotel name" column came to read "BB".
  final String serviceType;

  /// Whether the STORED record actually carried these, as opposed to
  /// falling back to a constructor default.
  ///
  /// `checkIn` defaults to `DateTime(2000)` and `rooms` to 1, and the
  /// desk rendered both as facts: a hotel request with no dates read
  /// "1 Jan · 1 room". A guard of `year < 2000` does not catch
  /// `DateTime(2000)` — it is the boundary, off by one — so the answer
  /// is not a cleverer sentinel check. It is recording presence at the
  /// point where it is still known.
  final bool hasCheckIn;
  final bool hasCheckOut;
  final bool hasRooms;
  final bool hasPax;
  final DateTime checkIn;
  final DateTime checkOut;
  final int rooms;
  final int adults;
  final int children;

  /// 0 = any.
  final int stars;
  final String mealPlan;
  final String maxDistance;
  /// Written by nothing: no intake form has a budget field. Read only
  /// by the internal costing PDF's "Customer budget" line, which
  /// therefore never prints. Deliberately NOT on the vendor row
  /// allowlist (request-fanout.js VENDOR_FIELDS): what a customer will
  /// pay is not a supplier's business, and the day an intake field is
  /// added it must not start reaching suppliers by default.
  final int budgetPkr;
  final String notes;
  final RequestStatus status;
  final List<StatusEvent> timeline;
  final String selectedQuoteId;

  /// Written by nothing and READ BY NOTHING — no desk control sets it.
  final String internalNotes;

  /// Customer-delivery truth, written by the server on approval:
  /// {ok, via|status, error, at}. Empty = not attempted yet. The desk
  /// renders these as pills with a Retry — a quotation that silently
  /// failed to reach the customer is the failure mode these end.
  final Map<String, dynamic> emailStatus;
  final Map<String, dynamic> waStatus;

  /// What the supplier filed after being asked to hold a reservation
  /// (§6): {at, vendor, vendorName, bookingRef, documentUrl}. Empty
  /// until a booking arrives. Written by the pull, never by this app —
  /// the desk shows it, it does not author it.
  final Map<String, dynamic> vendorBooking;

  /// The ISSUED ticket or voucher (§10): {at, vendor, vendorName,
  /// reference, documentUrl}. Distinct from [vendorBooking] because a
  /// reservation and an issued document are different facts — the
  /// reservation is what was held, this is what was bought — and losing
  /// the first when the second arrives loses the audit trail.
  final Map<String, dynamic> issuedDocument;

  /// §14 — the customer-facing service voucher's own reference,
  /// `MF-VOU-YYYYMMDD-NNNN`, empty until one has been issued.
  ///
  /// Allocated and stored by the API (server/app.js `/admin/voucher/:id`)
  /// so a reprint carries the same number the customer was given; the
  /// console only reads it. Deliberately not `MF-VCH-`, which is the
  /// accounting voucher register.
  final String voucherNumber;

  /// The customer's price on the request: written by approval and by
  /// "Set final rate" (admin_hotel_desk.dart) and by the server's
  /// auto-send (functions/vendor-pull.js), and sent by every customer
  /// message. 0 until one of them has run. Read only here: [toMap] does
  /// not write it, so no desk save can move it.
  ///
  /// The desk's tile shows it for the request's selected quote instead
  /// of working the figure out again (design 3.6): a quote read again
  /// after approval (the legacy reader, "Sync all", a desk-picked quote
  /// converted live) must not show, print or send a price other than
  /// the one the customer was given.
  final int sellingPkr;
  final DateTime? createdAt;

  int get nights => checkOut.difference(checkIn).inDays.clamp(1, 90);

  /// The service, resolved against the shared category list. This is what
  /// decides which vendors hear about the request.
  ServiceCategory get category => ServiceCategory.fromLabel(service);

  Map<String, dynamic> toMap() => {
        'service': service,
        'number': number,
        'customerName': customerName,
        'phone': phone,
        'email': email,
        'country': country,
        'city': city,
        'hotelName': hotelName,
        'serviceType': serviceType,
        'checkIn': checkIn.toUtc().toIso8601String(),
        'checkOut': checkOut.toUtc().toIso8601String(),
        'rooms': rooms,
        'adults': adults,
        'children': children,
        'stars': stars,
        'mealPlan': mealPlan,
        'maxDistance': maxDistance,
        'budgetPkr': budgetPkr,
        'notes': notes,
        'status': status.id,
        'timeline': [for (final e in timeline) e.toMap()],
        'selectedQuoteId': selectedQuoteId,
        'internalNotes': internalNotes,
        'createdAt': (createdAt ?? DateTime.now()).toUtc().toIso8601String(),
      };

  factory HotelRequest.fromMap(String id, Map<String, dynamic> m) =>
      HotelRequest(
        id: id,
        fanoutDone: (m['fanout'] as Map?)?['done'] == true,
        fanoutHeld: (m['fanout'] as Map?)?['held'] as String? ?? '',
        fanoutNoVendor: (m['fanout'] as Map?)?['noVendorMatched'] == true,
        fanoutMissing: [
          for (final f in ((m['fanout'] as Map?)?['missing'] as List? ??
              const []))
            f.toString(),
        ],
        fanoutDelivered:
            ((m['fanout'] as Map?)?['delivered'] as num?)?.toInt() ?? 0,
        fanoutFailed: (m['fanout'] as Map?)?['deliveryFailed'] == true ||
            (((m['fanout'] as Map?)?['error'] as String?)?.isNotEmpty ??
                false),
        service: m['service'] as String? ?? 'hotel',
        campaignId: m['campaignId'] as String? ?? '',
        number: m['number'] as String? ?? '',
        customerName: m['customerName'] as String? ?? '',
        phone: m['phone'] as String? ?? '',
        email: m['email'] as String? ?? '',
        country: m['country'] as String? ?? 'Saudi Arabia',
        city: m['city'] as String? ?? '',
        hotelName: m['hotelName'] as String? ?? '',
        serviceType: m['serviceType'] as String? ?? '',
        hasCheckIn: _dt(m['checkIn']) != null,
        hasCheckOut: _dt(m['checkOut']) != null,
        hasRooms: m['rooms'] != null,
        hasPax: m['adults'] != null,
        checkIn: _dt(m['checkIn']) ?? DateTime(2000),
        checkOut: _dt(m['checkOut']) ?? DateTime(2000),
        rooms: (m['rooms'] as num?)?.toInt() ?? 1,
        adults: (m['adults'] as num?)?.toInt() ?? 2,
        children: (m['children'] as num?)?.toInt() ?? 0,
        stars: (m['stars'] as num?)?.toInt() ?? 0,
        mealPlan: m['mealPlan'] as String? ?? '',
        maxDistance: m['maxDistance'] as String? ?? '',
        budgetPkr: (m['budgetPkr'] as num?)?.toInt() ?? 0,
        notes: m['notes'] as String? ?? '',
        status: RequestStatus.byId(m['status'] as String?),
        timeline: [
          for (final e in (m['timeline'] as List? ?? const []))
            StatusEvent.fromMap(Map<String, dynamic>.from(e as Map))
        ],
        selectedQuoteId: m['selectedQuoteId'] as String? ?? '',
        internalNotes: m['internalNotes'] as String? ?? '',
        emailStatus:
            Map<String, dynamic>.from(m['emailStatus'] as Map? ?? const {}),
        waStatus:
            Map<String, dynamic>.from(m['waStatus'] as Map? ?? const {}),
        vendorBooking: Map<String, dynamic>.from(
            m['vendorBooking'] as Map? ?? const {}),
        issuedDocument: Map<String, dynamic>.from(
            m['issuedDocument'] as Map? ?? const {}),
        voucherNumber: m['voucherNumber'] as String? ?? '',
        sellingPkr: (m['sellingPkr'] is num)
            ? (m['sellingPkr'] as num).toInt()
            : 0,
        createdAt: _dt(m['createdAt']),
      );
}

/// One vendor's quotation for one request. Vendors never see each
/// other's rows — each quote is imported from that vendor's own sheet.
class VendorQuote {
  const VendorQuote({
    this.id = '',
    required this.requestNumber,
    required this.vendorId,
    required this.vendorName,
    this.available = true,
    this.rate = 0,
    this.ratePkr = 0,
    this.rateBasis = '',
    this.adultRate = 0,
    this.childRate = 0,
    this.infantRate = 0,
    this.currency = 'PKR',
    this.roomType = '',
    this.mealPlan = '',
    this.notes = '',
    this.validity = '',
    this.attachmentUrl = '',
    this.archivedUrl = '',
    this.status = 'pending', // see ReviewDecision
    this.ticket = const {},
    this.extractStatus = '',
    this.extractNote = '',
    this.reviewNote = '',
    this.reviewedBy = '',
    this.reviewedAt,
    this.respondedAt,
    this.syncedAt,
    this.currencyPick = '',
    this.currencyPickByName = '',
    this.currencyPickAt = '',
    this.currencyUsed = '',
    this.currencySource = '',
    this.priceBasePkr = 0,
    this.fxMarket,
    this.fxRoe,
    this.fxTable = '',
    this.fxAt = '',
  });

  final String id;
  final String requestNumber;
  final String vendorId;
  final String vendorName;
  final bool available;

  /// The figure the desk compares on and applies margin to.
  ///
  /// Where the vendor sheet computed a "Total quoted" — every service
  /// priced per passenger — this IS that total. Where it did not (a
  /// hotel room, a vehicle, or any quote taken before the rates were
  /// split by passenger type) it is the single rate the supplier wrote,
  /// unchanged. It is never derived by multiplying an older figure out:
  /// a per-head fare nobody quoted is not a fact.
  final int rate;

  /// [rate] in rupees, as the server worked it out at pull time and
  /// stamped on the document — 0 when it never did (a quote entered by
  /// hand, one written before that code shipped, or a currency the
  /// server's table had no rate for). Never read this directly: ask
  /// `costOf(quote, rates)` in lib/data/models/fx.dart, which knows what
  /// a 0 here means and what to do about it.
  final int ratePkr;

  /// What the supplier says their number covers — "per night", "per
  /// person", "total". Written by functions/vendor-pull.js:858 and, until
  /// now, dropped on the floor here: a correct PKR 111,000 is still the
  /// wrong figure if it is per night and the stay is fourteen of them.
  /// Carried so the desk can show it beside the converted number; the
  /// arithmetic it implies is NOT applied anywhere yet.
  final String rateBasis;

  /// The per-passenger-type breakdown behind [rate].
  ///
  /// Zero means "not quoted", not "free". A request with no infants has
  /// no infant fare, and a supplier who has not yet filled the child
  /// fare has not quoted a child fare — the two look the same here and
  /// both are left out of the comparison's "Per passenger" line
  /// (quote_comparison.dart) rather than shown as nil.
  final int adultRate;
  final int childRate;
  final int infantRate;

  final String currency;
  final String roomType;
  final String mealPlan;
  final String notes;
  final String validity;

  /// A rate sheet or contract the supplier linked in their own sheet.
  ///
  /// Part of the sheet contract from the start and dropped on the way in,
  /// so a supplier who attached their tariff had it silently discarded and
  /// the desk compared rates without the document behind them.
  final String attachmentUrl;

  /// MavensFly's own copy, filed in Drive under the request and the
  /// supplier. Supplier links rot — they tidy up, the share expires, the
  /// account closes — and the screenshot a quotation was approved on is
  /// the evidence for what was agreed. Empty when the archive has not
  /// run or could not fetch it; [attachmentUrl] is always kept.
  final String archivedUrl;

  /// A [ReviewDecision] id. The one part of a quote's state that is a
  /// person's opinion rather than an observable event, which is why it
  /// is stored and everything else in quote_status.dart is derived.
  final String status;

  /// AI-extracted (then desk-reviewed) flight details from the vendor's
  /// screenshot. Customer-safe by construction: the extraction
  /// vocabulary has no field for vendor identity, cost, or margin.
  final Map<String, dynamic> ticket;

  /// '' | 'done' | 'needs_review' | 'reviewed' | 'unconfigured' |
  /// 'failed' — the extraction lifecycle. Empty = no screenshot or not
  /// yet processed.
  final String extractStatus;
  final String extractNote;

  /// Why it was rejected, or what needs changing. Shown to the desk, and
  /// sent to the supplier when a revision is requested — so it is
  /// written for the supplier to read, not as an internal aside.
  final String reviewNote;

  /// Who made the review decision — shown beside it on the comparison
  /// so a dispute with a supplier can be answered from the screen.
  final String reviewedBy;
  final DateTime? reviewedAt;

  final DateTime? respondedAt;
  final DateTime? syncedAt;

  // ── The currency and the rates behind the rupee figures (step 1) ────
  //
  // Each is written only when set, so a desk-side save of a fresh quote
  // (the legacy "Sync all") can never wipe a pick or a stamp.

  /// The currency the desk picked for a quote whose Currency cell was
  /// empty (decision 8), with who and when (ISO UTC). `''` when none.
  final String currencyPick;
  final String currencyPickByName;
  final String currencyPickAt;

  /// The currency the server converted with, and where it came from:
  /// 'sheet' (the cell), 'desk' (the pick), 'supplier' (the supplier's
  /// usual currency) or `''` (nothing named one). `currencyUsed` is the
  /// currency [ratePkr] was taken in (lib/data/models/fx.dart).
  final String currencyUsed;
  final String currencySource;

  /// [rate] in rupees at the agency ROE, stamped by the server after the
  /// switch beside [ratePkr] (the market rate): the base the margin is
  /// added to. 0 when it never did.
  final int priceBasePkr;

  /// The market rate and the agency ROE the server's stamps were taken
  /// at — only after the switch (design 3.4).
  final double? fxMarket;
  final double? fxRoe;

  /// Which table the server's stamps came from: 'fxRates' (the rate
  /// table) or 'legacy' (the old desk table over the built-in rates),
  /// and when (ISO UTC). `''` on a stamp from before step 1.
  final String fxTable;
  final String fxAt;

  Map<String, dynamic> toMap() => {
        'requestNumber': requestNumber,
        'vendorId': vendorId,
        'vendorName': vendorName,
        'available': available,
        'rate': rate,
        // Round-tripped so a desk-side save does not wipe the server's
        // conversion and silently make the quote unpriceable.
        'ratePkr': ratePkr,
        if (rateBasis.isNotEmpty) 'rateBasis': rateBasis,
        'adultRate': adultRate,
        'childRate': childRate,
        'infantRate': infantRate,
        'currency': currency,
        'roomType': roomType,
        'mealPlan': mealPlan,
        'notes': notes,
        'validity': validity,
        'attachmentUrl': attachmentUrl,
        'archivedUrl': archivedUrl,
        'status': status,
        'ticket': ticket,
        'extractStatus': extractStatus,
        'extractNote': extractNote,
        'reviewNote': reviewNote,
        'reviewedBy': reviewedBy,
        'reviewedAt': reviewedAt?.toUtc().toIso8601String(),
        'respondedAt': respondedAt?.toUtc().toIso8601String(),
        'syncedAt': (syncedAt ?? DateTime.now()).toUtc().toIso8601String(),
        if (currencyPick.isNotEmpty) 'currencyPick': currencyPick,
        if (currencyPickByName.isNotEmpty)
          'currencyPickByName': currencyPickByName,
        if (currencyPickAt.isNotEmpty) 'currencyPickAt': currencyPickAt,
        if (currencyUsed.isNotEmpty) 'currencyUsed': currencyUsed,
        if (currencySource.isNotEmpty) 'currencySource': currencySource,
        if (priceBasePkr > 0) 'priceBasePkr': priceBasePkr,
        if (fxMarket != null) 'fxMarket': fxMarket,
        if (fxRoe != null) 'fxRoe': fxRoe,
        if (fxTable.isNotEmpty) 'fxTable': fxTable,
        if (fxAt.isNotEmpty) 'fxAt': fxAt,
      };

  factory VendorQuote.fromMap(String id, Map<String, dynamic> m) =>
      VendorQuote(
        id: id,
        requestNumber: m['requestNumber'] as String? ?? '',
        vendorId: m['vendorId'] as String? ?? '',
        vendorName: m['vendorName'] as String? ?? '',
        available: m['available'] as bool? ?? true,
        rate: (m['rate'] as num?)?.toInt() ?? 0,
        // The server's own conversion, taken at pull time against the
        // table as it stood then (functions/vendor-pull.js:866). Read
        // at last: the desk priced `rate` in whatever currency the
        // supplier wrote and quoted the customer that number.
        ratePkr: (m['ratePkr'] as num?)?.toInt() ?? 0,
        rateBasis: m['rateBasis'] as String? ?? '',
        adultRate: (m['adultRate'] as num?)?.toInt() ?? 0,
        childRate: (m['childRate'] as num?)?.toInt() ?? 0,
        infantRate: (m['infantRate'] as num?)?.toInt() ?? 0,
        currency: m['currency'] as String? ?? 'PKR',
        roomType: m['roomType'] as String? ?? '',
        mealPlan: m['mealPlan'] as String? ?? '',
        notes: m['notes'] as String? ?? '',
        validity: m['validity'] as String? ?? '',
        attachmentUrl: m['attachmentUrl'] as String? ?? '',
        archivedUrl: m['archivedUrl'] as String? ?? '',
        status: m['status'] as String? ?? 'pending',
        ticket: Map<String, dynamic>.from(m['ticket'] as Map? ?? const {}),
        extractStatus: m['extractStatus'] as String? ?? '',
        extractNote: m['extractNote'] as String? ?? '',
        reviewNote: m['reviewNote'] as String? ?? '',
        reviewedBy: m['reviewedBy'] as String? ?? '',
        reviewedAt: _dt(m['reviewedAt']),
        respondedAt: _dt(m['respondedAt']),
        syncedAt: _dt(m['syncedAt']),
        currencyPick: _text(m['currencyPick']),
        currencyPickByName: _text(m['currencyPickByName']),
        currencyPickAt: _iso(m['currencyPickAt']),
        currencyUsed: _text(m['currencyUsed']),
        currencySource: _text(m['currencySource']),
        priceBasePkr: (m['priceBasePkr'] is num)
            ? (m['priceBasePkr'] as num).toInt()
            : 0,
        fxMarket: _rate(m['fxMarket']),
        fxRoe: _rate(m['fxRoe']),
        fxTable: _text(m['fxTable']),
        fxAt: _iso(m['fxAt']),
      );
}

String _text(Object? v) => v is String ? v : '';

/// A stored moment as ISO UTC text, whichever shape it was stored in.
String _iso(Object? v) =>
    v is String ? v : (_dt(v)?.toUtc().toIso8601String() ?? '');

/// A stored rate, or null when it is not a number above 0.
double? _rate(Object? v) =>
    v is num && v.isFinite && v > 0 ? v.toDouble() : null;

/// A hotel in the public directory — fully admin-managed content: any
/// country, any city, imagery, facilities, room types. Nothing
/// hardcoded; the storefront renders whatever the team publishes.
class HotelProfile {
  const HotelProfile({
    this.id = '',
    required this.name,
    this.country = 'Saudi Arabia',
    this.city = '',
    this.area = '',
    this.stars = 0,
    this.distance = '',
    this.description = '',
    this.facilities = const [],
    this.roomTypes = const [],
    this.mealPlans = const [],
    this.imageUrl,
    this.galleryUrls = const [],
    this.mapUrl = '',
    this.category = '',
    this.internalNotes = '',
    this.enabled = true,
    this.order = 0,
  });

  final String id;
  final String name;
  final String country;
  final String city;
  final String area;
  final int stars;

  /// e.g. "450m from Haram" / "5 min to Blue Mosque".
  final String distance;
  final String description;
  final List<String> facilities;

  /// Filled by the hotel dialog, READ BY NOTHING: the storefront hotel
  /// page renders facilities only.
  final List<String> roomTypes;

  /// No editor control and no reader — READ BY NOTHING. Kept so old
  /// documents round-trip.
  final List<String> mealPlans;
  final String? imageUrl;
  final List<String> galleryUrls;

  /// No editor control and no reader — READ BY NOTHING.
  final String mapUrl;

  /// Economy | Premium | 5-Star | ... (free-form, admin-defined).
  final String category;

  /// No editor control and no reader — READ BY NOTHING.
  final String internalNotes;
  final bool enabled;
  final int order;

  Map<String, dynamic> toMap() => {
        'name': name,
        'country': country,
        'city': city,
        'area': area,
        'stars': stars,
        'distance': distance,
        'description': description,
        'facilities': facilities,
        'roomTypes': roomTypes,
        'mealPlans': mealPlans,
        'imageUrl': imageUrl,
        'galleryUrls': galleryUrls,
        'mapUrl': mapUrl,
        'category': category,
        'internalNotes': internalNotes,
        'enabled': enabled,
        'order': order,
      };

  factory HotelProfile.fromMap(String id, Map<String, dynamic> m) =>
      HotelProfile(
        id: id,
        name: m['name'] as String? ?? '',
        country: m['country'] as String? ?? 'Saudi Arabia',
        city: m['city'] as String? ?? '',
        area: m['area'] as String? ?? '',
        stars: (m['stars'] as num?)?.toInt() ?? 0,
        distance: m['distance'] as String? ?? '',
        description: m['description'] as String? ?? '',
        facilities: [
          for (final f in (m['facilities'] as List? ?? const [])) '$f'
        ],
        roomTypes: [
          for (final r in (m['roomTypes'] as List? ?? const [])) '$r'
        ],
        mealPlans: [
          for (final p in (m['mealPlans'] as List? ?? const [])) '$p'
        ],
        imageUrl: m['imageUrl'] as String?,
        galleryUrls: [
          for (final g in (m['galleryUrls'] as List? ?? const [])) '$g'
        ],
        mapUrl: m['mapUrl'] as String? ?? '',
        category: m['category'] as String? ?? '',
        internalNotes: m['internalNotes'] as String? ?? '',
        enabled: m['enabled'] as bool? ?? true,
        order: (m['order'] as num?)?.toInt() ?? 0,
      );
}
