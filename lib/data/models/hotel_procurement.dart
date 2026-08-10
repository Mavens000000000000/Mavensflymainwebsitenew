/// Hotel procurement & vendor management core: customer availability
/// requests, hotel vendors (each with their own connected Google Sheet),
/// vendor quotations, and the full request status timeline.
library;

/// Lifecycle of one hotel request — from inquiry to voucher.
enum HotelRequestStatus {
  received('Request Received'),
  sentToVendors('Sent to Vendors'),
  waitingVendors('Waiting for Vendor Response'),
  quotesReceived('Quotations Received'),
  underReview('Under Review'),
  hotelSelected('Hotel Selected'),
  availabilityConfirmed('Availability Confirmed'),
  awaitingCustomer('Awaiting Customer Confirmation'),
  paymentPending('Payment Pending'),
  paymentReceived('Payment Received'),
  confirmed('Booking Confirmed'),
  voucherIssued('Voucher Issued'),
  completed('Completed'),
  cancelled('Cancelled');

  const HotelRequestStatus(this.label);
  final String label;

  static HotelRequestStatus byName(String? n) =>
      HotelRequestStatus.values.firstWhere((s) => s.name == n,
          orElse: () => HotelRequestStatus.received);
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
        at: DateTime.tryParse(m['at'] as String? ?? '')?.toLocal() ??
            DateTime(2000),
        note: m['note'] as String? ?? '',
      );
}

/// A customer availability request. Despite the historical name, this
/// powers the WHOLE procurement engine: service = 'hotel' | 'transport'
/// | 'flight' — same lifecycle, same vendor network, same tracking.
class HotelRequest {
  const HotelRequest({
    this.id = '',
    this.service = 'hotel',
    required this.number,
    required this.customerName,
    required this.phone,
    this.email = '',
    this.country = 'Saudi Arabia',
    required this.city,
    this.hotelName = '',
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
    this.status = HotelRequestStatus.received,
    this.timeline = const [],
    this.selectedQuoteId = '',
    this.internalNotes = '',
    this.createdAt,
  });

  final String id;

  /// 'hotel' | 'transport' | 'flight'.
  final String service;

  /// Human request number, e.g. HR-260718-4821 (TR-/FR- for other
  /// services).
  final String number;
  final String customerName;
  final String phone;
  final String email;

  /// Global directory: any country, any city — never Umrah-only.
  final String country;
  final String city;
  final String hotelName;
  final DateTime checkIn;
  final DateTime checkOut;
  final int rooms;
  final int adults;
  final int children;

  /// 0 = any.
  final int stars;
  final String mealPlan;
  final String maxDistance;
  final int budgetPkr;
  final String notes;
  final HotelRequestStatus status;
  final List<StatusEvent> timeline;
  final String selectedQuoteId;
  final String internalNotes;
  final DateTime? createdAt;

  int get nights => checkOut.difference(checkIn).inDays.clamp(1, 90);

  Map<String, dynamic> toMap() => {
        'service': service,
        'number': number,
        'customerName': customerName,
        'phone': phone,
        'email': email,
        'country': country,
        'city': city,
        'hotelName': hotelName,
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
        'status': status.name,
        'timeline': [for (final e in timeline) e.toMap()],
        'selectedQuoteId': selectedQuoteId,
        'internalNotes': internalNotes,
        'createdAt': (createdAt ?? DateTime.now()).toUtc().toIso8601String(),
      };

