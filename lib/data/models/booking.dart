enum BookingStatus { pending, paymentReview, confirmed, cancelled }

enum PaymentMethod {
  bankTransfer('Bank Transfer + Receipt'),
  payfast('PayFast (card/bank)'),
  jazzcash('JazzCash'),
  easypaisa('EasyPaisa');

  const PaymentMethod(this.label);
  final String label;
}

/// A booking request for a package. Payment flows attach receipts or
/// gateway references; staff confirm from the admin panel.
class Booking {
  const Booking({
    this.id = '',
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
    this.receiptPath,
    this.createdAt,
    this.dept = 'umrah',
    this.checkIn,
    this.checkOut,
    this.totalPkr,
  });

  /// CRM routing department.
  final String dept;

  /// Travel window selected in the booking wizard.
  final DateTime? checkIn;
  final DateTime? checkOut;

  /// Indicative total computed at booking time (incl. tax/discount).
  final int? totalPkr;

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

  /// Legacy: a base64 data URI (old bookings) or a text reference (e.g. a card
  /// transaction ref). Image receipts now upload to Storage — see receiptPath.
  final String? receiptUrl;

  /// Storage path of an uploaded receipt image (new bookings), resolved to a
  /// download URL by staff at view time. Null when the receipt is a text ref.
  final String? receiptPath;

  final DateTime? createdAt;

  Map<String, dynamic> toMap() => {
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
        'receiptPath': receiptPath,
        'checkIn': checkIn?.toUtc().toIso8601String(),
        'checkOut': checkOut?.toUtc().toIso8601String(),
        'totalPkr': totalPkr,
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
      };

  factory Booking.fromMap(String id, Map<String, dynamic> map) => Booking(
        id: id,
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
        receiptPath: map['receiptPath'] as String?,
        checkIn:
            DateTime.tryParse(map['checkIn'] as String? ?? '')?.toLocal(),
        checkOut:
            DateTime.tryParse(map['checkOut'] as String? ?? '')?.toLocal(),
        totalPkr: (map['totalPkr'] as num?)?.toInt(),
        createdAt:
            DateTime.tryParse(map['createdAt'] as String? ?? '')?.toLocal(),
      );
}
