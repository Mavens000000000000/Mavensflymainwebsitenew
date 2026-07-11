enum PackageCategory { umrah, tour }

/// One package-specific FAQ entry.
class PackageFaq {
  const PackageFaq({required this.question, required this.answer});

  final String question;
  final String answer;

  factory PackageFaq.fromMap(Map<String, dynamic> map) => PackageFaq(
        question: map['q'] as String? ?? '',
        answer: map['a'] as String? ?? '',
      );

  Map<String, dynamic> toMap() => {'q': question, 'a': answer};
}

/// A sellable package (Umrah package or international tour).
///
/// Field shapes mirror the planned Firestore `packages` documents so the
/// placeholder data can be swapped for the live backend without UI changes.
class TravelPackage {
  const TravelPackage({
    required this.id,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.pricePkr,
    required this.nights,
    required this.inclusions,
    this.makkahHotel,
    this.madinahHotel,
    this.destination,
    this.itinerary = const [],
    this.featured = false,
    this.imageUrl,
    this.galleryUrls = const [],
    this.exclusions = const [],
    this.faqs = const [],
    this.terms,
  });

  final String id;
  final PackageCategory category;
  final String title;
  final String subtitle;
  final int pricePkr;
  final int nights;
  final List<String> inclusions;
  final String? makkahHotel;
  final String? madinahHotel;
  final String? destination;
  final List<String> itinerary;
  final bool featured;
  final String? imageUrl;

  /// Additional photos shown in the package gallery (hero excluded).
  final List<String> galleryUrls;

  /// What is NOT covered — shown beside inclusions for honest selling.
  final List<String> exclusions;

  /// Package-specific FAQs (expandable on the detail page).
  final List<PackageFaq> faqs;

  /// Booking / cancellation terms shown inline on the detail page.
  final String? terms;

  String get durationLabel => '$nights nights / ${nights + 1} days';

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
      title: map['title'] as String? ?? '',
      subtitle: map['subtitle'] as String? ?? '',
      pricePkr: (map['pricePkr'] as num?)?.toInt() ?? 0,
      nights: (map['nights'] as num?)?.toInt() ?? 0,
      inclusions: List<String>.from(map['inclusions'] as List? ?? const []),
      makkahHotel: map['makkahHotel'] as String?,
      madinahHotel: map['madinahHotel'] as String?,
      destination: map['destination'] as String?,
      itinerary: List<String>.from(map['itinerary'] as List? ?? const []),
      featured: map['featured'] as bool? ?? false,
      imageUrl: map['imageUrl'] as String?,
      galleryUrls:
          List<String>.from(map['galleryUrls'] as List? ?? const []),
      exclusions:
          List<String>.from(map['exclusions'] as List? ?? const []),
      faqs: [
        for (final f in (map['faqs'] as List? ?? const []))
          if (f is Map) PackageFaq.fromMap(Map<String, dynamic>.from(f)),
      ],
      terms: map['terms'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        'category': category.name,
        'title': title,
        'subtitle': subtitle,
        'pricePkr': pricePkr,
        'nights': nights,
        'inclusions': inclusions,
        'makkahHotel': makkahHotel,
        'madinahHotel': madinahHotel,
        'destination': destination,
        'itinerary': itinerary,
        'featured': featured,
        'imageUrl': imageUrl,
        'galleryUrls': galleryUrls,
        'exclusions': exclusions,
        'faqs': [for (final f in faqs) f.toMap()],
        'terms': terms,
      };
}
