/// A customer inquiry (contact/lead form submission or manual CRM entry).
class Inquiry {
  const Inquiry({
    this.id = '',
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
  });

  /// CRM routing department (see Department ids in cms_models.dart).
  final String dept;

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
