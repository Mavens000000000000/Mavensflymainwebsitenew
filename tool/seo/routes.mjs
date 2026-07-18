// SEO route manifest — single source of truth for prerendered meta, content,
// structured data and the sitemap. Mirrors the app's Dart content
// (lib/data/content/*, lib/data/sample_data.dart); update both when data changes.

export const BASE = 'https://mavensflytravel.com';
export const TODAY = '2026-07-19';

const BRAND = 'MavensFly Travel & Tours';
const WHATSAPP = '+92 325 7359610';

// ---------------------------------------------------------------- packages
const packages = [
  {
    id: 'umrah-economy-15', title: 'Economy Umrah Package', days: 15, nights: 14, price: 285000,
    subtitle: 'Comfortable and affordable pilgrimage for families',
    detail: '15 days / 14 nights in Makkah and Madinah with visa processing, return airfare from Pakistan, hotel accommodation, airport transfers and guided Ziyarat. Our most popular package for families and first-time pilgrims.',
    type: 'umrah',
  },
  {
    id: 'umrah-executive-10', title: 'Executive Umrah Package', days: 10, nights: 9, price: 425000,
    subtitle: 'Closer hotels, shorter stay, premium comfort',
    detail: '10 days / 9 nights with hotels closer to Haram, visa, return airfare, private transfers and guided Ziyarat — premium comfort on a working-family schedule.',
    type: 'umrah',
  },
  {
    id: 'umrah-vip-7', title: 'VIP Umrah Package', days: 8, nights: 7, price: 695000,
    subtitle: 'Five-star Haram-view stay for the ultimate experience',
    detail: '7 nights in five-star Haram-view hotels with VIP transfers, visa, return airfare and a dedicated coordinator throughout your pilgrimage.',
    type: 'umrah',
  },
  {
    id: 'baku-tour', title: 'Baku Azerbaijan Tour', days: 6, nights: 5, price: 185000,
    subtitle: 'The Land of Fire — city lights, old town & Caspian shores',
    detail: '5 nights in Baku including ASAN e-visa (3 working days), return airfare, hotel, daily breakfast and guided tours of the Old City, Flame Towers, Gobustan and the Caspian corniche. Azerbaijan is one of the easiest visas for Pakistani travelers.',
    type: 'tour',
  },
  {
    id: '4-countries-tour', title: '4 Countries Europe Tour', days: 12, nights: 11, price: 565000,
    subtitle: 'One journey, four unforgettable destinations',
    detail: '11 nights across four countries in one itinerary with visa guidance, flights, hotels and guided sightseeing — our signature multi-country group tour from Pakistan.',
    type: 'tour',
  },
];

