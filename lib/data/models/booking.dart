import 'procurement.dart';

/// Firestore dates arrive in three shapes (Timestamp, ISO string,
/// millis int): the web console and `FieldValue.serverTimestamp()`
/// both write real Timestamps, while `toMap()` writes ISO strings.
/// Never cast a date field to String first — a Timestamp cast throws
/// `type 'Timestamp' is not a subtype of type 'String?'` and kills
/// the whole list that maps through `fromMap` (same class as the
/// staff-list crash, web admin, 2026-11-16). Same shape as the `_dt`
/// helper in the staff app (`lib/models/staff_member.dart`, REG-015,
/// 2026-11-11) and in `cms_models.dart`. Uses dynamic dispatch on
/// `millisecondsSinceEpoch` so this file needs no `cloud_firestore`
/// import.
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

enum BookingStatus { pending, paymentReview, confirmed, cancelled }

/// The agency takes bank transfer, online card payment and cash.
///
/// The two wallet values are RETAINED, deliberately: bookings taken
/// before 14 Aug 2026 may carry them, and deleting the values would
/// make those historical records unparseable. Nothing offers them any
/// more — see booking_screen.dart, where the options were removed.
enum PaymentMethod {
  bankTransfer('Bank Transfer + Receipt'),
  payfast('PayFast (card/bank)'),
  cash('Cash at our office'),
  jazzcash('JazzCash'),
  easypaisa('EasyPaisa');

  const PaymentMethod(this.label);
  final String label;
}

/// A booking request for a package. Payment flows attach receipts or
/// gateway references; staff confirm from the admin panel.
class Booking {
  /// See [Inquiry] for why `requestRef` is nullable-then-defaulted rather
  /// than issued at the call sites: null means "new submission, issue
  /// one", empty means "a record from before references existed".
  Booking({
    this.id = '',
    String? requestRef,
    required this.packageId,
    required this.packageTitle,
    required this.customerName,
    required this.phone,
    this.email,
    this.travelers = 1,
    this.notes,
    this.status = BookingStatus.pending,
    this.paymentMethod,
    this.receiptUrl,
    this.createdAt,
    this.dept = 'umrah',
    this.checkIn,
    this.checkOut,
    this.totalPkr,
    this.taxPkr,
  }) : requestRef = requestRef ?? newRequestRef();

  /// MF-REQ-… — the reference the customer is shown and quotes back.
  final String requestRef;

  /// CRM routing department.
  final String dept;

  /// Travel window selected in the booking wizard.
  final DateTime? checkIn;
  final DateTime? checkOut;

  /// Indicative total computed at booking time (incl. tax/discount).
  final int? totalPkr;

  /// The tax inside [totalPkr], as it stood when the customer booked.
  ///
  /// Stored because tax is a government fee the agency collects and owes
  /// onward — never its income — and [totalPkr] alone cannot be split
  /// back apart later: settings/pricing.taxPct moves, so a rate applied
  /// today would restate what a customer was charged in March. Null on
  /// bookings taken before this field existed, which is a different
  /// thing from zero and is treated as such on import.
  final int? taxPkr;

  final String id;
  final String packageId;
  final String packageTitle;
  final String customerName;
  final String phone;
  final String? email;
  final int travelers;
  final String? notes;
  final BookingStatus status;
  final PaymentMethod? paymentMethod;
  final String? receiptUrl;
  final DateTime? createdAt;

  Map<String, dynamic> toMap() => {
        'requestRef': requestRef,
        'packageId': packageId,
        'packageTitle': packageTitle,
        'dept': dept,
        'crmStatus': 'new',
        'customerName': customerName,
        'phone': phone,
        'email': email,
        'travelers': travelers,
        'notes': notes,
        'status': status.name,
        'paymentMethod': paymentMethod?.name,
        'receiptUrl': receiptUrl,
        'checkIn': checkIn?.toUtc().toIso8601String(),
        'checkOut': checkOut?.toUtc().toIso8601String(),
        'totalPkr': totalPkr,
        if (taxPkr != null) 'taxPkr': taxPkr,
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
      };

  factory Booking.fromMap(String id, Map<String, dynamic> map) => Booking(
        id: id,
        requestRef: map['requestRef'] as String? ?? '',
        packageId: map['packageId'] as String? ?? '',
        packageTitle: map['packageTitle'] as String? ?? '',
        customerName: map['customerName'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        email: map['email'] as String?,
        travelers: (map['travelers'] as num?)?.toInt() ?? 1,
        notes: map['notes'] as String?,
        status: BookingStatus.values.asNameMap()[map['status']] ??
            BookingStatus.pending,
        paymentMethod:
            PaymentMethod.values.asNameMap()[map['paymentMethod']],
        receiptUrl: map['receiptUrl'] as String?,
        checkIn: _dt(map['checkIn']),
        checkOut: _dt(map['checkOut']),
        totalPkr: (map['totalPkr'] as num?)?.toInt(),
        taxPkr: (map['taxPkr'] as num?)?.toInt(),
        createdAt: _dt(map['createdAt']),
      );
}
