import '../../core/utils/format.dart';
import '../../core/i18n/app_lang.dart';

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

  /// Accepts both historic shapes: {question, answer} and {q, a}.
  factory PackageFaq.fromMap(Map<String, dynamic> m) => PackageFaq(
        question:
            (m['question'] ?? m['q']) as String? ?? '',
        answer: (m['answer'] ?? m['a']) as String? ?? '',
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
    this.galleryUrls = const [],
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
  final num pricePkr;
  final String currency;
  final int nights;
  final List<String> inclusions;

  /// What is NOT covered — shown beside inclusions for honest selling.
  final List<String> exclusions;

  /// Booking / cancellation terms shown inline on the detail page.
  final String terms;

  /// Package-specific FAQs (expandable on the detail page).
  final List<PackageFaq> faqs;
  final List<CustomField> customFields;
  final List<String> requiredDocs;
  final String? makkahHotel;
  final String? madinahHotel;
  final String? destination;
  final List<String> itinerary;
  final bool featured;
  final String? imageUrl;

  /// Additional photos shown in the package gallery (hero excluded).
  final List<String> galleryUrls;
  final bool enabled;
  final int order;

  /// Isolated: in Urdu this rendered as "nights / 10 days 9".
  String get durationLabel =>
      ltr('$nights nights / ${nights + 1} days');

  String get typeLabel => type.isNotEmpty
      ? type
      : (category == PackageCategory.umrah
          ? 'Umrah Package'
          : 'Tour Package');

  /// Hero + gallery, deduplicated, for the detail-page gallery strip.
  List<String> get allImages => [
        if (imageUrl != null && imageUrl!.isNotEmpty) imageUrl!,
        ...galleryUrls.where((g) => g.isNotEmpty && g != imageUrl),
      ];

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
      pricePkr: (map['pricePkr'] as num?) ?? 0,
      currency: map['currency'] as String? ?? 'PKR',
      nights: (map['nights'] as num?)?.toInt() ?? 0,
      inclusions: List<String>.from(map['inclusions'] as List? ?? const []),
      exclusions: List<String>.from(map['exclusions'] as List? ?? const []),
      terms: map['terms'] as String? ?? '',
      faqs: [
        for (final f in (map['faqs'] as List? ?? const []))
          if (f is Map) PackageFaq.fromMap(Map<String, dynamic>.from(f)),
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
      galleryUrls:
          List<String>.from(map['galleryUrls'] as List? ?? const []),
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
        'pricePkr': money2(pricePkr),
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
        'galleryUrls': galleryUrls,
        'enabled': enabled,
        'order': order,
      };
}