// ---------------------------------------------------------------- visas
// Condensed from lib/data/content/visa_countries_data.dart
const visas = [
  { slug: 'saudi-arabia-umrah', country: 'Saudi Arabia (Umrah)', visaType: 'Umrah e-visa', processing: '3–7 working days', stay: 'Up to 90 days',
    overview: 'The Umrah visa is processed electronically through licensed operators. As a registered travel company we file your Nusuk application, handle approvals and deliver your e-visa — individually or for whole family groups. Umrah visas are included in all our Umrah packages.',
    reqs: ['Passport valid for at least 6 months', 'Recent white-background photograph', 'CNIC copy', 'Polio vaccination certificate (as applicable)', 'For women under 45: mahram details per current policy'] },
  { slug: 'turkey', country: 'Turkey', visaType: 'e-Visa / sticker visa', processing: 'e-Visa 2–4 days; sticker visa 10–15 working days', stay: 'Up to 30 days (single entry)',
    overview: 'Pakistani passport holders with a valid US/UK/Schengen visa or residence can obtain the Turkey e-visa quickly; otherwise a sticker visa is filed through the application center. We prepare your file to meet current requirements and book your appointment.',
    reqs: ['Passport valid 6+ months with blank pages', 'Biometric photographs', 'Bank statement (last 6 months)', 'Employment/business proof', 'Hotel bookings & return tickets'] },
  { slug: 'azerbaijan', country: 'Azerbaijan', visaType: 'ASAN e-Visa', processing: '3 working days (standard) / 3 hours (urgent)', stay: 'Up to 30 days',
    overview: 'Azerbaijan’s ASAN e-visa is one of the easiest for Pakistani travelers — fully online, fast and reliable. It is included free with our Baku tour packages.',
    reqs: ['Passport scan (valid 6+ months)', 'Photograph', 'Basic personal details form'] },
  { slug: 'uae', country: 'United Arab Emirates (Dubai)', visaType: 'Visit visa (30/60 day)', processing: '3–5 working days', stay: '30 or 60 days',
    overview: 'UAE visit visas for Dubai and Abu Dhabi are processed online through sponsors. We handle the application end-to-end, including Ok-to-Board where airlines require it.',
    reqs: ['Passport copy (valid 6+ months)', 'Photograph (white background)', 'CNIC copy', 'Confirmed return ticket (we can arrange)'] },
  { slug: 'malaysia', country: 'Malaysia', visaType: 'e-Visa', processing: '3–5 working days', stay: 'Up to 30 days',
    overview: 'Malaysia’s e-visa for Pakistani nationals is applied online with straightforward requirements — a favorite first long-haul trip for families.',
    reqs: ['Passport scan with 6+ months validity', 'Photograph', 'Confirmed return flight booking', 'Hotel reservation', 'Bank statement'] },
  { slug: 'thailand', country: 'Thailand', visaType: 'Tourist visa / e-visa', processing: '5–10 working days', stay: 'Up to 60 days',
    overview: 'Thailand’s tourist visa is filed through the e-visa portal with biometric submission where required. We prepare the financial and itinerary documents that approvals hinge on.',
    reqs: ['Passport valid 6+ months', 'Photographs', 'Bank statement & maintenance letter', 'Employment proof / NTN', 'Flight and hotel reservations'] },
  { slug: 'singapore', country: 'Singapore', visaType: 'Visit visa', processing: '5–7 working days', stay: 'Up to 30 days',
    overview: 'Singapore visit visas are filed through authorized agents. We prepare and submit your complete file with the supporting documents approvals depend on.',
    reqs: ['Passport valid 6+ months', 'Photographs', 'Bank statement', 'Employment proof', 'Travel itinerary'] },
  { slug: 'indonesia', country: 'Indonesia (Bali)', visaType: 'e-VoA / B211 visit visa', processing: 'e-VoA instant–2 days; B211 5–7 days', stay: '30 days (extendable)',
    overview: 'Indonesia offers Pakistani travelers an electronic visa-on-arrival for Bali and Jakarta and the B211 visit visa for longer stays. We advise the right route and file it.',
    reqs: ['Passport valid 6+ months', 'Photograph', 'Return ticket', 'Proof of funds'] },
  { slug: 'qatar', country: 'Qatar', visaType: 'Visit visa (Hayya)', processing: '3–7 working days', stay: 'Up to 30 days',
    overview: 'Qatar visit visas are processed through the Hayya platform with hotel sponsorship. We arrange compliant bookings and file your application.',
    reqs: ['Passport valid 6+ months', 'Photograph', 'Confirmed hotel booking', 'Return ticket'] },
  { slug: 'egypt', country: 'Egypt', visaType: 'Tourist visa', processing: '10–15 working days', stay: 'Up to 30 days',
    overview: 'Egypt tourist visas for Pakistani passport holders are filed through the embassy with documented itineraries. We prepare the file and appointments.',
    reqs: ['Passport valid 6+ months', 'Photographs', 'Bank statement', 'Employment proof', 'Flight & hotel reservations'] },
  { slug: 'schengen', country: 'Schengen (Europe)', visaType: 'Short-stay tourist visa (Type C)', processing: '15–45 calendar days', stay: 'Up to 90 days in 180',
    overview: 'Schengen files succeed on documentation: consistent bank statements, employment proof, insurance, and a credible itinerary. We build your file properly the first time and book your VFS appointment.',
    reqs: ['Passport valid 3+ months beyond return', 'Biometric photographs', '6-month bank statement', 'Employment/business documents', 'Travel insurance (€30,000)', 'Confirmed itinerary & bookings'] },
  { slug: 'united-kingdom', country: 'United Kingdom', visaType: 'Standard Visitor visa', processing: '3–6 weeks (priority options exist)', stay: 'Up to 6 months',
    overview: 'UK visitor visas for Pakistanis hinge on financial history and ties to Pakistan. We structure your application and supporting evidence to present them clearly.',
    reqs: ['Passport valid for the whole trip', '6-month bank statement', 'Employment/business proof', 'Accommodation & itinerary details', 'Previous travel history'] },
  { slug: 'united-states', country: 'United States', visaType: 'B1/B2 visitor visa', processing: 'Interview wait varies; plan months ahead', stay: 'Typically 6 months per entry',
    overview: 'US B1/B2 visas require a DS-160, fee payment and an embassy interview. We prepare your documentation and coach you for the interview honestly — no false promises.',
    reqs: ['Valid passport', 'DS-160 confirmation', 'Fee receipt', 'Financial & employment evidence', 'Ties-to-Pakistan evidence'] },
  { slug: 'canada', country: 'Canada', visaType: 'Visitor visa (TRV)', processing: 'Several weeks–months; biometrics required', stay: 'Up to 6 months',
    overview: 'Canada visitor visas are filed online with biometrics at VFS. Strong financials and purpose-of-visit evidence decide outcomes; we build the file accordingly.',
    reqs: ['Passport', 'Digital photograph', 'Proof of funds', 'Employment/business documents', 'Invitation letter (if visiting family)'] },
  { slug: 'china', country: 'China', visaType: 'L tourist visa', processing: '5–10 working days', stay: '30 days (single/double entry)',
    overview: 'China tourist visas are filed through the visa center with itinerary and hotel evidence. We handle forms, appointments and document checks.',
    reqs: ['Passport valid 6+ months', 'Photographs', 'Flight & hotel bookings', 'Bank statement', 'Employment proof'] },
];

