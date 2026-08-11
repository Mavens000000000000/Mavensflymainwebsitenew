import 'procurement.dart';

/// A customer inquiry (contact/lead form submission or manual CRM entry).
class Inquiry {
  /// [requestRef] is issued here rather than by each of the twenty-odd
  /// forms that build an Inquiry, so no form can forget to.
  ///
  /// `null` — the default — means "this is a new submission, give it a
  /// reference". An explicit empty string means "this record genuinely has
  /// none", which is what [Inquiry.fromMap] passes for the inquiries filed
  /// before references existed. The distinction matters: if `fromMap`
  /// minted one, an old lead would show a different, invented reference
  /// every time the admin list rebuilt.
  Inquiry({
    this.id = '',
    String? requestRef,
    required this.name,
    required this.phone,
    required this.message,
    this.email = '',
    this.city = '',
    this.service = '',
    this.campaign = '',
    this.source = 'website',
    this.packageId,
    this.packageTitle,
    this.handled = false,
    this.createdAt,
    this.dept = 'sales',
  }) : requestRef = requestRef ?? newRequestRef();

  /// CRM routing department (see Department ids in cms_models.dart).
  final String dept;

  /// MF-REQ-… — the reference the customer is shown and quotes back.
  /// Empty only on records created before references existed.
  final String requestRef;

  final String id;
  final String name;
  final String phone;
  final String email;
  final String city;

  /// Required service, e.g. "Umrah 15-day", "Turkey visa".
  final String service;

  /// Marketing campaign name (Meta ads etc.) — empty for organic.
  final String campaign;

  /// website | campaign | meta | manual | referral | walk-in …
  final String source;

  final String message;
  final String? packageId;
  final String? packageTitle;
  final bool handled;
  final DateTime? createdAt;

  Map<String, dynamic> toMap() => {
        'requestRef': requestRef,
        'name': name,
        'phone': phone,
        'email': email,
        'city': city,
        'service': service,
        'campaign': campaign,
        'source': source,
        'message': message,
        'packageId': packageId,
        'packageTitle': packageTitle,
        'handled': handled,
        'dept': dept,
        'status': 'new',
        'paymentStatus': 'pending',
        'docsStatus': 'pending',
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
      };

  factory Inquiry.fromMap(String id, Map<String, dynamic> map) => Inquiry(
        id: id,
        requestRef: map['requestRef'] as String? ?? '',
        name: map['name'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        email: map['email'] as String? ?? '',
        city: map['city'] as String? ?? '',
        service: map['service'] as String? ?? '',
        campaign: map['campaign'] as String? ?? '',
        source: map['source'] as String? ?? 'website',
        message: map['message'] as String? ?? '',
        packageId: map['packageId'] as String?,
        packageTitle: map['packageTitle'] as String?,
        handled: map['handled'] as bool? ?? false,
        createdAt:
            DateTime.tryParse(map['createdAt'] as String? ?? '')?.toLocal(),
      );
}