  factory HotelRequest.fromMap(String id, Map<String, dynamic> m) =>
      HotelRequest(
        id: id,
        service: m['service'] as String? ?? 'hotel',
        number: m['number'] as String? ?? '',
        customerName: m['customerName'] as String? ?? '',
        phone: m['phone'] as String? ?? '',
        email: m['email'] as String? ?? '',
        country: m['country'] as String? ?? 'Saudi Arabia',
        city: m['city'] as String? ?? '',
        hotelName: m['hotelName'] as String? ?? '',
        checkIn:
            DateTime.tryParse(m['checkIn'] as String? ?? '')?.toLocal() ??
                DateTime(2000),
        checkOut:
            DateTime.tryParse(m['checkOut'] as String? ?? '')?.toLocal() ??
                DateTime(2000),
        rooms: (m['rooms'] as num?)?.toInt() ?? 1,
        adults: (m['adults'] as num?)?.toInt() ?? 2,
        children: (m['children'] as num?)?.toInt() ?? 0,
        stars: (m['stars'] as num?)?.toInt() ?? 0,
        mealPlan: m['mealPlan'] as String? ?? '',
        maxDistance: m['maxDistance'] as String? ?? '',
        budgetPkr: (m['budgetPkr'] as num?)?.toInt() ?? 0,
        notes: m['notes'] as String? ?? '',
        status: HotelRequestStatus.byName(m['status'] as String?),
        timeline: [
          for (final e in (m['timeline'] as List? ?? const []))
            StatusEvent.fromMap(Map<String, dynamic>.from(e as Map))
        ],
        selectedQuoteId: m['selectedQuoteId'] as String? ?? '',
        internalNotes: m['internalNotes'] as String? ?? '',
        createdAt:
            DateTime.tryParse(m['createdAt'] as String? ?? '')?.toLocal(),
      );
}

/// A hotel supplier with a dedicated Google Sheet connection.
class HotelVendor {
  const HotelVendor({
    this.id = '',
    this.service = 'hotel',
    this.services = const [],
    required this.name,
    this.contact = '',
    this.phone = '',
    this.sheetUrl = '',
    this.sheetWebhookUrl = '',
    this.notifyWhatsApp = true,
    this.sheetId = '',
    this.gid = '',
    this.enabled = true,
    this.quotesCount = 0,
    this.acceptedCount = 0,
    this.lastSyncAt,
    this.lastError = '',
  });

  final String id;

  /// Which desk this vendor supplies: hotel | transport | flight.
  ///
  /// Kept because every existing vendor document carries it. [services]
  /// supersedes it; this is the fallback when that is empty.
  final String service;

  /// Every service this vendor can quote for.
  ///
  /// The desk was built when there were three of them. The site now takes
  /// requests for Umrah, Hajj, visas, tours, group tickets and air
  /// tickets as well, and a supplier is rarely a supplier of exactly one
  /// thing — the transport vendor who also does Ziyarat, the ticketing
  /// agent who also handles group fares. A single-value field forced
  /// duplicate vendor records to express that, and duplicate records mean
  /// duplicate WhatsApps to the same person.
  final List<String> services;

  final String name;
  final String contact;
  final String phone;

  /// The sheet a human opens to read quotes. Display only.
  final String sheetUrl;

  /// The Apps Script Web App that new requests are appended to.
  ///
  /// This is what makes the vendor's sheet fill itself. See
  /// tool/sheets/mavensfly-sheet-endpoint.gs for the script and the
  /// five-minute setup.
  ///
  /// It is a BEARER CREDENTIAL: whoever holds the URL can append to that
  /// sheet. It lives here because Firestore rules keep vendor documents
  /// staff-only, it is never read by the storefront, and only the Cloud
  /// Function ever posts to it. Do not surface it in any customer-facing
  /// widget.
  final String sheetWebhookUrl;

  /// Whether this vendor gets a WhatsApp on each new request. Some
  /// suppliers want the sheet only.
  final bool notifyWhatsApp;

  final String sheetId;
  final String gid;
  final bool enabled;

  /// Lifetime counters powering the reliability score.
  final int quotesCount;
  final int acceptedCount;
  final DateTime? lastSyncAt;
  final String lastError;

  double get acceptanceRate =>
      quotesCount == 0 ? 0 : acceptedCount / quotesCount;

  /// Every service key this vendor answers for, with the legacy single
  /// field as the fallback. Used by the fan-out to decide who hears about
  /// a request.
  List<String> get serviceKeys =>
      services.isNotEmpty ? services : (service.isEmpty ? const [] : [service]);

