/// A customer inquiry (contact/lead form submission).
class Inquiry {
  const Inquiry({
    this.id = '',
    required this.name,
    required this.phone,
    required this.message,
    this.packageId,
    this.packageTitle,
    this.handled = false,
    this.createdAt,
    this.dept = 'accounts',
  });

  /// CRM routing department (see Department ids in cms_models.dart).
  final String dept;

  final String id;
  final String name;
  final String phone;
  final String message;
  final String? packageId;
  final String? packageTitle;
  final bool handled;
  final DateTime? createdAt;

  Map<String, dynamic> toMap() => {
        'name': name,
        'phone': phone,
        'message': message,
        'packageId': packageId,
        'packageTitle': packageTitle,
        'handled': handled,
        'dept': dept,
        'status': 'new',
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
      };

  factory Inquiry.fromMap(String id, Map<String, dynamic> map) => Inquiry(
        id: id,
        name: map['name'] as String? ?? '',
        phone: map['phone'] as String? ?? '',
        message: map['message'] as String? ?? '',
        packageId: map['packageId'] as String?,
        packageTitle: map['packageTitle'] as String?,
        handled: map['handled'] as bool? ?? false,
        createdAt:
            DateTime.tryParse(map['createdAt'] as String? ?? '')?.toLocal(),
      );
}
