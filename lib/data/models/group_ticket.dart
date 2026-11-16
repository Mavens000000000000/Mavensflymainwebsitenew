/// Group ticket inventory — blocked seats the agency resells.
/// Supports one-way, return and multi-city itineraries through an
/// ordered list of [FlightSegment]s.
library;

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

enum TripType {
  oneWay('oneWay', 'One Way'),
  returnTrip('return', 'Return'),
  multiCity('multiCity', 'Multi-City');

  const TripType(this.id, this.label);
  final String id;
  final String label;

  static TripType byId(String? id) => TripType.values
      .firstWhere((t) => t.id == id, orElse: () => TripType.oneWay);
}

/// One flight leg of a group ticket.
class FlightSegment {
  const FlightSegment({
    this.airline = '',
    this.flightNo = '',
    this.fromCity = '',
    this.toCity = '',
    this.departDate = '',
    this.departTime = '',
    this.arriveTime = '',
  });

  final String airline;
  final String flightNo;
  final String fromCity;
  final String toCity;

  /// Kept as strings so partial data ("Sep 2026", "TBA") stays valid.
  final String departDate;
  final String departTime;
  final String arriveTime;

  String get routeLabel => '$fromCity \u203a $toCity';

  Map<String, dynamic> toMap() => {
        'airline': airline,
        'flightNo': flightNo,
        'fromCity': fromCity,
        'toCity': toCity,
        'departDate': departDate,
        'departTime': departTime,
        'arriveTime': arriveTime,
      };

  factory FlightSegment.fromMap(Map<String, dynamic> m) => FlightSegment(
        airline: m['airline'] as String? ?? '',
        flightNo: m['flightNo'] as String? ?? '',
        fromCity: m['fromCity'] as String? ?? '',
        toCity: m['toCity'] as String? ?? '',
        departDate: m['departDate'] as String? ?? '',
        departTime: m['departTime'] as String? ?? '',
        arriveTime: m['arriveTime'] as String? ?? '',
      );
}

class GroupTicket {
  const GroupTicket({
    this.id = '',
    required this.tripType,
    this.segments = const [],
    this.airline = '',
    this.cabinClass = 'Economy',
    this.baggage = '',
    this.seatsTotal = 0,
    this.seatsAvailable = 0,
    this.costPrice = 0,
    this.sellingPrice = 0,
    this.currency = 'PKR',
    this.status = 'available', // available | filling | soldOut | closed
    this.notes = '',
    this.terms = '',
    this.order = 0,
    this.enabled = true,
    this.createdAt,
  });

  final String id;
  final TripType tripType;
  final List<FlightSegment> segments;

  /// Headline airline (defaults from first segment when empty).
  final String airline;
  final String cabinClass;
  final String baggage;
  final int seatsTotal;
  final int seatsAvailable;

  /// Internal purchase cost — shown only to accounts/super admin.
  final int costPrice;
  final int sellingPrice;
  final String currency;
  final String status;
  final String notes;
  final String terms;
  final int order;
  final bool enabled;
  final DateTime? createdAt;

  String get headlineAirline => airline.isNotEmpty
      ? airline
      : (segments.isEmpty ? '' : segments.first.airline);

  String get routeLabel =>
      segments.map((s) => s.routeLabel).join('  ·  ');

  String get departDate =>
      segments.isEmpty ? '' : segments.first.departDate;

  String get returnDate => tripType == TripType.returnTrip &&
          segments.length > 1
      ? segments.last.departDate
      : '';

  static const statuses = ['available', 'filling', 'soldOut', 'closed'];

  static String statusLabel(String s) => switch (s) {
        'filling' => 'Filling Fast',
        'soldOut' => 'Sold Out',
        'closed' => 'Closed',
        _ => 'Available',
      };

  Map<String, dynamic> toMap() => {
        'tripType': tripType.id,
        'segments': [for (final s in segments) s.toMap()],
        'airline': airline,
        'cabinClass': cabinClass,
        'baggage': baggage,
        'seatsTotal': seatsTotal,
        'seatsAvailable': seatsAvailable,
        'costPrice': costPrice,
        'sellingPrice': sellingPrice,
        'currency': currency,
        'status': status,
        'notes': notes,
        'terms': terms,
        'order': order,
        'enabled': enabled,
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
      };

  factory GroupTicket.fromMap(String id, Map<String, dynamic> m) =>
      GroupTicket(
        id: id,
        tripType: TripType.byId(m['tripType'] as String?),
        segments: [
          for (final s in (m['segments'] as List? ?? const []))
            FlightSegment.fromMap(Map<String, dynamic>.from(s as Map))
        ],
        airline: m['airline'] as String? ?? '',
        cabinClass: m['cabinClass'] as String? ?? 'Economy',
        baggage: m['baggage'] as String? ?? '',
        seatsTotal: (m['seatsTotal'] as num?)?.toInt() ?? 0,
        seatsAvailable: (m['seatsAvailable'] as num?)?.toInt() ?? 0,
        costPrice: (m['costPrice'] as num?)?.toInt() ?? 0,
        sellingPrice: (m['sellingPrice'] as num?)?.toInt() ?? 0,
        currency: m['currency'] as String? ?? 'PKR',
        status: m['status'] as String? ?? 'available',
        notes: m['notes'] as String? ?? '',
        terms: m['terms'] as String? ?? '',
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
        createdAt: _dt(m['createdAt']),
      );
}