  Map<String, dynamic> toMap() => {
        'service': service,
        'services': services,
        'name': name,
        'contact': contact,
        'phone': phone,
        'sheetUrl': sheetUrl,
        'sheetWebhookUrl': sheetWebhookUrl,
        'notifyWhatsApp': notifyWhatsApp,
        'sheetId': sheetId,
        'gid': gid,
        'enabled': enabled,
        'quotesCount': quotesCount,
        'acceptedCount': acceptedCount,
        'lastSyncAt': lastSyncAt?.toUtc().toIso8601String(),
        'lastError': lastError,
      };

  factory HotelVendor.fromMap(String id, Map<String, dynamic> m) =>
      HotelVendor(
        id: id,
        service: m['service'] as String? ?? 'hotel',
        services: [
          for (final s in (m['services'] as List? ?? const []))
            if (s is String && s.trim().isNotEmpty) s.trim(),
        ],
        name: m['name'] as String? ?? '',
        contact: m['contact'] as String? ?? '',
        phone: m['phone'] as String? ?? '',
        sheetUrl: m['sheetUrl'] as String? ?? '',
        sheetWebhookUrl: m['sheetWebhookUrl'] as String? ?? '',
        notifyWhatsApp: m['notifyWhatsApp'] as bool? ?? true,
        sheetId: m['sheetId'] as String? ?? '',
        gid: m['gid'] as String? ?? '',
        enabled: m['enabled'] as bool? ?? true,
        quotesCount: (m['quotesCount'] as num?)?.toInt() ?? 0,
        acceptedCount: (m['acceptedCount'] as num?)?.toInt() ?? 0,
        lastSyncAt:
            DateTime.tryParse(m['lastSyncAt'] as String? ?? '')?.toLocal(),
        lastError: m['lastError'] as String? ?? '',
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
    this.currency = 'PKR',
    this.roomType = '',
    this.mealPlan = '',
    this.notes = '',
    this.validity = '',
    this.status = 'pending', // pending | approved | rejected
    this.respondedAt,
    this.syncedAt,
  });

  final String id;
  final String requestNumber;
  final String vendorId;
  final String vendorName;
  final bool available;
  final int rate;
  final String currency;
  final String roomType;
  final String mealPlan;
  final String notes;
  final String validity;
  final String status;
  final DateTime? respondedAt;
  final DateTime? syncedAt;

  Map<String, dynamic> toMap() => {
        'requestNumber': requestNumber,
        'vendorId': vendorId,
        'vendorName': vendorName,
        'available': available,
        'rate': rate,
        'currency': currency,
        'roomType': roomType,
        'mealPlan': mealPlan,
        'notes': notes,
        'validity': validity,
        'status': status,
        'respondedAt': respondedAt?.toUtc().toIso8601String(),
        'syncedAt': (syncedAt ?? DateTime.now()).toUtc().toIso8601String(),
      };

  factory VendorQuote.fromMap(String id, Map<String, dynamic> m) =>
      VendorQuote(
        id: id,
        requestNumber: m['requestNumber'] as String? ?? '',
        vendorId: m['vendorId'] as String? ?? '',
        vendorName: m['vendorName'] as String? ?? '',
        available: m['available'] as bool? ?? true,
        rate: (m['rate'] as num?)?.toInt() ?? 0,
        currency: m['currency'] as String? ?? 'PKR',
        roomType: m['roomType'] as String? ?? '',
        mealPlan: m['mealPlan'] as String? ?? '',
        notes: m['notes'] as String? ?? '',
        validity: m['validity'] as String? ?? '',
        status: m['status'] as String? ?? 'pending',
        respondedAt:
            DateTime.tryParse(m['respondedAt'] as String? ?? '')?.toLocal(),
        syncedAt:
            DateTime.tryParse(m['syncedAt'] as String? ?? '')?.toLocal(),
      );
}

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
  final List<String> roomTypes;
  final List<String> mealPlans;
  final String? imageUrl;
  final List<String> galleryUrls;
  final String mapUrl;

  /// Economy | Premium | 5-Star | ... (free-form, admin-defined).
  final String category;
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
