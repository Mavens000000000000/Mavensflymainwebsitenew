import '../core/constants/brand_images.dart';
import 'models/travel_package.dart';

/// Placeholder packages until the Firebase backend and admin panel are live.
/// The owner will replace these with real packages via the admin panel.
abstract final class SampleData {
  // Shared boilerplate — the admin panel lets the owner override per package.
  static const _umrahTerms =
      '25% advance confirms the booking; balance is due 10 days before '
      'departure. Free date change up to 21 days before travel (fare '
      'difference may apply). Cancellations 15+ days before departure: '
      'full refund minus visa fee. Prices depend on rates and availability '
      'at the time of written confirmation.';

  static const _tourTerms =
      '30% advance confirms the booking; balance is due 14 days before '
      'departure. Cancellations 21+ days before departure: full refund '
      'minus visa and booking fees. Itinerary order may adjust for '
      'weather and local conditions. Prices confirmed in the written quote.';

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
      exclusions: [
        'Meals other than those listed',
        'Personal shopping and expenses',
        'Qurbani / Fidya',
        'Room service and minibar',
      ],
      faqs: [
        PackageFaq(
            question: 'How far are the hotels from the Haram?',
            answer:
                'Makkah stay is about 900m from the Haram (10–12 minutes '
                'on foot or a short shuttle ride); Madinah stay is about '
                '700m from Masjid an-Nabawi.'),
        PackageFaq(
            question: 'Can we travel as a large family group?',
            answer:
                'Yes — enter any number of travelers when booking. Quad '
                'sharing keeps the per-person cost low for families, and '
                'we arrange connecting rooms where possible.'),
        PackageFaq(
            question: 'Which documents do I need?',
            answer:
                'Passport valid 6+ months, CNIC copy, passport-size '
                'photograph and vaccination certificate. Upload them '
                'during booking or send them on WhatsApp.'),
      ],
      terms: _umrahTerms,
      // Only ONE package per category carries "MOST POPULAR" — a badge
      // on every card communicates nothing and reads as fake.
      imageUrl: BrandImages.mosqueBlueDomes,
      galleryUrls: [
        BrandImages.heroNabawi,
        BrandImages.mosqueSheikhZayed,
        BrandImages.mosqueBlueIstanbul,
      ],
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
      exclusions: [
        'Lunch and dinner',
        'Personal shopping and expenses',
        'Qurbani / Fidya',
        'Laundry and room service',
      ],
      faqs: [
        PackageFaq(
            question: 'How close are the hotels really?',
            answer:
                'Swissôtel Al Maqam is inside the Abraj Al Bait complex, '
                'about 200m from the Haram gates. Frontel Al Harithia is '
                'roughly 100m from Masjid an-Nabawi — both an easy walk '
                'for elderly travelers.'),
        PackageFaq(
            question: 'Are flights direct?',
            answer:
                'Yes, we book direct Saudia/PIA sectors where seats are '
                'available for your dates; your written quote names the '
                'exact airline and timings before you pay.'),
        PackageFaq(
            question: 'Can I upgrade to double sharing?',
            answer:
                'Yes — tell us on WhatsApp after booking; the written '
                'quote will show the exact difference for your dates.'),
      ],
      terms: _umrahTerms,
      featured: true,
      imageUrl: BrandImages.mosqueSheikhZayed,
      galleryUrls: [
        BrandImages.heroNabawi,
        BrandImages.mosqueBlueDomes,
        BrandImages.mosqueBlueIstanbul,
      ],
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
      exclusions: [
        'Meals beyond half-board',
        'Personal shopping and spa services',
        'Qurbani / Fidya',
      ],
      faqs: [
        PackageFaq(
            question: 'Is a Haram-view room guaranteed?',
            answer:
                'Haram-view rooms at the Fairmont are confirmed at the '
                'time of the written quote, subject to availability for '
                'your dates — book early for peak season.'),
        PackageFaq(
            question: 'What does the concierge handle?',
            answer:
                'A dedicated coordinator manages check-ins, Ziyarat '
                'timings, wheelchair assistance, dining reservations and '
                'any special request throughout the trip.'),
      ],
      terms: _umrahTerms,
      imageUrl: BrandImages.mosqueBlueIstanbul,
      galleryUrls: [
        BrandImages.heroNabawi,
        BrandImages.mosqueSheikhZayed,
        BrandImages.mosqueBlueDomes,
      ],
    ),
    TravelPackage(
      id: 'baku-tour',
      category: PackageCategory.tour,
      type: 'Signature Group Tour 2026',
      title: 'Azerbaijan Tour Package',
      subtitle:
          '4 Nights / 5 Days · Group departure 6th May 2026 · '
          'per person, twin sharing',
      description:
          'Step into the magical world of Azerbaijan — where ancient '
          'history meets modern architecture. From the charming streets '
          'of Baku to the scenic beauty of Gabala, this curated '
          'experience delivers culture, adventure and relaxation in one '
          'seamless journey.',
      pricePkr: 240000,
      nights: 4,
      destination: 'Baku, Azerbaijan',
      inclusions: [
        'Return air tickets',
        'Visa processing assistance',
        '4 nights stay at Maris Hotel Baku',
        'Airport transfers (arrival & departure)',
        'Full-day Baku city tour',
        'Ateshgah Fire Temple excursion',
        'Yanar Dag (Burning Mountain) visit',
        'Comfortable transport & guided tours',
      ],
      exclusions: [
        'Breakfast and other meals (lunch & dinner)',
        'Personal expenses',
        'Tips & gratuities',
        'Optional tours / activities',
      ],
      itinerary: [
        'Day 1 — Arrival in Baku, check-in at Maris Hotel, Boulevard walk',
        'Day 2 — Full-day city tour: walled Icherisheher old city, Maiden '
            'Tower & the futuristic Flame Towers',
        'Day 3 — Ateshgah Fire Temple — the legendary temple of eternal '
            'flames, symbol of Azerbaijan\'s fire heritage',
        'Day 4 — Yanar Dag, the naturally burning mountain of the '
            'Absheron Peninsula, plus Nizami Street shopping',
        'Day 5 — Free morning, airport transfer and departure',
      ],
      faqs: [
        PackageFaq(
            question: 'Do Pakistani passport holders need a visa?',
            answer:
                'Yes — Azerbaijan issues an e-visa in about 3 working '
                'days. We handle the whole application; it is included '
                'in this package.'),
        PackageFaq(
            question: 'What is the best season for Baku?',
            answer:
                'April–June and September–October have the mildest '
                'weather. Summer is lively but warm; winter city lights '
                'are beautiful with cold Caspian winds.'),
        PackageFaq(
            question: 'Is this suitable for families?',
            answer:
                'Very — distances are short, the Boulevard and Old City '
                'are stroller-friendly, and we can add family rooms and '
                'halal dining recommendations.'),
      ],
      terms: _tourTerms,
      featured: true,
      imageUrl: BrandImages.wingSunset,
      galleryUrls: [
        BrandImages.bannerWing,
        BrandImages.parisDusk,
        BrandImages.mosqueBlueIstanbul,
      ],
    ),
    TravelPackage(
      id: '4-countries-tour',
      category: PackageCategory.tour,
      type: 'Signature Group Tour 2026',
      title: '4 Countries Tour',
      subtitle:
          'Sri Lanka · Thailand · Indonesia · Malaysia — group '
          'departure 15th May 2026 · per person, twin sharing',
      description:
          'Explore four stunning countries in one luxury journey. '
          'Beachfront Pattaya, Bangkok\'s temples and river, Kuala '
          'Lumpur\'s skyline, Jakarta\'s energy and a coastal Sri Lankan '
          'welcome — premium hotels, daily breakfast and guided tours '
          'throughout, in one signature group departure.',
      pricePkr: 475000,
      nights: 9,
      destination: 'Sri Lanka · Thailand · Indonesia · Malaysia',
      inclusions: [
        'Complete visa assistance (all 4 countries)',
        'International return airfare & all inter-country flights',
        'Premium hotels with daily breakfast',
        'Coral Island trip + Alcazar Show (Pattaya)',
        'Chao Phraya dinner cruise (Bangkok)',
        'Bangkok city tour',
        'Genting Highlands excursion & KL shopping tour',
        'Jakarta city tour',
        'All airport transfers',
      ],
      exclusions: [
        'Lunch and dinner',
        'Personal expenses',
        'Tips & gratuities',
        'Optional tours / activities',
      ],
      itinerary: [
        'Negombo, Sri Lanka (1 night) — coastal stay near Colombo, '
            'beachside seafood and warm Sri Lankan hospitality',
        'Pattaya, Thailand (2 nights) — beachfront relaxation, Coral '
            'Island trip and the famous Alcazar Show',
        'Bangkok, Thailand (2 nights) — city temples, markets and a '
            'Chao Phraya river dinner cruise',
        'Kuala Lumpur, Malaysia (3 nights) — Petronas Towers, Batu '
            'Caves, Genting Highlands and shopping districts',
        'Jakarta, Indonesia (1 night) — capital-city culture, iconic '
            'landmarks and vibrant local life',
      ],
      faqs: [
        PackageFaq(
            question: 'Which countries are covered?',
            answer:
                'Sri Lanka, Thailand, Indonesia and Malaysia — one '
                'signature routing with every visa, flight and hotel '
                'arranged by our team.'),
        PackageFaq(
            question: 'Are visas included?',
            answer:
                'Complete visa assistance for all four countries is '
                'included; our team prepares and lodges every file.'),
        PackageFaq(
            question: 'Is breakfast included?',
            answer:
                'Yes — daily breakfast is included at every hotel on '
                'this tour. Lunch and dinner are on your own.'),
      ],
      terms: _tourTerms,
      imageUrl: BrandImages.parisDusk,
      galleryUrls: [
        BrandImages.bannerParis,
        BrandImages.wingSunset,
        BrandImages.mosqueBlueIstanbul,
      ],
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
