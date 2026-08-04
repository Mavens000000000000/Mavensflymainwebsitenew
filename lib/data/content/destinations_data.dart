import '../../core/constants/brand_images.dart';
import 'content_models.dart';

/// Destination guide content — placeholder copy the owner refines via the
/// admin panel later.
const destinations = <Destination>[
  // ── Holy cities ────────────────────────────────────────────────────────
  Destination(
    slug: 'makkah',
    name: 'Makkah Al-Mukarramah',
    country: 'Saudi Arabia',
    region: 'holy-cities',
    tagline: 'The holiest city on Earth, home of the Kaaba',
    overview:
        'Makkah is the birthplace of the Prophet Muhammad ﷺ and the direction '
        'of prayer for two billion Muslims. Every year millions arrive for '
        'Umrah and Hajj, drawn to Masjid al-Haram and the Kaaba at its heart. '
        'Beyond the Haram, the city offers historic sites from the earliest '
        'days of Islam, modern hotels within walking distance of the mosque, '
        'and an atmosphere of devotion found nowhere else in the world.',
    highlights: [
      'Masjid al-Haram & the Holy Kaaba',
      'Safa and Marwa (the Sa\'i galleries)',
      'Jabal al-Noor & the Cave of Hira',
      'Jabal Thawr',
      'Mina, Muzdalifah and Arafat',
      'Makkah Clock Tower & museums',
    ],
    bestTime:
        'Year-round for Umrah; milder weather November–February. Ramadan is '
        'spiritually unmatched but extremely busy.',
    visaNote: 'Travel on an Umrah visa arranged with your package.',
    imageUrl: BrandImages.mosqueBlueDomes,
  ),
  Destination(
    slug: 'madinah',
    name: 'Madinah Al-Munawwarah',
    country: 'Saudi Arabia',
    region: 'holy-cities',
    tagline: 'The radiant city of the Prophet ﷺ',
    overview:
        'Madinah welcomed the Prophet Muhammad ﷺ at the Hijrah and became the '
        'first capital of Islam. Pilgrims visit Masjid an-Nabawi to pray in '
        'the Rawdah and give salam at the Prophet\'s ﷺ resting place. The '
        'city moves at a gentler pace than Makkah — wide courtyards, cool '
        'marble underfoot, and a peace that visitors describe for the rest '
        'of their lives.',
    highlights: [
      'Masjid an-Nabawi & the Green Dome',
      'The Rawdah ash-Sharifah',
      'Quba Mosque — the first mosque in Islam',
      'Mount Uhud & the martyrs\' cemetery',
      'Masjid al-Qiblatain',
      'Date farms and the famous Ajwa dates',
    ],
    bestTime:
        'Comfortable from November to March. Combine with Makkah in every '
        'Umrah itinerary.',
    visaNote: 'Included in your Umrah visa itinerary.',
    imageUrl: BrandImages.heroNabawi,
  ),
  Destination(
    slug: 'jeddah',
    imageUrl: BrandImages.jeddah,
    name: 'Jeddah',
    country: 'Saudi Arabia',
    region: 'middle-east',
    tagline: 'Gateway to the Holy Cities on the Red Sea',
    overview:
        'Most pilgrims meet Saudi Arabia first in Jeddah — but the city '
        'deserves more than a transit stop. The UNESCO-listed old town of '
        'Al-Balad hides coral-stone houses and centuries-old souqs, while '
        'the Corniche offers Red Sea views, the world\'s tallest fountain '
        'and family-friendly waterfronts.',
    highlights: [
      'Al-Balad historic district (UNESCO)',
      'Jeddah Corniche & King Fahd Fountain',
      'Floating Mosque (Al-Rahma)',
      'Red Sea diving and beaches',
      'Souq Al-Alawi',
    ],
    bestTime: 'October to April for pleasant sea breezes.',
    visaNote: 'Covered by Umrah or Saudi tourist visa.',
  ),
  Destination(
    slug: 'taif',
    imageUrl: BrandImages.taif,
    name: 'Taif',
    country: 'Saudi Arabia',
    region: 'middle-east',
    tagline: 'The city of roses in the mountains above Makkah',
    overview:
        'An hour from Makkah, Taif sits high in the Sarawat mountains — '
        'cool air, rose gardens and fruit orchards. It is a beloved summer '
        'escape and a meaningful stop for pilgrims following the footsteps '
        'of the Prophet ﷺ, who journeyed here seeking support for his '
        'message.',
    highlights: [
      'Al-Hada mountain road & cable car',
      'Taif rose farms and attar distilleries',
      'Shubra Palace',
      'Al-Rudaf Park',
      'Souq Okaz heritage market',
    ],
    bestTime: 'April to October, when the plains below are hottest.',
    visaNote: 'Easy add-on to any Umrah itinerary.',
  ),

  // ── Middle East & nearby ───────────────────────────────────────────────
  Destination(
    slug: 'dubai',
    name: 'Dubai',
    country: 'United Arab Emirates',
    region: 'middle-east',
    tagline: 'Superlatives in the desert — shopping, sky and sea',
    overview:
        'Dubai turned sand into spectacle: the world\'s tallest tower, '
        'man-made islands, indoor ski slopes and souks stacked with gold. '
        'It is a favorite for Pakistani families — short flight, easy visa '
        'processing, halal dining everywhere, and enough attractions to fill '
        'a week without repeating a day.',
    highlights: [
      'Burj Khalifa & Dubai Mall',
      'Desert safari with BBQ dinner',
      'Palm Jumeirah & Atlantis',
      'Gold and spice souks of Deira',
      'Global Village (seasonal)',
      'Jumeirah Mosque & beaches',
    ],
    bestTime: 'November to March; avoid the height of summer.',
    visaNote: 'UAE visit visa — we process it for you.',
    imageUrl: BrandImages.bannerSheikhZayed,
  ),
  Destination(
    slug: 'abu-dhabi',
    name: 'Abu Dhabi',
    country: 'United Arab Emirates',
    region: 'middle-east',
    tagline: 'Grand mosques, grand prix and island culture',
    overview:
        'The UAE\'s capital pairs the breathtaking Sheikh Zayed Grand '
        'Mosque — one of the most beautiful in the world — with Louvre Abu '
        'Dhabi, Ferrari World and calm corniche beaches. Quieter than '
        'Dubai, it rewards travelers who want culture with their comfort.',
    highlights: [
      'Sheikh Zayed Grand Mosque',
      'Louvre Abu Dhabi',
      'Ferrari World & Yas Island',
      'Qasr Al Watan palace',
      'Corniche beach promenade',
    ],
    bestTime: 'November to March.',
    visaNote: 'Same UAE visit visa as Dubai.',
    imageUrl: BrandImages.mosqueSheikhZayed,
  ),
  Destination(
    slug: 'istanbul',
    name: 'Istanbul',
    country: 'Turkey',
    region: 'middle-east',
    tagline: 'Two continents, a thousand minarets',
    overview:
        'Istanbul straddles Europe and Asia across the Bosphorus, layering '
        'Byzantine domes, Ottoman mosques and modern bazaars. For Muslim '
        'travelers it is deeply resonant — Hagia Sophia, Sultan Ahmed (the '
        'Blue Mosque) and relics of the Prophet ﷺ at Topkapi Palace — with '
        'legendary food at every corner.',
    highlights: [
      'Sultan Ahmed (Blue) Mosque & Hagia Sophia',
      'Topkapi Palace & sacred relics',
      'Bosphorus cruise between two continents',
      'Grand Bazaar & Spice Bazaar',
      'Süleymaniye Mosque at sunset',
    ],
    bestTime: 'April–June and September–November.',
    visaNote: 'Turkey e-visa/sticker visa — assistance available.',
    imageUrl: BrandImages.mosqueBlueIstanbul,
  ),
  Destination(
    slug: 'cappadocia',
    imageUrl: BrandImages.cappadocia,
    name: 'Cappadocia',
    country: 'Turkey',
    region: 'middle-east',
    tagline: 'Hot-air balloons over a fairy-tale valley',
    overview:
        'Cappadocia\'s volcanic valleys hide cave hotels, underground '
        'cities and rock churches — and at dawn, hundreds of hot-air '
        'balloons drift over it all. Pair it with Istanbul for the classic '
        'Turkey itinerary that fills every camera roll.',
    highlights: [
      'Sunrise hot-air balloon flight',
      'Göreme open-air museum',
      'Derinkuyu underground city',
      'Cave-hotel stays',
      'Red & Rose Valley hikes',
    ],
    bestTime: 'April to June, September to October for calm flight weather.',
    visaNote: 'Covered by the same Turkey visa.',
  ),
  Destination(
    slug: 'baku',
    name: 'Baku',
    country: 'Azerbaijan',
    region: 'middle-east',
    tagline: 'The Land of Fire\'s windswept capital',
    overview:
        'Baku mixes a medieval walled old city with flame-shaped glass '
        'towers on the Caspian shore. Visas are quick, flights are short, '
        'and the lari-to-rupee math is friendly — which is why it has '
        'become Pakistan\'s favorite new getaway. Mud volcanoes, burning '
        'hillsides and Gobustan\'s ancient rock art wait just outside town.',
    highlights: [
      'Icherisheher — the walled Old City',
      'Flame Towers & Caspian Boulevard',
      'Gobustan rock art & mud volcanoes',
      'Ateshgah Fire Temple & Yanar Dag',
      'Heydar Aliyev Center architecture',
    ],
    bestTime: 'April to June and September to October.',
    visaNote: 'Azerbaijan e-visa in ~3 working days — we arrange it.',
    imageUrl: BrandImages.wingSunset,
  ),
  Destination(
    slug: 'doha',
    imageUrl: BrandImages.doha,
    name: 'Doha',
    country: 'Qatar',
    region: 'middle-east',
    tagline: 'Museums, souqs and skyline on the Gulf',
    overview:
        'Post-World-Cup Doha gleams: the Museum of Islamic Art holds one '
        'of the finest collections anywhere, Souq Waqif keeps the old '
        'trading spirit alive, and the Corniche curves beneath a striking '
        'skyline. Compact, safe and easy — ideal for a stopover or a '
        'long weekend.',
    highlights: [
      'Museum of Islamic Art',
      'Souq Waqif & falcon souq',
      'Katara Cultural Village',
      'The Pearl island',
      'Desert trip to the Inland Sea',
    ],
    bestTime: 'November to March.',
    visaNote: 'Hayya/visit visa options — ask our team.',
  ),
  Destination(
    slug: 'cairo',
    imageUrl: BrandImages.cairo,
    name: 'Cairo',
    country: 'Egypt',
    region: 'middle-east',
    tagline: 'Pyramids, the Nile and a thousand years of Al-Azhar',
    overview:
        'Cairo is overwhelming in the best way: the last surviving Wonder '
        'of the Ancient World at Giza, the treasures of Tutankhamun, and '
        'Islamic Cairo\'s minarets around Al-Azhar — a millennium-old '
        'center of learning. Sail the Nile at sunset and the chaos melts '
        'into magic.',
    highlights: [
      'Pyramids of Giza & the Sphinx',
      'Grand Egyptian Museum',
      'Al-Azhar Mosque & Khan el-Khalili',
      'Nile felucca ride',
      'Saladin Citadel',
    ],
    bestTime: 'October to April.',
    visaNote: 'Egypt visa assistance available.',
  ),

  // ── Asia ───────────────────────────────────────────────────────────────
  Destination(
    slug: 'kuala-lumpur',
    imageUrl: BrandImages.kualaLumpur,
    name: 'Kuala Lumpur',
    country: 'Malaysia',
    region: 'asia',
    tagline: 'Twin towers, street food and easy halal travel',
    overview:
        'Malaysia\'s capital is tailor-made for Muslim travelers: halal '
        'food courts under the Petronas Towers, mosques beside mega-malls, '
        'and rainforest within the city limits. English is everywhere and '
        'the e-visa is straightforward — a stress-free first taste of '
        'Southeast Asia.',
    highlights: [
      'Petronas Twin Towers & KLCC Park',
      'Batu Caves',
      'Masjid Negara & Masjid Jamek',
      'Bukit Bintang food streets',
      'Genting Highlands day trip',
    ],
    bestTime: 'Year-round; slightly drier March to September.',
    visaNote: 'Malaysia e-visa — quick processing.',
  ),
  Destination(
    slug: 'langkawi',
    imageUrl: BrandImages.langkawi,
    name: 'Langkawi',
    country: 'Malaysia',
    region: 'asia',
    tagline: 'Ninety-nine islands of beaches and rainforest',
    overview:
        'Langkawi is Malaysia\'s island playground — duty-free, ringed by '
        'jade water, and threaded with mangroves you can explore by boat. '
        'Ride the SkyCab above the rainforest, walk the curved Sky Bridge, '
        'and end each day with a Cenang Beach sunset.',
    highlights: [
      'Langkawi SkyCab & Sky Bridge',
      'Pantai Cenang beach',
      'Kilim Geoforest mangrove cruise',
      'Island-hopping boat tours',
      'Duty-free shopping',
    ],
    bestTime: 'November to April for the driest beach days.',
    visaNote: 'Same Malaysia e-visa.',
  ),
  Destination(
    slug: 'bangkok',
    imageUrl: BrandImages.bangkok,
    name: 'Bangkok',
    country: 'Thailand',
    region: 'asia',
    tagline: 'Golden temples and floating markets',
    overview:
        'Bangkok never idles: river taxis weave past golden stupas, '
        'markets float, and food stalls earn Michelin stars. Halal dining '
        'is easy to find around Sukhumvit and Pratunam, and shopping runs '
        'from luxury malls to the 15,000 stalls of Chatuchak.',
    highlights: [
      'Grand Palace & Wat Arun',
      'Chao Phraya river cruise',
      'Chatuchak weekend market',
      'Floating markets day trip',
      'Pratunam & Siam shopping',
    ],
    bestTime: 'November to February — cool and dry.',
    visaNote: 'Thailand tourist visa / visa-on-arrival guidance provided.',
  ),
  Destination(
    slug: 'phuket',
    imageUrl: BrandImages.phuket,
    name: 'Phuket',
    country: 'Thailand',
    region: 'asia',
    tagline: 'The Andaman\'s island of limestone and lagoons',
    overview:
        'Phuket launches you into the Andaman Sea — Phi Phi\'s cliffs, '
        'Phang Nga Bay\'s sea caves, and beaches for every mood from lively '
        'Patong to serene Kata Noi. A significant local Muslim community '
        'means halal food is never far.',
    highlights: [
      'Phi Phi Islands speedboat trip',
      'Phang Nga Bay & James Bond Island',
      'Big Buddha viewpoint',
      'Old Phuket Town shophouses',
      'Kata & Karon beaches',
    ],
    bestTime: 'November to April, before the monsoon.',
    visaNote: 'Same Thailand visa guidance.',
  ),
  Destination(
    slug: 'maldives',
    imageUrl: BrandImages.maldives,
    name: 'Maldives',
    country: 'Maldives',
    region: 'asia',
    tagline: 'Overwater villas in a turquoise infinity',
    overview:
        'A thousand coral islands scattered across the equator — the '
        'Maldives is the honeymoon standard for a reason. As a Muslim '
        'country it offers effortless halal dining, and visas are free on '
        'arrival for Pakistanis. Choose a resort island for seclusion or '
        'a local island for budget-friendly paradise.',
    highlights: [
      'Overwater villa sunrises',
      'Snorkeling with mantas and turtles',
      'Sandbank picnics',
      'Bioluminescent beaches',
      'Seaplane transfers over the atolls',
    ],
    bestTime: 'November to April (dry season).',
    visaNote: 'Free 30-day visa on arrival for Pakistani passports.',
  ),
  Destination(
    slug: 'singapore',
    imageUrl: BrandImages.singapore,
    name: 'Singapore',
    country: 'Singapore',
    region: 'asia',
    tagline: 'The garden city that works like clockwork',
    overview:
        'Singapore packs futuristic gardens, a rainforest zoo, and some of '
        'Asia\'s best halal-certified food into an island you can cross in '
        'an hour. It is clean, safe and dazzling at night — Gardens by the '
        'Bay\'s light show alone is worth the trip.',
    highlights: [
      'Gardens by the Bay & Supertree show',
      'Marina Bay Sands SkyPark',
      'Sentosa Island & Universal Studios',
      'Sultan Mosque & Kampong Glam',
      'Hawker centres with halal stalls',
    ],
    bestTime: 'Year-round; February to April is driest.',
    visaNote: 'Singapore visa via authorized agents — we assist.',
  ),

  // ── Europe ─────────────────────────────────────────────────────────────
  Destination(
    slug: 'paris',
    name: 'Paris',
    country: 'France',
    region: 'europe',
    tagline: 'The city of light, art and riverside evenings',
    overview:
        'Paris rewards every kind of traveler: world-class museums, café '
        'terraces, Seine-side walks and the Eiffel Tower sparkling on the '
        'hour after dark. The Grande Mosquée de Paris offers a beautiful '
        'moment of calm, and halal dining thrives across the city.',
    highlights: [
      'Eiffel Tower & Trocadéro views',
      'Louvre Museum',
      'Seine river cruise',
      'Montmartre & Sacré-Cœur',
      'Grande Mosquée de Paris',
      'Day trip to Versailles',
    ],
    bestTime: 'April to June, September to October.',
    visaNote: 'Schengen visa — full file preparation with our team.',
    imageUrl: BrandImages.parisDusk,
  ),
  Destination(
    slug: 'london',
    imageUrl: BrandImages.london,
    name: 'London',
    country: 'United Kingdom',
    region: 'europe',
    tagline: 'Royal landmarks and world cultures on the Thames',
    overview:
        'London feels familiar before you land — Big Ben, red buses, '
        'Premier League weekends — yet still surprises: free world-class '
        'museums, Borough Market\'s food stalls, and one of Europe\'s '
        'largest Muslim communities, which means halal options everywhere '
        'from Whitechapel to Edgware Road.',
    highlights: [
      'Big Ben & Westminster',
      'Tower of London & Tower Bridge',
      'British Museum (free entry)',
      'London Eye river views',
      'Oxford Street & Harrods',
      'East London Mosque district',
    ],
    bestTime: 'May to September for the longest days.',
    visaNote: 'UK visit visa — strong file preparation is key; we help.',
  ),
  Destination(
    slug: 'switzerland',
    imageUrl: BrandImages.switzerland,
    name: 'Switzerland',
    country: 'Switzerland',
    region: 'europe',
    tagline: 'Alps, lakes and trains through postcard country',
    overview:
        'Switzerland is the Europe of imagination: mirror lakes beneath '
        'snow peaks, trains that glide through meadows, and villages where '
        'every window box blooms. Interlaken and Lucerne anchor the classic '
        'route, with Jungfraujoch — the Top of Europe — as the crown.',
    highlights: [
      'Jungfraujoch — Top of Europe',
      'Interlaken between two lakes',
      'Lucerne\'s Chapel Bridge',
      'Mt. Titlis rotating cable car',
      'Zurich & Geneva lakefronts',
    ],
    bestTime: 'June to September for hiking; December to March for snow.',
    visaNote: 'Schengen visa covers Switzerland.',
  ),
];

List<Destination> destinationsByRegion(String region) =>
    destinations.where((d) => d.region == region).toList(growable: false);

Destination? destinationBySlug(String slug) {
  for (final d in destinations) {
    if (d.slug == slug) return d;
  }
  return null;
}