// ------------------------------------------------------------ destinations
const destinations = [
  { slug: 'makkah', name: 'Makkah Al-Mukarramah', tagline: 'The holiest city on Earth, home of the Kaaba', extra: 'Every MavensFly Umrah package stays in Makkah within reach of Masjid al-Haram.' },
  { slug: 'madinah', name: 'Madinah Al-Munawwarah', tagline: 'The radiant city of the Prophet صلى الله عليه وسلم', extra: 'Our packages include Madinah hotel nights and guided Ziyarat of Masjid Quba, Uhud and Masjid al-Qiblatain.' },
  { slug: 'jeddah', name: 'Jeddah', tagline: 'Gateway to the Holy Cities on the Red Sea', extra: 'Most Umrah flights from Pakistan land in Jeddah; transfers to Makkah take about an hour.' },
  { slug: 'taif', name: 'Taif', tagline: 'The city of roses in the mountains above Makkah', extra: 'A popular day trip on longer Umrah stays.' },
  { slug: 'dubai', name: 'Dubai', tagline: 'Superlatives in the desert — shopping, sky and sea', extra: 'UAE visit visas process in 3–5 working days for Pakistani travelers.' },
  { slug: 'abu-dhabi', name: 'Abu Dhabi', tagline: 'Grand mosques, grand prix and island culture', extra: 'Combine with Dubai on one UAE visit visa.' },
  { slug: 'istanbul', name: 'Istanbul', tagline: 'Two continents, a thousand minarets', extra: 'Turkey tour packages and e-visa/sticker visa assistance available from all Pakistani cities.' },
  { slug: 'cappadocia', name: 'Cappadocia', tagline: 'Hot-air balloons over a fairy-tale valley', extra: 'Best combined with Istanbul on a 7–10 day Turkey itinerary.' },
  { slug: 'baku', name: 'Baku', tagline: 'The Land of Fire’s windswept capital', extra: 'Our 5-night Baku tour from PKR 185,000 includes the easy ASAN e-visa (3 working days).' },
  { slug: 'doha', name: 'Doha', tagline: 'Museums, souqs and skyline on the Gulf', extra: 'Qatar visit visas process in 3–7 working days via the Hayya platform.' },
  { slug: 'cairo', name: 'Cairo', tagline: 'Pyramids, the Nile and a thousand years of Al-Azhar', extra: 'Egypt tourist visas take 10–15 working days for Pakistani passports.' },
  { slug: 'kuala-lumpur', name: 'Kuala Lumpur', tagline: 'Twin towers, street food and easy halal travel', extra: 'Malaysia e-visas process in 3–5 working days — a favorite family destination.' },
  { slug: 'langkawi', name: 'Langkawi', tagline: 'Ninety-nine islands of beaches and rainforest', extra: 'Combine with Kuala Lumpur on one Malaysia e-visa.' },
  { slug: 'bangkok', name: 'Bangkok', tagline: 'Golden temples and floating markets', extra: 'Thailand tourist visas take 5–10 working days with proper financial documents.' },
  { slug: 'phuket', name: 'Phuket', tagline: 'The Andaman’s island of limestone and lagoons', extra: 'Popular honeymoon add-on to Bangkok itineraries.' },
  { slug: 'maldives', name: 'Maldives', tagline: 'Overwater villas in a turquoise infinity', extra: 'Visa-free on arrival for Pakistani passport holders — the easiest luxury honeymoon from Pakistan.' },
  { slug: 'singapore', name: 'Singapore', tagline: 'The garden city that works like clockwork', extra: 'Visit visas are filed through authorized agents like MavensFly in 5–7 working days.' },
  { slug: 'paris', name: 'Paris', tagline: 'The city of light, art and riverside evenings', extra: 'Reached on a Schengen visa — we build application files that meet embassy standards.' },
  { slug: 'london', name: 'London', tagline: 'Royal landmarks and world cultures on the Thames', extra: 'UK visitor visas take 3–6 weeks; strong documentation matters most.' },
  { slug: 'switzerland', name: 'Switzerland', tagline: 'Alps, lakes and trains through postcard country', extra: 'Part of the Schengen area — one visa covers 27 countries.' },
];

// ---------------------------------------------------------------- guides
const guides = [
  { slug: 'how-to-perform-umrah', title: 'How to Perform Umrah — Step by Step', tagline: 'The four pillars of Umrah explained simply',
    summary: 'Umrah has four essential steps: (1) Ihram — assumed before the Miqat with ghusl, the two white garments for men, two rakats and the intention “Labbayk Allahumma Umrah”; (2) Tawaf — seven counter-clockwise circuits of the Kaaba starting at the Black Stone; (3) Sa’i — seven lengths between Safa and Marwah after two rakats at Maqam Ibrahim and Zamzam; (4) Halq or Taqsir — shaving or trimming the hair, which lifts the restrictions of Ihram.' },
  { slug: 'ihram-guide', title: 'Ihram: Rules, Miqat Points & Common Mistakes', tagline: 'Enter the sacred state with confidence',
    summary: 'Ihram begins with niyyah and talbiyah at the Miqat — flights from Pakistan usually cross Yalamlam or Qarn al-Manazil, so most pilgrims assume Ihram at the airport or on board. Restrictions include perfume, cutting hair or nails, and for men sewn fitted clothing and covering the head. The most common mistake is passing the Miqat without intention, which requires a damm.' },
  { slug: 'ziyarat-makkah', title: 'Ziyarat in Makkah: Places to Visit', tagline: 'Walk where revelation began',
    summary: 'Key Ziyarat sites in Makkah: Jabal al-Noor and the Cave of Hira (a steep 45–90 minute climb, best at dawn), Jabal Thawr, the plains of Mina, Muzdalifah and Arafat, Masjid Aisha at Taneem (the nearest Miqat for a repeat Umrah), and Jannat al-Mualla cemetery.' },
  { slug: 'ziyarat-madinah', title: 'Ziyarat in Madinah: Places to Visit', tagline: 'The city that loved the Prophet صلى الله عليه وسلم',
    summary: 'Essential Madinah Ziyarat: Masjid Quba (praying two rakats there after purifying at home earns the reward of an Umrah), Mount Uhud and the martyrs’ cemetery, Masjid al-Qiblatain where the qiblah changed mid-prayer, and Jannat al-Baqi. MavensFly packages include guided Ziyarat with historical narration.' },
  { slug: 'umrah-packing-checklist', title: 'Umrah Packing Checklist', tagline: 'Everything to pack for Makkah and Madinah',
    summary: 'Pack Ihram garments (two sets for men), unscented toiletries, comfortable walking shoes, a small drawstring bag for tawaf, universal adapter, medicines with prescriptions, and copies of passport, visa and vaccination records. Makkah is hot year-round; Madinah evenings can be cool in winter.' },
  { slug: 'umrah-with-family', title: 'Umrah with Family: Children & Elders', tagline: 'A calm pilgrimage with your whole family',
    summary: 'Family Umrah works best with hotels close to Haram, wheelchair booking through the hotel or Haramain apps for elders, off-peak timing for tawaf with children, and a 12–15 day duration. Our Economy 15-day package is designed for families.' },
  { slug: 'best-time-for-umrah', title: 'Best Time for Umrah: Month by Month', tagline: 'Weather, crowds and prices through the year',
    summary: 'Ramadan carries the greatest reward and the highest prices and crowds. For lower costs and mild weather, the weeks after Hajj (Muharram–Safar) and Pakistani winter (November–January) are ideal. Summer offers the lowest package prices but 40°C+ heat in Makkah.' },
  { slug: 'first-international-trip', title: 'Your First International Trip from Pakistan', tagline: 'Passports, visas and airports without stress',
    summary: 'First-time travelers need a machine-readable passport valid 6+ months, the right visa filed early, and airport basics: arrive 3 hours before international departures, keep documents in hand luggage, and declare currency over the legal limit. Easy first destinations for Pakistani passports: Azerbaijan, Malaysia, Thailand and the UAE.' },
  { slug: 'halal-travel-tips', title: 'Halal Travel Tips for Pakistani Families', tagline: 'Halal food, prayer and family comfort abroad',
    summary: 'Baku, Istanbul, Kuala Lumpur and Doha are the easiest halal-friendly cities from Pakistan — abundant halal food, mosques in walking distance and family norms close to home. Use prayer-time apps, book hotels near city-center mosques, and confirm halal breakfast when reserving.' },
  { slug: 'travel-insurance-why', title: 'Why Travel Insurance Matters', tagline: 'Small cost, huge protection',
    summary: 'Schengen visas require €30,000 medical coverage by law, and most other embassies expect insurance in the file. Beyond visas, it covers emergency treatment, trip cancellation and lost baggage — typically for under 1% of your trip cost.' },
];

