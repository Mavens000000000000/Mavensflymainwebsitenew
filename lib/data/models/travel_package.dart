enum PackageCategory { umrah, tour }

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

  String get durationLabel => '$nights nights / ${nights + 1} days';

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
      };
}
