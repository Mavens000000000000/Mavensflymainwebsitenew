import '../core/constants/brand_images.dart';
import 'models/travel_package.dart';

/// Placeholder packages until the Firebase backend and admin panel are live.
/// The owner will replace these with real packages via the admin panel.
abstract final class SampleData {
  static const packages = <TravelPackage>[
    TravelPackage(
      id: 'umrah-economy-15',
      category: PackageCategory.umrah,
      title: 'Economy Umrah Package',
      subtitle: 'Comfortable and affordable pilgrimage for families',
      pricePkr: 285000,
      nights: 14,
      makkahHotel: 'Al Kiswah Towers (900m from Haram)',
      madinahHotel: 'Manazil Al Madinah (700m from Masjid an-Nabawi)',
      inclusions: [
        'Umrah visa processing',
        'Return airfare from Lahore/Islamabad/Karachi',
        'Hotel accommodation (quad sharing)',
        'Airport transfers in Saudi Arabia',
        'Ziyarat in Makkah & Madinah',
        '24/7 travel assistant support',
      ],
      // Only ONE package per category carries "MOST POPULAR" — a badge
      // on every card communicates nothing and reads as fake.
      imageUrl: BrandImages.mosqueBlueDomes,
    ),
    TravelPackage(
      id: 'umrah-executive-10',
      category: PackageCategory.umrah,
      title: 'Executive Umrah Package',
      subtitle: 'Closer hotels, shorter stay, premium comfort',
      pricePkr: 425000,
      nights: 9,
      makkahHotel: 'Swissôtel Al Maqam (200m from Haram)',
      madinahHotel: 'Frontel Al Harithia (100m from Masjid an-Nabawi)',
      inclusions: [
        'Umrah visa processing',
        'Return airfare (direct flights)',
        'Hotel accommodation (double/triple sharing)',
        'Private airport transfers',
        'Guided Ziyarat in Makkah & Madinah',
        'Daily breakfast',
        '24/7 travel assistant support',
      ],
      featured: true,
      imageUrl: BrandImages.mosqueSheikhZayed,
    ),
    TravelPackage(
      id: 'umrah-vip-7',
      category: PackageCategory.umrah,
      title: 'VIP Umrah Package',
      subtitle: 'Five-star Haram-view stay for the ultimate experience',
      pricePkr: 695000,
      nights: 7,
      makkahHotel: 'Fairmont Makkah Clock Royal Tower (Haram view)',
      madinahHotel: 'The Oberoi Madinah (steps from the Haram)',
      inclusions: [
        'Priority Umrah visa processing',
        'Business-class return airfare',
        'Five-star accommodation (double sharing)',
        'Luxury private transfers',
        'Private guided Ziyarat',
        'Half-board meals',
        'Dedicated travel concierge',
      ],
      imageUrl: BrandImages.mosqueBlueIstanbul,
    ),
    TravelPackage(
      id: 'baku-tour',
      category: PackageCategory.tour,
      title: 'Baku Azerbaijan Tour',
      subtitle: 'The Land of Fire — city lights, old town & Caspian shores',
      pricePkr: 185000,
      nights: 5,
      destination: 'Baku, Azerbaijan',
      inclusions: [
        'Azerbaijan e-visa',
        'Return airfare',
        '4-star hotel with breakfast',
        'Guided city tour: Old City, Flame Towers, Boulevard',
        'Gobustan & Absheron day trip',
        'Airport transfers',
      ],
      itinerary: [
        'Day 1 — Arrival in Baku, check-in and Boulevard evening walk',
        'Day 2 — Old City (Icherisheher), Maiden Tower & Flame Towers',
        'Day 3 — Gobustan rock art, mud volcanoes & Fire Temple',
        'Day 4 — Shopping at Nizami Street, Heydar Aliyev Center',
        'Day 5 — Free morning, departure',
      ],
      featured: true,
      imageUrl: BrandImages.wingSunset,
    ),
    TravelPackage(
      id: '4-countries-tour',
      category: PackageCategory.tour,
      title: '4 Countries Europe Tour',
      subtitle: 'One journey, four unforgettable destinations',
      pricePkr: 565000,
      nights: 11,
      destination: 'Multi-country',
      inclusions: [
        'Visa assistance for all four countries',
        'Return airfare',
        '3–4 star hotels with breakfast',
        'Inter-city transport',
        'Guided tours in every city',
        'Travel insurance',
      ],
      itinerary: [
        'Days 1–3 — Country one: arrival, city tour, local experiences',
        'Days 4–6 — Country two: historic old town & museums',
        'Days 7–9 — Country three: scenic countryside excursion',
        'Days 10–12 — Country four: shopping, farewell dinner, departure',
      ],
      imageUrl: BrandImages.parisDusk,
    ),
  ];

  static List<TravelPackage> get umrahPackages => packages
      .where((p) => p.category == PackageCategory.umrah)
      .toList(growable: false);

  static List<TravelPackage> get tours => packages
      .where((p) => p.category == PackageCategory.tour)
      .toList(growable: false);

  static List<TravelPackage> get featured =>
      packages.where((p) => p.featured).toList(growable: false);

  static TravelPackage? byId(String id) {
    for (final p in packages) {
      if (p.id == id) return p;
    }
    return null;
  }
}