// ------------------------------------------------------------ helpers
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const money = (n) => 'PKR ' + n.toLocaleString('en-PK');

const NAV =
  `<nav><a href="/">Home</a> · <a href="/umrah-packages">Umrah Packages</a> · ` +
  `<a href="/umrah-visa-assistance">Umrah Visa</a> · <a href="/tours">Tours</a> · ` +
  `<a href="/visas">Visas</a> · <a href="/destinations">Destinations</a> · ` +
  `<a href="/guides">Guides</a> · <a href="/contact">Contact</a></nav>`;

const CONTACT_P = `<p>Talk to a travel consultant on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> — ${BRAND}, serving all cities of Pakistan. <em>Where Devotion Meets Destination.</em></p>`;

function breadcrumbs(items) {
  return {
    '@context': 'https://schema.org', '@type': 'BreadcrumbList',
    itemListElement: items.map(([name, url], i) => ({
      '@type': 'ListItem', position: i + 1, name, item: BASE + url,
    })),
  };
}

function faqSchema(faqs) {
  return {
    '@context': 'https://schema.org', '@type': 'FAQPage',
    mainEntity: faqs.map(([q, a]) => ({
      '@type': 'Question', name: q,
      acceptedAnswer: { '@type': 'Answer', text: a },
    })),
  };
}

function faqHtml(faqs) {
  return '<h2>Frequently asked questions</h2>' +
    faqs.map(([q, a]) => `<h3>${esc(q)}</h3><p>${esc(a)}</p>`).join('');
}

function productSchema(p) {
  return {
    '@context': 'https://schema.org', '@type': 'Product',
    name: p.title, description: p.detail,
    brand: { '@type': 'Brand', name: 'MavensFly' },
    offers: {
      '@type': 'Offer', url: `${BASE}/package/${p.id}`,
      price: String(p.price), priceCurrency: 'PKR',
      availability: 'https://schema.org/InStock',
      seller: { '@id': `${BASE}/#agency` },
    },
  };
}

const pkgTable =
  '<table><tr><th>Package</th><th>Duration</th><th>Price per person</th></tr>' +
  packages.map((p) =>
    `<tr><td><a href="/package/${p.id}">${esc(p.title)}</a></td>` +
    `<td>${p.days} days / ${p.nights} nights</td><td>from ${money(p.price)}</td></tr>`).join('') +
  '</table><p>Prices are indicative per person and vary with travel dates, hotel category and group size. Current rates are always confirmed before booking.</p>';

// ------------------------------------------------------------ route list
export const routes = [];

