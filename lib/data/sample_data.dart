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
      exclusions: [
        'Lunch and dinner',
        'Entry tickets not listed in the itinerary',
        'Personal shopping and expenses',
        'Travel insurance (available on request)',
      ],
      itinerary: [
        'Day 1 — Arrival in Baku, check-in and Boulevard evening walk',
        'Day 2 — Old City (Icherisheher), Maiden Tower & Flame Towers',
        'Day 3 — Gobustan rock art, mud volcanoes & Fire Temple',
        'Day 4 — Shopping at Nizami Street, Heydar Aliyev Center',
        'Day 5 — Free morning, departure',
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
      exclusions: [
        'Schengen visa fee (paid to embassy)',
        'Lunch and dinner',
        'Optional excursions and shows',
        'Personal shopping and expenses',
      ],
      itinerary: [
        'Days 1–3 — Country one: arrival, city tour, local experiences',
        'Days 4–6 — Country two: historic old town & museums',
        'Days 7–9 — Country three: scenic countryside excursion',
        'Days 10–12 — Country four: shopping, farewell dinner, departure',
      ],
      faqs: [
        PackageFaq(
            question: 'Which countries are covered?',
            answer:
                'The classic routing covers four Schengen countries — '
                'the exact list is confirmed in your written quote based '
                'on season and visa appointments.'),
        PackageFaq(
            question: 'How strong does my travel history need to be?',
            answer:
                'Schengen approval is easier with previous international '
                'travel, but our visa team assesses every profile '
                'individually and prepares the strongest possible file.'),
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
