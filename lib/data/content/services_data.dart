// Rate-card content for the Hotels / Air Tickets / Transport verticals.
// All figures are indicative "from" rates the owner refines via the admin
// panel later — every card carries a live-quote CTA.

class HotelRate {
  const HotelRate(this.city, this.name, this.distance, this.category,
      this.perNightPkr);
  final String city; // Makkah | Madinah
  final String name;
  final String distance;
  final String category; // Economy | Premium | 5-Star
  final int perNightPkr;
}

const hotelRates = <HotelRate>[
  HotelRate('Makkah', 'Al Kiswah Towers', '900m from Haram', 'Economy',
      9500),
  HotelRate('Makkah', 'Voco Makkah', '450m from Haram', 'Premium', 24000),
  HotelRate('Makkah', 'Swissôtel Al Maqam', '150m from Haram', '5-Star',
      52000),
  HotelRate('Makkah', 'Fairmont Clock Tower', 'Haram view', '5-Star',
      78000),
  HotelRate('Madinah', 'Manazil Al Madinah', '700m from Masjid an-Nabawi',
      'Economy', 8000),
  HotelRate('Madinah', 'Saja Al Madinah', '250m from Masjid an-Nabawi',
      'Premium', 21000),
  HotelRate('Madinah', 'Frontel Al Harithia', '100m from Masjid an-Nabawi',
      '5-Star', 43000),
  HotelRate('Madinah', 'The Oberoi Madinah', 'Steps from the Haram',
      '5-Star', 69000),
];

class FlightRoute {
  const FlightRoute(this.from, this.to, this.airlineHint, this.fromPkr,
      {this.tag});
  final String from;
  final String to;
  final String airlineHint;
  final int fromPkr;
  final String? tag; // e.g. 'UMRAH', 'POPULAR'
}

const flightRoutes = <FlightRoute>[
  FlightRoute('Lahore', 'Jeddah', 'Saudia · PIA · flynas', 118000,
      tag: 'UMRAH'),
  FlightRoute('Islamabad', 'Jeddah', 'Saudia · Serene', 112000,
      tag: 'UMRAH'),
  FlightRoute('Karachi', 'Jeddah', 'Saudia · PIA', 98000, tag: 'UMRAH'),
  FlightRoute('Lahore', 'Madinah', 'Saudia · flynas', 121000,
      tag: 'UMRAH'),
  FlightRoute('Lahore', 'Dubai', 'Emirates · flydubai', 62000,
      tag: 'POPULAR'),
  FlightRoute('Islamabad', 'Istanbul', 'Turkish Airlines', 145000),
  FlightRoute('Lahore', 'Baku', 'Azerbaijan Airlines', 89000,
      tag: 'POPULAR'),
  FlightRoute('Karachi', 'Kuala Lumpur', 'Malaysia Airlines', 132000),
  FlightRoute('Lahore', 'London', 'PIA · Qatar · Emirates', 245000),
];

class TransportOption {
  const TransportOption(this.vehicle, this.capacity, this.route,
      this.fromPkr, this.icon);
  final String vehicle;
  final String capacity;
  final String route;
  final int fromPkr;
  final String icon; // 'car' | 'suv' | 'van' | 'bus'
}

const transportOptions = <TransportOption>[
  TransportOption('Camry / Sonata', 'Up to 4', 'Jeddah Airport › Makkah',
      16000, 'car'),
  TransportOption('GMC Yukon', 'Up to 7', 'Jeddah Airport › Makkah',
      32000, 'suv'),
  TransportOption('Hyundai H1 / Staria', 'Up to 7',
      'Makkah \u203a Madinah', 38000, 'van'),
  TransportOption('Hiace / Coaster', 'Up to 22',
      'Group Ziyarat — Makkah & Madinah', 26000, 'bus'),
  TransportOption('GMC Yukon', 'Up to 7', 'Madinah \u203a Madinah Airport',
      14000, 'suv'),
  TransportOption('Camry / Sonata', 'Up to 4',
      'Full-day Taif excursion', 42000, 'car'),
];

/// Visa quick-rate strip for the rates section (service fees, indicative).
class VisaRate {
  const VisaRate(this.country, this.type, this.fromPkr, this.days);
  final String country;
  final String type;
  final int fromPkr;
  final String days;
}

const visaRates = <VisaRate>[
  VisaRate('Saudi Arabia', 'Umrah e-visa', 32000, '3–7 days'),
  VisaRate('UAE (Dubai)', '30-day visit', 28000, '3–5 days'),
  VisaRate('Azerbaijan', 'e-Visa', 9500, '3 days'),
  VisaRate('Turkey', 'e-Visa / sticker', 24000, '2–15 days'),
  VisaRate('Malaysia', 'e-Visa', 12500, '3–5 days'),
  VisaRate('Thailand', 'Tourist visa', 19500, '5–10 days'),
];