// -- Home
routes.push({
  path: '/',
  title: 'Umrah Packages from Pakistan 2026 | MavensFly Travel & Tours',
  desc: 'Umrah packages from Pakistan with prices — economy to VIP, 7 to 21 days, from Lahore, Karachi & Islamabad. Turkey, Dubai & Schengen visas, Baku tours. WhatsApp +92 325 7359610.',
  h1: 'Umrah Packages, Tours & Visa Assistance from Pakistan',
  body:
    `<p>${BRAND} is a licensed Pakistani travel agency for Umrah packages, Umrah visa processing, international tours and visit visas. Pakistan sends about 2 million pilgrims for Umrah every year — we make the journey simple with transparent pricing, WhatsApp support and online or bank-transfer payment.</p>` +
    '<h2>Current packages and prices</h2>' + pkgTable +
    '<h2>Our services</h2><ul>' +
    '<li><a href="/umrah-packages">Umrah packages</a> — economy to VIP, all durations, departures from every major Pakistani city</li>' +
    '<li><a href="/umrah-visa-assistance">Umrah visa assistance</a> — Nusuk e-visa processing in 3–7 working days</li>' +
    '<li><a href="/tours">International tours</a> — Baku from PKR 185,000, multi-country group tours</li>' +
    '<li><a href="/visas">Visit visa assistance</a> — Turkey, UAE/Dubai, UK, Schengen, Malaysia, Thailand and 15+ countries</li>' +
    '<li><a href="/hotels">Hotels</a>, <a href="/flights">flights</a> and <a href="/transport">transport</a> arrangements</li></ul>' +
    faqHtml([
      ['How much does an Umrah package cost from Pakistan in 2026?', 'MavensFly Umrah packages currently range from PKR 285,000 (15-day economy) to PKR 695,000 (VIP with Haram-view five-star hotels) per person, including visa, return airfare, hotels and transfers. Ramadan departures cost more due to demand.'],
      ['Which cities do you serve?', 'All of Pakistan — Lahore, Karachi, Islamabad, Faisalabad, Multan, Peshawar, Sialkot and every other city. Consultation and booking happen online and on WhatsApp.'],
      ['How do I book?', 'Message us on WhatsApp at ' + WHATSAPP + ' or use the inquiry form. Pay by bank transfer with receipt upload or online payment.'],
    ]) + CONTACT_P,
  jsonld: [faqSchema([
    ['How much does an Umrah package cost from Pakistan in 2026?', 'MavensFly Umrah packages currently range from PKR 285,000 (15-day economy) to PKR 695,000 (VIP with Haram-view five-star hotels) per person, including visa, return airfare, hotels and transfers. Ramadan departures cost more due to demand.'],
    ['Which cities do you serve?', 'All of Pakistan — Lahore, Karachi, Islamabad, Faisalabad, Multan, Peshawar, Sialkot and every other city. Consultation and booking happen online and on WhatsApp.'],
    ['How do I book?', 'Message us on WhatsApp at ' + WHATSAPP + ' or use the inquiry form. Pay by bank transfer with receipt upload or online payment.'],
  ])],
});

