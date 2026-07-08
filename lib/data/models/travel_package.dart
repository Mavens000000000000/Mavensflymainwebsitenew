enum PackageCategory { umrah, tour }

/// A labelled free-form field so any service type (visa, transport,
/// ticketing, honeymoon…) can carry its own structure without schema
/// changes.
class CustomField {
  const CustomField({required this.label, required this.value});

  final String label;
  final String value;

  Map<String, dynamic> toMap() => {'label': label, 'value': value};

  factory CustomField.fromMap(Map<String, dynamic> m) => CustomField(
        label: m['label'] as String? ?? '',
        value: m['value'] as String? ?? '',
      );
}

/// Q&A pair shown on the package/service detail page.
class PackageFaq {
  const PackageFaq({required this.question, required this.answer});

  final String question;
  final String answer;

  Map<String, dynamic> toMap() =>
      {'question': question, 'answer': answer};

  factory PackageFaq.fromMap(Map<String, dynamic> m) => PackageFaq(
        question: m['question'] as String? ?? '',
        answer: m['answer'] as String? ?? '',
      );
}

/// A sellable package or service — Umrah package, international tour,
/// honeymoon tour, visa service, transport, ticketing, or any future
/// type. [type] is a free label; [category] keeps the legacy
/// umrah/tour storefront split working.
///
/// Field shapes mirror the Firestore `packages` documents so placeholder
/// data can be swapped for the live backend without UI changes.
class TravelPackage {
  const TravelPackage({
    required this.id,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.pricePkr,
    required this.nights,
    required this.inclusions,
    this.type = '',
    this.exclusions = const [],
    this.terms = '',
    this.description = '',
    this.faqs = const [],
    this.customFields = const [],
    this.requiredDocs = const [],
    this.currency = 'PKR',
    this.makkahHotel,
    this.madinahHotel,
    this.destination,
    this.itinerary = const [],
    this.featured = false,
    this.imageUrl,
    this.enabled = true,
    this.order = 0,
  });

  final String id;
  final PackageCategory category;

  /// Free-form service type: "Umrah Package", "Honeymoon Tour",
  /// "Visa Service", "Group Ticket"… Empty falls back to the category.
  final String type;
  final String title;
  final String subtitle;
  final String description;
  final int pricePkr;
  final String currency;
  final int nights;
  final List<String> inclusions;
  final List<String> exclusions;
  final String terms;
  final List<PackageFaq> faqs;
  final List<CustomField> customFields;
  final List<String> requiredDocs;
  final String? makkahHotel;
  final String? madinahHotel;
  final String? destination;
  final List<String> itinerary;
  final bool featured;
  final String? imageUrl;
  final bool enabled;
  final int order;

  String get durationLabel => '$nights nights / ${nights + 1} days';

  String get typeLabel => type.isNotEmpty
      ? type
      : (category == PackageCategory.umrah
          ? 'Umrah Package'
          : 'Tour Package');

  factory TravelPackage.fromMap(String id, Map<String, dynamic> map) {
    return TravelPackage(
      id: id,
      category: map['category'] == 'tour'
          ? PackageCategory.tour
          : PackageCategory.umrah,
      type: map['type'] as String? ?? '',
      title: map['title'] as String? ?? '',
      subtitle: map['subtitle'] as String? ?? '',
      description: map['description'] as String? ?? '',
      pricePkr: (map['pricePkr'] as num?)?.toInt() ?? 0,
      currency: map['currency'] as String? ?? 'PKR',
      nights: (map['nights'] as num?)?.toInt() ?? 0,
      inclusions: List<String>.from(map['inclusions'] as List? ?? const []),
      exclusions: List<String>.from(map['exclusions'] as List? ?? const []),
      terms: map['terms'] as String? ?? '',
      faqs: [
        for (final f in (map['faqs'] as List? ?? const []))
          PackageFaq.fromMap(Map<String, dynamic>.from(f as Map))
      ],
      customFields: [
        for (final f in (map['customFields'] as List? ?? const []))
          CustomField.fromMap(Map<String, dynamic>.from(f as Map))
      ],
      requiredDocs:
          List<String>.from(map['requiredDocs'] as List? ?? const []),
      makkahHotel: map['makkahHotel'] as String?,
      madinahHotel: map['madinahHotel'] as String?,
      destination: map['destination'] as String?,
      itinerary: List<String>.from(map['itinerary'] as List? ?? const []),
      featured: map['featured'] as bool? ?? false,
      imageUrl: map['imageUrl'] as String?,
      enabled: map['enabled'] as bool? ?? true,
      order: (map['order'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'category': category.name,
        'type': type,
        'title': title,
        'subtitle': subtitle,
        'description': description,
        'pricePkr': pricePkr,
        'currency': currency,
        'nights': nights,
        'inclusions': inclusions,
        'exclusions': exclusions,
        'terms': terms,
        'faqs': [for (final f in faqs) f.toMap()],
        'customFields': [for (final f in customFields) f.toMap()],
        'requiredDocs': requiredDocs,
        'makkahHotel': makkahHotel,
        'madinahHotel': madinahHotel,
        'destination': destination,
        'itinerary': itinerary,
        'featured': featured,
        'imageUrl': imageUrl,
        'enabled': enabled,
        'order': order,
      };
}