// -- Umrah packages hub
routes.push({
  path: '/umrah-packages',
  title: 'Umrah Packages 2026 from Pakistan — Prices from PKR 285,000 | MavensFly',
  desc: 'Compare Umrah packages 2026 from Pakistan: 15-day economy PKR 285,000, 10-day executive PKR 425,000, VIP PKR 695,000. Visa, flights, hotels & Ziyarat included. All cities.',
  h1: 'Umrah Packages 2026 from Pakistan',
  body:
    '<p>Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat. Choose by duration and hotel class — prices below are per person.</p>' +
    pkgTable +
    '<h2>What is included</h2><ul><li>Umrah e-visa processed via Nusuk (3–7 working days)</li><li>Return international airfare from your departure city</li><li>Makkah and Madinah hotels (distance to Haram varies by package)</li><li>Airport and inter-city transfers</li><li>Guided Ziyarat in both holy cities</li><li>WhatsApp support throughout your journey</li></ul>' +
    faqHtml([
      ['What is the cheapest Umrah package from Pakistan?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included.'],
      ['Do prices change for Ramadan?', 'Yes — Ramadan Umrah is the peak season and hotels near Haram price 2–3× higher. Book 3–5 months ahead for Ramadan 2027 (expected mid-February to mid-March 2027).'],
      ['Can you customize a package for my family or group?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
      ['Which departure cities are available?', 'Lahore, Karachi, Islamabad and all other Pakistani cities — fares are adjusted to your departure airport.'],
    ]),
  jsonld: [
    { '@context': 'https://schema.org', '@type': 'ItemList',
      itemListElement: packages.filter((p) => p.type === 'umrah').map((p, i) => ({ '@type': 'ListItem', position: i + 1, item: productSchema(p) })) },
    faqSchema([
      ['What is the cheapest Umrah package from Pakistan?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included.'],
      ['Do prices change for Ramadan?', 'Yes — Ramadan Umrah is the peak season and hotels near Haram price 2–3× higher. Book 3–5 months ahead for Ramadan 2027 (expected mid-February to mid-March 2027).'],
      ['Can you customize a package for my family or group?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
      ['Which departure cities are available?', 'Lahore, Karachi, Islamabad and all other Pakistani cities — fares are adjusted to your departure airport.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages']]),
  ],
});

// -- Umrah visa
routes.push({
  path: '/umrah-visa-assistance',
  title: 'Umrah Visa from Pakistan — Price, Requirements & Processing Time | MavensFly',
  desc: 'Umrah visa for Pakistanis: requirements, documents and 3–7 working day processing via Nusuk. Filed by a licensed operator — individually or for family groups.',
  h1: 'Umrah Visa Assistance for Pakistani Pilgrims',
  body:
    '<p>The Umrah e-visa is processed electronically through licensed operators on the Nusuk platform. MavensFly files your application, tracks approvals and delivers your e-visa in typically 3–7 working days — individually or for whole family groups. The visa allows a stay of up to 90 days.</p>' +
    '<h2>Requirements</h2><ul>' + visas[0].reqs.map((r) => `<li>${esc(r)}</li>`).join('') + '</ul>' +
    faqHtml([
      ['How long does an Umrah visa take from Pakistan?', 'Typically 3–7 working days once documents are complete, processed electronically via Nusuk.'],
      ['Is the Umrah visa included in packages?', 'Yes — every MavensFly Umrah package includes visa processing. Standalone visa processing is also available.'],
      ['How long can I stay on an Umrah visa?', 'Up to 90 days, covering Makkah, Madinah and Ziyarat travel.'],
    ]),
  jsonld: [
    faqSchema([
      ['How long does an Umrah visa take from Pakistan?', 'Typically 3–7 working days once documents are complete, processed electronically via Nusuk.'],
      ['Is the Umrah visa included in packages?', 'Yes — every MavensFly Umrah package includes visa processing. Standalone visa processing is also available.'],
      ['How long can I stay on an Umrah visa?', 'Up to 90 days, covering Makkah, Madinah and Ziyarat travel.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Visa Assistance', '/umrah-visa-assistance']]),
  ],
});

// -- Tours hub
routes.push({
  path: '/tours',
  title: 'International Tour Packages from Pakistan 2026 — Baku, Europe & More | MavensFly',
  desc: 'Group and private tour packages from Pakistan: Baku Azerbaijan from PKR 185,000 (visa included), 4-countries Europe tour PKR 565,000. Flights, hotels & guides included.',
  h1: 'International Tour Packages from Pakistan',
  body:
    '<p>MavensFly group and private tours include flights, hotels, visas or visa assistance, and guided sightseeing — departing from Lahore, Karachi and Islamabad.</p>' +
    '<table><tr><th>Tour</th><th>Duration</th><th>Price per person</th></tr>' +
    packages.filter((p) => p.type === 'tour').map((p) =>
      `<tr><td><a href="/package/${p.id}">${esc(p.title)}</a></td><td>${p.days} days / ${p.nights} nights</td><td>from ${money(p.price)}</td></tr>`).join('') +
    '</table>' +
    '<p>The Baku tour is Pakistan’s favorite quick international getaway: the Azerbaijan ASAN e-visa takes just 3 working days and is included in the package. See our <a href="/destinations/baku">Baku destination guide</a> and <a href="/visas/azerbaijan">Azerbaijan visa page</a>.</p>' + CONTACT_P,
  jsonld: [breadcrumbs([['Home', '/'], ['Tours', '/tours']])],
});

// -- Package pages
for (const p of packages) {
  routes.push({
    path: `/package/${p.id}`,
    title: `${p.title} ${p.type === 'umrah' ? '2026 ' : ''}— ${p.days} Days from ${money(p.price)} | MavensFly`,
    desc: `${p.subtitle}. ${p.days} days / ${p.nights} nights from ${money(p.price)} per person. ${p.type === 'umrah' ? 'Visa, flights, hotels, transfers & Ziyarat included.' : 'Flights, hotels, visa support & guided tours included.'} Book on WhatsApp.`,
    h1: `${p.title} — ${p.days} Days / ${p.nights} Nights`,
    body:
      `<p><strong>From ${money(p.price)} per person.</strong> ${esc(p.detail)}</p>` +
      `<p>Departures from Lahore, Karachi, Islamabad and all major Pakistani cities. Confirm current dates and rates on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> — quotes within the day.</p>` +
      (p.type === 'umrah'
        ? '<p>See also: <a href="/umrah-packages">all Umrah packages</a>, <a href="/umrah-visa-assistance">Umrah visa requirements</a>, <a href="/guides/how-to-perform-umrah">how to perform Umrah</a>.</p>'
        : '<p>See also: <a href="/tours">all tours</a>, <a href="/visas">visa assistance</a>, <a href="/destinations">destination guides</a>.</p>'),
    jsonld: [
      productSchema(p),
      ...(p.type === 'tour' ? [{ '@context': 'https://schema.org', '@type': 'TouristTrip', name: p.title, description: p.detail, provider: { '@id': `${BASE}/#agency` } }] : []),
      breadcrumbs([['Home', '/'], [p.type === 'umrah' ? 'Umrah Packages' : 'Tours', p.type === 'umrah' ? '/umrah-packages' : '/tours'], [p.title, `/package/${p.id}`]]),
    ],
  });
}

// -- Visas hub
routes.push({
  path: '/visas',
  title: 'Visit Visa Assistance from Pakistan — 15+ Countries | MavensFly',
  desc: 'Visit visa assistance for Pakistani passport holders: Turkey, UAE/Dubai, UK, Schengen, Malaysia, Thailand, Azerbaijan & more. Requirements, fees and honest file preparation.',
  h1: 'Visit Visa Assistance by Country',
  body:
    '<p>MavensFly prepares complete, honest visa files for Pakistani passport holders — documents, appointments and follow-up. Choose your destination:</p><ul>' +
    visas.map((v) => `<li><a href="/visas/${v.slug}">${esc(v.country)} — ${esc(v.visaType)}</a> (${esc(v.processing)})</li>`).join('') +
    '</ul>' + CONTACT_P,
  jsonld: [breadcrumbs([['Home', '/'], ['Visas', '/visas']])],
});

// -- Visa country pages
for (const v of visas) {
  const faqs = [
    [`How long does the ${v.country} visa take for Pakistani applicants?`, `${v.processing}. We confirm the current timeline when your file is prepared.`],
    [`How long can I stay in ${v.country.replace(/ \(.*\)/, '')}?`, v.stay + '.'],
    [`What documents are required?`, v.reqs.join('; ') + '.'],
  ];
  routes.push({
    path: `/visas/${v.slug}`,
    title: `${v.country} Visa for Pakistanis 2026 — Requirements & Processing | MavensFly`,
    desc: `${v.country} ${v.visaType} for Pakistani passport holders: processing ${v.processing.toLowerCase()}, stay ${v.stay.toLowerCase()}. Document checklist and expert file preparation.`,
    h1: `${v.country} Visa for Pakistani Citizens`,
    body:
      `<p>${esc(v.overview)}</p>` +
      `<table><tr><th>Visa type</th><td>${esc(v.visaType)}</td></tr>` +
      `<tr><th>Processing time</th><td>${esc(v.processing)}</td></tr>` +
      `<tr><th>Length of stay</th><td>${esc(v.stay)}</td></tr></table>` +
      '<h2>Requirements</h2><ul>' + v.reqs.map((r) => `<li>${esc(r)}</li>`).join('') + '</ul>' +
      faqHtml(faqs) +
      `<p><em>Last updated: ${TODAY}. Requirements change — we verify against current embassy guidance when preparing every file.</em></p>`,
    jsonld: [
      { '@context': 'https://schema.org', '@type': 'Service', name: `${v.country} visa assistance for Pakistani citizens`, serviceType: 'Visa assistance', provider: { '@id': `${BASE}/#agency` }, areaServed: { '@type': 'Country', name: 'Pakistan' } },
      faqSchema(faqs),
      breadcrumbs([['Home', '/'], ['Visas', '/visas'], [v.country, `/visas/${v.slug}`]]),
    ],
  });
}

// -- Destinations hub
routes.push({
  path: '/destinations',
  title: 'Destination Guides for Pakistani Travelers | MavensFly',
  desc: 'Destination guides written for Pakistani travelers — Makkah, Madinah, Istanbul, Baku, Dubai, Kuala Lumpur, Maldives and more, with visa notes and package links.',
  h1: 'Destination Guides',
  body:
    '<p>Guides written for Pakistani travelers — what to see, visa notes for Pakistani passports, and the packages that take you there.</p><ul>' +
    destinations.map((d) => `<li><a href="/destinations/${d.slug}">${esc(d.name)}</a> — ${esc(d.tagline)}</li>`).join('') +
    '</ul>',
  jsonld: [breadcrumbs([['Home', '/'], ['Destinations', '/destinations']])],
});

// -- Destination pages
for (const d of destinations) {
  routes.push({
    path: `/destinations/${d.slug}`,
    title: `${d.name} — Guide for Pakistani Travelers | MavensFly`,
    desc: `${d.tagline}. ${d.extra}`,
    h1: d.name,
    body:
      `<p><strong>${esc(d.tagline)}.</strong> ${esc(d.extra)}</p>` +
      '<p>Plan this trip with <a href="/tours">our tour packages</a>, <a href="/visas">visa assistance</a> and <a href="/guides">travel guides</a>, or ask on WhatsApp for a custom itinerary.</p>',
    jsonld: [
      { '@context': 'https://schema.org', '@type': 'TouristDestination', name: d.name, description: `${d.tagline}. ${d.extra}` },
      breadcrumbs([['Home', '/'], ['Destinations', '/destinations'], [d.name, `/destinations/${d.slug}`]]),
    ],
  });
}

// -- Guides hub
routes.push({
  path: '/guides',
  title: 'Umrah & Travel Guides for Pakistanis | MavensFly',
  desc: 'Free guides for Pakistani pilgrims and travelers: how to perform Umrah step by step, Ihram rules, Ziyarat, packing checklists, best time for Umrah and more.',
  h1: 'Umrah & Travel Guides',
  body:
    '<p>Practical guides written for Pakistani pilgrims and travelers:</p><ul>' +
    guides.map((g) => `<li><a href="/guides/${g.slug}">${esc(g.title)}</a> — ${esc(g.tagline)}</li>`).join('') +
    '</ul>',
  jsonld: [breadcrumbs([['Home', '/'], ['Guides', '/guides']])],
});

// -- Guide pages
for (const g of guides) {
  routes.push({
    path: `/guides/${g.slug}`,
    title: `${g.title} | MavensFly Guides`,
    desc: g.summary.length > 155 ? g.summary.slice(0, 152).trimEnd() + '…' : g.summary,
    h1: g.title,
    body:
      `<p>${esc(g.summary)}</p>` +
      '<p>Read more guides in our <a href="/guides">guide library</a>, or see <a href="/umrah-packages">current Umrah packages</a>.</p>',
    jsonld: [
      { '@context': 'https://schema.org', '@type': 'Article', headline: g.title, description: g.summary, datePublished: '2026-07-04', dateModified: TODAY, author: { '@type': 'Organization', name: BRAND }, publisher: { '@id': `${BASE}/#agency` } },
      breadcrumbs([['Home', '/'], ['Guides', '/guides'], [g.title, `/guides/${g.slug}`]]),
    ],
  });
}

// -- Service verticals & simple pages
const simple = [
  ['/hotels', 'Hotel Bookings in Makkah, Madinah & Worldwide | MavensFly',
    'Hotel reservations for Umrah (Makkah & Madinah, all distances from Haram) and worldwide — booked by a licensed Pakistani travel agency.',
    'Hotel Bookings', '<p>We book Makkah and Madinah hotels at every budget and distance from Haram, plus hotels worldwide for tours and independent travel. Tell us your dates on WhatsApp for same-day options and prices.</p>'],
  ['/flights', 'Flight Bookings from Pakistan — Umrah & International | MavensFly',
    'Flight reservations from Lahore, Karachi, Islamabad and all Pakistani cities — Umrah routes to Jeddah/Madinah and international destinations.',
    'Flight Bookings', '<p>We arrange competitive fares from all Pakistani cities — Jeddah and Madinah for Umrah, plus Baku, Istanbul, Dubai, Kuala Lumpur and beyond. Group fares available for family Umrah and tours.</p>'],
  ['/transport', 'Umrah Transport: Jeddah–Makkah–Madinah Transfers | MavensFly',
    'Private and shared transfers between Jeddah airport, Makkah and Madinah — sedans, GMCs and coasters for families and groups.',
    'Transport & Transfers', '<p>Airport pickups and inter-city transfers across Saudi Arabia — sedans, GMC SUVs and coasters for groups. Included in packages; also bookable separately.</p>'],
  ['/services', 'All Travel Services | MavensFly',
    'Every MavensFly service: Umrah packages, visas, tours, hotels, flights, transport and travel assistance — with current rates.',
    'Our Services', '<p>Browse every service category with current rates — from Umrah packages and visa processing to hotels, flights and transport.</p>'],
  ['/news', 'Travel News & Updates for Pakistani Travelers | MavensFly',
    'Visa policy changes, Umrah season updates and travel news that matters to Pakistani travelers.',
    'News & Updates', '<p>Visa policy changes, Umrah season announcements and travel updates for Pakistani travelers — posted by our consultants.</p>'],
  ['/travel-assistant', 'Free Travel Assistant & Trip Planning | MavensFly',
    'Free trip-planning help from real consultants: destination advice, visa guidance and budgeting for Pakistani travelers.',
    'Travel Assistant', '<p>Not sure where to start? Our consultants help you choose destinations, understand visa chances and budget realistically — free, on WhatsApp.</p>'],
  ['/about', 'About MavensFly Travel And Tours Pvt Ltd | Licensed Pakistani Agency',
    'MavensFly Travel And Tours Pvt Ltd is a registered Pakistani travel company for Umrah, tours and visas. Where Devotion Meets Destination.',
    'About MavensFly', `<p>MavensFly Travel And Tours Pvt Ltd is a registered Pakistani travel company specializing in Umrah packages, international tours and visa assistance — serving customers in every city of Pakistan online and on WhatsApp. Our tagline says it best: <em>Where Devotion Meets Destination</em>.</p>`],
  ['/contact', 'Contact MavensFly — WhatsApp +92 325 7359610',
    'Contact MavensFly Travel & Tours: WhatsApp +92 325 7359610, inquiry form, Facebook, Instagram and TikTok. Replies within business hours, Pakistan-wide.',
    'Contact Us', `<p>WhatsApp <a href="https://wa.me/923257359610">${WHATSAPP}</a> for the fastest response, or use the inquiry form. We serve every city in Pakistan.</p>`],
  ['/faqs', 'FAQs — Bookings, Payments, Visas & Umrah | MavensFly',
    'Answers about booking, payment methods (bank transfer & online), Umrah visas, package inclusions and cancellations.',
    'Frequently Asked Questions',
    faqHtml([
      ['How do I pay?', 'Bank transfer with receipt upload (verified within hours) or online payment. JazzCash/EasyPaisa support is coming soon.'],
      ['Are your Umrah visas genuine?', 'Yes — we process visas electronically through the official Nusuk platform as a licensed operator, and you can verify your visa number directly.'],
      ['Can I cancel or change a booking?', 'Yes, subject to airline and hotel policies — see our refund policy page for exact terms per fare and season.'],
      ['Do you serve customers outside Lahore/Karachi/Islamabad?', 'Yes, all of Pakistan. Every step — consultation, documents, payment — works online and on WhatsApp.'],
    ])],
  ['/reviews', 'Customer Reviews | MavensFly Travel & Tours',
    'Reviews from MavensFly customers — Umrah pilgrims, tour groups and visa clients across Pakistan.',
    'Customer Reviews', '<p>Real reviews from our Umrah pilgrims, tour groups and visa clients across Pakistan. Traveled with us? We would love your feedback on Google or right here.</p>'],
  ['/info/terms-and-conditions', 'Terms & Conditions | MavensFly', 'Booking terms and conditions of MavensFly Travel And Tours Pvt Ltd.', 'Terms & Conditions', '<p>The terms that govern bookings with MavensFly Travel And Tours Pvt Ltd, including payment, documentation and liability terms.</p>'],
  ['/info/privacy-policy', 'Privacy Policy | MavensFly', 'How MavensFly collects, uses and protects your personal information.', 'Privacy Policy', '<p>How we collect, use and protect your personal information across our website, apps and WhatsApp service.</p>'],
  ['/info/refund-policy', 'Refund Policy | MavensFly', 'Refund and cancellation policy for packages, visas, flights and hotels.', 'Refund Policy', '<p>Refund and cancellation terms per service type — packages, visa processing, flights and hotels — including season-specific airline and hotel rules.</p>'],
  ['/info/payment-methods', 'Payment Methods — Bank Transfer & Online | MavensFly', 'Pay by bank transfer with receipt upload or secure online payment. JazzCash/EasyPaisa coming soon.', 'Payment Methods', '<p>Pay by direct bank transfer with in-app receipt upload (verified within hours) or secure online payment. JazzCash and EasyPaisa merchant support is coming soon.</p>'],
];

for (const [path, title, desc, h1, body] of simple) {
  routes.push({
    path, title, desc, h1,
    body: body + (path === '/contact' ? '' : ''),
    jsonld: [breadcrumbs([['Home', '/'], [h1, path]])],
  });
}

// Shared nav prepended to every page body at render time.
export { NAV };
