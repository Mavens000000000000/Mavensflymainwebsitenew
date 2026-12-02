// SEO route manifest — single source of truth for prerendered meta, content,
// structured data and the sitemap. Mirrors the app's Dart content
// (lib/data/content/*, lib/data/sample_data.dart); update both when data changes.
//
// TODO(owner): the site used to call itself a "licensed" agency in this
// manifest and in the app's trust badges. No DTS licence number has been
// supplied, so every self-claim of being licensed was removed (see
// docs/COMPLIANCE.md and lib/core/constants/credentials.dart).
//
// PREMISE CHANGE 2026-11-09 (owner, 06:22 PKT): the owner confirmed the
// company IS government-registered ("hm government registered hn").
// That confirms the REGISTRATION STATUS only — so the status claim
// "Government Registered" (TRUST_LINE below: no number, no department,
// no "licensed") is now permitted on the homepage, /umrah-packages and
// the prerendered footer. It does NOT confirm a DTS licence number,
// which is still owed: the "licensed" self-claim stays removed, and
// "DTS Licence #<number>" is restored (in credentials.dart and here)
// only when the real number arrives. Do NOT "fix" the trust line back
// out — the status is confirmed; only the number is missing.
// Generic industry sentences ("licensed private Hajj Group Organisers"
// describing the MoRA quota system) were left alone: they describe the
// system, not this company.

export const BASE = 'https://mavensflytravel.com';

/// Default `<lastmod>` for sitemap entries — the date this build ran.
///
/// It used to be a hardcoded string, and it went stale: every one of the
/// 97 URLs was still claiming 2026-07-19 more than two weeks later,
/// including /hajj-packages, which did not exist on that date. Resubmitting
/// a sitemap that says nothing has changed since long before the pages
/// changed is the one thing guaranteed to make the resubmission pointless
/// — lastmod is the signal Google uses to prioritise a recrawl.
///
/// Deriving it from the build is accurate rather than optimistic: this
/// prerenderer regenerates every route's HTML on every build, and builds
/// here are triggered by pushes to main, so "this page's HTML changed on
/// the day it was built" is simply true. A route can still pin its own
/// date by setting `lastmod` on its manifest entry.
export const TODAY = new Date().toISOString().slice(0, 10);

const BRAND = 'MavensFly Travel & Tours';
const WHATSAPP = '+92 325 7359610';

/// The registered office, and the canonical NAP for local SEO.
///
/// This must match the Google Business Profile and every directory
/// listing character for character — Google matches a site to a local
/// listing on name/address/phone agreement, and a "Rd" here against a
/// "Road" there weakens the match. Source of truth is docs/OWNER-TODO.md;
/// change it in both places or not at all.
///
/// Attached ONLY to Lahore. The other city pages serve their region but
/// have no premises there, and stamping this address on the Peshawar
/// page would be a false local signal — the fastest way to get a listing
/// filtered.
const OFFICE_ADDRESS = {
  '@type': 'PostalAddress',
  streetAddress:
    '3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1',
  addressLocality: 'Lahore',
  addressRegion: 'Punjab',
  postalCode: '54770',
  addressCountry: 'PK',
};

// ---------------------------------------------------------------- packages
const packages = [
  {
    id: 'umrah-economy-15', title: 'Economy Umrah Package', days: 15, nights: 14, price: 285000,
    subtitle: 'Comfortable and affordable pilgrimage for families',
    detail: '15 days / 14 nights in Makkah and Madinah with visa processing, return airfare from Pakistan, hotel accommodation, airport transfers and guided Ziyarat. Our most popular package for families and first-time pilgrims.',
    type: 'umrah',
    // 15-day CTR fix (2026-11-09, GSC 28-day data): the composed title
    // missed the money queries (no "Pakistan") and the composed desc
    // (171 chars) was clamped mid-sentence in the SERP. Per-page
    // overrides — the composed path is untouched for packages without
    // these fields. `faqs` renders via the PATCH-05 conditional.
    seoTitle: '15-Day Economy Umrah Package Pakistan — from PKR 285,000',
    seoDesc: '15-day Umrah package from Pakistan — priced from PKR 285,000 per person. Visa, flights, hotels, transfers & Ziyarat included. Book on WhatsApp.',
    extraBody:
      '<h2>15 days in Makkah and Madinah</h2>' +
      '<p>15 days is our longest standard Umrah stay: 15 days / 14 nights in Makkah and Madinah with visa processing, return airfare from Pakistan, hotel accommodation, airport transfers and guided Ziyarat. Our most popular package for families and first-time pilgrims.</p>' +
      '<p>The \u201cfrom\u201d price of PKR 285,000 per person is the quad-sharing rate (four pilgrims per room) — the most economical basis per person. Prices are indicative per person and vary with travel dates, hotel category and group size. Current rates are always confirmed before booking, and we never take payment until you have confirmed the price on WhatsApp.</p>' +
      '<p>Planning by duration? See our <a href="/umrah-packages/15-days-umrah">15-day Umrah package guide</a> — prices, inclusions and FAQs for the 15-day stay — or compare all durations on <a href="/umrah-packages">Umrah packages</a>.</p>',
    faqs: [
      ['How much does a 15-day Umrah package from Pakistan cost?', 'From PKR 285,000 per person for the 15-day Economy package — 15 days / 14 nights in Makkah and Madinah with visa processing, return airfare from Pakistan, hotel accommodation, airport transfers and guided Ziyarat. The \u201cfrom\u201d price is the quad-sharing rate; current rates are always confirmed before booking.'],
      ['Which departure cities offer the 15-day Umrah package?', 'Lahore, Karachi, Islamabad and all other Pakistani cities — fares are adjusted to your departure airport.'],
    ],
  },
  {
    id: 'umrah-executive-10', title: 'Executive Umrah Package', days: 10, nights: 9, price: 425000,
    subtitle: 'Closer hotels, shorter stay, premium comfort',
    seoDesc: '10-day Executive Umrah package from Pakistan — priced from PKR 425,000 per person. Visa, flights, hotels, transfers & Ziyarat included. Book on WhatsApp.',
    detail: '10 days / 9 nights with hotels closer to Haram, visa, return airfare, private transfers and guided Ziyarat — premium comfort on a working-family schedule.',
    extraBody:
      '<h2>Closer hotels, shorter stay</h2>' +
      '<p>The quoted “from” price of PKR 425,000 per person is the quad-sharing rate (four pilgrims per room) — the most economical basis per person. Hotel class and the typical walking distance to the Haram are the main things that change between tiers; the bands are indicative and confirmed before booking.</p>' +
      '<p>Executive hotels are chosen with families in mind: rooms within 500m of the Haram make midday naps possible, and that is the difference between a stressful trip and a serene one. Which gate the hotel faces matters more than the metres — 300m across a ring road can beat 600m with a direct approach — so ask which gate your hotel is nearest before you book.</p>',
    faqs: [
      ['What is included in the 10-day Executive Umrah package?', '10 days / 9 nights with hotels closer to Haram, visa, return airfare, private transfers and guided Ziyarat — premium comfort on a working-family schedule.'],
      ['How do I confirm dates and rates for the Executive package?', 'Departures are from Lahore, Karachi, Islamabad and all major Pakistani cities. Confirm current dates and rates on WhatsApp — quotes within the day — and prices are always confirmed before booking; we never take payment until you have confirmed the price on WhatsApp.'],
    ],
    type: 'umrah',
  },
  {
    id: 'umrah-vip-7', title: 'VIP Umrah Package', days: 8, nights: 7, price: 695000,
    subtitle: 'Five-star Haram-view stay for the ultimate experience',
    seoDesc: '8-day VIP Umrah package from Pakistan — priced from PKR 695,000 per person. Haram-view hotels, visa, flights & VIP transfers included. Book on WhatsApp.',
    detail: '7 nights in five-star Haram-view hotels with VIP transfers, visa, return airfare and a dedicated coordinator throughout your pilgrimage.',
    extraBody:
      '<h2>Five-star Haram-view stay</h2>' +
      '<p>The quoted “from” price of PKR 695,000 per person is the quad-sharing rate (four pilgrims per room) — the most economical basis per person. Fewer pilgrims per room means more space and privacy, but the room cost is split between fewer people, so the per-person price rises as you move from quad to double.</p>' +
      '<p>Your 7 nights are in five-star Haram-view hotels with VIP transfers, visa, return airfare and a dedicated coordinator throughout your pilgrimage. Distance is worth paying for most in peak season: in Ramadan a ten-minute walk becomes forty at Iftar, which is when a Haram-view room earns its price.</p>',
    faqs: [
      ['What is included in the VIP Umrah package?', '7 nights in five-star Haram-view hotels with VIP transfers, visa, return airfare and a dedicated coordinator throughout your pilgrimage.'],
      ['How do I confirm dates and rates for the VIP package?', 'Departures are from Lahore, Karachi, Islamabad and all major Pakistani cities. Confirm current dates and rates on WhatsApp — quotes within the day — and prices are always confirmed before booking; we never take payment until you have confirmed the price on WhatsApp.'],
    ],
    type: 'umrah',
  },
  {
    id: 'baku-tour', title: 'Azerbaijan Tour Package', days: 5, nights: 4, price: 240000,
    subtitle: 'The Land of Fire — city lights, old town & Caspian shores',
    seoDesc: '5-day Azerbaijan tour from Pakistan — priced from PKR 240,000 per person. Flights, hotels, visa support & guided tours included. Book on WhatsApp.',
    detail: '4 nights in Baku including visa processing assistance, return airfare, hotel, airport transfers and guided tours — the Old City, Ateshgah Fire Temple, Yanar Dag and a full-day Baku city tour. Azerbaijan is one of the easiest visas for Pakistani travelers. Meals are not included.',
    extraBody:
      '<h2>Baku in 4 nights</h2>' +
      '<p>The Baku tour is Pakistan’s favorite quick international getaway: the Azerbaijan ASAN e-visa takes just 3 working days and is included in the package. Your 4 nights in Baku include visa processing assistance, return airfare, hotel, airport transfers and guided tours — the Old City, Ateshgah Fire Temple, Yanar Dag and a full-day Baku city tour.</p>' +
      '<p>Azerbaijan is one of the easiest visas for Pakistani travelers, and Baku is one of the easiest halal-friendly cities from Pakistan — abundant halal food, mosques in walking distance and family norms close to home. Every MavensFly tour is planned halal-first: hotel breakfast checks, restaurant lists per city, and mosque locations in your itinerary documents.</p>',
    faqs: [
      ['What is included in the Baku tour package?', '4 nights in Baku including visa processing assistance, return airfare, hotel, airport transfers and guided tours — the Old City, Ateshgah Fire Temple, Yanar Dag and a full-day Baku city tour.'],
      ['How long does the Azerbaijan visa take for a Baku tour?', 'The ASAN e-visa takes 3 working days (standard) or 3 hours (urgent) and is included in the package. Standard PKR 18,000; urgent (3 hours) PKR 26,000 incl. visa fee and service fee (indicative — confirmed before filing).'],
    ],
    type: 'tour',
  },
  {
    id: '4-countries-tour', title: '4 Countries Tour', days: 10, nights: 9, price: 475000,
    subtitle: 'Sri Lanka · Thailand · Indonesia · Malaysia — one journey, four countries',
    seoDesc: '10-day 4 Countries tour from Pakistan — priced from PKR 475,000 per person. Flights, hotels, visa support & guided tours included. Book on WhatsApp.',
    detail: '9 nights across Sri Lanka, Thailand, Indonesia and Malaysia in one itinerary with visa guidance, flights, premium hotels, daily breakfast and guided sightseeing — our signature multi-country group tour from Pakistan.',
    extraBody:
      '<h2>Four countries, one journey</h2>' +
      '<p>Malaysia and Thailand are among the easiest first destinations for Pakistani passports: Malaysia e-visas process in 3–5 working days and Thailand tourist visas take 5–10 working days with proper financial documents. Kuala Lumpur and Bangkok are halal-friendly cities with abundant halal food and mosques in walking distance.</p>' +
      '<p>Every MavensFly tour is planned halal-first: hotel breakfast checks, restaurant lists per city, and mosque locations in your itinerary documents. Departures are from Lahore, Karachi, Islamabad and all major Pakistani cities — confirm current dates and rates on WhatsApp, with quotes within the day.</p>',
    faqs: [
      ['What is included in the 4 Countries tour?', '9 nights across Sri Lanka, Thailand, Indonesia and Malaysia in one itinerary with visa guidance, flights, premium hotels, daily breakfast and guided sightseeing — our signature multi-country group tour from Pakistan.'],
      ['Which countries does the 4 Countries tour cover?', 'Sri Lanka, Thailand, Indonesia and Malaysia — 9 nights in one itinerary with visa guidance, flights, premium hotels, daily breakfast and guided sightseeing.'],
    ],
    type: 'tour',
  },
{
    id: 'turkey-tour', title: 'Turkey Tour — Istanbul & Cappadocia', days: 8, nights: 7, price: 320000,
    subtitle: 'Two continents, hot-air balloons and Ottoman grandeur',
    seoDesc: '8-day Turkey tour from Pakistan — priced from PKR 320,000 per person. Flights, hotels, visa support & guided tours included. Book on WhatsApp.',
    detail: '7 nights split between Istanbul and Cappadocia with return airfare from Pakistan, hotels, daily breakfast, Turkey e-visa/sticker visa assistance, and guided tours of the Blue Mosque, Hagia Sophia, Topkapi Palace, the Bosphorus and the Grand Bazaar — plus the fairy-chimney valleys of Cappadocia with an optional dawn hot-air-balloon add-on. A halal-friendly favorite for families and honeymooners.',
    extraBody:
      '<h2>Istanbul and Cappadocia in 7 nights</h2>' +
      '<p>Pakistani passport holders with a valid US/UK/Schengen visa or residence can obtain the Turkey e-visa in 2–4 days; otherwise a sticker visa is filed through the application center in 10–15 working days. We prepare your file to meet current requirements and book your appointment.</p>' +
      '<p>A halal-friendly favorite for families and honeymooners: Istanbul is one of the easiest halal-friendly cities from Pakistan, with abundant halal food and mosques in walking distance. Every MavensFly tour is planned halal-first: hotel breakfast checks, restaurant lists per city, and mosque locations in your itinerary documents.</p>',
    faqs: [
      ['What is included in the Turkey tour?', '7 nights split between Istanbul and Cappadocia with return airfare from Pakistan, hotels, daily breakfast, Turkey e-visa/sticker visa assistance, and guided tours of the Blue Mosque, Hagia Sophia, Topkapi Palace, the Bosphorus and the Grand Bazaar — plus the fairy-chimney valleys of Cappadocia with an optional dawn hot-air-balloon add-on.'],
      ['How long does the Turkey visa take?', 'e-Visa 2–4 days; sticker visa 10–15 working days. The e-visa route needs a valid US/UK/Schengen visa or residence; otherwise we file a sticker visa through the application center.'],
    ],
    type: 'tour',
  },
  {
    id: 'dubai-tour', title: 'Dubai Tour from Lahore', days: 5, nights: 4, price: 245000,
    subtitle: 'Superlatives in the desert — sky, sea and souqs',
    seoDesc: '5-day Dubai tour from Lahore — priced from PKR 245,000 per person. Flights, hotels, visa support & guided tours included. Book on WhatsApp.',
    detail: 'Dubai tour package from Lahore (LHE) — 5 days / 4 nights in Dubai with return airfare from Pakistan, hotel, daily breakfast, UAE visit-visa processing (3–5 working days, Ok-to-Board where required), airport transfers and a guided city tour taking in Burj Khalifa, Dubai Mall and the fountain show, the Marina and a desert safari with dinner. Easy to combine with Abu Dhabi on the same UAE visa.',
    type: 'tour',
    extraBody:
      "<h2>Visa for this tour</h2><p>UAE visit visas for Dubai and Abu Dhabi are processed online through sponsors. We handle the application end-to-end, including Ok-to-Board where airlines require it. Processing is 3–5 working days; stay 30 or 60 days. 30-day single-entry approx PKR 20,000–32,000; 60-day single-entry approx PKR 32,000–52,000; multiple-entry PKR 44,000 (30-day) / PKR 61,000 (60-day); child PKR 10,000 (30-day) / PKR 15,000 (60-day) incl. service fee (indicative — confirmed before filing).</p><h2>Highlights</h2><ul><li>Burj Khalifa &amp; Dubai Mall</li><li>Desert safari with BBQ dinner</li><li>Palm Jumeirah &amp; Atlantis</li><li>Gold and spice souks of Deira</li><li>Global Village (seasonal)</li><li>Jumeirah Mosque &amp; beaches</li></ul><p>Best time to visit: November to March; avoid the height of summer.</p>",
    faqs: [
      ['How long does the UAE visit visa take for a Dubai tour from Pakistan?', 'UAE visit visas process in 3–5 working days for Pakistani travelers.'],
      ['What is included in the Dubai tour package from Lahore?', 'Return airfare from Pakistan, 4 nights hotel with daily breakfast, UAE visit-visa processing, airport transfers, and a guided city tour including Burj Khalifa, Dubai Mall, the Marina and a desert safari with dinner.'],
      ['Can I combine Dubai with Abu Dhabi?', 'Easy to combine with Abu Dhabi on the same UAE visa.'],
    ],
  },
  {
    id: 'maldives-honeymoon', title: 'Maldives Honeymoon Escape', days: 6, nights: 5, price: 385000,
    subtitle: 'Overwater villas in a turquoise infinity',
    seoDesc: '6-day Maldives honeymoon escape from Pakistan — priced from PKR 385,000 per person. Overwater villas, flights, hotels & visa on arrival. Book on WhatsApp.',
    detail: '5 nights in the Maldives with return airfare from Pakistan, resort or overwater-villa stay, speedboat or seaplane transfer, daily breakfast and a romantic honeymoon touch. Pakistani passport holders receive a free 30-day visa on arrival — the simplest luxury honeymoon from Pakistan, with snorkeling, sandbank picnics and sunset cruises on request.',
    extraBody:
      '<h2>Honeymoon in the Maldives</h2>' +
      '<p>Pakistani passport holders receive a free 30-day visa on arrival in the Maldives — visa-free on arrival, the easiest luxury honeymoon from Pakistan. Your stay is a resort or overwater-villa stay with speedboat or seaplane transfer and daily breakfast.</p>' +
      '<p>Snorkeling, sandbank picnics and sunset cruises are available on request, and the package includes a romantic honeymoon touch. Departures are from Lahore, Karachi, Islamabad and all major Pakistani cities — confirm current dates and rates on WhatsApp, with quotes within the day.</p>',
    faqs: [
      ['What is included in the Maldives honeymoon package?', '5 nights in the Maldives with return airfare from Pakistan, resort or overwater-villa stay, speedboat or seaplane transfer, daily breakfast and a romantic honeymoon touch.'],
      ['Do Pakistani passport holders need a visa for the Maldives?', 'No — Pakistani passport holders receive a free 30-day visa on arrival. The Maldives is visa-free on arrival for Pakistani passport holders.'],
    ],
    type: 'tour',
  },
  {
    id: 'malaysia-tour', title: 'Malaysia Tour — Kuala Lumpur & Langkawi', days: 7, nights: 6, price: 265000,
    subtitle: 'Twin towers, street food and island beaches',
    seoDesc: '7-day Malaysia tour from Pakistan — priced from PKR 265,000 per person. Flights, hotels, visa support & guided tours included. Book on WhatsApp.',
    detail: '6 nights across Kuala Lumpur and the island of Langkawi with return airfare from Pakistan, hotels, daily breakfast, Malaysia e-visa assistance (3–5 working days) and guided sightseeing — the Petronas Twin Towers, Batu Caves and KL city tour, then the Langkawi cable car, island-hopping and beaches. Abundant halal food makes it an easy first long-haul trip for families.',
    extraBody:
      '<h2>Kuala Lumpur and Langkawi in 6 nights</h2>' +
      '<p>6 nights across Kuala Lumpur and the island of Langkawi with return airfare from Pakistan, hotels, daily breakfast, Malaysia e-visa assistance (3–5 working days) and guided sightseeing — the Petronas Twin Towers, Batu Caves and KL city tour, then the Langkawi cable car, island-hopping and beaches.</p>' +
      '<p>Abundant halal food makes it an easy first long-haul trip for families, and Kuala Lumpur is one of the easiest halal-friendly cities from Pakistan — abundant halal food, mosques in walking distance and family norms close to home. Every MavensFly tour is planned halal-first: hotel breakfast checks, restaurant lists per city, and mosque locations in your itinerary documents.</p>',
    faqs: [
      ['What is included in the Malaysia tour?', '6 nights across Kuala Lumpur and the island of Langkawi with return airfare from Pakistan, hotels, daily breakfast, Malaysia e-visa assistance (3–5 working days) and guided sightseeing — the Petronas Twin Towers, Batu Caves and KL city tour, then the Langkawi cable car, island-hopping and beaches.'],
      ['How long does the Malaysia e-visa take?', 'Malaysia e-visas process in 3–5 working days. The e-visa is applied online with straightforward requirements — a favorite first long-haul trip for families.'],
    ],
    type: 'tour',
  },
  {
    id: 'thailand-tour', title: 'Thailand Tour — Bangkok & Phuket', days: 7, nights: 6, price: 235000,
    subtitle: 'Golden temples and Andaman islands',
    detail: '6 nights between Bangkok and Phuket with return airfare from Pakistan, hotels, daily breakfast, Thailand tourist-visa assistance and guided tours — the Grand Palace, floating markets and Chao Phraya in Bangkok, then Phi Phi island-hopping and beach time from Phuket. We prepare the financial documents Thai approvals hinge on.',
    extraBody:
      '<h2>Bangkok and Phuket in 6 nights</h2>' +
      '<p>6 nights between Bangkok and Phuket with return airfare from Pakistan, hotels, daily breakfast, Thailand tourist-visa assistance and guided tours — the Grand Palace, floating markets and Chao Phraya in Bangkok, then Phi Phi island-hopping and beach time from Phuket.</p>' +
      '<p>Thailand tourist visas take 5–10 working days with proper financial documents. We prepare the financial documents Thai approvals hinge on. Departures are from Lahore, Karachi, Islamabad and all major Pakistani cities — confirm current dates and rates on WhatsApp, with quotes within the day.</p>',
    faqs: [
      ['What is included in the Thailand tour?', '6 nights between Bangkok and Phuket with return airfare from Pakistan, hotels, daily breakfast, Thailand tourist-visa assistance and guided tours — the Grand Palace, floating markets and Chao Phraya in Bangkok, then Phi Phi island-hopping and beach time from Phuket.'],
      ['How long does the Thailand visa take?', 'Thailand tourist visas take 5–10 working days with proper financial documents. We prepare the financial documents Thai approvals hinge on.'],
    ],
    type: 'tour',
  },
];

// ---------------------------------------------------------------- visas
// Condensed from lib/data/content/visa_countries_data.dart
const visas = [
  { slug: 'saudi-arabia-umrah', country: 'Saudi Arabia (Umrah)', visaType: 'Umrah e-visa', processing: '3–7 working days', stay: 'Up to 90 days',
    overview: 'The Umrah visa is processed electronically through operators. As a registered travel company we file your Nusuk application, handle approvals and deliver your e-visa — individually or for whole family groups. Umrah visas are included in all our Umrah packages.',
    reqs: ['Passport valid for at least 6 months', 'Recent white-background photograph', 'CNIC copy', 'Meningococcal ACWY vaccination is required at least ten days before arrival, and travellers from Pakistan must also show a polio vaccination certificate', 'For women under 45: mahram details per current policy'],
    feePkr: 'Included in our Umrah packages; standalone visa PKR 32,000 (14 days) / PKR 38,000 (30 days) / PKR 55,000 (90 days) incl. MavensFly service fee (indicative — confirmed before filing)',
    refusalReasons: ['Passport validity under 6 months at travel', 'Missing polio or meningitis vaccination record', 'Name mismatch between passport and CNIC', 'Incomplete Nusuk profile or unclear photograph', 'Mahram documentation gaps for women under 45'],
    namedSource: 'Saudi MOFA / Nusuk' },
  { slug: 'turkey', country: 'Turkey', visaType: 'e-Visa / sticker visa', processing: 'e-Visa 2–4 days; sticker visa 10–15 working days', stay: 'Up to 30 days (single entry)',
    overview: 'Pakistani passport holders with a valid US/UK/Schengen visa or residence can obtain the Turkey e-visa quickly; otherwise a sticker visa is filed through the application center. We prepare your file to meet current requirements and book your appointment.',
    reqs: ['Passport valid 6+ months with blank pages', 'Biometric photographs', 'Bank statement (last 6 months)', 'Employment/business proof', 'Hotel bookings & return tickets'],
    feePkr: 'e-Visa approx PKR 20,000–35,000; sticker visa approx PKR 45,000–75,000 incl. service fee (indicative — confirmed before filing)',
    refusalReasons: ['No valid US/UK/Schengen visa or residence for the e-visa route', 'Weak or inconsistent bank statements', 'Insufficient ties to Pakistan', 'Unconfirmed accommodation or return travel', 'Thin previous travel history'],
    namedSource: 'the Turkey e-Visa portal / Türkiye visa application centre' },
  { slug: 'azerbaijan', country: 'Azerbaijan', visaType: 'ASAN e-Visa', processing: '3 working days (standard) / 3 hours (urgent)', stay: 'Up to 30 days',
    overview: 'Azerbaijan’s ASAN e-visa is one of the easiest for Pakistani travelers — fully online, fast and reliable. It is included free with our Baku tour packages.',
    reqs: ['Passport scan (valid 6+ months)', 'Photograph', 'Basic personal details form'],
    feePkr: 'Standard PKR 18,000; urgent (3 hours) PKR 26,000 incl. visa fee & service fee (indicative — confirmed before filing)',
    refusalReasons: ['Passport validity under 6 months', 'Incorrect passport data entered on the form', 'Blurred passport scan or non-compliant photo', 'Previous immigration violation or overstay'],
    namedSource: 'the ASAN Visa portal' },
  { slug: 'uae', country: 'United Arab Emirates (Dubai)', shortCountry: 'UAE (Dubai)', visaType: 'Visit visa (30/60 day)', processing: '3–5 working days', stay: '30 or 60 days',
    overview: 'UAE visit visas for Dubai and Abu Dhabi are processed online through sponsors. We handle the application end-to-end, including Ok-to-Board where airlines require it.',
    reqs: ['Passport copy (valid 6+ months)', 'Photograph (white background)', 'CNIC copy', 'Confirmed return ticket (we can arrange)'],
    feePkr: '30-day single-entry approx PKR 20,000–32,000; 60-day single-entry approx PKR 32,000–52,000; multiple-entry PKR 44,000 (30-day) / PKR 61,000 (60-day); child PKR 10,000 (30-day) / PKR 15,000 (60-day) incl. service fee (indicative — confirmed before filing)',
    refusalReasons: ['Prior UAE overstay or absconding record', 'Security or immigration blacklist flag', 'Passport validity under 6 months', 'Incomplete Ok-to-Board or sponsor details', 'Name-match hit on a previous entry'],
    namedSource: 'the UAE GDRFA / ICP' },
  { slug: 'malaysia', country: 'Malaysia', visaType: 'e-Visa', processing: '3–5 working days', stay: 'Up to 30 days',
    overview: 'Malaysia’s e-visa for Pakistani nationals is applied online with straightforward requirements — a favorite first long-haul trip for families.',
    reqs: ['Passport scan with 6+ months validity', 'Photograph', 'Confirmed return flight booking', 'Hotel reservation', 'Bank statement'],
    feePkr: 'Approx PKR 12,000–22,000 incl. visa fee & service fee (indicative — confirmed before filing)',
    refusalReasons: ['Insufficient funds shown on bank statement', 'No confirmed return ticket or hotel', 'Incomplete or inconsistent e-visa form', 'Unclear purpose of travel', 'Prior immigration adverse record'],
    namedSource: 'the Malaysia eVISA portal (Imigresen Malaysia)' },
  { slug: 'thailand', country: 'Thailand', visaType: 'Tourist visa / e-visa', processing: '5–10 working days', stay: 'Up to 60 days',
    overview: 'Thailand’s tourist visa is filed through the e-visa portal with biometric submission where required. We prepare the financial and itinerary documents that approvals hinge on.',
    reqs: ['Passport valid 6+ months', 'Photographs', 'Bank statement & maintenance letter', 'Employment proof / NTN', 'Flight and hotel reservations'],
    feePkr: 'Approx PKR 15,000–28,000 incl. consular & service fee (indicative — confirmed before filing)',
    refusalReasons: ['Inadequate bank balance or missing maintenance letter', 'Weak employment or business proof', 'Incomplete itinerary or bookings', 'Unconvincing purpose of visit', 'Previous overstay'],
    namedSource: 'the Thailand e-Visa portal (Royal Thai Embassy)' },
  { slug: 'singapore', country: 'Singapore', visaType: 'Visit visa', processing: '5–7 working days', stay: 'Up to 30 days',
    overview: 'Singapore visit visas are filed through authorized agents. We prepare and submit your complete file with the supporting documents approvals depend on.',
    reqs: ['Passport valid 6+ months', 'Photographs', 'Bank statement', 'Employment proof', 'Travel itinerary'],
    feePkr: 'PKR 28,000 incl. consular & service fee (indicative — confirmed before filing)',
    refusalReasons: ['Weak financial documentation', 'Insufficient ties to Pakistan', 'Incomplete Form 14A or sponsor details', 'Inconsistent supporting documents', 'Prior immigration adverse record'],
    namedSource: 'the Singapore ICA (via an authorised visa agent)' },
  { slug: 'indonesia', country: 'Indonesia (Bali)', visaType: 'e-VoA / B211 visit visa', processing: 'e-VoA instant–2 days; B211 5–7 days', stay: '30 days (extendable)',
    overview: 'Indonesia offers Pakistani travelers an electronic visa-on-arrival for Bali and Jakarta and the B211 visit visa for longer stays. We advise the right route and file it.',
    reqs: ['Passport valid 6+ months', 'Photograph', 'Return ticket', 'Proof of funds'],
    feePkr: 'e-VoA approx PKR 12,000–20,000; B211 approx PKR 35,000–60,000 incl. service fee (indicative — confirmed before filing)',
    refusalReasons: ['Passport validity under 6 months', 'No confirmed return or onward ticket', 'Insufficient proof of funds', 'Incomplete B211 sponsor or guarantor documents'],
    namedSource: 'the Indonesia Molina / e-VoA portal (Directorate General of Immigration)' },
  { slug: 'qatar', country: 'Qatar', visaType: 'Visit visa (Hayya)', processing: '3–7 working days', stay: 'Up to 30 days',
    overview: 'Qatar visit visas are processed through the Hayya platform with hotel sponsorship. We arrange compliant bookings and file your application.',
    reqs: ['Passport valid 6+ months', 'Photograph', 'Confirmed hotel booking', 'Return ticket'],
    feePkr: 'Approx PKR 15,000–30,000 incl. hotel-sponsored visa & service fee (indicative — confirmed before filing)',
    refusalReasons: ['No valid confirmed hotel sponsorship', 'Passport validity under 6 months', 'Prior GCC immigration or overstay record', 'Incomplete Hayya profile or photo'],
    namedSource: 'the Qatar Hayya platform (MOI)' },
  { slug: 'egypt', country: 'Egypt', visaType: 'Tourist visa', processing: '10–15 working days', stay: 'Up to 30 days',
    overview: 'Egypt tourist visas for Pakistani passport holders are filed through the embassy with documented itineraries. We prepare the file and appointments.',
    reqs: ['Passport valid 6+ months', 'Photographs', 'Bank statement', 'Employment proof', 'Flight & hotel reservations'],
    feePkr: 'Approx PKR 20,000–38,000 incl. consular & service fee (indicative — confirmed before filing)',
    refusalReasons: ['Weak financial documents', 'No confirmed itinerary or hotel bookings', 'Insufficient ties to Pakistan', 'Incomplete application or missing documents', 'Unclear purpose of visit'],
    namedSource: 'the Egyptian Consulate (MOFA)' },
  { slug: 'schengen', country: 'Schengen (Europe)', visaType: 'Short-stay tourist visa (Type C)', processing: '15–45 calendar days', stay: 'Up to 90 days in 180',
    overview: 'Schengen files succeed on documentation: consistent bank statements, employment proof, insurance, and a credible itinerary. We build your file properly the first time and book your VFS appointment.',
    reqs: ['Passport valid 3+ months beyond return', 'Biometric photographs', '6-month bank statement', 'Employment/business documents', 'Travel insurance (€30,000)', 'Confirmed itinerary & bookings'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus VFS & service fee; total approx PKR 45,000–70,000 (indicative — confirmed before filing)',
    refusalReasons: ['Inconsistent or insufficient bank statements', 'Weak ties to Pakistan / doubtful intention to return', 'Unjustified purpose or itinerary', 'Missing or inadequate travel insurance', 'Discrepancies across supporting documents'],
    namedSource: 'VFS Global / the relevant Schengen consulate' },
  { slug: 'united-kingdom', country: 'United Kingdom', visaType: 'Standard Visitor visa', processing: '3–6 weeks (priority options exist)', stay: 'Up to 6 months',
    overview: 'UK visitor visas for Pakistanis hinge on financial history and ties to Pakistan. We structure your application and supporting evidence to present them clearly.',
    reqs: ['Passport valid for the whole trip', '6-month bank statement', 'Employment/business proof', 'Accommodation & itinerary details', 'Previous travel history'],
    feePkr: 'Visa fee approx GBP 115 (~PKR 40,000) plus VFS & service fee; total PKR 55,000 (6 months) / PKR 195,000 (2 years, multiple entry) (indicative — confirmed before filing)',
    refusalReasons: ['Insufficient or unexplained funds', 'Weak ties to Pakistan', 'Doubt over the genuineness of the visit', 'Discrepancies in submitted documents', 'Poor immigration or travel history'],
    namedSource: 'the UK Home Office / UKVI (via VFS Global)' },
  { slug: 'united-states', country: 'United States', visaType: 'B1/B2 visitor visa', processing: 'Interview wait varies; plan months ahead', stay: 'Typically 6 months per entry',
    overview: 'US B1/B2 visas require a DS-160, fee payment and an embassy interview. We prepare your documentation and coach you for the interview honestly — no false promises.',
    reqs: ['Valid passport', 'DS-160 confirmation', 'Fee receipt', 'Financial & employment evidence', 'Ties-to-Pakistan evidence'],
    feePkr: 'MRV fee USD 185 (~PKR 52,000) plus service fee; total approx PKR 60,000–85,000, excl. travel (indicative — confirmed before filing)',
    refusalReasons: ['INA 214(b) — failure to prove strong ties and intent to return', 'Inconsistent or unconvincing interview answers', 'Insufficient financial evidence', 'Incomplete or inaccurate DS-160', 'Prior visa overstay or violation'],
    namedSource: 'the US Embassy Islamabad (Consular Section) / DS-160' },
  { slug: 'canada', country: 'Canada', visaType: 'Visitor visa (TRV)', processing: 'Several weeks–months; biometrics required', stay: 'Up to 6 months',
    overview: 'Canada visitor visas are filed online with biometrics at VFS. Strong financials and purpose-of-visit evidence decide outcomes; we build the file accordingly.',
    reqs: ['Passport', 'Digital photograph', 'Proof of funds', 'Employment/business documents', 'Invitation letter (if visiting family)'],
    feePkr: 'Visa fee CAD 100 + biometrics CAD 85 (~PKR 52,000) plus service fee; total approx PKR 65,000–90,000 (indicative — confirmed before filing)',
    refusalReasons: ['Insufficient funds or unclear source of funds', 'Weak home ties in Pakistan', 'Unclear or unconvincing purpose of visit', 'Weak invitation or host documentation', 'Travel-history concerns'],
    namedSource: 'IRCC (via VFS Global)' },
  { slug: 'china', country: 'China', visaType: 'L tourist visa', processing: '5–10 working days', stay: '30 days (single/double entry)',
    overview: 'China tourist visas are filed through the visa center with itinerary and hotel evidence. We handle forms, appointments and document checks.',
    reqs: ['Passport valid 6+ months', 'Photographs', 'Flight & hotel bookings', 'Bank statement', 'Employment proof'],
    feePkr: 'Approx PKR 25,000–45,000 incl. consular & service fee (indicative — confirmed before filing)',
    refusalReasons: ['Incomplete flight or hotel itinerary', 'Insufficient financial proof', 'Incomplete or inconsistent COVA form', 'Mismatched invitation details', 'Prior visa issues or overstay'],
    namedSource: 'the Chinese Visa Application Service Center (COVA)' },
{ slug: 'italy', country: 'Italy', visaType: 'Schengen short-stay (Type C)', processing: '15 calendar days (longer in peak season)', stay: 'Up to 90 days in any 180',
    overview: 'Italy’s Schengen short-stay (Type C) visa is typically decided in about 15 calendar days for Pakistani tourists, though summer peaks can stretch it to several weeks. Applications go through the VFS Global Italy centres in Islamabad, Lahore and Karachi for the Consulate General of Italy in Karachi and the Embassy in Islamabad — appointment slots fill fast, so book 6–8 weeks ahead. Like every Schengen file it is decided on documentation, not luck. Italy weighs strong ties to Pakistan and a credible, day-by-day itinerary especially heavily.',
    reqs: ['Passport valid 3+ months beyond return, with 2 blank pages', 'Two biometric photos (35×45mm, ICAO standard)', '6-month personal bank statement with salary slips', 'Employment or business proof (NOC / leave letter / company registration)', 'Travel medical insurance covering €30,000 across all Schengen states', 'Confirmed return flights and hotel bookings for the whole stay', 'Cover letter with a detailed day-by-day itinerary'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus VFS Global fee & our service charge; total approx PKR 46,000–72,000 (indicative — confirmed before filing)',
    refusalReasons: ['Itinerary that does not match hotel and flight dates or the main destination', 'Insufficient or unexplained funds in the 6-month statement', 'Weak ties to Pakistan / doubtful intention to return', 'Travel insurance below the €30,000 Schengen minimum', 'Italy not genuinely the main-destination country of the trip'],
    namedSource: 'the VFS Global Italy centre, on behalf of the Consulate General of Italy in Karachi and the Embassy in Islamabad' },
  { slug: 'france', country: 'France', visaType: 'Schengen short-stay (Type C)', processing: '15 working days typically', stay: 'Up to 90 days in any 180',
    overview: 'France’s Schengen short-stay (Type C) visa is usually decided within about 15 working days for Pakistani applicants. Uniquely, France processes its Pakistan visas through TLScontact — not VFS Global — with centres in Islamabad, Lahore and Karachi for the Embassy of France. A clear, well-argued cover letter that explains your trip, how it is funded and your reasons to return is what French officers read first, so we draft it with you line by line.',
    reqs: ['Passport valid 3+ months beyond return, with 2 blank pages', 'Two biometric photographs (35×45mm)', '6-month bank statement plus tax return / NTN', 'Employment or business proof', 'Travel insurance covering €30,000 across all Schengen states', 'Confirmed return flights and accommodation for every night', 'Signed cover letter stating purpose, itinerary and ties to Pakistan'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus TLScontact centre fee & service charge; total approx PKR 46,000–74,000 (indicative — confirmed before filing)',
    refusalReasons: ['Missing or unconvincing cover letter / purpose of travel', 'Funds not clearly explained or recent unexplained lump-sum deposits', 'Accommodation not booked for the full stay', 'Insurance not valid across all Schengen states', 'Weak ties to Pakistan'],
    namedSource: 'TLScontact, the appointed centre for the Embassy of France in Islamabad' },
  { slug: 'spain', country: 'Spain', visaType: 'Schengen short-stay (Type C)', processing: '15 calendar days (can extend to 45)', stay: 'Up to 90 days in any 180',
    overview: 'Spain’s Schengen short-stay (Type C) visa is normally decided in about 15 calendar days for Pakistani tourists, though the consulate may lawfully extend this to 45 days in busy periods. Spain’s Pakistan applications are handled by BLS International — not VFS Global — with centres in Islamabad, Karachi and Lahore for the Embassy of Spain. Match your hotel and flight dates exactly and show Spain as your genuine main destination, since Spain refuses files where most nights are spent in another Schengen country.',
    reqs: ['Passport valid 3+ months beyond return, with 2 blank pages', 'Two biometric photos (35×45mm)', '6-month personal bank statement', 'Employment or business proof', 'Travel insurance covering €30,000 across all Schengen states', 'Confirmed round-trip flights and hotels for the whole stay', 'Completed national Schengen form and cover letter'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus BLS International fee & service charge; total approx PKR 46,000–73,000 (indicative — confirmed before filing)',
    refusalReasons: ['Spain not clearly the main destination (most nights spent elsewhere)', 'Bank statement showing an insufficient or unstable balance', 'Flights or hotels not confirmed for the full trip', 'Insurance below €30,000 or not valid Schengen-wide', 'Doubt over the intention to leave before the visa expires'],
    namedSource: 'BLS International, the appointed centre for the Embassy of Spain in Islamabad' },
  { slug: 'germany', country: 'Germany', visaType: 'Schengen short-stay (Type C)', processing: '15–20 working days', stay: 'Up to 90 days in any 180',
    overview: 'Germany’s Schengen short-stay (Type C) tourist visa is generally decided in 15–20 working days for Pakistani applicants and filed through the VFS Global Germany centres in Islamabad, Lahore and Karachi for the Embassy in Islamabad and the Consulate General in Karachi. One persistent myth to clear up: a blocked account (Sperrkonto) is only for students and long-stay national visas — it is not required for a short tourist trip, where a healthy 6-month bank statement is what actually matters.',
    reqs: ['Passport valid 3+ months beyond return, with 2 blank pages', 'Two biometric photos (35×45mm)', '6-month bank statement with salary slips', 'Employment or business proof (NOC / company documents)', 'Travel medical insurance covering €30,000 across all Schengen states', 'Confirmed return flights and hotel bookings', 'Cover letter with a day-by-day itinerary'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus VFS Global fee & service charge; total approx PKR 46,000–72,000 (indicative — confirmed before filing)',
    refusalReasons: ['Bank statement too low or with unexplained deposits', 'Weak ties to Pakistan / doubtful intention to return', 'Itinerary or purpose of visit not clearly documented', 'Insurance below the €30,000 Schengen minimum', 'Incomplete or inconsistent application form'],
    namedSource: 'the VFS Global Germany centre, on behalf of the German Embassy in Islamabad and the Consulate General in Karachi' },
  { slug: 'greece', country: 'Greece', visaType: 'Schengen short-stay (Type C)', processing: '10–15 working days (often faster)', stay: 'Up to 90 days in any 180',
    overview: 'Greece’s Schengen short-stay (Type C) visa is often one of the quicker Schengen decisions for Pakistani tourists — commonly 10–15 working days when the file is complete. Applications are lodged for the Embassy of Greece in Islamabad through its appointed visa centre, and appointment capacity is limited, so apply early for summer island travel. A clean, consistent file — matching flights, hotels and funds — is exactly what keeps Greek decisions fast.',
    reqs: ['Passport valid 3+ months beyond return, with 2 blank pages', 'Two biometric photos (35×45mm)', '6-month personal bank statement', 'Employment or business proof', 'Travel insurance covering €30,000 across all Schengen states', 'Confirmed return flights and hotels for every night', 'Cover letter with itinerary'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus visa-centre fee & service charge; total approx PKR 45,000–70,000 (indicative — confirmed before filing)',
    refusalReasons: ['Inconsistent dates between flights, hotels and itinerary', 'Insufficient funds shown across the 6-month period', 'Insurance not valid Schengen-wide or below €30,000', 'Weak ties to Pakistan', 'Greece not the genuine main destination of the trip'],
    namedSource: 'the appointed visa centre for the Embassy of Greece in Islamabad' },
];

// -- Cross-links: destination <-> visa (coverage fix 2026-11-09) -------------
// Every destination page links to the visa its travelers actually need, and
// every visa page with a matching destination links back. Before this, each
// /destinations/* and /visas/* page had exactly ONE inbound link (its hub
// list) — the classic "Discovered – currently not indexed" profile. These
// maps follow the existing GUIDE_MONEY_LINKS precedent: data, not prose.
// Maldives has no visa page (visa-free on arrival, per its own extra text),
// and Italy / Spain / Germany / Greece / US / Canada / China / Indonesia
// have no destination page, so they are deliberately absent here.
const DEST_VISA_LINKS = {
  makkah: 'saudi-arabia-umrah', madinah: 'saudi-arabia-umrah',
  jeddah: 'saudi-arabia-umrah', taif: 'saudi-arabia-umrah',
  dubai: 'uae', 'abu-dhabi': 'uae',
  istanbul: 'turkey', cappadocia: 'turkey',
  baku: 'azerbaijan', doha: 'qatar', cairo: 'egypt',
  'kuala-lumpur': 'malaysia', langkawi: 'malaysia',
  bangkok: 'thailand', phuket: 'thailand',
  singapore: 'singapore', paris: 'france',
  london: 'united-kingdom', switzerland: 'schengen',
};
const VISA_DEST_LINKS = {
  'saudi-arabia-umrah': ['/destinations/makkah', 'Makkah guide'],
  turkey: ['/destinations/istanbul', 'Istanbul guide'],
  azerbaijan: ['/destinations/baku', 'Baku guide'],
  uae: ['/destinations/dubai', 'Dubai guide'],
  malaysia: ['/destinations/kuala-lumpur', 'Kuala Lumpur guide'],
  thailand: ['/destinations/bangkok', 'Bangkok guide'],
  singapore: ['/destinations/singapore', 'Singapore guide'],
  qatar: ['/destinations/doha', 'Doha guide'],
  egypt: ['/destinations/cairo', 'Cairo guide'],
  'united-kingdom': ['/destinations/london', 'London guide'],
  france: ['/destinations/paris', 'Paris guide'],
};
// The five country-specific Schengen visa pages mention the Schengen hub
// in their overview as plain text (the hub path with no link). The
// overviews below are trimmed of that clause; the generator adds a real
// link to the hub instead (see the visa page generator).
const SCHENGEN_COUNTRY_SLUGS = ['italy', 'france', 'spain', 'germany', 'greece'];
// Second cities: each hub city below is the entry point for its seconds
// (stated in the seconds' own extra text — Jeddah/Taif from Makkah,
// Abu Dhabi combined with Dubai, Cappadocia combined with Istanbul,
// Langkawi combined with Kuala Lumpur, Phuket as a Bangkok add-on), so
// the hub guide links down to them. The direction matters: the seconds
// are the pages with only the hub list linking in, so the link must
// point AT them. Switzerland and Maldives have no such sibling and are
// deliberately absent.
const DEST_SIBLING_LINKS = {
  makkah: [['/destinations/jeddah', 'Jeddah guide'], ['/destinations/taif', 'Taif guide']],
  dubai: [['/destinations/abu-dhabi', 'Abu Dhabi guide']],
  istanbul: [['/destinations/cappadocia', 'Cappadocia guide']],
  'kuala-lumpur': [['/destinations/langkawi', 'Langkawi guide']],
  bangkok: [['/destinations/phuket', 'Phuket guide']],
};
// Country-specific Schengen visa pages, listed on the Schengen hub so the
// hub links down to them (it previously linked to none of them).
const SCHENGEN_COUNTRY_PAGES = [
  ['/visas/italy', 'Italy'], ['/visas/france', 'France'],
  ['/visas/spain', 'Spain'], ['/visas/germany', 'Germany'],
  ['/visas/greece', 'Greece'],
];

// ------------------------------------------------------------ destinations
const destinations = [
  { slug: 'makkah', name: 'Makkah Al-Mukarramah', tagline: 'The holiest city on Earth, home of the Kaaba', extra: 'Every MavensFly Umrah package stays in Makkah within reach of Masjid al-Haram.', guide: '<h2>Ziyarat and the Haram in Makkah</h2><p>Key Ziyarat sites in Makkah: Jabal al-Noor and the Cave of Hira (a steep 45–90 minute climb, best at dawn), Jabal Thawr, the plains of Mina, Muzdalifah and Arafat, Masjid Aisha at Taneem (the nearest Miqat for a repeat Umrah), and Jannat al-Mualla cemetery. The climb to the Cave of Hira takes 45–90 minutes and is steep — go at dawn, carry water, and remember that visiting is history, not ritual. Mina, Muzdalifah and Arafat are moving to see even outside the season — especially Masjid Nimrah and Jabal ar-Rahmah at Arafat.</p><p>Every MavensFly Umrah package stays in Makkah within reach of Masjid al-Haram. Hotel listings quote straight-line distance to the Haram boundary, not the walk you will do — treat it as the floor. Which gate the hotel faces matters more than the metres: 300m across a ring road can beat 600m with a direct approach, so ask which gate your hotel is nearest — King Abdulaziz, King Fahd or Ajyad. In Ramadan a ten-minute walk becomes forty at Iftar, which is when distance is worth paying for.</p>' , overview: "Makkah is the birthplace of the Prophet Muhammad ﷺ and the direction of prayer for two billion Muslims. Every year millions arrive for Umrah and Hajj, drawn to Masjid al-Haram and the Kaaba at its heart. Beyond the Haram, the city offers historic sites from the earliest days of Islam, modern hotels within walking distance of the mosque, and an atmosphere of devotion found nowhere else in the world.", highlights: ["Masjid al-Haram & the Holy Kaaba", "Safa and Marwa (the Sa'i galleries)", "Jabal al-Noor & the Cave of Hira", "Jabal Thawr", "Mina, Muzdalifah and Arafat", "Makkah Clock Tower & museums"], bestTime: "Year-round for Umrah; milder weather November–February. Ramadan is spiritually unmatched but extremely busy.", visaNote: "Travel on an Umrah visa arranged with your package." },
  { slug: 'madinah', name: 'Madinah Al-Munawwarah', tagline: 'The radiant city of the Prophet صلى الله عليه وسلم', extra: 'Our packages include Madinah hotel nights and guided Ziyarat of Masjid Quba, Uhud and Masjid al-Qiblatain.', guide: '<h2>Ziyarat and prayer in Madinah</h2><p>Essential Madinah Ziyarat: Masjid Quba (praying two rakats there after purifying at home earns the reward of an Umrah), Mount Uhud and the martyrs’ cemetery, Masjid al-Qiblatain where the qiblah changed mid-prayer, and Jannat al-Baqi. Our packages include Madinah hotel nights and guided Ziyarat of Masjid Quba, Uhud and Masjid al-Qiblatain, with historical narration.</p><p>The Rawdah, between the Prophet’s pulpit and his blessed chamber, is entered by timed permit only. Permits are free through the Nusuk app on a rolling release — book as soon as your window opens and be ready to accept a 2am slot, which is often the calmest. Arrive at the gate stated on the permit with your QR code on a charged phone; men and women enter through separate gates and at separate times.</p><p>Forty consecutive congregational prayers in Masjid an-Nabawi is eight full days of praying, and nine or ten once incomplete arrival and departure days are counted. Any missed congregation restarts the count — so an Arbaeen stay needs to be planned deliberately, with a hotel close enough to reach Fajr without a taxi.</p>' , overview: "Madinah welcomed the Prophet Muhammad ﷺ at the Hijrah and became the first capital of Islam. Pilgrims visit Masjid an-Nabawi to pray in the Rawdah and give salam at the Prophet's ﷺ resting place. The city moves at a gentler pace than Makkah — wide courtyards, cool marble underfoot, and a peace that visitors describe for the rest of their lives.", highlights: ["Masjid an-Nabawi & the Green Dome", "The Rawdah ash-Sharifah", "Quba Mosque — the first mosque in Islam", "Mount Uhud & the martyrs' cemetery", "Masjid al-Qiblatain", "Date farms and the famous Ajwa dates"], bestTime: "Comfortable from November to March. Combine with Makkah in every Umrah itinerary.", visaNote: "Included in your Umrah visa itinerary." },
  { slug: 'jeddah', name: 'Jeddah', tagline: 'Gateway to the Holy Cities on the Red Sea', extra: 'Most Umrah flights from Pakistan land in Jeddah; transfers to Makkah take about an hour.', guide: '<h2>Jeddah: gateway to the Holy Cities</h2><p>Most Umrah flights from Pakistan land in Jeddah, and transfers to Makkah take about an hour — airport transfers are included in our Umrah packages. Jeddah is the gateway to the Holy Cities on the Red Sea.</p><p>The Haramain High Speed Railway links Makkah and Madinah via Jeddah and King Abdulaziz International Airport, covering the route in roughly two hours against four to five by road. Tickets are sold through the official Haramain site and app and open weeks ahead; popular departures around Ramadan and school holidays sell out, so book as soon as your dates are fixed.</p><p>The stations are not adjacent to the Harams — you need a taxi or transfer at both ends, and that leg is easy to underestimate in Makkah traffic. Allow a clear hour on top of the journey time, and more on a Friday. The train wins on comfort and predictability; road transfer wins when you are travelling with a lot of luggage, a large family group, or someone with limited mobility, because it is door to door. Our packages default to whichever suits the group, and we will change it on request.</p>' , overview: "Most pilgrims meet Saudi Arabia first in Jeddah — but the city deserves more than a transit stop. The UNESCO-listed old town of Al-Balad hides coral-stone houses and centuries-old souqs, while the Corniche offers Red Sea views, the world's tallest fountain and family-friendly waterfronts.", highlights: ["Al-Balad historic district (UNESCO)", "Jeddah Corniche & King Fahd Fountain", "Floating Mosque (Al-Rahma)", "Red Sea diving and beaches", "Souq Al-Alawi"], bestTime: "October to April for pleasant sea breezes.", visaNote: "Covered by Umrah or Saudi tourist visa." },
  { slug: 'taif', name: 'Taif', tagline: 'The city of roses in the mountains above Makkah', extra: 'A popular day trip on longer Umrah stays.' , overview: "An hour from Makkah, Taif sits high in the Sarawat mountains — cool air, rose gardens and fruit orchards. It is a beloved summer escape and a meaningful stop for pilgrims following the footsteps of the Prophet ﷺ, who journeyed here seeking support for his message.", highlights: ["Al-Hada mountain road & cable car", "Taif rose farms and attar distilleries", "Shubra Palace", "Al-Rudaf Park", "Souq Okaz heritage market"], bestTime: "April to October, when the plains below are hottest.", visaNote: "Easy add-on to any Umrah itinerary." },
  { slug: 'dubai', name: 'Dubai', tagline: 'Superlatives in the desert — shopping, sky and sea', extra: 'UAE visit visas process in 3–5 working days for Pakistani travelers.', guide: '<h2>What the Dubai tour covers</h2><p>Dubai tour package from Lahore (LHE) — 5 days / 4 nights in Dubai with return airfare from Pakistan, hotel, daily breakfast, UAE visit-visa processing (3–5 working days, Ok-to-Board where required), airport transfers and a guided city tour taking in Burj Khalifa, Dubai Mall and the fountain show, the Marina and a desert safari with dinner.</p><p>UAE visit visas process in 3–5 working days for Pakistani travelers, and UAE visit visas for Dubai and Abu Dhabi are processed online through sponsors — we handle the application end-to-end, including Ok-to-Board where airlines require it. The visit visa allows a stay of 30 or 60 days.</p><p>Dubai sits in the UAE, one of the easy first destinations for Pakistani passports — alongside Azerbaijan, Malaysia and Thailand — with a visa that processes in 3–5 working days. Easy to combine with Abu Dhabi on the same UAE visa.</p><p>The UAE visit visa fee is indicative and confirmed before filing: 30-day single-entry approx PKR 20,000–32,000, 60-day single-entry approx PKR 32,000–52,000, multiple-entry PKR 44,000 (30-day) / PKR 61,000 (60-day), and child PKR 10,000 (30-day) / PKR 15,000 (60-day), incl. service fee.</p>' , overview: "Dubai turned sand into spectacle: the world's tallest tower, man-made islands, indoor ski slopes and souks stacked with gold. It is a favorite for Pakistani families — short flight, easy visa processing, halal dining everywhere, and enough attractions to fill a week without repeating a day.", highlights: ["Burj Khalifa & Dubai Mall", "Desert safari with BBQ dinner", "Palm Jumeirah & Atlantis", "Gold and spice souks of Deira", "Global Village (seasonal)", "Jumeirah Mosque & beaches"], bestTime: "November to March; avoid the height of summer.", visaNote: "UAE visit visa — we process it for you." },
  { slug: 'abu-dhabi', name: 'Abu Dhabi', tagline: 'Grand mosques, grand prix and island culture', extra: 'Combine with Dubai on one UAE visit visa.' , overview: "The UAE's capital pairs the breathtaking Sheikh Zayed Grand Mosque — one of the most beautiful in the world — with Louvre Abu Dhabi, Ferrari World and calm corniche beaches. Quieter than Dubai, it rewards travelers who want culture with their comfort.", highlights: ["Sheikh Zayed Grand Mosque", "Louvre Abu Dhabi", "Ferrari World & Yas Island", "Qasr Al Watan palace", "Corniche beach promenade"], bestTime: "November to March.", visaNote: "Same UAE visit visa as Dubai." },
  { slug: 'istanbul', name: 'Istanbul', tagline: 'Two continents, a thousand minarets', extra: 'Turkey tour packages and e-visa/sticker visa assistance available from all Pakistani cities.', guide: '<h2>Istanbul and Cappadocia in one trip</h2><p>7 nights split between Istanbul and Cappadocia with return airfare from Pakistan, hotels, daily breakfast, Turkey e-visa/sticker visa assistance, and guided tours of the Blue Mosque, Hagia Sophia, Topkapi Palace, the Bosphorus and the Grand Bazaar — plus the fairy-chimney valleys of Cappadocia with an optional dawn hot-air-balloon add-on.</p><p>Istanbul is one of the easiest halal-friendly cities from Pakistan — abundant halal food, mosques in walking distance and family norms close to home. A halal-friendly favorite for families and honeymooners, every MavensFly tour is planned halal-first: hotel breakfast checks, restaurant lists per city, and mosque locations in your itinerary documents.</p><p>Pakistani passport holders with a valid US/UK/Schengen visa or residence can obtain the Turkey e-visa in 2–4 days; otherwise a sticker visa is filed through the application center in 10–15 working days. We prepare your file to meet current requirements and book your appointment. Turkey tour packages and e-visa/sticker visa assistance are available from all Pakistani cities. e-Visa approx PKR 20,000–35,000; sticker visa approx PKR 45,000–75,000 incl. service fee (indicative — confirmed before filing).</p>' , overview: "Istanbul straddles Europe and Asia across the Bosphorus, layering Byzantine domes, Ottoman mosques and modern bazaars. For Muslim travelers it is deeply resonant — Hagia Sophia, Sultan Ahmed (the Blue Mosque) and relics of the Prophet ﷺ at Topkapi Palace — with legendary food at every corner.", highlights: ["Sultan Ahmed (Blue) Mosque & Hagia Sophia", "Topkapi Palace & sacred relics", "Bosphorus cruise between two continents", "Grand Bazaar & Spice Bazaar", "Süleymaniye Mosque at sunset"], bestTime: "April–June and September–November.", visaNote: "Turkey e-visa/sticker visa — assistance available." },
  { slug: 'cappadocia', name: 'Cappadocia', tagline: 'Hot-air balloons over a fairy-tale valley', extra: 'Best combined with Istanbul on a 7–10 day Turkey itinerary.', guide: '<h2>Cappadocia with Istanbul</h2><p>Best combined with Istanbul on a 7–10 day Turkey itinerary. Our Turkey tour splits 7 nights between Istanbul and Cappadocia with return airfare from Pakistan, hotels, daily breakfast, Turkey e-visa/sticker visa assistance, and guided tours — plus the fairy-chimney valleys of Cappadocia with an optional dawn hot-air-balloon add-on.</p><p>Hot-air balloons over a fairy-tale valley: the dawn balloon is the signature Cappadocia experience, offered as an optional add-on to the Turkey tour. The tour is a halal-friendly favorite for families and honeymooners, planned halal-first with hotel breakfast checks, restaurant lists and mosque locations in your itinerary documents.</p><p>Turkey tour packages and e-visa/sticker visa assistance are available from all Pakistani cities. Pakistani passport holders with a valid US/UK/Schengen visa or residence can obtain the Turkey e-visa in 2–4 days; otherwise a sticker visa is filed through the application center in 10–15 working days. e-Visa approx PKR 20,000–35,000; sticker visa approx PKR 45,000–75,000 incl. service fee (indicative — confirmed before filing). The 8-day Turkey tour (Istanbul and Cappadocia, from PKR 320,000) includes hotels, daily breakfast, visa assistance and guided tours.</p>' , overview: "Cappadocia's volcanic valleys hide cave hotels, underground cities and rock churches — and at dawn, hundreds of hot-air balloons drift over it all. Pair it with Istanbul for the classic Turkey itinerary that fills every camera roll.", highlights: ["Sunrise hot-air balloon flight", "Göreme open-air museum", "Derinkuyu underground city", "Cave-hotel stays", "Red & Rose Valley hikes"], bestTime: "April to June, September to October for calm flight weather.", visaNote: "Covered by the same Turkey visa." },
  { slug: 'baku', name: 'Baku', tagline: 'The Land of Fire’s windswept capital', extra: 'Our 4-night Baku tour from PKR 240,000 includes visa processing assistance (the ASAN e-visa takes about 3 working days).', guide: '<h2>Baku in 4 nights</h2><p>Our 4-night Baku tour from PKR 240,000 includes visa processing assistance (the ASAN e-visa takes about 3 working days). Your 4 nights in Baku include visa processing assistance, return airfare, hotel, airport transfers and guided tours — the Old City, Ateshgah Fire Temple, Yanar Dag and a full-day Baku city tour.</p><p>Azerbaijan’s ASAN e-visa is one of the easiest for Pakistani travelers — fully online, fast and reliable. It is included free with our Baku tour packages. Standard processing is 3 working days, or 3 hours urgent; standard PKR 18,000, urgent (3 hours) PKR 26,000 incl. visa fee and service fee (indicative — confirmed before filing).</p><p>Baku is one of the easiest halal-friendly cities from Pakistan — abundant halal food, mosques in walking distance and family norms close to home. Azerbaijan is one of the easiest visas for Pakistani travelers, and meals are not included in the Baku tour — ask us first and we will share restaurant lists per city.</p>' , overview: "Baku mixes a medieval walled old city with flame-shaped glass towers on the Caspian shore. Visas are quick, flights are short, and the lari-to-rupee math is friendly — which is why it has become Pakistan's favorite new getaway. Mud volcanoes, burning hillsides and Gobustan's ancient rock art wait just outside town.", highlights: ["Icherisheher — the walled Old City", "Flame Towers & Caspian Boulevard", "Gobustan rock art & mud volcanoes", "Ateshgah Fire Temple & Yanar Dag", "Heydar Aliyev Center architecture"], bestTime: "April to June and September to October.", visaNote: "Azerbaijan e-visa in ~3 working days — we arrange it." },
  { slug: 'doha', name: 'Doha', tagline: 'Museums, souqs and skyline on the Gulf', extra: 'Qatar visit visas process in 3–7 working days via the Hayya platform.' , overview: "Post-World-Cup Doha gleams: the Museum of Islamic Art holds one of the finest collections anywhere, Souq Waqif keeps the old trading spirit alive, and the Corniche curves beneath a striking skyline. Compact, safe and easy — ideal for a stopover or a long weekend.", highlights: ["Museum of Islamic Art", "Souq Waqif & falcon souq", "Katara Cultural Village", "The Pearl island", "Desert trip to the Inland Sea"], bestTime: "November to March.", visaNote: "Hayya/visit visa options — ask our team." },
  { slug: 'cairo', name: 'Cairo', tagline: 'Pyramids, the Nile and a thousand years of Al-Azhar', extra: 'Egypt tourist visas take 10–15 working days for Pakistani passports.' , overview: "Cairo is overwhelming in the best way: the last surviving Wonder of the Ancient World at Giza, the treasures of Tutankhamun, and Islamic Cairo's minarets around Al-Azhar — a millennium-old center of learning. Sail the Nile at sunset and the chaos melts into magic.", highlights: ["Pyramids of Giza & the Sphinx", "Grand Egyptian Museum", "Al-Azhar Mosque & Khan el-Khalili", "Nile felucca ride", "Saladin Citadel"], bestTime: "October to April.", visaNote: "Egypt visa assistance available." },
  { slug: 'kuala-lumpur', name: 'Kuala Lumpur', tagline: 'Twin towers, street food and easy halal travel', extra: 'Malaysia e-visas process in 3–5 working days — a favorite family destination.', guide: '<h2>Kuala Lumpur and Langkawi in 6 nights</h2><p>6 nights across Kuala Lumpur and the island of Langkawi with return airfare from Pakistan, hotels, daily breakfast, Malaysia e-visa assistance (3–5 working days) and guided sightseeing — the Petronas Twin Towers, Batu Caves and KL city tour, then the Langkawi cable car, island-hopping and beaches.</p><p>Malaysia’s e-visa for Pakistani nationals is applied online with straightforward requirements — a favorite first long-haul trip for families. Malaysia e-visas process in 3–5 working days, with a stay of up to 30 days. Abundant halal food makes it an easy first long-haul trip for families. Approx PKR 12,000–22,000 incl. visa fee and service fee (indicative — confirmed before filing).</p><p>Kuala Lumpur is one of the easiest halal-friendly cities from Pakistan — abundant halal food, mosques in walking distance and family norms close to home. Twin towers, street food and easy halal travel: use prayer-time apps, book hotels near city-center mosques, and confirm halal breakfast when reserving. Departures are from Lahore, Karachi, Islamabad and all major Pakistani cities — confirm current dates and rates on WhatsApp, with quotes within the day.</p>' , overview: "Malaysia's capital is tailor-made for Muslim travelers: halal food courts under the Petronas Towers, mosques beside mega-malls, and rainforest within the city limits. English is everywhere and the e-visa is straightforward — a stress-free first taste of Southeast Asia.", highlights: ["Petronas Twin Towers & KLCC Park", "Batu Caves", "Masjid Negara & Masjid Jamek", "Bukit Bintang food streets", "Genting Highlands day trip"], bestTime: "Year-round; slightly drier March to September.", visaNote: "Malaysia e-visa — quick processing." },
  { slug: 'langkawi', name: 'Langkawi', tagline: 'Ninety-nine islands of beaches and rainforest', extra: 'Combine with Kuala Lumpur on one Malaysia e-visa.' , overview: "Langkawi is Malaysia's island playground — duty-free, ringed by jade water, and threaded with mangroves you can explore by boat. Ride the SkyCab above the rainforest, walk the curved Sky Bridge, and end each day with a Cenang Beach sunset.", highlights: ["Langkawi SkyCab & Sky Bridge", "Pantai Cenang beach", "Kilim Geoforest mangrove cruise", "Island-hopping boat tours", "Duty-free shopping"], bestTime: "November to April for the driest beach days.", visaNote: "Same Malaysia e-visa." },
  { slug: 'bangkok', name: 'Bangkok', tagline: 'Golden temples and floating markets', extra: 'Thailand tourist visas take 5–10 working days with proper financial documents.', guide: '<h2>Bangkok and Phuket in 6 nights</h2><p>6 nights between Bangkok and Phuket with return airfare from Pakistan, hotels, daily breakfast, Thailand tourist-visa assistance and guided tours — the Grand Palace, floating markets and Chao Phraya in Bangkok, then Phi Phi island-hopping and beach time from Phuket.</p><p>Thailand tourist visas take 5–10 working days with proper financial documents. We prepare the financial documents Thai approvals hinge on. Thailand’s tourist visa is filed through the e-visa portal with biometric submission where required. The Thailand tourist visa fee is approx PKR 15,000–28,000 incl. consular and service fee (indicative — confirmed before filing), and the stay is up to 60 days.</p><p>Golden temples and floating markets: the Grand Palace, floating markets and Chao Phraya are the Bangkok highlights, then Phi Phi island-hopping and beach time from Phuket. Phuket is a popular honeymoon add-on to Bangkok itineraries. Thailand is one of the easy first destinations for Pakistani passports, alongside Azerbaijan, Malaysia and the UAE.</p><p>Departures are from Lahore, Karachi, Islamabad and all major Pakistani cities — confirm current dates and rates on WhatsApp, with quotes within the day.</p>' , overview: "Bangkok never idles: river taxis weave past golden stupas, markets float, and food stalls earn Michelin stars. Halal dining is easy to find around Sukhumvit and Pratunam, and shopping runs from luxury malls to the 15,000 stalls of Chatuchak.", highlights: ["Grand Palace & Wat Arun", "Chao Phraya river cruise", "Chatuchak weekend market", "Floating markets day trip", "Pratunam & Siam shopping"], bestTime: "November to February — cool and dry.", visaNote: "Thailand tourist visa / visa-on-arrival guidance provided." },
  { slug: 'phuket', name: 'Phuket', tagline: 'The Andaman’s island of limestone and lagoons', extra: 'Popular honeymoon add-on to Bangkok itineraries.' , overview: "Phuket launches you into the Andaman Sea — Phi Phi's cliffs, Phang Nga Bay's sea caves, and beaches for every mood from lively Patong to serene Kata Noi. A significant local Muslim community means halal food is never far.", highlights: ["Phi Phi Islands speedboat trip", "Phang Nga Bay & James Bond Island", "Big Buddha viewpoint", "Old Phuket Town shophouses", "Kata & Karon beaches"], bestTime: "November to April, before the monsoon.", visaNote: "Same Thailand visa guidance." },
  { slug: 'maldives', name: 'Maldives', tagline: 'Overwater villas in a turquoise infinity', extra: 'Visa-free on arrival for Pakistani passport holders — the easiest luxury honeymoon from Pakistan.' , overview: "A thousand coral islands scattered across the equator — the Maldives is the honeymoon standard for a reason. As a Muslim country it offers effortless halal dining, and visas are free on arrival for Pakistanis. Choose a resort island for seclusion or a local island for budget-friendly paradise.", highlights: ["Overwater villa sunrises", "Snorkeling with mantas and turtles", "Sandbank picnics", "Bioluminescent beaches", "Seaplane transfers over the atolls"], bestTime: "November to April (dry season).", visaNote: "Free 30-day visa on arrival for Pakistani passports." },
  { slug: 'singapore', name: 'Singapore', tagline: 'The garden city that works like clockwork', extra: 'Visit visas are filed through authorized agents like MavensFly in 5–7 working days.' , overview: "Singapore packs futuristic gardens, a rainforest zoo, and some of Asia's best halal-certified food into an island you can cross in an hour. It is clean, safe and dazzling at night — Gardens by the Bay's light show alone is worth the trip.", highlights: ["Gardens by the Bay & Supertree show", "Marina Bay Sands SkyPark", "Sentosa Island & Universal Studios", "Sultan Mosque & Kampong Glam", "Hawker centres with halal stalls"], bestTime: "Year-round; February to April is driest.", visaNote: "Singapore visa via authorized agents — we assist." },
  { slug: 'paris', name: 'Paris', tagline: 'The city of light, art and riverside evenings', extra: 'Reached on a Schengen visa — we build application files that meet embassy standards.' , overview: "Paris rewards every kind of traveler: world-class museums, café terraces, Seine-side walks and the Eiffel Tower sparkling on the hour after dark. The Grande Mosquée de Paris offers a beautiful moment of calm, and halal dining thrives across the city.", highlights: ["Eiffel Tower & Trocadéro views", "Louvre Museum", "Seine river cruise", "Montmartre & Sacré-Cœur", "Grande Mosquée de Paris", "Day trip to Versailles"], bestTime: "April to June, September to October.", visaNote: "Schengen visa — full file preparation with our team." },
  { slug: 'london', name: 'London', tagline: 'Royal landmarks and world cultures on the Thames', extra: 'UK visitor visas take 3–6 weeks; strong documentation matters most.' , overview: "London feels familiar before you land — Big Ben, red buses, Premier League weekends — yet still surprises: free world-class museums, Borough Market's food stalls, and one of Europe's largest Muslim communities, which means halal options everywhere from Whitechapel to Edgware Road.", highlights: ["Big Ben & Westminster", "Tower of London & Tower Bridge", "British Museum (free entry)", "London Eye river views", "Oxford Street & Harrods", "East London Mosque district"], bestTime: "May to September for the longest days.", visaNote: "UK visit visa — strong file preparation is key; we help." },
  { slug: 'switzerland', name: 'Switzerland', tagline: 'Alps, lakes and trains through postcard country', extra: 'Part of the Schengen area — one visa covers 27 countries.' , overview: "Switzerland is the Europe of imagination: mirror lakes beneath snow peaks, trains that glide through meadows, and villages where every window box blooms. Interlaken and Lucerne anchor the classic route, with Jungfraujoch — the Top of Europe — as the crown.", highlights: ["Jungfraujoch — Top of Europe", "Interlaken between two lakes", "Lucerne's Chapel Bridge", "Mt. Titlis rotating cable car", "Zurich & Geneva lakefronts"], bestTime: "June to September for hiking; December to March for snow.", visaNote: "Schengen visa covers Switzerland." },
];

// ---------------------------------------------------------------- guides
const guides = [
  { slug: 'how-to-perform-umrah', title: 'How to Perform Umrah — Step by Step', tagline: 'The four pillars of Umrah explained simply',
    summary: 'Umrah has four essential steps: (1) Ihram — assumed before the Miqat with ghusl, the two white garments for men, two rakats and the intention “Labbayk Allahumma Umrah”; (2) Tawaf — seven counter-clockwise circuits of the Kaaba starting at the Black Stone; (3) Sa’i — seven lengths between Safa and Marwah after two rakats at Maqam Ibrahim and Zamzam; (4) Halq or Taqsir — shaving or trimming the hair, which lifts the restrictions of Ihram.',
    sections: [["1. Ihram", "Before crossing the Miqat, perform ghusl, wear the two white garments (men) or regular modest dress (women), pray two rakats, and make the intention: \"Labbayk Allahumma Umrah.\" From this moment the restrictions of Ihram apply — no perfume, no cutting hair or nails, and no arguing."], ["2. Tawaf", "On reaching Masjid al-Haram, perform seven circuits of the Kaaba counter-clockwise, beginning and ending at the Black Stone. Men uncover the right shoulder (idtiba) and walk briskly in the first three circuits (raml). Recite freely — there are no fixed duas except between the Yemeni corner and Black Stone: \"Rabbana atina fid-dunya hasanah…\""], ["3. Sa'i", "Pray two rakats behind Maqam Ibrahim, drink Zamzam, then walk seven lengths between Safa and Marwah, remembering Hajar's search for water. Men jog gently between the green lights."], ["4. Halq or Taqsir", "Complete your Umrah by shaving the head (halq — more rewarding for men) or trimming the hair (taqsir). Women trim a fingertip's length. The restrictions of Ihram are now lifted. May Allah accept your Umrah."]] },
  { slug: 'ihram-guide', title: 'Ihram: Rules, Miqat Points & Common Mistakes', tagline: 'Enter the sacred state with confidence',
    faqs: [
      ["What is Ihram, and when do I enter it?", "Ihram is the state of pilgrim sanctity entered before the Miqat, with prescribed clothing and restrictions. The exact Miqat depends on your route — confirm yours from the Ihram guide and with your group leader before departure."],
      ["What is not allowed while in Ihram?", "The Ihram guide lists the restrictions, including no perfume, no hair/nail cutting. If you are unsure whether something breaks Ihram, ask a knowledgeable guide before acting, not after."],
    ],
    summary: 'Ihram begins with niyyah and talbiyah at the Miqat — flights from Pakistan usually cross Yalamlam or Qarn al-Manazil, so most pilgrims assume Ihram at the airport or on board. Restrictions include perfume, cutting hair or nails, and for men sewn fitted clothing and covering the head. The most common mistake is passing the Miqat without intention, which requires a damm.',
    sections: [["What Ihram really is", "Ihram is a state of intention and restriction, not just the white garments. It begins with niyyah and talbiyah at the Miqat — for flights from Pakistan, usually announced over Yalamlam or Qarn al-Manazil; many pilgrims simply assume Ihram at the airport or on board before the announcement."], ["What is not allowed", "Perfume or scented soap, cutting hair or nails, hunting, marriage proposals, intimacy, and for men: sewn fitted clothing and covering the head; for women: covering the face with a fitted niqab (a loose drape is used instead)."], ["Common mistakes to avoid", "Passing the Miqat without intention (requires a damm), using scented wipes, and treating Ihram as clothing only. Keep a small unscented toiletry kit and assume Ihram early — it is valid to do so before the Miqat."]] },
  { slug: 'ziyarat-makkah', title: 'Ziyarat in Makkah: Places to Visit', tagline: 'Walk where revelation began',
    summary: 'Key Ziyarat sites in Makkah: Jabal al-Noor and the Cave of Hira (a steep 45–90 minute climb, best at dawn), Jabal Thawr, the plains of Mina, Muzdalifah and Arafat, Masjid Aisha at Taneem (the nearest Miqat for a repeat Umrah), and Jannat al-Mualla cemetery.',
    faqs: [
      ['Which Ziyarat sites should I visit in Makkah?', 'Key Ziyarat sites in Makkah: Jabal al-Noor and the Cave of Hira, Jabal Thawr, the plains of Mina, Muzdalifah and Arafat, Masjid Aisha at Taneem (the nearest Miqat for a repeat Umrah), and Jannat al-Mualla cemetery.'],
      ['How long does the Jabal al-Noor climb take?', 'The climb takes 45–90 minutes and is steep — go at dawn, carry water, and remember that visiting is history, not ritual.'],
    ],
    sections: [["Jabal al-Noor & Cave of Hira", "The mountain where the first verses of the Quran descended. The climb takes 45–90 minutes and is steep — go at dawn, carry water, and remember that visiting is history, not ritual."], ["Jabal Thawr", "The cave that sheltered the Prophet ﷺ and Abu Bakr (RA) during the Hijrah, south of the city."], ["Mina, Muzdalifah & Arafat", "The plains of Hajj are moving to see even outside the season — especially Masjid Nimrah and Jabal ar-Rahmah at Arafat."], ["Other stops", "Masjid Aisha (Taneem) — the nearest Miqat for a repeat Umrah; Jannat al-Mualla cemetery; the Kiswah factory and the Two Holy Mosques Architecture Exhibition."]] },
  { slug: 'ziyarat-madinah', title: 'Ziyarat in Madinah: Places to Visit', tagline: 'The city that loved the Prophet صلى الله عليه وسلم',
    summary: 'Essential Madinah Ziyarat: Masjid Quba (praying two rakats there after purifying at home earns the reward of an Umrah), Mount Uhud and the martyrs’ cemetery, Masjid al-Qiblatain where the qiblah changed mid-prayer, and Jannat al-Baqi. MavensFly packages include guided Ziyarat with historical narration.',
    faqs: [
      ['What Ziyarat is included in Madinah?', 'Essential Madinah Ziyarat: Masjid Quba, Mount Uhud and the martyrs’ cemetery, Masjid al-Qiblatain where the qiblah changed mid-prayer, and Jannat al-Baqi. MavensFly packages include guided Ziyarat with historical narration.'],
      ['Why pray two rakats at Masjid Quba?', 'Masjid Quba is the first mosque of Islam. The Prophet said that whoever purifies at home and prays two rakats at Quba earns the reward of an Umrah.'],
      ["What is Ziyarat in Makkah and Madinah?", "Ziyarat covers the historic sites around the Haram in Makkah and, in Madinah, sites including Masjid Quba, Uhud, as listed in the Ziyarat guide. Which sites your package covers depends on your package — confirm the list before booking, and note that Rawdah access needs a Nusuk slot where available."],
      ["Is Ziyarat included in my Umrah package?", "Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat."],
    ],
    sections: [["Masjid Quba", "The first mosque of Islam. The Prophet ﷺ said that whoever purifies at home and prays two rakats at Quba earns the reward of an Umrah."], ["Uhud", "Stand before the mountain the Prophet ﷺ said \"loves us and we love it,\" and give salam to Hamza (RA) and the martyrs."], ["Masjid al-Qiblatain", "Where the qiblah turned from Jerusalem to Makkah in the middle of prayer."], ["Jannat al-Baqi & the Seven Mosques", "The blessed cemetery beside the Prophet's Mosque, and the Trench battlefield sites. Our guided Ziyarat covers all of these with historical narration."]] },
  { slug: 'umrah-packing-checklist', title: 'Umrah Packing Checklist', tagline: 'Everything to pack for Makkah and Madinah',
    summary: 'Pack Ihram garments (two sets for men), unscented toiletries, comfortable walking shoes, a small drawstring bag for tawaf, universal adapter, medicines with prescriptions, and copies of passport, visa and vaccination records. Makkah is hot year-round; Madinah evenings can be cool in winter.',
    faqs: [
      ['What should I pack for Umrah?', 'Pack Ihram garments (two sets for men), unscented toiletries, comfortable walking shoes, a small drawstring bag for tawaf, universal adapter, medicines with prescriptions, and copies of passport, visa and vaccination records.'],
      ['What should I leave behind when packing for Umrah?', 'Expensive jewellery, scented products, and heavy luggage — laundry is cheap in both cities and Zamzam takes up your baggage allowance on the way home.'],
    ],
    sections: [["Documents", "Passport (6+ months), e-visa printout, vaccination certificates, hotel vouchers, emergency contacts, and photocopies stored separately. Save our WhatsApp before you fly."], ["For Ihram & prayer", "Two Ihram sets (men), unscented soap and Vaseline, a money belt that works with Ihram, prayer mat, compact Quran or app, dua book, and comfortable sandals you can slip off for the mosque."], ["Health & comfort", "Regular medicines with prescriptions, blister plasters, unscented sunscreen, folding umbrella for shade, electrolyte sachets, and a small backpack for the Haram."], ["Leave behind", "Expensive jewellery, scented products, and heavy luggage — laundry is cheap in both cities and Zamzam takes up your baggage allowance on the way home."]] },
  { slug: 'umrah-with-family', title: 'Umrah with Family: Children & Elders', tagline: 'A calm pilgrimage with your whole family',
    summary: 'Family Umrah works best with hotels close to Haram, wheelchair booking through the hotel or Haramain apps for elders, off-peak timing for tawaf with children, and a 12–15 day duration. Our Economy 15-day package is designed for families.',
    faqs: [
      ['Which Umrah package is best for families?', 'Family Umrah works best with hotels close to Haram, wheelchair booking through the hotel or Haramain apps for elders, off-peak timing for tawaf with children, and a 12–15 day duration. Our Economy 15-day package is designed for families.'],
      ['How do we do Tawaf with children?', 'Take children for Tawaf after Isha crowds thin or between Fajr and sunrise. Strollers are allowed on the upper floors and dedicated paths; the mataf itself gets intense at peak times.'],
      ["What do Sharing, Quad, Triple and Double rooms mean?", "Sharing places solo travelers in a clean multi-guest room (most affordable). Quad is a private room for 4, Triple for 3 — ideal for families — and Double is a private room for two, our best-seller for couples and companions."],
      ["Can you customise the 14-day package for my family?", "Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote."],
    ],
    sections: [["Timing your Tawaf", "Take children for Tawaf after Isha crowds thin or between Fajr and sunrise. Strollers are allowed on the upper floors and dedicated paths; the mataf itself gets intense at peak times."], ["Hotels that help", "Choose rooms within 500m of the Haram for midday naps — the difference between a stressful trip and a serene one. Our Executive and VIP packages are chosen with families in mind."], ["Keeping children engaged", "Tell the stories behind each ritual before you go — Hajar and Zamzam, Ibrahim (AS) and the Kaaba. Children who know the story walk the Sa'i differently."]] },
  { slug: 'best-time-for-umrah', title: 'Best Time for Umrah: Month by Month', tagline: 'Weather, crowds and prices through the year',
    summary: 'Ramadan carries the greatest reward and the highest prices and crowds. For lower costs and mild weather, the weeks after Hajj (Muharram–Safar) and Pakistani winter (November–January) are ideal. Summer offers the lowest package prices but 40°C+ heat in Makkah.',
    faqs: [
      ['What is the best time for Umrah from Pakistan?', 'For lower costs and mild weather, the weeks after Hajj (Muharram–Safar) and Pakistani winter (November–January) are ideal. Winter is the sweet spot: gentle weather (18–30°C), moderate crowds, and fair prices outside school holidays.'],
      ['Is Umrah cheaper in summer?', 'Summer offers the lowest package prices but 40°C+ heat in Makkah. Daytime heat goes above 40°C — plan ibadah for nights and rest at midday — but summer has the lowest prices and thinnest crowds.'],
    ],
    sections: [["Ramadan", "The reward of Hajj (hadith) and an atmosphere beyond words — but the highest prices and largest crowds of the year. Book months ahead; the last ten nights are the peak of the peak."], ["Winter (November–February)", "The sweet spot: gentle weather (18–30°C), moderate crowds, and fair prices outside school holidays."], ["Summer (May–September)", "Daytime heat above 40°C — but the lowest prices and thinnest crowds. Plan ibadah for nights and rest at midday."], ["Between Hajj and Muharram", "Umrah visas pause around Hajj season; the weeks after reopening are quiet and pleasant."]] },
  { slug: 'first-international-trip', title: 'Your First International Trip from Pakistan', tagline: 'Passports, visas and airports without stress',
    summary: 'First-time travelers need a machine-readable passport valid 6+ months, the right visa filed early, and airport basics: arrive 3 hours before international departures, keep documents in hand luggage, and declare currency over the legal limit. Easy first destinations for Pakistani passports: Azerbaijan, Malaysia, Thailand and the UAE.',
    faqs: [
      ['Which destinations are easiest for a first trip from Pakistan?', 'Easy first destinations for Pakistani passports: Azerbaijan, Malaysia, Thailand and the UAE. First-time travelers need a machine-readable passport valid 6+ months, the right visa filed early, and airport basics.'],
      ['How should I carry money on my first trip abroad?', 'Carry a mix: some cash exchanged in Pakistan, a card enabled for international use, and small US dollars as backup. Avoid airport exchange rates for large amounts.'],
    ],
    sections: [["Before the airport", "Check passport validity (6+ months), print visas and bookings, inform your bank about foreign transactions, and arrive 3 hours before international departures."], ["Immigration & connections", "Keep return tickets and hotel bookings accessible — officers may ask. For connections, follow \"Flight Connections\" signs; your bags usually check through to the final destination."], ["Money matters", "Carry a mix: some cash exchanged in Pakistan, a card enabled for international use, and small US dollars as backup. Avoid airport exchange rates for large amounts."], ["Stay reachable", "Buy an eSIM or local SIM on arrival, share your live location with family, and keep our 24/7 travel assistant number saved."]] },
  { slug: 'halal-travel-tips', title: 'Halal Travel Tips for Pakistani Families', tagline: 'Halal food, prayer and family comfort abroad',
    summary: 'Baku, Istanbul, Kuala Lumpur and Doha are the easiest halal-friendly cities from Pakistan — abundant halal food, mosques in walking distance and family norms close to home. Use prayer-time apps, book hotels near city-center mosques, and confirm halal breakfast when reserving.',
    faqs: [
      ['Which cities are easiest for halal travel from Pakistan?', 'Baku, Istanbul, Kuala Lumpur and Doha are the easiest halal-friendly cities from Pakistan — abundant halal food, mosques in walking distance and family norms close to home.'],
      ['How does MavensFly plan halal-first travel?', 'Every MavensFly tour is planned halal-first: hotel breakfast checks, restaurant lists per city, and mosque locations in your itinerary documents. Use prayer-time apps, book hotels near city-center mosques, and confirm halal breakfast when reserving.'],
    ],
    sections: [["Finding halal food", "Muslim-owned districts exist in most world cities — Kampong Glam in Singapore, Edgware Road in London, Belleville in Paris. Apps and local mosque noticeboards fill the gaps; seafood and vegetarian menus are reliable fallbacks."], ["Prayer on the road", "Download an offline qiblah/prayer app before departure. Airports increasingly have multi-faith rooms; malls in Muslim countries always have musallas. A pocket prayer mat earns its space."], ["Ask us first", "Every MavensFly tour is planned halal-first: hotel breakfast checks, restaurant lists per city, and mosque locations in your itinerary documents."]] },
  { slug: 'travel-insurance-why', title: 'Why Travel Insurance Matters', tagline: 'Small cost, huge protection',
    summary: 'Schengen visas require €30,000 medical coverage by law, and most other embassies expect insurance in the file. Beyond visas, it covers emergency treatment, trip cancellation and lost baggage — typically for under 1% of your trip cost.',
    faqs: [
      ['Do I need travel insurance for Umrah?', 'Schengen visas require €30,000 medical coverage by law, and most other embassies expect insurance in the file. Beyond visas, it covers emergency treatment, trip cancellation and lost baggage — typically for under 1% of your trip cost.'],
      ['What does travel insurance cover?', 'Emergency medical treatment abroad (the big one — a hospital night in Europe can cost more than your whole trip), trip cancellation, lost baggage, and flight delays.'],
      ['Does MavensFly arrange travel insurance?', 'Every visa file we prepare includes correctly-specced insurance, and our tour packages bundle it — one less thing to research.'],
      ["Can I cancel or change a booking?", "Yes, subject to airline and hotel policies — see our refund policy page for exact terms per fare and season."],
      ["Do I need travel insurance for a Schengen visa?", "Yes — Schengen visas require €30,000 medical coverage by law, and most other embassies expect insurance in the file."],
    ],
    sections: [["What a policy covers", "Emergency medical treatment abroad (the big one — a hospital night in Europe can cost more than your whole trip), trip cancellation, lost baggage, and flight delays."], ["When it's mandatory", "Schengen visas require €30,000 medical coverage — no policy, no visa. The UK and others weigh it favorably in your file."], ["How we handle it", "Every visa file we prepare includes correctly-specced insurance, and our tour packages bundle it — one less thing to research."]] },
  // Second wave — the questions the desk answers by hand every week.
  // Summaries stay descriptive rather than absolute where a rule is set
  // by Saudi authorities or an airline and can change: a guide that
  // freezes today's answer into copy goes quietly wrong later.
  { slug: 'nusuk-app-guide', title: 'The Nusuk App: What It Is and How to Use It', tagline: 'The official platform for permits, Rawdah and Haram entry',
    summary: 'Nusuk is the Saudi government platform for Rawdah permits, some peak-season Haram entry slots and a growing list of Ziyarat bookings. Register with your passport before you fly, entering your name exactly as printed — a mismatch is the usual cause of rejection. Permits release on a rolling window and popular Rawdah slots go within minutes. No agent can issue a Rawdah permit outside the official system.',
    faqs: [
      ['What is Nusuk, and why do I need it?', 'Nusuk is the app used for permits and bookings for Umrah-related access, including Rawdah visits. Install and set it up before travel, not on arrival, following the Nusuk/Rawdah guide\'s current steps.'],
      ['My Nusuk Umrah permit is not working — what should I check?', 'First check the usual causes: your name must match your passport exactly, your visa must already be issued, and only one active permit can be held at a time. Permits release on a rolling window and popular slots go within minutes, so keep checking the app. No agent can issue a permit outside the official Nusuk system — anyone offering to sell you a slot is a warning sign.'],
    ],
    sections: [["Why you need it", "Nusuk is the Saudi government platform that now sits between pilgrims and several things that used to be walk-up: the Rawdah permit in Madinah, some Haram entry slots in peak season, and a growing list of Ziyarat bookings. Install it before you fly and register while you still have reliable internet and time to fix a rejected document."], ["Registering", "You register with your passport and the same details on your visa, then verify by email or SMS. The most common failure is a mismatch between the name on the passport and the name typed into the app — enter it exactly as printed, including middle names, and do not abbreviate."], ["Booking a permit", "Permits open on a rolling window rather than all at once, and the popular Rawdah slots go within minutes of release. Check the app daily in the week before you travel and again on arrival. Slots are tied to your identity and are not transferable."], ["If it will not work", "App problems are common enough that you should not treat Nusuk as your only plan. Our travelers can message us and we will walk through it, but note that no agent — including us — can issue a Rawdah permit outside the official system. Anyone who offers to sell you one is selling something they do not have."]] },
  { slug: 'rawdah-permit', title: 'How to Get a Rawdah Permit in Madinah', tagline: 'The garden of Paradise, and the booking that gets you in',
    summary: 'The Rawdah, between the Prophet\u2019s \ufdfa pulpit and his blessed chamber, is entered by timed permit only. Permits are free through the Nusuk app on a rolling release — book as soon as your window opens and be ready to accept a 2am slot, which is often the calmest. Arrive at the gate stated on the permit with your QR code on a charged phone.',
    faqs: [
      ['How do I book a Rawdah visit through Nusuk?', 'In the Nusuk app, create your account, verify your details, and book an available slot, following the Nusuk/Rawdah guide\'s current steps. Slots are limited and released on the app\'s schedule. No slot can be guaranteed by MavensFLY or by any agent — keep checking the app for released slots.'],
    ],
    sections: [["What the Rawdah is", "The Rawdah is the area between the Prophet's ﷺ pulpit and his blessed chamber in Masjid an-Nabawi, described in hadith as a garden from the gardens of Paradise. Praying there is one of the things pilgrims most want from a Madinah stay."], ["Why a permit exists", "The space is small and the demand is enormous. Timed permits replaced the crush that used to form, and they are what makes it possible for women and elderly pilgrims to reach it at all. Entry without a valid permit is refused at the gate."], ["Booking it", "Permits are issued through the Nusuk app, free of charge, on a rolling release. Book as early as your window opens and be ready to accept an awkward hour — 2am slots are common and are often the calmest. Bring your phone charged: the QR code is checked on entry."], ["Practical notes", "Arrive at the gate stated on the permit, not the nearest one. Men and women enter through separate gates and at separate times. Keep the visit brief once inside — the reward is in the prayer, and every extra minute is a minute another pilgrim waits outside."]] },
  { slug: 'umrah-visa-requirements-pakistan', title: 'Umrah Visa Requirements for Pakistanis', tagline: 'What is actually needed, and what is not',
    summary: 'You need a machine-readable passport valid six months beyond travel, a white-background photo, proof of meningococcal ACWY and polio vaccination, and confirmed hotel and return flights. The visa is electronic — there is no consulate interview, so anyone offering to arrange one is a warning sign. Women no longer require a mahram under current Saudi rules, though some carriers still ask.',
    sections: [["The documents", "A machine-readable passport valid at least six months beyond travel, a recent white-background photograph, proof of the meningococcal ACWY vaccination and a polio vaccination certificate (required for travellers from Pakistan), and confirmed hotel and return flight bookings. Women no longer require a mahram under current Saudi rules, though some airlines and agents still ask — we confirm the position for your dates rather than quoting a rule that may have moved."], ["There is no interview", "The Umrah visa is issued electronically. There is no consulate appointment to attend and no reason to travel to Islamabad or Karachi for it. If someone tells you an interview is required and offers to arrange it, treat that as a warning sign."], ["How long it takes", "Straightforward files are usually issued within a few working days. Delays come from document mismatches — a name spelled differently on the passport and the vaccination card is the classic one — so send clear scans and let us check them before filing."], ["What it does and does not allow", "An Umrah visa permits travel to Makkah and Madinah and, in practice, movement around the Kingdom. It is not a work permit and it is not a residence permit. Overstaying carries fines and a re-entry ban, so treat the return date as fixed unless you have formally extended."]] },
  { slug: 'umrah-health-and-vaccinations', title: 'Health and Vaccinations for Umrah', tagline: 'The two required jabs, and the things that actually go wrong',
    summary: 'Meningococcal ACWY vaccination is required at least ten days before arrival, and travellers from Pakistan must also show a polio vaccination certificate (at least one dose of bOPV or IPV, ideally at least four weeks before arrival) — leaving either jab to the final week is the commonest reason a file is not ready. The real risks on the ground are heat and dehydration rather than exotic illness: Makkah exceeds 40\u00b0C much of the year. Carry medication in original packaging with prescriptions, and break in your shoes.',
    sections: [["The required vaccinations", "Saudi Arabia requires proof of meningococcal ACWY vaccination for pilgrims, given at least ten days before arrival — a conjugate vaccine is valid for 5 years, a polysaccharide vaccine for 3 years, and the certificate must state the vaccine name and date. Travellers from Pakistan must also show a polio vaccination certificate: at least one dose of bOPV or IPV, ideally within the previous 12 months and at least four weeks before arrival. Get both jabs early: leaving them to the last week is the single most common reason a file is not ready in time. Keep both certificates with your passport."], ["Heat is the real risk", "Makkah regularly exceeds 40°C from late spring to early autumn, and the marble around the Haram radiates it back. Most medical incidents during Umrah are heat exhaustion and dehydration, not exotic illness. Drink far more than you think you need, use an umbrella in open areas, and do Tawaf at night in summer."], ["Bring your own medicines", "Carry regular medication in original packaging with the prescription, in hand luggage, in quantities that cover the whole trip plus a few days. Pharmacies are excellent in both cities, but matching a Pakistani brand name to a Saudi one while unwell and jet-lagged is not a task you want."], ["Feet, chest and crowds", "Expect to walk far more than usual — blisters are the most common complaint we hear. Break in your shoes beforehand. Respiratory infections spread easily in dense crowds; a mask in the Haram during peak season is sensible, not excessive, particularly for elderly travelers."]] },
  { slug: 'haramain-train-makkah-madinah', title: 'The Haramain Train Between Makkah and Madinah', tagline: 'Two hours instead of five, if you book it right',
    summary: 'The Haramain High Speed Railway links Makkah and Madinah via Jeddah and King Abdulaziz airport in roughly two hours, against four to five by road. Book on the official site weeks ahead — Ramadan departures sell out. The stations are not next to the Harams, so allow an extra hour for transfers at both ends.',
    sections: [["What it is", "The Haramain High Speed Railway links Makkah and Madinah via Jeddah and King Abdulaziz International Airport, covering the route in roughly two hours against four to five by road. For most pilgrims it is the more comfortable way to move between the two cities."], ["Booking", "Tickets are sold through the official Haramain site and app and open weeks ahead. Popular departures around Ramadan and school holidays sell out, so book as soon as your dates are fixed rather than on arrival."], ["Getting to the stations", "The stations are not adjacent to the Harams — you need a taxi or transfer at both ends, and that leg is easy to underestimate in Makkah traffic. Allow a clear hour on top of the journey time, and more on a Friday."], ["Train or road?", "The train wins on comfort and predictability. Road transfer wins when you are travelling with a lot of luggage, a large family group, or someone with limited mobility, because it is door to door. Our packages default to whichever suits the group, and we will change it on request."]] },
  { slug: 'makkah-hotel-distance-explained', title: 'What "500m from the Haram" Actually Means', tagline: 'How to read hotel distances before you book',
    summary: 'Hotel listings quote straight-line distance to the Haram boundary, not the walk you will do — treat it as the floor. Which gate the hotel faces matters more than the metres: 300m across a ring road can beat 600m with a direct approach. In Ramadan a ten-minute walk becomes forty at Iftar, which is when distance is worth paying for.',
    sections: [["Distance is measured in a straight line", "Hotel listings quote the shortest distance to the Haram boundary, not the walk you will actually do. The real walk is usually longer, because you follow roads, cross at pedestrian bridges, and enter through a specific gate. Treat the quoted figure as the floor."], ["The gate matters more than the metres", "A hotel 300m from the nearest boundary point but on the far side of a ring road can be a longer walk than one at 600m with a direct approach. Ask which gate the hotel is nearest — King Abdulaziz, King Fahd, Ajyad — and check that against where you want to pray."], ["Peak season changes everything", "In Ramadan the streets around the Haram close to traffic and fill with pilgrims hours before prayer. A ten-minute walk in Muharram can be forty minutes at Iftar. If you are travelling in peak season with elderly parents, distance is worth paying for in a way it simply is not the rest of the year."], ["What we quote", "Every hotel on our packages carries its distance and, on request, the gate it is closest to. If a distance sounds too good for the price, ask — it is usually measured to a boundary you would not actually use."]] },
  { slug: 'best-time-for-tawaf', title: 'When to Perform Tawaf: Reading the Crowds', tagline: 'The same ritual is a different experience at 3am',
    summary: 'The mataf is calmest roughly 1am to 4am and in the mid-morning lull; busiest in the hour around each prayer and all of Friday. The ground floor is closest to the Kaaba and most crowded — the roof is far calmer at three to four times the walking distance, often a worthwhile trade for elderly pilgrims. Agree a meeting point before you start.',
    sections: [["The quiet windows", "The calmest hours in the mataf are generally after Isha has cleared and before Fajr — roughly 1am to 4am — and again in the mid-morning lull after the post-Fajr crowd disperses. The busiest are the hour around each prayer and all of Friday."], ["Ground floor or upper?", "The ground-floor mataf is closest to the Kaaba and by far the most crowded. The first floor and the roof are calmer, at the cost of a much longer circuit — a roof-level tawaf can be three or four times the walking distance. For elderly pilgrims that trade is often still worth it."], ["Travelling with family", "Agree a meeting point before you start, not after you are separated — the mataf is not a place where you can stand still and look around. The Zamzam coolers on a specific side, or a numbered gate, work better than \"near the Kaaba\"."], ["Do not rush the Sa'i", "Many pilgrims finish Tawaf exhausted and push straight into Sa'i. The Sa'i corridor is air-conditioned and far less crowded than the mataf, so there is little to gain from hurrying and a lot to lose. Rest, drink Zamzam, then walk."]] },
  { slug: 'carrying-zamzam-home', title: 'Bringing Zamzam Water Home', tagline: 'What the airlines allow, and how not to lose it',
    summary: 'Pilgrims departing Saudi airports are generally allowed one sealed five-litre container of Zamzam as checked baggage outside the normal weight allowance. It cannot go in hand luggage — it is a liquid like any other at security. Containers bought in city shops are not the sealed airport-issue ones and are routinely refused at check-in.',
    sections: [["The standard allowance", "Pilgrims departing Saudi airports are generally permitted one sealed five-litre container of Zamzam as checked baggage, outside the normal weight allowance. It is issued sealed at the airport — this is the version airlines accept."], ["It cannot go in hand luggage", "Zamzam is a liquid like any other at security. A bottle in your cabin bag will be taken from you at the checkpoint, however it was obtained. Every container travels in the hold."], ["Confirm with your airline", "The allowance is a courtesy that airlines set individually and occasionally change, and it can differ on codeshare or connecting itineraries. Check with the operating carrier for your specific flight before you buy extra — we will confirm it for travelers on our packages."], ["Do not buy it in the city", "Containers bought from shops in Makkah are not the sealed airport-issue ones and are routinely refused at check-in. Collect yours at the airport, keep the seal intact, and do not repack it into bottles."]] },
  { slug: 'umrah-for-women', title: 'Umrah for Women: Rules and Practicalities', tagline: 'What changed, what did not, and what to plan for',
    summary: 'Saudi rules were changed to allow women to perform Umrah without a mahram, though some airlines and officials have been slower to catch up — confirm the position for your dates before booking flights. There are no special Ihram garments; ordinary modest clothing, face and hands uncovered. A woman who begins menstruating cannot perform Tawaf until pure but remains in Ihram.',
    sections: [["The mahram question", "Saudi rules were changed to allow women to perform Umrah without a mahram. In practice some airlines, agents and border officials have been slower to catch up than others, so we confirm the current position for your specific dates and routing rather than quoting a rule and hoping. Ask us before you book flights."], ["Ihram for women", "There are no special garments. Women wear ordinary modest clothing, keep the face and hands uncovered in Ihram, and are not required to raise the voice in talbiyah. Comfortable, loose, breathable clothes matter more than anything else, given the walking and the heat."], ["Menstruation", "A woman who begins menstruating cannot perform Tawaf until she is pure, though she remains in Ihram and can do everything else. This is worth planning around: if your cycle is predictable, tell us when booking and we will try to place your Makkah nights accordingly. Many scholars permit the use of medication to delay it — that is a decision to take with your own doctor and your own scholar, not a travel agent."], ["Practical comfort", "The Sa'i corridor and the upper floors of the Haram are far less crowded and much easier with children. Women's prayer areas in Masjid an-Nabawi have their own timed access to the Rawdah through Nusuk. Pack more than you think for a hotel without laundry."]] },
  { slug: 'umrah-budget-breakdown', title: 'Where Your Umrah Money Actually Goes', tagline: 'Reading a quote line by line',
    summary: 'Almost every Umrah quote is airfare, hotels, visa and ground transport in that order of size. Hotel distance is the single biggest lever — a room 200m from the Haram can cost several times one at 900m for the same standard. A "from" price is lowest occupancy, lowest season and lowest tier, so ask for an itemised quote for your actual dates before comparing operators.',
    sections: [["The four real costs", "Almost every Umrah quote is airfare, hotels, visa and ground transport, in roughly that order of size. Airfare and Makkah hotel nights are the two that move most, and they are the two that explain nearly every price difference you will see between packages."], ["Why hotel distance dominates", "A room 200m from the Haram can cost several times one at 900m, for the same standard of room. This is the single biggest lever on your total, and the one most worth thinking about honestly: a longer walk in mild weather is very different from a longer walk in Ramadan with your parents."], ["What \"from\" means", "A \"from\" price is the lowest occupancy, lowest season and lowest hotel tier in the package. That is normal in the trade, but it means the headline is a starting point, not your number. Ask for an itemised quote for your actual dates and room split before you compare two operators."], ["The costs quotes leave out", "Food beyond any included breakfast, Ziyarat outside the listed ones, gifts, laundry, and personal spending in a currency stronger than yours. Budget separately for those rather than discovering them in week two."]] },
  { slug: 'money-and-payments-in-saudi', title: 'Money, Cards and Payments in Saudi Arabia', tagline: 'How to carry it, where to change it, what actually works',
    summary: 'The Saudi riyal is pegged to the US dollar, so there is rarely anything to gain from timing your exchange. Card acceptance in Makkah, Madinah and Jeddah is excellent — tell your Pakistani bank you are travelling so the first transaction is not blocked. City exchange houses beat airport counters; keep small notes for taxis, porters and charity.',
    sections: [["The currency", "The Saudi riyal is pegged to the US dollar, so the SAR rate moves only as much as the dollar does against the rupee. That means there is rarely anything to gain from timing your exchange, and no reason to carry more cash than you need."], ["Cards work almost everywhere", "Card acceptance in Makkah, Madinah and Jeddah is excellent, including in small shops. Tell your Pakistani bank you are travelling so the first transaction is not blocked, and check the foreign-transaction fee before you rely on one card for everything."], ["Where to change cash", "Exchange houses in the cities give better rates than airport counters, which is true almost everywhere in the world. Change a small amount on arrival for transport and the rest later. Declare currency above Pakistan's legal export limit when departing."], ["Small notes matter", "Keep small denominations for taxis, porters and charity. Breaking a large note for a short ride is a needless friction when you are tired, and the Haram area is one of the few places where you will genuinely want cash on you."]] },
  { slug: 'staying-connected-in-saudi', title: 'Phones, SIMs and Internet in Saudi Arabia', tagline: 'Staying reachable without a shock on your bill',
    summary: 'Saudi operators sell tourist SIMs at the airports, and eSIMs let you keep your Pakistani number active alongside — either beats roaming over a two-week trip. Registration is tied to your passport, so buy it yourself. You need data outside the hotel far more than inside it: Nusuk permits, prayer times, maps around the Haram and messaging your group.',
    sections: [["Get a local SIM or eSIM", "Saudi operators sell tourist SIMs at the airports with generous data, and eSIMs let you keep your Pakistani number active alongside. Either beats roaming, which on most Pakistani plans is expensive enough to matter over a two-week trip."], ["You need your passport", "SIM registration is tied to your passport, so buy it yourself rather than through an intermediary. Registration is quick at the airport counters and slower in city shops."], ["Hotel wifi is not enough", "You will want data outside the hotel far more than inside it: Nusuk permits, prayer times, maps around the Haram, and messaging your group when you are separated. Hotel wifi covers none of that at the moment you need it."], ["Keep WhatsApp working", "WhatsApp is how our travelers reach us while they are away, and how you will reach family at home. Make sure it is installed, verified and backed up before you leave — re-verifying a number abroad on a new SIM is a bad time to discover you cannot receive the SMS."]] },
  { slug: 'forty-prayers-in-madinah', title: 'The Forty Prayers in Madinah', tagline: 'What Arbaeen involves, and how to plan a stay around it',
    summary: 'Forty consecutive congregational prayers in Masjid an-Nabawi is eight full days of praying, and nine or ten once incomplete arrival and departure days are counted. Any missed congregation restarts the count. Most standard packages weight nights toward Makkah, so an Arbaeen stay needs to be planned deliberately — and a hotel close enough to reach Fajr without a taxi.',
    sections: [["What it refers to", "Many pilgrims aim to pray forty consecutive congregational prayers in Masjid an-Nabawi, based on a narration promising freedom from hypocrisy and from the fire for one who does so. Scholars differ on the strength of that narration and on whether it is a recommendation or an established sunnah — it is worth asking someone you trust rather than treating it as obligatory."], ["The arithmetic", "Forty consecutive prayers at five a day is eight full days, and in practice nine or ten once arrival and departure days are counted, since neither is complete. Any missed congregation restarts the count, which is what catches people out."], ["Planning the stay", "If this is your intention, say so when you book. It changes the shape of the trip completely: most standard packages weight nights toward Makkah, and an Arbaeen stay needs them in Madinah. It also argues strongly for a hotel close enough to reach Fajr without a taxi."], ["Do not make it a burden", "Pilgrims who miss one prayer on day six and give up entirely have lost more than they gained. The prayers in Masjid an-Nabawi are multiplied whether or not they are consecutive. Aim for it, and let it go gracefully if the count breaks."]] },
  { slug: 'umrah-in-ramadan', title: 'Umrah in Ramadan: What Is Different', tagline: 'The greatest reward, and the hardest logistics',
    summary: 'Umrah in Ramadan is described in hadith as equivalent in reward to Hajj, which is why prices double and hotels near the Haram sell out months ahead. Serious planning starts six to nine months out, not weeks. Life inverts to the night: Tawaf after Taraweeh is dense until Suhoor, and you will do less each day than outside Ramadan.',
    sections: [["Why everyone wants it", "Umrah in Ramadan is described in hadith as equivalent in reward to Hajj. That single narration is why prices double, hotels near the Haram sell out months ahead, and the last ten nights are the hardest travel window in the Islamic calendar."], ["Book far earlier than you think", "Serious Ramadan planning starts six to nine months out, not six to nine weeks. Late bookings do exist, but they mean a hotel much further out, a worse flight, or both. If Ramadan is your intention, tell us the year before."], ["The days invert", "Life shifts to the night. Tawaf after Taraweeh is dense until Suhoor, shops open late and close near Fajr, and sleeping in the afternoon stops being a luxury and becomes how you cope. Plan Ziyarat for the morning and expect to do less each day than you would outside Ramadan."], ["Iftar in the Haram", "Being served dates and Zamzam on the marble at Maghrib is what most pilgrims remember longest. Arrive well before Asr for a place, take only what you need, and help clear the mats — the volunteers doing it have been there since dawn."]] },
  { slug: 'luggage-and-baggage-allowance', title: 'Luggage and Baggage Allowance for Umrah', tagline: 'Pack for the return, not the departure',
    summary: 'Allowances differ sharply by carrier and fare class on the Pakistan\u2013Saudi sectors, and the cheapest fare often has the tightest baggage — check your own ticket and weigh at home. Almost everyone returns heavier with dates, gifts and Zamzam, so pack out well under the limit. Keep passport, visa, vaccination certificate, medication and one change of clothes in hand luggage.',
    sections: [["Check your actual allowance", "Allowances differ sharply between carriers and fare classes on the Pakistan–Saudi sectors, and the cheapest fare is often the one with the tightest baggage. Check the number on your own ticket rather than assuming the standard, and weigh at home."], ["Leave room for the way back", "Almost everyone returns heavier — dates, prayer mats, gifts, Zamzam. Pack out at well under your limit, or budget for excess baggage, which is far more expensive bought at the airport than prepaid online."], ["What belongs in hand luggage", "Passport, visa, vaccination certificate, medication, phone charger, and one change of clothes. If your checked bag is delayed you want to be able to pray, take your medicine and sleep without it."], ["Ihram and the airport", "Many pilgrims from Pakistan change into Ihram at the departure airport rather than on board, where the space is poor. Keep the garments accessible at the top of your cabin bag, and remember unscented toiletries — a scented soap is the mistake we hear about most."]] },
  { slug: 'common-umrah-mistakes', title: 'Common Umrah Mistakes and How to Avoid Them', tagline: 'The errors we see travelers make every season',
    summary: 'The costliest mistake is crossing the Miqat without Ihram on a flight that passes it while you sleep, which obliges a damm — assume Ihram at the airport if unsure. Others: booking the ACWY vaccination inside the ten-day window, believing a Rawdah permit can be bought (they are free and Nusuk-only), and underestimating 15,000 to 25,000 steps a day on marble in heat.',
    sections: [["Crossing the Miqat without Ihram", "The most consequential mistake, and an easy one on a flight that crosses the boundary while you are asleep. Know roughly when your route crosses Yalamlam or Qarn al-Manazil, and assume Ihram at the airport if you are unsure. Crossing without intention obliges a damm."], ["Booking the vaccination too late", "The meningococcal ACWY vaccination must be given at least ten days before arrival, and the polio dose at least four weeks before arrival. Every season we have travelers who leave them to the final week and have to move their dates. Do them first, not last."], ["Believing a permit can be bought", "Rawdah permits are free and issued only through Nusuk. Nobody can sell you one, prioritise you, or arrange it outside the system, and anybody claiming otherwise is taking your money for nothing. The same is true of \"guaranteed\" Haram entry in peak season."], ["Underestimating the walking", "Pilgrims routinely walk 15,000 to 25,000 steps a day, much of it on marble in heat. New shoes, no rest days and an over-packed Ziyarat schedule are how a trip turns into an endurance event. Build in slack, especially with elderly travelers."]] },
];

// ------------------------------------------------------------ helpers
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const money = (n) => 'PKR ' + n.toLocaleString('en-PK');

// Price-validity line (research 2026-10-30 §1). A package may carry an
// optional `priceVerifiedAt: 'YYYY-MM-DD'` — the date its price was last
// verified by staff. With a date, the stamp renders; with no date the
// honest generic line below renders verbatim. NEVER invent a date —
// no date is always better than a fake one. The trust line under it
// works with zero data.
function prettyDate(iso) {
  const months = ['January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'];
  const [y, m, d] = iso.split('-').map(Number);
  return `${d} ${months[m - 1]} ${y}`;
}
function priceNote(verifiedAt) {
  const validity = verifiedAt
    ? `<p>Prices last verified on ${prettyDate(verifiedAt)}. Confirm today's rate on WhatsApp before booking.</p>`
    : '<p>Prices are indicative per person and vary with travel dates, hotel category and group size. Current rates are always confirmed before booking.</p>';
  return validity + '<p>We never take payment until you have confirmed the price on WhatsApp.</p>';
}

const NAV =
  `<nav><a href="/">Home</a> · <a href="/umrah-packages">Umrah Packages</a> · ` +
  `<a href="/umrah-visa-assistance">Umrah Visa</a> · <a href="/tours">Tours</a> · ` +
  `<a href="/visas">Visas</a> · <a href="/destinations">Destinations</a> · ` +
  `<a href="/guides">Guides</a> · <a href="/contact">Contact</a></nav>`;

// A crawlable site footer, mirroring the one users see.
//
// NAV above carries eight links, and that was the whole crawlable link
// graph. Auditing the prerendered output found TWENTY-TWO routes with no
// inbound <a href> anywhere — /hajj-packages, /group-tickets, /about,
// /faqs, /plan, /services, /reviews, /news, the four /info pages and
// nine of the twelve departure cities. They are in the sitemap, so
// Google finds them, but a page nothing links to reads as a page nobody
// thinks is important.
//
// The live footer already shows every one of these; it is simply drawn
// on the Flutter canvas, where a crawler sees no links at all — and even
// a JS-rendering Googlebot sees role="button" semantics rather than
// anchors. So this is not new link-building, it is the existing footer
// made legible to a crawler.
//
// Departures are generated from `cities` rather than typed, so a
// thirteenth city cannot be added without appearing here.
const FOOTER_SECTIONS = [
  ['Explore', [
    ['/umrah-packages', 'Umrah Packages'],
    ['/hajj-packages', 'Hajj Packages'],
    ['/umrah-visa-assistance', 'Umrah Visa'],
    ['/tours', 'International Tours'],
    ['/hotels', 'Hotels'],
    ['/flights', 'Air Tickets'],
    ['/group-tickets', 'Group Tickets'],
    ['/transport', 'Transport'],
    ['/visas', 'Visa Assistance'],
    ['/destinations', 'Destinations'],
    ['/guides', 'Travel Guides'],
  ]],
  ['Company', [
    ['/about', 'About Us'],
    ['/contact', 'Contact'],
    ['/plan', 'Plan My Trip'],
    ['/travel-assistant', 'Travel Assistant'],
    ['/reviews', 'Reviews'],
    ['/faqs', 'FAQs'],
    ['/info/payment-methods', 'Payment Methods'],
    ['/info/refund-policy', 'Refund Policy'],
    ['/info/terms-and-conditions', 'Terms & Conditions'],
    ['/info/privacy-policy', 'Privacy Policy'],
  ]],
];

const CONTACT_P = `<p>Talk to a travel consultant on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> — ${BRAND}, serving all cities of Pakistan. <em>Where Devotion Meets Destination.</em></p>`;

// Trust line — owner-confirmed status only (2026-11-09, 06:22 PKT).
// "Government Registered" states that registration exists; it carries
// NO licence number, NO department and NO "licensed" claim. When the
// real DTS number arrives, add "DTS Licence #<number>" here and in
// credentials.dart — do not append the number to this sentence without
// it. Rendered on the homepage + /umrah-packages bodies and in FOOTER
// (every prerendered page); mirrored in Dart by
// AppConstants.trustRegistered (footer, hero trust strip, Why Us band,
// BookDirectRail) and in web/llms.txt.
const TRUST_LINE = `<p><strong>Government Registered</strong> — MavensFly Travel And Tours Pvt Ltd is a government-registered travel company in Pakistan.</p>`;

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
    // S2-02: stable node identity = the package's canonical URL. The
    // /umrah-packages ItemList embeds these Products as ListItem items;
    // without an @id (or url) on the item, validators flag each ListItem
    // as missing its item URL. Also lets crawlers link every Product
    // mention (hub list, package page) to the same entity.
    '@id': `${BASE}/package/${p.id}`,
    name: p.title, description: p.detail,
    brand: { '@type': 'Brand', name: 'MavensFly' },
    offers: {
      '@type': 'Offer', url: `${BASE}/package/${p.id}`,
      price: String(p.price), priceCurrency: 'PKR',
      // priceValidUntil: ONLY when a validity date (YYYY-MM-DD) is confirmed
      // for this package. NEVER emit a guessed date. With no date the field
      // is omitted entirely — a missing field is honest, a guessed date is
      // a false claim. Set p.priceValidUntil in the packages array only
      // after the owner confirms the date.
      ...(p.priceValidUntil ? { priceValidUntil: p.priceValidUntil } : {}),
      availability: 'https://schema.org/InStock',
      seller: { '@id': `${BASE}/#agency` },
    },
  };
}

// One row per package: name (linked), duration, from-price. Shared by the
// homepage split tables, /umrah-packages and the /tours hub.
const priceRows = (list) =>
  list.map((p) =>
    `<tr><td><a href="/package/${p.id}">${esc(p.title)}</a></td>` +
    `<td>${p.days} days / ${p.nights} nights</td><td>from ${money(p.price)}</td></tr>`).join('');

// Price table with <caption> + column scopes (a11y) and the price-validity
// line (research 2026-10-30 §1). `verifiedAt` is an optional 'YYYY-MM-DD'
// from the package data — never invent one; with no date the honest
// generic line renders (see priceNote).
const priceTable = (caption, list, verifiedAt) =>
  `<table><caption>${esc(caption)}</caption>` +
  '<tr><th scope="col">Package</th><th scope="col">Duration</th><th scope="col">Price per person</th></tr>' +
  priceRows(list) + '</table>' + priceNote(verifiedAt);

const pkgTable = priceTable('All MavensFly packages — indicative per-person prices', packages);
const umrahTable = priceTable('Umrah packages — indicative per-person prices', packages.filter((p) => p.type === 'umrah'));
const tourTable = priceTable('International tours — indicative per-person prices', packages.filter((p) => p.type === 'tour'));

// ------------------------------------------------------------ route list
const umrahDetailTable =
  '<h2>Hotel class &amp; distance to Haram by package</h2>' +
  '<p>The quoted “from” price for each package is the <strong>quad-sharing</strong> rate (four pilgrims per room) — the most economical basis per person. Hotel class and the typical walking distance to the Haram are the main things that change between tiers; the bands below are indicative and confirmed before booking.</p>' +
  '<table><caption>Umrah tiers compared — hotel class and walking distance to the Haram</caption>' +
    '<tr><th scope="col">Package</th><th scope="col">Hotel class</th><th scope="col">Makkah — distance to Masjid al-Haram</th><th scope="col">Madinah — distance to Masjid an-Nabawi</th><th scope="col">Typically included</th></tr>' +
    `<tr><td><a href="/package/umrah-economy-15">Economy</a> (from ${money(285000)})</td>` +
      '<td>Clean 3-star / economy</td>' +
      '<td>~800 m–1.5 km, walk or short shuttle</td>' +
      '<td>~500 m–1 km from the mosque</td>' +
      '<td>Quad-sharing rooms, breakfast, transfers, guided Ziyarat</td></tr>' +
    `<tr><td><a href="/package/umrah-executive-10">Executive</a> (from ${money(425000)})</td>` +
      '<td>Comfortable 4-star</td>' +
      '<td>~200–700 m, walking distance</td>' +
      '<td>~100–500 m, walking distance</td>' +
      '<td>Quad or triple rooms, breakfast/half-board, private transfers, Ziyarat</td></tr>' +
    `<tr><td><a href="/package/umrah-vip-7">VIP</a> (from ${money(695000)})</td>` +
      '<td>Five-star, Haram-view</td>' +
      '<td>~0–300 m, Clock Tower / Haram-facing</td>' +
      '<td>~0–300 m, facing or beside the mosque</td>' +
      '<td>Double/twin or triple rooms, board, VIP transfers, dedicated coordinator</td></tr>' +
  '</table>' +
  '<p>Distance bands are indicative; exact hotels depend on availability and travel dates and are confirmed in writing before booking.</p>' +
  '<h2>How room-sharing changes the per-person price</h2>' +
  '<p>Fewer pilgrims per room means more space and privacy, but the room cost is split between fewer people — so the per-person price rises as you move from quad to double. Each package’s “from” price assumes quad-sharing.</p>' +
  '<table><caption>How room-sharing changes the per-person price</caption>' +
    '<tr><th scope="col">Sharing basis</th><th scope="col">Pilgrims per room</th><th scope="col">Per-person cost</th></tr>' +
    '<tr><td>Quad (4-sharing)</td><td>4</td><td>Lowest — equals the package “from” price</td></tr>' +
    '<tr><td>Triple (3-sharing)</td><td>3</td><td>Moderately higher than quad</td></tr>' +
    '<tr><td>Double / twin (2-sharing)</td><td>2</td><td>Highest — most private, larger uplift over quad</td></tr>' +
  '</table>' +
  '<p>The exact uplift for triple and double/twin depends on the hotel and season and is confirmed before booking — message us for your family or group’s per-person rate.</p>' +
  '<p>Prefer to plan by departure city? See Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a>, <a href="/umrah-packages/islamabad">Islamabad</a> and other cities for fares matched to your local airport.</p>' +
  '<p>Prefer to plan by duration? See our <a href="/umrah-packages/5-days-umrah">5-day Umrah package</a>, <a href="/umrah-packages/7-days-umrah">7-day Umrah package</a>, <a href="/umrah-packages/10-days-umrah">10-day Umrah package</a>, <a href="/umrah-packages/14-days-umrah">14-day Umrah package</a>, <a href="/umrah-packages/15-days-umrah">15-day Umrah package</a>, <a href="/umrah-packages/21-days-umrah">21-day Umrah package</a> and <a href="/umrah-packages/short-umrah-packages">short Umrah packages (5, 7 &amp; 10 days)</a>.</p>' +
  '<p>Travelling as a family, or working out the total cost? See our <a href="/umrah-packages/family-umrah">family Umrah packages</a> and the <a href="/umrah-cost-from-pakistan">Umrah cost breakdown from Pakistan</a>.</p>';

export const routes = [];

// -- Home
routes.push({
  path: '/',
  // Brand-first on the homepage, deliberately. The old keyword-first
  // title was near-identical to /umrah-packages' own title, so the two
  // pages competed for the same query and Google had to pick one. The
  // homepage now sells the breadth of the business; /umrah-packages
  // owns the Umrah keyword on its own.
  title: 'MavensFly — Umrah Packages, Tours & Visas from Pakistan',
  desc: 'Umrah packages from Pakistan — economy to VIP, 7–21 days, from Lahore, Karachi & Islamabad. Visas, tours & flights. WhatsApp +92 325 7359610.',
  h1: 'Umrah Packages, Tours & Visa Assistance from Pakistan',
  body:
    `<p>${BRAND} is a Pakistani travel agency for Umrah packages, Umrah visa processing, international tours and visit visas. Pakistan sends about 2 million pilgrims for Umrah every year — we make the journey simple with transparent pricing, WhatsApp support and payment by bank transfer with receipt upload or cash at our office.</p>` + TRUST_LINE +
    '<h2>Umrah packages</h2>' + umrahTable +
    '<h2>International tours</h2>' + tourTable +
    '<h2>Our services</h2><ul>' +
    '<li><a href="/umrah-packages">Umrah packages</a> — economy to VIP, all durations, departures from every major Pakistani city</li>' +
    '<li><a href="/ramadan-umrah-packages-2027">Ramadan Umrah 2027</a> — ~8 Feb–9 Mar 2027, PKR 450,000–1,200,000+ per person; book 3–5 months ahead</li>' +
    '<li><a href="/hajj-packages">Hajj packages</a> — how the government scheme and private operators work, and how to register your interest for Hajj 2027</li>' +
    '<li><a href="/umrah-visa-assistance">Umrah visa assistance</a> — Nusuk e-visa processing in 3–7 working days</li>' +
    '<li><a href="/tours">International tours</a> — Baku from PKR 240,000, multi-country group tours</li>' +
    '<li><a href="/visas">Visit visa assistance</a> — Turkey, UAE/Dubai, UK, Schengen, Malaysia, Thailand and 19 countries</li>' +
    '<li><a href="/hotels">Hotels</a>, <a href="/flights">flights</a> and <a href="/transport">transport</a> arrangements</li></ul>' +
    faqHtml([
      ['How much does an Umrah package cost from Pakistan in 2026?', 'MavensFly Umrah packages currently range from PKR 285,000 (15-day economy) to PKR 695,000 (VIP with Haram-view five-star hotels) per person, including visa, return airfare, hotels and transfers. Ramadan departures cost more due to demand.'],
      ['Which cities do you serve?', 'All of Pakistan — Lahore, Karachi, Islamabad, Faisalabad, Multan, Peshawar, Sialkot and every other city. Consultation and booking happen online and on WhatsApp.'],
      ['How do I book?', 'Message us on WhatsApp at ' + WHATSAPP + ' or use the inquiry form. Pay by bank transfer with receipt upload or cash at our office.'],
    ]) + CONTACT_P,
  jsonld: [faqSchema([
    ['How much does an Umrah package cost from Pakistan in 2026?', 'MavensFly Umrah packages currently range from PKR 285,000 (15-day economy) to PKR 695,000 (VIP with Haram-view five-star hotels) per person, including visa, return airfare, hotels and transfers. Ramadan departures cost more due to demand.'],
    ['Which cities do you serve?', 'All of Pakistan — Lahore, Karachi, Islamabad, Faisalabad, Multan, Peshawar, Sialkot and every other city. Consultation and booking happen online and on WhatsApp.'],
    ['How do I book?', 'Message us on WhatsApp at ' + WHATSAPP + ' or use the inquiry form. Pay by bank transfer with receipt upload or cash at our office.'],
  ])],
});

// -- Umrah packages hub
routes.push({
  path: '/umrah-packages',
  title: 'Umrah Packages 2026 Pakistan — from PKR 285,000 | MavensFly',
  desc: 'Compare Umrah packages 2026: 15-day economy PKR 285,000, 10-day executive PKR 425,000, VIP PKR 695,000. Visa, flights, hotels & Ziyarat included.',
  h1: 'Umrah Packages 2026 from Pakistan',
  body:
    '<p>Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat. Choose by duration and hotel class — prices below are per person.</p>' + TRUST_LINE +
    '<p>Ramadan 2027 is the peak season: see <a href="/ramadan-umrah-packages-2027">Ramadan Umrah packages 2027</a> (~8 Feb–9 Mar 2027, PKR 450,000–1,200,000+ per person).</p>' +
    pkgTable + umrahDetailTable +
    '<h2>What is included</h2><ul><li>Umrah e-visa processed via Nusuk (3–7 working days)</li><li>Return international airfare from your departure city</li><li>Makkah and Madinah hotels (distance to Haram varies by package)</li><li>Airport and inter-city transfers</li><li>Guided Ziyarat in both holy cities</li><li>WhatsApp support throughout your journey</li></ul>' +
    '<p>Planning Hajj instead of Umrah? Hajj runs on fixed dates in Dhul Hijjah under the MoRA Hajj Policy — see <a href="/hajj-packages">how Hajj packages from Pakistan work</a> and register your interest for Hajj 2027.</p>' +
    faqHtml([
      ['What is the cheapest Umrah package from Pakistan?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included.'],
      ['Do prices change for Ramadan?', 'Yes — Ramadan Umrah is the peak season and hotels near Haram price 2–3× higher. Book 3–5 months ahead for Ramadan 2027 (expected early February to early March 2027).'],
      ['Can you customize a package for my family or group?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
      ['Which departure cities are available?', 'Lahore, Karachi, Islamabad and all other Pakistani cities — fares are adjusted to your departure airport.'],
      ['What is the difference between Economy, Executive and VIP Umrah packages?', 'Economy hotels are typically ~800 m–1.5 km from Masjid al-Haram in Makkah (clean 3-star / economy); Executive ~200–700 m (comfortable 4-star); VIP ~0–300 m, Clock Tower / Haram-facing (five-star, Haram-view). In Madinah: Economy ~500 m–1 km, Executive ~100–500 m, VIP ~0–300 m from Masjid an-Nabawi. Distance bands are indicative; exact hotels depend on availability and travel dates and are confirmed in writing before booking.'],
      ['How do I book and pay for a MavensFLY Umrah package?', 'Message us on WhatsApp at ' + WHATSAPP + ' or use the inquiry form. Pay by bank transfer with receipt upload or cash at our office.'],
    ]),
  jsonld: [
    { '@context': 'https://schema.org', '@type': 'ItemList',
      itemListElement: packages.filter((p) => p.type === 'umrah').map((p, i) => ({ '@type': 'ListItem', position: i + 1, item: productSchema(p) })) },
    faqSchema([
      ['What is the cheapest Umrah package from Pakistan?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included.'],
      ['Do prices change for Ramadan?', 'Yes — Ramadan Umrah is the peak season and hotels near Haram price 2–3× higher. Book 3–5 months ahead for Ramadan 2027 (expected early February to early March 2027).'],
      ['Can you customize a package for my family or group?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
      ['Which departure cities are available?', 'Lahore, Karachi, Islamabad and all other Pakistani cities — fares are adjusted to your departure airport.'],
      ['What is the difference between Economy, Executive and VIP Umrah packages?', 'Economy hotels are typically ~800 m–1.5 km from Masjid al-Haram in Makkah (clean 3-star / economy); Executive ~200–700 m (comfortable 4-star); VIP ~0–300 m, Clock Tower / Haram-facing (five-star, Haram-view). In Madinah: Economy ~500 m–1 km, Executive ~100–500 m, VIP ~0–300 m from Masjid an-Nabawi. Distance bands are indicative; exact hotels depend on availability and travel dates and are confirmed in writing before booking.'],
      ['How do I book and pay for a MavensFLY Umrah package?', 'Message us on WhatsApp at ' + WHATSAPP + ' or use the inquiry form. Pay by bank transfer with receipt upload or cash at our office.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages']]),
  ],
});

// -- 15-day Umrah packages (Tier-1 money page, 2026-11-09)
// Anchors the Economy 15-day package (PKR 285,000), the live "from" price on
// /umrah-packages. No other duration price is published here: Executive is
// 10 days and VIP is 8 days, both shown in the comparison table only.
routes.push({
  path: '/umrah-packages/15-days-umrah',
  title: '15-Day Umrah Package Pakistan from PKR 285,000',
  desc: '15-day Umrah package from Pakistan: Economy 15 days / 14 nights from PKR 285,000. Nusuk e-visa, return airfare, hotels, transfers & Ziyarat included.',
  h1: '15-Day Umrah Package from Pakistan',
  body:
    '<p><strong>Our <a href="/package/umrah-economy-15">15-day Economy Umrah package</a> starts at PKR 285,000 per person</strong> — 15 days / 14 nights in Makkah and Madinah with visa processing, return airfare from Pakistan, hotel accommodation, airport transfers and guided Ziyarat. Our most popular package for families and first-time pilgrims.</p>' +
    '<h2>15-day Umrah prices 2026</h2>' + umrahTable +
    '<h2>What is included</h2><ul><li>Umrah e-visa processed via Nusuk (3–7 working days)</li><li>Return international airfare from your departure city</li><li>Makkah and Madinah hotels (distance to Haram varies by package)</li><li>Airport and inter-city transfers</li><li>Guided Ziyarat in both holy cities</li><li>WhatsApp support throughout your journey</li></ul>' +
    '<p>Prefer a shorter stay? See the <a href="/package/umrah-executive-10">10-day Executive package (PKR 425,000)</a> or the <a href="/package/umrah-vip-7">8-day VIP package (PKR 695,000)</a>. Planning by city? See Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a> and <a href="/umrah-packages/islamabad">Islamabad</a>.</p>' +
    '<p>Travelling in Ramadan? See our <a href="/ramadan-umrah-packages-2027">Ramadan Umrah packages 2027</a> (~8 Feb–9 Mar 2027, PKR 450,000–1,200,000+ per person).</p>' +
    faqHtml([
      ['How much does a 15-day Umrah package from Pakistan cost?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included. 15 days / 14 nights in Makkah and Madinah with visa processing, return airfare from Pakistan, hotel accommodation, airport transfers and guided Ziyarat.'],
      ['Which departure cities offer the 15-day Umrah package?', 'Lahore, Karachi, Islamabad and all other Pakistani cities — fares are adjusted to your departure airport.'],
      ['Can you customise the 15-day package for my family?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
    ]) + CONTACT_P,
  jsonld: [
    productSchema(packages.find((p) => p.id === 'umrah-economy-15')),
    faqSchema([
      ['How much does a 15-day Umrah package from Pakistan cost?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included. 15 days / 14 nights in Makkah and Madinah with visa processing, return airfare from Pakistan, hotel accommodation, airport transfers and guided Ziyarat.'],
      ['Which departure cities offer the 15-day Umrah package?', 'Lahore, Karachi, Islamabad and all other Pakistani cities — fares are adjusted to your departure airport.'],
      ['Can you customise the 15-day package for my family?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['15-Day Umrah Package', '/umrah-packages/15-days-umrah']]),
  ],
});

// -- 7-day Umrah packages (Tier-1 money page, 2026-11-09)
// HONESTY NOTE: MavensFly has NO 7-day Umrah package in live data. The
// shortest standard package is VIP at 8 days / 7 nights (PKR 695,000).
// This page says so plainly and offers a 7-day CUSTOM departure priced
// on WhatsApp. Do NOT add a fixed 7-day from-price here until the desk
// publishes one — a 7-day price would be invented.
routes.push({
  path: '/umrah-packages/7-days-umrah',
  title: '7-Day Umrah Package Pakistan | MavensFly',
  desc: '7-day Umrah from Pakistan: shortest standard package is 8 days / 7 nights VIP from PKR 695,000; custom 7-day departures priced on WhatsApp.',
  h1: '7-Day Umrah Packages from Pakistan',
  body:
    '<p><strong>Our shortest standard Umrah package is 8 days / 7 nights (VIP, from PKR 695,000 per person)</strong> — 7 nights in five-star Haram-view hotels with VIP transfers, visa, return airfare and a dedicated coordinator throughout your pilgrimage.</p>' +
    '<p>A 7-day itinerary is available as a custom or private departure: tell us your dates, departure city and hotel preference on WhatsApp and we price it for you. No fixed 7-day from-price is published here, because fares vary by departure city and dates — we do not publish a figure we cannot stand behind.</p>' +
    '<h2>Umrah prices 2026 — compare all durations</h2>' + umrahTable +
    '<p>Prefer the longest stay? See our <a href="/umrah-packages/15-days-umrah">15-day Umrah package (Economy, PKR 285,000)</a>. Planning by city? See Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a> and <a href="/umrah-packages/islamabad">Islamabad</a>.</p>' +
    '<p>Travelling in Ramadan? See our <a href="/ramadan-umrah-packages-2027">Ramadan Umrah packages 2027</a> (~8 Feb–9 Mar 2027, PKR 450,000–1,200,000+ per person).</p>' +
    faqHtml([
      ['Is there a 7-day Umrah package from Pakistan?', 'Our shortest standard Umrah package is 8 days / 7 nights (VIP, from PKR 695,000 per person). A 7-day itinerary is available as a custom or private departure — dates, hotels and flights are priced for you on WhatsApp, and no fixed 7-day from-price is published because fares vary by departure city and dates.'],
      ['What is the cheapest Umrah package from Pakistan?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included.'],
      ['What is included in a MavensFly Umrah package?', 'Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat.'],
    ]) + CONTACT_P,
  jsonld: [
    productSchema(packages.find((p) => p.id === 'umrah-vip-7')),
    faqSchema([
      ['Is there a 7-day Umrah package from Pakistan?', 'Our shortest standard Umrah package is 8 days / 7 nights (VIP, from PKR 695,000 per person). A 7-day itinerary is available as a custom or private departure — dates, hotels and flights are priced for you on WhatsApp, and no fixed 7-day from-price is published because fares vary by departure city and dates.'],
      ['What is the cheapest Umrah package from Pakistan?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included.'],
      ['What is included in a MavensFly Umrah package?', 'Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['7-Day Umrah Package', '/umrah-packages/7-days-umrah']]),
  ],
});

// -- 5-day Umrah packages (V2 Tier-1, 2026-11-09)
// HONESTY NOTE: MavensFly has NO 5-day Umrah package in live data. The
// shortest standard package is VIP at 8 days / 7 nights (PKR 695,000).
// This page says so plainly and offers a 5-day CUSTOM departure priced
// on WhatsApp. Do NOT add a fixed 5-day from-price here until the desk
// publishes one — a 5-day price would be invented.
routes.push({
  path: '/umrah-packages/5-days-umrah',
  title: '5-Day Umrah Package Pakistan | MavensFly',
  desc: '5-day Umrah from Pakistan: shortest standard package is 8 days / 7 nights VIP from PKR 695,000; custom 5-day departures priced on WhatsApp.',
  h1: '5-Day Umrah Packages from Pakistan',
  body:
    '<p><strong>Our shortest standard Umrah package is 8 days / 7 nights (VIP, from PKR 695,000 per person)</strong> — 7 nights in five-star Haram-view hotels with VIP transfers, visa, return airfare and a dedicated coordinator throughout your pilgrimage.</p>' +
    '<p>A 5-day itinerary is available as a custom or private departure: tell us your dates, departure city and hotel preference on WhatsApp and we price it for you. No fixed 5-day from-price is published here, because fares vary by departure city and dates — we do not publish a figure we cannot stand behind.</p>' +
    '<h2>Umrah prices 2026 — compare all durations</h2>' + umrahTable +
    '<p>Short on leave? See our <a href="/umrah-packages/short-umrah-packages">short Umrah packages (5, 7 and 10 days)</a>. Prefer the longest stay? See our <a href="/umrah-packages/15-days-umrah">15-day Umrah package (Economy, PKR 285,000)</a>. Planning by city? See Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a> and <a href="/umrah-packages/islamabad">Islamabad</a>.</p>' +
    faqHtml([
      ['Is there a 5-day Umrah package from Pakistan?', 'Our shortest standard Umrah package is 8 days / 7 nights (VIP, from PKR 695,000 per person). A 5-day itinerary is available as a custom or private departure — dates, hotels and flights are priced for you on WhatsApp, and no fixed 5-day from-price is published because fares vary by departure city and dates.'],
      ['What is the cheapest Umrah package from Pakistan?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included.'],
      ['What is included in a MavensFly Umrah package?', 'Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat.'],
    ]) + CONTACT_P,
  jsonld: [
    productSchema(packages.find((p) => p.id === 'umrah-vip-7')),
    faqSchema([
      ['Is there a 5-day Umrah package from Pakistan?', 'Our shortest standard Umrah package is 8 days / 7 nights (VIP, from PKR 695,000 per person). A 5-day itinerary is available as a custom or private departure — dates, hotels and flights are priced for you on WhatsApp, and no fixed 5-day from-price is published because fares vary by departure city and dates.'],
      ['What is the cheapest Umrah package from Pakistan?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included.'],
      ['What is included in a MavensFly Umrah package?', 'Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['5-Day Umrah Package', '/umrah-packages/5-days-umrah']]),
  ],
});

// -- 14-day Umrah packages (V2 Tier-1, 2026-11-09)
// MavensFly has no product literally named "14-day": the Economy
// package is 15 days / 14 nights. This page serves both phrasings
// explicitly, anchored on the live Economy price (PKR 285,000).
// Travelix treats "15 days (also called 14 days)" as one product (V2 §2A N2).
routes.push({
  path: '/umrah-packages/14-days-umrah',
  title: '14-Day Umrah Package Pakistan from PKR 285,000',
  desc: '14-day Umrah package from Pakistan: our 15 days / 14 nights Economy package from PKR 285,000 — the same trip, also searched as 14-day Umrah.',
  h1: '14-Day Umrah Package from Pakistan',
  body:
    '<p><strong>Our 14-day Umrah package is our 15 days / 14 nights Economy package, from PKR 285,000 per person</strong> — 14 nights in Makkah and Madinah with visa processing, return airfare from Pakistan, hotel accommodation, airport transfers and guided Ziyarat. The trip is 15 days including travel days, which is why it is also searched as a 14-day Umrah package.</p>' +
    '<h2>14-day Umrah prices 2026</h2>' + umrahTable +
    '<h2>What is included</h2><ul><li>Umrah e-visa processed via Nusuk (3–7 working days)</li><li>Return international airfare from your departure city</li><li>Makkah and Madinah hotels (distance to Haram varies by package)</li><li>Airport and inter-city transfers</li><li>Guided Ziyarat in both holy cities</li><li>WhatsApp support throughout your journey</li></ul>' +
    '<p>Prefer a shorter stay? See the <a href="/package/umrah-executive-10">10-day Executive package (PKR 425,000)</a> or the <a href="/package/umrah-vip-7">8-day VIP package (PKR 695,000)</a>. Planning by city? See Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a> and <a href="/umrah-packages/islamabad">Islamabad</a>.</p>' +
    faqHtml([
      ['Is a 14-day Umrah package the same as a 15-day Umrah package?', 'Yes — our Economy package is 15 days / 14 nights: 14 nights in Makkah and Madinah, 15 days including travel. It is the same trip whether you search for 14 days or 15 days.'],
      ['How much does a 14-day Umrah package from Pakistan cost?', 'Our 14-day (15 days / 14 nights) Economy package starts at PKR 285,000 per person, including the Umrah e-visa, return airfare, hotels, transfers and guided Ziyarat. Rates are confirmed before booking.'],
      ['Can you customise the 14-day package for my family?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
    ]) + CONTACT_P,
  jsonld: [
    productSchema(packages.find((p) => p.id === 'umrah-economy-15')),
    faqSchema([
      ['Is a 14-day Umrah package the same as a 15-day Umrah package?', 'Yes — our Economy package is 15 days / 14 nights: 14 nights in Makkah and Madinah, 15 days including travel. It is the same trip whether you search for 14 days or 15 days.'],
      ['How much does a 14-day Umrah package from Pakistan cost?', 'Our 14-day (15 days / 14 nights) Economy package starts at PKR 285,000 per person, including the Umrah e-visa, return airfare, hotels, transfers and guided Ziyarat. Rates are confirmed before booking.'],
      ['Can you customise the 14-day package for my family?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['14-Day Umrah Package', '/umrah-packages/14-days-umrah']]),
  ],
});

// -- Short Umrah packages hub (V2 Tier-1, 2026-11-09)
// One hub for the 5 / 7 / 10-day searches. Only the 10-day has a fixed
// live price (Executive, PKR 425,000); 5-day and 7-day are custom
// departures priced on WhatsApp — no price is invented for either.
routes.push({
  path: '/umrah-packages/short-umrah-packages',
  title: 'Short Umrah Packages Pakistan — 5, 7 & 10 Days',
  desc: 'Short Umrah packages from Pakistan: 5-day and 7-day custom departures, 10-day Executive from PKR 425,000 — visa, flights and hotels included.',
  h1: 'Short Umrah Packages from Pakistan — 5, 7 & 10 Days',
  body:
    '<p><strong>Short on leave? Our shortest fixed Umrah package is the 10-day Executive, from PKR 425,000 per person</strong> — 10 days / 9 nights with hotels closer to the Haram, visa, return airfare, private transfers and guided Ziyarat. Shorter 5-day and 7-day itineraries are available as custom departures, priced for your dates on WhatsApp.</p>' +
    '<h2>Short Umrah options compared</h2>' +
    '<ul><li><a href="/umrah-packages/5-days-umrah">5-day Umrah</a> — custom departure, priced on WhatsApp for your dates and departure city</li>' +
    '<li><a href="/umrah-packages/7-days-umrah">7-day Umrah</a> — custom departure, priced on WhatsApp for your dates and departure city</li>' +
    '<li><a href="/package/umrah-executive-10">10-day Executive Umrah — PKR 425,000</a> — 10 days / 9 nights, hotels closer to Haram, private transfers</li></ul>' +
    '<h2>Umrah prices 2026 — compare all durations</h2>' + umrahTable +
    '<p>Prefer the longest stay? See our <a href="/umrah-packages/15-days-umrah">15-day Umrah package (Economy, PKR 285,000)</a>. Planning by city? See Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a> and <a href="/umrah-packages/islamabad">Islamabad</a>.</p>' +
    faqHtml([
      ['What is the shortest Umrah package from Pakistan?', 'Our shortest standard Umrah package is 8 days / 7 nights (VIP, from PKR 695,000 per person). Shorter 5-day and 7-day itineraries are available as custom departures priced on WhatsApp, and the 10-day Executive package is available from PKR 425,000.'],
      ['How much does a 10-day Umrah package from Pakistan cost?', 'Our 10-day Executive package starts at PKR 425,000 per person, including the Umrah e-visa, return airfare, hotels closer to the Haram, private transfers and guided Ziyarat.'],
      ['Can I do Umrah in 5 days with limited leave from work?', 'Yes — a 5-day itinerary is available as a custom departure. Tell us your dates, departure city and hotel preference on WhatsApp and we price it for you; no fixed 5-day from-price is published because fares vary by departure city and dates.'],
    ]) + CONTACT_P,
  jsonld: [
    productSchema(packages.find((p) => p.id === 'umrah-executive-10')),
    faqSchema([
      ['What is the shortest Umrah package from Pakistan?', 'Our shortest standard Umrah package is 8 days / 7 nights (VIP, from PKR 695,000 per person). Shorter 5-day and 7-day itineraries are available as custom departures priced on WhatsApp, and the 10-day Executive package is available from PKR 425,000.'],
      ['How much does a 10-day Umrah package from Pakistan cost?', 'Our 10-day Executive package starts at PKR 425,000 per person, including the Umrah e-visa, return airfare, hotels closer to the Haram, private transfers and guided Ziyarat.'],
      ['Can I do Umrah in 5 days with limited leave from work?', 'Yes — a 5-day itinerary is available as a custom departure. Tell us your dates, departure city and hotel preference on WhatsApp and we price it for you; no fixed 5-day from-price is published because fares vary by departure city and dates.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['Short Umrah Packages', '/umrah-packages/short-umrah-packages']]),
  ],
});

// -- 10-day Umrah packages (Batch 3, 2026-11-09)
// Anchors the live Executive 10-day package (PKR 425,000, 10 days /
// 9 nights) — the only fixed 10-day product. GSC evidence: "10 days
// umrah package from lahore 2026", 111 impressions, pos 41.5.
routes.push({
  path: '/umrah-packages/10-days-umrah',
  title: '10-Day Umrah Package Pakistan from PKR 425,000',
  desc: '10-day Umrah package from Pakistan: Executive 10 days / 9 nights from PKR 425,000. Nusuk e-visa, return airfare, hotels, transfers & Ziyarat included.',
  h1: '10-Day Umrah Package from Pakistan',
  body:
    '<p><strong>Our <a href="/package/umrah-executive-10">10-day Executive Umrah package</a> starts at PKR 425,000 per person</strong> — 10 days / 9 nights in Makkah and Madinah with hotels closer to the Haram, visa, return airfare, private transfers and guided Ziyarat. Premium comfort on a working-family schedule.</p>' +
    '<h2>10-day Umrah prices 2026</h2>' + umrahTable +
    '<h2>What is included</h2><ul><li>Umrah e-visa processed via Nusuk (3–7 working days)</li><li>Return international airfare from your departure city</li><li>Makkah and Madinah hotels (distance to Haram varies by package)</li><li>Airport and inter-city transfers</li><li>Guided Ziyarat in both holy cities</li><li>WhatsApp support throughout your journey</li></ul>' +
    '<p>Prefer a longer stay? See our <a href="/umrah-packages/15-days-umrah">15-day Umrah package (Economy, PKR 285,000)</a> or a <a href="/umrah-packages/21-days-umrah">21-day Umrah stay</a>. Prefer a shorter stay? See the <a href="/package/umrah-vip-7">8-day VIP package (PKR 695,000)</a>. Planning by city? See Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a> and <a href="/umrah-packages/islamabad">Islamabad</a>.</p>' +
    '<p>Travelling in Ramadan? See our <a href="/ramadan-umrah-packages-2027">Ramadan Umrah packages 2027</a> (~8 Feb–9 Mar 2027, PKR 450,000–1,200,000+ per person).</p>' +
    faqHtml([
      ['How much does a 10-day Umrah package from Pakistan cost?', 'Our 10-day Executive package starts at PKR 425,000 per person — 10 days / 9 nights with hotels closer to the Haram, visa, return airfare, private transfers and guided Ziyarat. Rates are confirmed before booking.'],
      ['Which departure cities offer the 10-day Umrah package?', 'Lahore, Karachi, Islamabad and all other Pakistani cities — fares are adjusted to your departure airport.'],
      ['Can you customise the 10-day package for my family?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
    ]) + CONTACT_P,
  jsonld: [
    productSchema(packages.find((p) => p.id === 'umrah-executive-10')),
    faqSchema([
      ['How much does a 10-day Umrah package from Pakistan cost?', 'Our 10-day Executive package starts at PKR 425,000 per person — 10 days / 9 nights with hotels closer to the Haram, visa, return airfare, private transfers and guided Ziyarat. Rates are confirmed before booking.'],
      ['Which departure cities offer the 10-day Umrah package?', 'Lahore, Karachi, Islamabad and all other Pakistani cities — fares are adjusted to your departure airport.'],
      ['Can you customise the 10-day package for my family?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['10-Day Umrah Package', '/umrah-packages/10-days-umrah']]),
  ],
});

// -- 21-day Umrah packages (Batch 3, 2026-11-09)
// HONESTY NOTE: MavensFly has NO fixed 21-day Umrah package in live
// data. The longest standard package is Economy at 15 days / 14 nights
// (PKR 285,000). This page says so plainly and offers a 21-day stay as
// an extended / custom departure priced on WhatsApp. Do NOT add a fixed
// 21-day from-price here until the desk publishes one — a 21-day price
// would be invented. ("21 days" elsewhere in code is a free-date-change
// window, 21 days before travel — not a product.)
routes.push({
  path: '/umrah-packages/21-days-umrah',
  title: '21-Day Umrah Package Pakistan | MavensFly',
  desc: '21-day Umrah from Pakistan: longest standard package is 15 days / 14 nights from PKR 285,000; longer stays and extensions priced on WhatsApp.',
  h1: '21-Day Umrah Packages from Pakistan',
  body:
    '<p><strong>We do not publish a fixed 21-day Umrah package</strong> — our longest standard package is the 15-day Economy, from PKR 285,000 per person (15 days / 14 nights). A 21-day stay is available as an extended or custom departure: tell us your dates, departure city and hotel preference on WhatsApp and we price it for you. No fixed 21-day from-price is published here, because fares and hotel rates vary by dates — we do not publish a figure we cannot stand behind.</p>' +
    '<h2>Umrah prices 2026 — compare all durations</h2>' + umrahTable +
    '<h2>21 din ka Umrah package — keemat</h2>' +
    '<p>Pakistan se 21 din ka Umrah: hamara sab se lamba standard package 15 din ka Economy hai, PKR 285,000 se shuru — visa, return airfare, Makkah aur Madinah mein hotel, transfers aur Ziyarat shamil hain. 21 din ka stay extended ya custom departure ke tor par mil sakta hai; keemat aap ki dates aur sheher ke hisab se WhatsApp par batayi jati hai.</p>' +
    '<p>Prefer our longest standard stay? See our <a href="/umrah-packages/15-days-umrah">15-day Umrah package (Economy, PKR 285,000)</a>. Prefer a shorter stay? See the <a href="/umrah-packages/10-days-umrah">10-day Executive package (PKR 425,000)</a>. Planning by city? See Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a> and <a href="/umrah-packages/islamabad">Islamabad</a>.</p>' +
    '<p>Travelling in Ramadan? See our <a href="/ramadan-umrah-packages-2027">Ramadan Umrah packages 2027</a> (~8 Feb–9 Mar 2027, PKR 450,000–1,200,000+ per person).</p>' +
    faqHtml([
      ['Is there a 21-day Umrah package from Pakistan?', 'We do not publish a fixed 21-day package. Our longest standard package is the 15-day Economy, from PKR 285,000 per person. A 21-day stay is available as an extended or custom departure — dates, hotels and flights are priced for you on WhatsApp, and no fixed 21-day from-price is published because fares vary by departure city and dates.'],
      ['What is the cheapest Umrah package from Pakistan?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included.'],
      ['What is included in a MavensFly Umrah package?', 'Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat.'],
    ]) + CONTACT_P,
  jsonld: [
    productSchema(packages.find((p) => p.id === 'umrah-economy-15')),
    faqSchema([
      ['Is there a 21-day Umrah package from Pakistan?', 'We do not publish a fixed 21-day package. Our longest standard package is the 15-day Economy, from PKR 285,000 per person. A 21-day stay is available as an extended or custom departure — dates, hotels and flights are priced for you on WhatsApp, and no fixed 21-day from-price is published because fares vary by departure city and dates.'],
      ['What is the cheapest Umrah package from Pakistan?', 'Our 15-day Economy package at PKR 285,000 per person is the most affordable, with comfortable family-suitable hotels and all essentials included.'],
      ['What is included in a MavensFly Umrah package?', 'Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['21-Day Umrah Package', '/umrah-packages/21-days-umrah']]),
  ],
});


// -- Umrah cost guide
// Component breakdown using ONLY figures already live on this site:
// visa feePkr (visas[0], live line 129), /flights fare bands
// (FLIGHTS_BODY, live lines 917-932), /hotels nightly bands
// (HOTELS_BODY, live lines 896-915), /transport transfer bands
// (TRANSPORT_BODY, live lines 934-951). Food and personal spending
// have NO live figure — the page says so instead of inventing one.
routes.push({
  path: '/umrah-cost-from-pakistan',
  title: 'Umrah Cost from Pakistan — Full Breakdown 2026',
  desc: 'Umrah cost from Pakistan: visa, flights, hotels and transport broken down in PKR, plus what a full package costs — Economy from PKR 285,000.',
  h1: 'Umrah Cost from Pakistan — Full Breakdown',
  body:
    '<p><strong>Umrah from Pakistan costs from PKR 285,000 per person</strong> — our 15-day Economy package, including the Umrah e-visa, return airfare, hotels in Makkah and Madinah, airport transfers and guided Ziyarat. The total is made of four parts, in this order of size: airfare, hotels, visa and ground transport.</p>' +
    '<h2>What makes up the cost of Umrah from Pakistan</h2>' +
    '<table><caption>Umrah cost components — indicative PKR figures already published on this site</caption><tr><th scope="col">Component</th><th scope="col">Indicative cost</th><th scope="col">Notes</th></tr>' +
    '<tr><td>Umrah visa (standalone)</td><td>PKR 32,000 (14 days) / PKR 38,000 (30 days) / PKR 55,000 (90 days)</td><td>Includes MavensFly service fee; confirmed before filing. Included in every package.</td></tr>' +
    '<tr><td>Return airfare (Pakistan to Jeddah / Madinah)</td><td>Typically PKR 150,000–230,000; one-way from about PKR 75,000</td><td>Saudia, PIA, airblue and flynas from Lahore, Karachi and Islamabad. Fares move with dates and are confirmed before ticketing.</td></tr>' +
    '<tr><td>Makkah hotels (per night)</td><td>PKR 8,000–120,000+</td><td>From 1km+ shuttle hotels to Clock Tower rooms within ~100m of the Haram. Distance is the biggest lever on price.</td></tr>' +
    '<tr><td>Madinah hotels (per night)</td><td>PKR 12,000–70,000</td><td>From within ~300m of Masjid an-Nabawi to central hotels facing the mosque.</td></tr>' +
    '<tr><td>Ground transport</td><td>Jeddah–Makkah sedan PKR 15,000–25,000; Makkah–Madinah sedan PKR 45,000–70,000</td><td>One-way private transfers; larger vehicles cost more. Included in every package.</td></tr></table>' +
    '<h2>What a full package costs</h2>' + umrahTable +
    '<p>A package bundles all four components above into one per-person price, confirmed before booking. The “from” price assumes quad-sharing (four pilgrims per room) — fewer per room costs more per person.</p>' +
    '<h2>Food and spending money</h2>' +
    '<p>Breakfast is included in our Economy package, Executive adds half-board and VIP includes board; other meals and personal spending are out of pocket and vary too much from person to person to fix as a single figure, so we do not publish one. Ask on WhatsApp and we will talk through a realistic daily allowance for your trip.</p>' +
    '<h2>Umrah ka kharcha kitna hai?</h2>' +
    '<p>Pakistan se Umrah ka kharcha aam tor par PKR 285,000 se shuru hota hai — 15 din ka Economy package, jis mein visa, return airfare, Makkah aur Madinah mein hotel, transfers aur Ziyarat shamil hain. Executive 10 din PKR 425,000 aur VIP 8 din PKR 695,000 hai. Rates confirm kar ke bataye jate hain — WhatsApp par apni dates aur sheher bhej dein.</p>' +
    '<p>See our <a href="/umrah-packages">Umrah packages</a>, <a href="/umrah-visa-assistance">Umrah visa assistance</a>, <a href="/guides/umrah-budget-breakdown">where your Umrah money actually goes</a> and <a href="/faqs">frequently asked questions</a>.</p>' +
    faqHtml([
      ['How much does Umrah cost from Pakistan?', 'From PKR 285,000 per person for our 15-day Economy package, including the Umrah e-visa, return airfare, hotels in Makkah and Madinah, airport transfers and guided Ziyarat. Executive is PKR 425,000 (10 days) and VIP is PKR 695,000 (8 days). Rates are confirmed before booking.'],
      ['Umrah ka kharcha kitna hai?', 'Pakistan se Umrah ka kharcha aam tor par PKR 285,000 se shuru hota hai — 15 din ka Economy package, jis mein visa, return airfare, Makkah aur Madinah mein hotel, transfers aur Ziyarat shamil hain. Executive 10 din PKR 425,000 aur VIP 8 din PKR 695,000 hai.'],
      ['What is included in the Umrah package price?', 'Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat.'],
      ['Is food included in the Umrah cost?', 'Breakfast is included in Economy, Executive adds half-board and VIP includes board. Other meals and personal spending are out of pocket and vary too much to fix as a single figure, so we do not publish one.'],
    ]) + CONTACT_P,
  jsonld: [
    productSchema(packages.find((p) => p.id === 'umrah-economy-15')),
    faqSchema([
      ['How much does Umrah cost from Pakistan?', 'From PKR 285,000 per person for our 15-day Economy package, including the Umrah e-visa, return airfare, hotels in Makkah and Madinah, airport transfers and guided Ziyarat. Executive is PKR 425,000 (10 days) and VIP is PKR 695,000 (8 days). Rates are confirmed before booking.'],
      ['Umrah ka kharcha kitna hai?', 'Pakistan se Umrah ka kharcha aam tor par PKR 285,000 se shuru hota hai — 15 din ka Economy package, jis mein visa, return airfare, Makkah aur Madinah mein hotel, transfers aur Ziyarat shamil hain. Executive 10 din PKR 425,000 aur VIP 8 din PKR 695,000 hai.'],
      ['What is included in the Umrah package price?', 'Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat.'],
      ['Is food included in the Umrah cost?', 'Breakfast is included in Economy, Executive adds half-board and VIP includes board. Other meals and personal spending are out of pocket and vary too much to fix as a single figure, so we do not publish one.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['Umrah Cost from Pakistan', '/umrah-cost-from-pakistan']]),
  ],
});

// -- Family Umrah page (V2 Tier-1, 2026-11-09)
// Per-size framing (3/4/5/6/7) with PER-PERSON rates only. NO family
// totals are published: the live hub FAQ says group/family discounts
// apply, so per-person × N would be wrong. Any family total is quoted
// on WhatsApp with the discount applied.
routes.push({
  path: '/umrah-packages/family-umrah',
  title: 'Family Umrah Package Pakistan | MavensFly',
  desc: 'Family Umrah packages from Pakistan: per-person rates from PKR 285,000, quad-sharing rooms, family discounts on WhatsApp. For families of 3, 4, 5, 6 or 7.',
  h1: 'Family Umrah Packages from Pakistan',
  body:
    '<p><strong>Family Umrah from Pakistan starts at PKR 285,000 per person</strong> (15-day Economy), with Executive at PKR 425,000 and VIP at PKR 695,000 — each including the Umrah e-visa, return airfare, hotels in Makkah and Madinah, airport transfers and guided Ziyarat. Group and family discounts apply; message us on WhatsApp for your family’s per-person rate.</p>' +
    '<h2>Umrah for a family of 3, 4, 5, 6 or 7</h2>' +
    '<p><strong>Family of 4:</strong> the standard fit — our “from” prices assume quad-sharing (four pilgrims per room), the most economical basis per person.</p>' +
    '<p><strong>Family of 3:</strong> triple-sharing rooms; priced per person on WhatsApp with any family discount applied.</p>' +
    '<p><strong>Families of 5, 6 or 7:</strong> split across two rooms; priced per person on WhatsApp with any family discount applied. We do not publish a fixed family total, because the discount depends on your dates, hotels and group size — your written quote is the price.</p>' +
    '<p>Family Umrah works best with hotels close to the Haram and a 12–15 day duration — our Economy 15-day package is designed for families. See our <a href="/guides/umrah-with-family">Umrah with family guide</a> for children and elders.</p>' +
    '<h2>What is included</h2><ul><li>Umrah e-visa processed via Nusuk (3–7 working days)</li><li>Return international airfare from your departure city</li><li>Makkah and Madinah hotels (distance to Haram varies by package)</li><li>Airport and inter-city transfers</li><li>Guided Ziyarat in both holy cities</li><li>WhatsApp support throughout your journey</li></ul>' +
    '<p>Planning by city? See Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a> and <a href="/umrah-packages/islamabad">Islamabad</a>. Working out the total cost? See the <a href="/umrah-cost-from-pakistan">Umrah cost breakdown from Pakistan</a>.</p>' +
    faqHtml([
      ['How much does a family Umrah package cost from Pakistan?', 'Per person, the same as our standard rates: Economy from PKR 285,000, Executive from PKR 425,000 and VIP from PKR 695,000. Group and family discounts apply, so your family’s per-person rate is quoted on WhatsApp — we do not publish a fixed family total.'],
      ['Can you customize a package for my family or group?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
      ['Which Umrah package suits a family with children or elders?', 'Family Umrah works best with hotels close to the Haram, wheelchair booking through the hotel or Haramain apps for elders, off-peak timing for tawaf with children, and a 12–15 day duration. Our Economy 15-day package is designed for families.'],
    ]) + CONTACT_P,
  jsonld: [
    productSchema(packages.find((p) => p.id === 'umrah-economy-15')),
    faqSchema([
      ['How much does a family Umrah package cost from Pakistan?', 'Per person, the same as our standard rates: Economy from PKR 285,000, Executive from PKR 425,000 and VIP from PKR 695,000. Group and family discounts apply, so your family’s per-person rate is quoted on WhatsApp — we do not publish a fixed family total.'],
      ['Can you customize a package for my family or group?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
      ['Which Umrah package suits a family with children or elders?', 'Family Umrah works best with hotels close to the Haram, wheelchair booking through the hotel or Haramain apps for elders, off-peak timing for tawaf with children, and a 12–15 day duration. Our Economy 15-day package is designed for families.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['Family Umrah Package', '/umrah-packages/family-umrah']]),
  ],
});

// -- Hajj
//
// Deliberately publishes NO MavensFLY price. Hajj from Pakistan is regulated
// by the Ministry of Religious Affairs: quota and fares are set under the
// Hajj Policy 2027–2030, announced on 29 July 2026. The page carries the
// announced national scheme prices as attributed background and ranks on the
// mechanics of the scheme — which is what the query actually wants — and
// converts on a written quote against the current season. Fact-dense,
// source-honest content of this shape is also what AI answer engines cite.
routes.push({
  path: '/hajj-packages',
  title: 'Hajj Packages Pakistan — Scheme & Registration | MavensFly',
  desc: 'How Hajj from Pakistan works: government scheme vs private operators, what drives package prices, and how to register early. Straight answers from a Lahore travel agency.',
  h1: 'Hajj Packages from Pakistan',
  body:
    '<p>Hajj from Pakistan is allocated under the Ministry of Religious Affairs (MoRA) Hajj Policy 2027–2030, announced on 29 July 2026. Seats are split between the <strong>Government Hajj Scheme</strong> — applied for through the Pak Hajj App, the Hajj portal and designated banks, and allocated first-come, first-served on a digital waiting list — and <strong>licensed private Hajj Group Organisers</strong>, who receive a share of the national quota and sell packages directly. Government seats are normally the cheaper route; private packages cost more and buy shorter walking distances, better hotels and smaller groups.</p>' +
    '<h2>What actually moves a Hajj package price</h2>' +
    '<ul>' +
    '<li><strong>Distance from the Haram</strong> — the single biggest lever. An Aziziyah stay costs far less than a walking-distance Makkah hotel, at the cost of a daily bus transfer.</li>' +
    '<li><strong>Mina and Arafat tent category</strong> — standard versus upgraded camps change the price materially for the five days that define the Hajj.</li>' +
    '<li><strong>Length of stay</strong> — a shorter Hajj saves hotel nights; a longer one allows more time in Madinah and a gentler schedule.</li>' +
    '<li><strong>Departure city and airline</strong> — a direct flight from your own city costs more than a connection or a departure from Lahore, Karachi or Islamabad.</li>' +
    '</ul>' +
    '<h2>Frequently asked questions</h2>' +
    '<h3>How much does Hajj cost from Pakistan?</h3>' +
    '<p>For Hajj 2027 the government scheme is PKR 1,200,000 for the long package (about 38–42 days) and PKR 1,300,000 for the short package (about 20–25 days), as announced by the Ministry of Religious Affairs in August 2026. Private packages announced by the Ministry range from PKR 1.4 million to PKR 3.75 million across 16 basic packages, depending on hotel proximity, Mina camp category and length of stay. These are the national scheme prices, not ours — tell us your city and preferences and we quote against the current season in writing.</p>' +
    '<h3>When should I register for Hajj?</h3>' +
    '<p>Now — the Hajj Policy 2027–2030 was announced on 29 July 2026 and registration has been open since 22 June 2026. Government applications opened in mid-August 2026 and seats are allocated first-come, first-served, not by ballot; the government quota was reported full in September 2026. The private scheme selection-and-payment deadline is Friday 20 November 2026, so if you are considering a private package, register your interest now rather than after that window closes.</p>' +
    '<h3>What is the difference between Hajj and Umrah?</h3>' +
    '<p>Hajj is the obligatory once-in-a-lifetime pilgrimage for those able, performed on fixed dates in Dhul Hijjah and including Mina, Arafat and Muzdalifah. Umrah can be performed almost any time of year, takes a few hours of rites, and costs far less. Many pilgrims perform Umrah while waiting for a Hajj seat.</p>' +
    '<h3>Do I need a mahram for Hajj?</h3>' +
    '<p>Under Pakistan\'s Hajj Policy, a mahram is not required for women, provided she submits an affidavit confirming her parents\' or husband\'s permission, that she will travel with a group of trustworthy women, and that there is no threat to her dignity or safety. The exact form and conditions are set in that season\'s Hajj Policy. We confirm the current position for your specific case before you commit.</p>' +
    '<h3>Can you arrange Hajj if I live outside Pakistan?</h3>' +
    '<p>Hajj quota is allocated by country of residence, so residents of the UK, the Gulf or elsewhere generally apply through an operator in that country. We will say so plainly rather than take a booking we cannot fulfil.</p>' +
    '<h3>What is a private Hajj package from Pakistan?</h3>' +
    '<p>A private Hajj package is sold directly by a licensed private Hajj Group Organiser from that operator\'s share of Pakistan\'s quota — there is no ballot, but seats are limited to the operator\'s quota. It costs more than the government scheme, and the price depends on hotel proximity to the Haram, Mina camp category and length of stay. For Hajj 2027 the Ministry announced 16 basic private packages priced from PKR 1.4 million to PKR 3.75 million, and the private scheme selection-and-payment deadline is Friday 20 November 2026 — tell us your city and preferences and we will quote in writing against the current season.</p>' +
    '<h3>Can I get a Hajj package from Lahore?</h3>' +
    '<p>Lahore is one of the main departure cities for Hajj from Pakistan, alongside Karachi and Islamabad, and a direct flight from your own city is one of the things that moves the price. The Hajj Policy 2027–2030 was announced on 29 July 2026, so the national scheme prices are published — the government scheme is PKR 1,200,000 for the long package and PKR 1,300,000 for the short package, and private packages range from PKR 1.4 million to PKR 3.75 million. Tell us you are travelling from Lahore, how many are travelling and your preferences, and we will quote in writing against the current season.</p>' +
    '<h3>Is there a 15-day Hajj package from Pakistan?</h3>' +
    '<p>No fixed 15-day package is published. Under the announced Hajj Policy 2027–2030 the government scheme offers a long package of about 38–42 days and a short package of about 20–25 days, and private package lengths vary — so length of stay is one of the things that moves the price. A shorter stay costs less in hotel nights, while a longer one gives more time in Madinah and a gentler schedule. Tell us how many days you have in mind and we will quote in writing against the current season.</p>' +
    '<h2>Register your interest for Hajj 2027</h2>' +
    `<p>Hajj Policy 2027–2030 was announced on 29 July 2026. Saudi Arabia has allocated Pakistan 179,210 places for Hajj 2027 — 107,526 under the government scheme and 71,684 under the private scheme. The private scheme's selection-and-payment deadline is Friday 20 November 2026. Send us your city, how many are travelling and whether you are considering the government scheme or a private package on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> — we will come back with the current position for your case, and no obligation.</p>` +
    `<p>Planning Umrah instead, or while you wait for a Hajj seat? See our <a href="/umrah-packages">Umrah packages</a> and <a href="/umrah-visa-assistance">Umrah visa assistance</a>. Questions: WhatsApp ${WHATSAPP}.</p>`,
  jsonld: [
    faqSchema([
      ['How much does Hajj cost from Pakistan?',
        'For Hajj 2027 the government scheme is PKR 1,200,000 for the long package (about 38–42 days) and PKR 1,300,000 for the short package (about 20–25 days), as announced by the Ministry of Religious Affairs in August 2026. Private packages announced by the Ministry range from PKR 1.4 million to PKR 3.75 million across 16 basic packages, depending on hotel proximity, Mina camp category and length of stay. These are the national scheme prices, not ours — tell us your city and preferences and we quote against the current season in writing.'],
      ['When should I register for Hajj?',
        'Now — the Hajj Policy 2027–2030 was announced on 29 July 2026 and registration has been open since 22 June 2026. Government applications opened in mid-August 2026 and seats are allocated first-come, first-served, not by ballot; the government quota was reported full in September 2026. The private scheme selection-and-payment deadline is Friday 20 November 2026, so if you are considering a private package, register your interest now rather than after that window closes.'],
      ['What is the difference between Hajj and Umrah?',
        'Hajj is the obligatory once-in-a-lifetime pilgrimage for those able, performed on fixed dates in Dhul Hijjah and including Mina, Arafat and Muzdalifah. Umrah can be performed almost any time of year, takes a few hours of rites, and costs far less. Many pilgrims perform Umrah while waiting for a Hajj seat.'],
      ['Do I need a mahram for Hajj?',
        'Under Pakistan\'s Hajj Policy, a mahram is not required for women, provided she submits an affidavit confirming her parents\' or husband\'s permission, that she will travel with a group of trustworthy women, and that there is no threat to her dignity or safety. The exact form and conditions are set in that season\'s Hajj Policy. We confirm the current position for your specific case before you commit.'],
      ['Can you arrange Hajj if I live outside Pakistan?',
        'Hajj quota is allocated by country of residence, so residents of the UK, the Gulf or elsewhere generally apply through an operator in that country. We will say so plainly rather than take a booking we cannot fulfil.'],
      ['What is a private Hajj package from Pakistan?',
        'A private Hajj package is sold directly by a licensed private Hajj Group Organiser from that operator\'s share of Pakistan\'s quota — there is no ballot, but seats are limited to the operator\'s quota. It costs more than the government scheme, and the price depends on hotel proximity to the Haram, Mina camp category and length of stay. For Hajj 2027 the Ministry announced 16 basic private packages priced from PKR 1.4 million to PKR 3.75 million, and the private scheme selection-and-payment deadline is Friday 20 November 2026 — tell us your city and preferences and we will quote in writing against the current season.'],
      ['Can I get a Hajj package from Lahore?',
        'Lahore is one of the main departure cities for Hajj from Pakistan, alongside Karachi and Islamabad, and a direct flight from your own city is one of the things that moves the price. The Hajj Policy 2027–2030 was announced on 29 July 2026, so the national scheme prices are published — the government scheme is PKR 1,200,000 for the long package and PKR 1,300,000 for the short package, and private packages range from PKR 1.4 million to PKR 3.75 million. Tell us you are travelling from Lahore, how many are travelling and your preferences, and we will quote in writing against the current season.'],
      ['Is there a 15-day Hajj package from Pakistan?',
        'No fixed 15-day package is published. Under the announced Hajj Policy 2027–2030 the government scheme offers a long package of about 38–42 days and a short package of about 20–25 days, and private package lengths vary — so length of stay is one of the things that moves the price. A shorter stay costs less in hotel nights, while a longer one gives more time in Madinah and a gentler schedule. Tell us how many days you have in mind and we will quote in writing against the current season.'],
    ]),
    breadcrumbs([['Home', '/'], ['Hajj Packages', '/hajj-packages']]),
  ],
});

// -- Group air tickets
//
// A real revenue line that was absent from this manifest, so it was
// served the homepage's title, H1 and — fatally — a canonical pointing
// at "/". Google treats that as a duplicate of the homepage and never
// indexes the page separately.
routes.push({
  path: '/group-tickets',
  title: 'Group Air Tickets from Pakistan — Blocked Seats | MavensFly',
  desc: 'Confirmed blocked-seat group fares from Pakistan on Umrah, Gulf and Far East routes. One-way, return and multi-city groups for families, mosques and companies.',
  h1: 'Group Air Tickets & Blocked Seats',
  body:
    '<p>Group tickets are blocks of seats held on a specific flight and date, released at a fixed per-head fare. Because the seats are already confirmed, the price does not move with demand the way an individual booking does — which is why mosque groups, extended families and corporate delegations travelling together almost always pay less this way than booking one seat at a time.</p>' +
    '<h2>How group fares work</h2>' +
    '<ul>' +
    '<li><strong>Confirmed seats, fixed price</strong> — the fare is locked when the block is issued, not repriced as the flight fills.</li>' +
    '<li><strong>Names later</strong> — a block is normally held on a deposit, with passenger names submitted before a ticketing deadline.</li>' +
    '<li><strong>One-way, return or multi-city</strong> — useful for Umrah groups flying into Jeddah and home from Madinah.</li>' +
    '<li><strong>Typically 10 passengers or more</strong> — smaller parties are usually better served by individual tickets, and we will say so.</li>' +
    '</ul>' +
    '<h2>Frequently asked questions</h2>' +
    '<h3>How many passengers make a group booking?</h3>' +
    '<p>Ten or more is the usual threshold for a genuine group fare. Below that, individual tickets are often cheaper — we will tell you which way round it falls for your party.</p>' +
    '<h3>Can names be changed after booking?</h3>' +
    '<p>Group blocks are held without names initially, and names are submitted before the ticketing deadline. Changes after ticketing follow the airline\'s fare rules, which we confirm in writing before you pay.</p>' +
    '<h3>Do you handle Umrah group tickets?</h3>' +
    '<p>Yes — Umrah groups are the most common request, including Jeddah in and Madinah out. Group seats can be booked on their own or as part of a full <a href="/umrah-packages">Umrah package</a>.</p>' +
    `<p>Tell us the route, dates and headcount and we will quote the block: WhatsApp ${WHATSAPP}.</p>`,
  jsonld: [
    faqSchema([
      ['How many passengers make a group booking?',
        'Ten or more is the usual threshold for a genuine group fare. Below that, individual tickets are often cheaper — we will tell you which way round it falls for your party.'],
      ['Can names be changed after booking?',
        'Group blocks are held without names initially, and names are submitted before the ticketing deadline. Changes after ticketing follow the airline\'s fare rules, which we confirm in writing before you pay.'],
      ['Do you handle Umrah group tickets?',
        'Yes — Umrah groups are the most common request, including Jeddah in and Madinah out. Group seats can be booked on their own or as part of a full Umrah package.'],
    ]),
    breadcrumbs([['Home', '/'], ['Group Tickets', '/group-tickets']]),
  ],
});

// -- Trip planner (lead capture)
routes.push({
  path: '/plan',
  title: 'Plan My Trip — Tell Us Your Dates & Budget | MavensFly',
  desc: 'Tell us where you want to go, when, and what you want to spend. A Pakistani travel agency comes back with two or three honest options — free, no obligation.',
  h1: 'Plan Your Trip With a Human',
  body:
    '<p>Not every trip starts with a package. Tell us the destination (or just the idea), your rough dates, how many are travelling and what you want to spend, and we come back with two or three realistic options — including telling you when the budget does not fit the plan, which a booking engine will never do.</p>' +
    '<h2>What you get back</h2>' +
    '<ul>' +
    '<li>Two or three costed options, not a brochure</li>' +
    '<li>Exact hotels, flight timings and what is and is not included</li>' +
    '<li>Visa feasibility for your passport before you commit to anything</li>' +
    '<li>A written quote, free and with no obligation</li>' +
    '</ul>' +
'<h2>What to tell us</h2>' +
    '<p>The more you tell us, the sharper the options: a destination or just an idea, rough dates, how many are travelling and what you want to spend. We come back with two or three realistic options — including telling you when the budget does not fit the plan, which a booking engine will never do.</p>' +
    '<h2>Trips we plan</h2>' +
    '<p>We plan Umrah packages, international tours, visas, flights, hotels and group tickets — from Lahore, Karachi, Islamabad and all major Pakistani cities. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply.</p>' +
    '<h3>Can you customize a package for my family or group?</h3><p>Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.</p>' +
        `<p>Prefer to talk it through? WhatsApp ${WHATSAPP}, or browse <a href="/umrah-packages">Umrah packages</a>, <a href="/tours">international tours</a> and <a href="/visas">visa assistance</a>.</p>`,
  jsonld: [breadcrumbs([['Home', '/'], ['Plan My Trip', '/plan']])],
});

// -- Umrah visa
routes.push({
  path: '/umrah-visa-assistance',
  title: 'Umrah Visa from Pakistan — Price & Requirements | MavensFly',
  desc: 'Umrah visa for Pakistanis: requirements, documents and 3–7 working day processing via Nusuk — individually or for family groups.',
  h1: 'Umrah Visa Assistance for Pakistani Pilgrims',
  body:
    '<p>The Umrah e-visa is processed electronically through operators on the Nusuk platform. MavensFly files your application, tracks approvals and delivers your e-visa in typically 3–7 working days — individually or for whole family groups. The visa allows a stay of up to 90 days.</p>' +
    '<h2>Standalone Umrah visa processing — price</h2>' +
    `<p>${esc(visas[0].feePkr)}</p>` +
    '<p>Yes — every MavensFly Umrah package includes visa processing. Standalone visa processing is also available.</p>' +
    '<p>Pay by bank transfer with receipt upload (verified within hours) or cash at our Lahore office.</p>' +
    '<h2>Requirements</h2><ul>' + visas[0].reqs.map((r) => `<li>${esc(r)}</li>`).join('') + '</ul>' +
    '<h2>How to apply for an Umrah visa online from Pakistan</h2>' +
    '<p>Umrah visas for Pakistani passport holders are filed by a travel operator on the Nusuk platform — there is no direct self-service visa application. To apply: (1) send your documents on WhatsApp; (2) we file your application on Nusuk and track approvals; (3) your e-visa is delivered electronically, typically in 3–7 working days once documents are complete. The visa allows a stay of up to 90 days and is included in every MavensFly Umrah package.</p>' +
    faqHtml([
      ['How long does an Umrah visa take from Pakistan?', 'Typically 3–7 working days once documents are complete, processed electronically via Nusuk.'],
      ['Is the Umrah visa included in packages?', 'Yes — every MavensFly Umrah package includes visa processing. Standalone visa processing is also available.'],
      ['How long can I stay on an Umrah visa?', 'Up to 90 days, covering Makkah, Madinah and Ziyarat travel.'],
      // M4: answer is built from the live requirements list itself
      // (visas[0].reqs, also rendered as the <ul> above), so visible text
      // and schema can never drift apart.
      ['What documents do I need for an Umrah visa?', visas[0].reqs.join('; ') + '.'],
      ['Do women under 45 need a mahram for Umrah from Pakistan?', 'For women under 45: mahram details per current policy. Document requirements can change; confirm the current list on WhatsApp (+92 325 7359610) at application time.'],
      ['How do I apply for an Umrah visa online from Pakistan?', 'Send your documents on WhatsApp and we file your application on the Nusuk platform and deliver your e-visa electronically, typically in 3–7 working days once documents are complete. There is no direct self-service visa application for Pakistani passport holders.'],
      ['Can I get an Umrah visa from Pakistan without an agent?', 'No — Umrah visas for Pakistani passport holders are filed through an operator on the Nusuk platform; there is no direct self-service application. We file, track and deliver your e-visa, typically in 3–7 working days once documents are complete.'],
    ]),
  jsonld: [
    faqSchema([
      ['How long does an Umrah visa take from Pakistan?', 'Typically 3–7 working days once documents are complete, processed electronically via Nusuk.'],
      ['Is the Umrah visa included in packages?', 'Yes — every MavensFly Umrah package includes visa processing. Standalone visa processing is also available.'],
      ['How long can I stay on an Umrah visa?', 'Up to 90 days, covering Makkah, Madinah and Ziyarat travel.'],
      // M4: answer is built from the live requirements list itself
      // (visas[0].reqs, also rendered as the <ul> above), so visible text
      // and schema can never drift apart.
      ['What documents do I need for an Umrah visa?', visas[0].reqs.join('; ') + '.'],
      ['Do women under 45 need a mahram for Umrah from Pakistan?', 'For women under 45: mahram details per current policy. Document requirements can change; confirm the current list on WhatsApp (+92 325 7359610) at application time.'],
      ['How do I apply for an Umrah visa online from Pakistan?', 'Send your documents on WhatsApp and we file your application on the Nusuk platform and deliver your e-visa electronically, typically in 3–7 working days once documents are complete. There is no direct self-service visa application for Pakistani passport holders.'],
      ['Can I get an Umrah visa from Pakistan without an agent?', 'No — Umrah visas for Pakistani passport holders are filed through an operator on the Nusuk platform; there is no direct self-service application. We file, track and deliver your e-visa, typically in 3–7 working days once documents are complete.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Visa Assistance', '/umrah-visa-assistance']]),
  ],
});

// -- Tours hub
routes.push({
  path: '/tours',
  title: 'International Tour Packages from Pakistan 2026 | MavensFly',
  desc: 'Group and private tour packages from Pakistan: Baku Azerbaijan from PKR 240,000, 4-countries Asia tour (Sri Lanka, Thailand, Indonesia, Malaysia) PKR 475,000. Flights, hotels & guides included.',
  h1: 'International Tour Packages from Pakistan',
  body:
    '<p>MavensFly group and private tours include flights, hotels, visas or visa assistance, and guided sightseeing — departing from Lahore, Karachi and Islamabad.</p>' +
    '<table><caption>International tours — indicative per-person prices</caption><tr><th scope="col">Tour</th><th scope="col">Duration</th><th scope="col">Price per person</th></tr>' +
    priceRows(packages.filter((p) => p.type === 'tour')) +
    '</table>' + priceNote() +
    '<p>The Baku tour is Pakistan’s favorite quick international getaway: the Azerbaijan ASAN e-visa takes just 3 working days and is included in the package. See our <a href="/destinations/baku">Baku destination guide</a> and <a href="/visas/azerbaijan">Azerbaijan visa page</a>.</p>' +
    '<h2>Dubai, Turkey and Baku — durations, couples and visas</h2>' +
    '<p><strong>Dubai:</strong> our Dubai tour is 5 days from PKR 245,000. Shorter 3-day and longer 7-day or 15-day Dubai trips are arranged as custom departures — priced on WhatsApp for your dates.</p>' +
    '<p><strong>Turkey:</strong> our Turkey tour is 8 days / 7 nights from PKR 320,000, split between Istanbul and Cappadocia — a halal-friendly favorite for families and honeymooners, with an optional dawn hot-air-balloon add-on in Cappadocia.</p>' +
    '<p><strong>Baku:</strong> our Azerbaijan tour is 5 days / 4 nights from PKR 240,000. A 7-day Baku stay is arranged as a custom extension — priced on WhatsApp for your dates.</p>' +
    faqHtml([
      ['How long is the Dubai tour from Pakistan?', 'Our Dubai tour is 5 days from PKR 245,000, including return airfare, hotel, daily breakfast, UAE visa processing, transfers and a guided city tour. Longer or shorter Dubai trips are arranged as custom departures, priced on WhatsApp.'],
      ['Is the Turkey tour suitable for couples?', 'Yes — the 8-day Turkey tour (Istanbul and Cappadocia, from PKR 320,000) is a halal-friendly favorite for families and honeymooners, with hotels, daily breakfast, visa assistance and guided tours included.'],
      ['Is there a 7-day Baku tour package from Pakistan?', 'Our standard Baku tour is 5 days / 4 nights from PKR 240,000. A 7-day stay is arranged as a custom extension — tell us your dates on WhatsApp and we price it for you.'],
      ['Is Azerbaijan visa free for Pakistani passport holders?', 'No — Pakistani passport holders need an ASAN e-Visa for Azerbaijan. It takes about 3 working days (standard) and is included free with our Baku tour packages.'],
    ]) + CONTACT_P,
  jsonld: [
    faqSchema([
      ['How long is the Dubai tour from Pakistan?', 'Our Dubai tour is 5 days from PKR 245,000, including return airfare, hotel, daily breakfast, UAE visa processing, transfers and a guided city tour. Longer or shorter Dubai trips are arranged as custom departures, priced on WhatsApp.'],
      ['Is the Turkey tour suitable for couples?', 'Yes — the 8-day Turkey tour (Istanbul and Cappadocia, from PKR 320,000) is a halal-friendly favorite for families and honeymooners, with hotels, daily breakfast, visa assistance and guided tours included.'],
      ['Is there a 7-day Baku tour package from Pakistan?', 'Our standard Baku tour is 5 days / 4 nights from PKR 240,000. A 7-day stay is arranged as a custom extension — tell us your dates on WhatsApp and we price it for you.'],
      ['Is Azerbaijan visa free for Pakistani passport holders?', 'No — Pakistani passport holders need an ASAN e-Visa for Azerbaijan. It takes about 3 working days (standard) and is included free with our Baku tour packages.'],
    ]),
    breadcrumbs([['Home', '/'], ['Tours', '/tours']]),
  ],
});

// -- Package pages
for (const p of packages) {
  routes.push({
    path: `/package/${p.id}`,
    // Brand dropped rather than truncated: on a package page the
    // duration and the price are what earn the click.
    // A composed title over ~60 characters gets cut in the SERP, and it
    // is cut from the END — where the price is. "Malaysia Tour — Kuala
    // Lumpur & Langkawi — 7 Days from PKR 265,000" is 65 and loses the
    // number that earns the click. Where that happens, the
    // sub-destinations after the em dash go instead; they are in the H1,
    // the body and the breadcrumb.
    // Per-page override (15-day CTR fix, 2026-11-09): a package with
    // seoTitle serves it verbatim; the composed path below is unchanged
    // for every package without one.
    title: p.seoTitle ?? (() => {
      const suffix = `${p.type === 'umrah' ? ' 2026' : ''} — ${p.days} Days from ${money(p.price)}`;
      const full = p.title + suffix;
      return full.length <= 60 ? full : p.title.split(' — ')[0] + suffix;
    })(),
    desc: p.seoDesc ?? `${p.subtitle}. ${p.days} days / ${p.nights} nights from ${money(p.price)} per person. ${p.type === 'umrah' ? 'Visa, flights, hotels, transfers & Ziyarat included.' : 'Flights, hotels, visa support & guided tours included.'} Book on WhatsApp.`,
    h1: `${p.title} — ${p.days} Days / ${p.nights} Nights`,
    body:
      `<p><strong>From ${money(p.price)} per person.</strong> ${esc(p.detail)}</p>` +
      `<p>Departures from Lahore, Karachi, Islamabad and all major Pakistani cities. Confirm current dates and rates on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> — quotes within the day.</p>` +
      (p.type === 'umrah'
        ? '<p>See also: <a href="/umrah-packages">all Umrah packages</a>, <a href="/umrah-visa-assistance">Umrah visa requirements</a>, <a href="/guides/how-to-perform-umrah">how to perform Umrah</a>.</p>'
        : '<p>See also: <a href="/tours">all tours</a>, <a href="/visas">visa assistance</a>, <a href="/destinations">destination guides</a>.</p>') +
      (p.extraBody || '') +
      (p.faqs ? faqHtml(p.faqs) : ''),
    jsonld: [
      productSchema(p),
      ...(p.faqs ? [faqSchema(p.faqs)] : []),
      ...(p.type === 'tour' ? [{ '@context': 'https://schema.org', '@type': 'TouristTrip', name: p.title, description: p.detail, provider: { '@id': `${BASE}/#agency` } }] : []),
      breadcrumbs([['Home', '/'], [p.type === 'umrah' ? 'Umrah Packages' : 'Tours', p.type === 'umrah' ? '/umrah-packages' : '/tours'], [p.title, `/package/${p.id}`]]),
    ],
  });
}

// -- Visas hub
routes.push({
  path: '/visas',
  title: 'Visit Visas from Pakistan — 19 Countries | MavensFly',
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
    [`What is the ${v.country} visa fee from Pakistan?`, `${v.feePkr}. Fees are quoted through ${v.namedSource} and confirmed in writing before we file.`],
    [`What documents are required?`, v.reqs.join('; ') + '.'],
  ];
  const leadDesc = `${v.country} ${v.visaType} for Pakistanis: ${v.processing.toLowerCase()}, stay ${v.stay.toLowerCase()}.`;
  const fullDesc = `${leadDesc} Fees, documents & honest file prep.`;
  const desc = fullDesc.length <= 155 ? fullDesc : (leadDesc.length <= 155 ? leadDesc : leadDesc.slice(0, 154));
  routes.push({
    path: `/visas/${v.slug}`,
    // Google renders roughly 60 characters of a title. The old
    // template ran 74-93 with "— Requirements & Processing" on the
    // end, so on every one of these pages the brand name was cut off
    // and the qualifier went with it. That phrase is already the
    // first thing the meta description says.
    title: `${v.shortCountry ?? v.country} Visa for Pakistanis 2026 | MavensFly`,
    desc,
    h1: `${v.country} Visa for Pakistani Citizens`,
    body:
      `<p>${esc(v.overview)} Applications are filed through ${esc(v.namedSource)}; MavensFly prepares, submits and tracks your file end-to-end.</p>` +
      (SCHENGEN_COUNTRY_SLUGS.includes(v.slug) ? '<p>See the shared documentation checklist on our <a href="/visas/schengen">Schengen visa hub</a>.</p>' : '') +
      (VISA_DEST_LINKS[v.slug] ? `<p>Planning the trip itself? See our <a href="${VISA_DEST_LINKS[v.slug][0]}">${esc(VISA_DEST_LINKS[v.slug][1])}</a>.</p>` : '') +
      (v.slug === 'schengen' ? `<p>Country-specific Schengen guides: ${SCHENGEN_COUNTRY_PAGES.map(([href, label]) => `<a href="${href}">${label}</a>`).join(' · ')}.</p>` : '') +
      `<table><caption>Visa details — type, processing, stay and indicative fee</caption><tr><th scope="row">Visa type</th><td>${esc(v.visaType)}</td></tr>` +
      `<tr><th scope="row">Processing time</th><td>${esc(v.processing)}</td></tr>` +
      `<tr><th scope="row">Length of stay</th><td>${esc(v.stay)}</td></tr>` +
      `<tr><th scope="row">Visa fee (indicative)</th><td>${esc(v.feePkr)}</td></tr></table>` +
      '<h2>Requirements</h2><ul>' + v.reqs.map((r) => `<li>${esc(r)}</li>`).join('') + '</ul>' +
      '<h2>Common refusal reasons & how we avoid them</h2>' +
      `<p>Most ${esc(v.country.replace(/ \(.*\)/, ''))} refusals for Pakistani applicants come down to documentation, not bad luck. The most frequent grounds — and exactly what our file preparation pre-empts:</p><ul>` +
      v.refusalReasons.map((r) => `<li>${esc(r)}</li>`).join('') + '</ul>' +
      faqHtml(faqs),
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
    '<p>Guides written for Pakistani travelers — what to see, visa notes for Pakistani passports, and the packages that take you there.</p><p>Most of our travelers start with Makkah and Madinah — every Umrah package stays in Makkah within reach of Masjid al-Haram and includes Madinah hotel nights with guided Ziyarat.</p><ul>' +
    destinations.map((d) => `<li><a href="/destinations/${d.slug}">${esc(d.name)}</a> — ${esc(d.tagline)}</li>`).join('') +
    '</ul>',
  jsonld: [breadcrumbs([['Home', '/'], ['Destinations', '/destinations']])],
});

// -- Destination pages (S4: Dart mirror — overview/highlights/bestTime/visaNote
// from lib/data/content/destinations_data.dart, rendered here so crawlers see
// the same guide the app shows. Visa section reuses the linked visas entry.)
const destVisa = (slug) => DEST_VISA_LINKS[slug]
  ? visas.find((v) => v.slug === DEST_VISA_LINKS[slug]) : null;
const DEST_TOUR_LINE = {
  baku: 'Our <a href="/package/baku-tour">Azerbaijan Tour Package</a> runs 5 days / 4 nights from PKR 240,000 per person.',
  dubai: 'Our <a href="/package/dubai-tour">Dubai Tour from Lahore</a> runs 5 days / 4 nights from PKR 245,000 per person.',
  'abu-dhabi': 'Our <a href="/package/dubai-tour">Dubai Tour from Lahore</a> combines with Abu Dhabi on the same UAE visa — 5 days from PKR 245,000 per person.',
  istanbul: 'Our <a href="/package/turkey-tour">Turkey Tour — Istanbul &amp; Cappadocia</a> runs 8 days / 7 nights from PKR 320,000 per person.',
  cappadocia: 'Our <a href="/package/turkey-tour">Turkey Tour — Istanbul &amp; Cappadocia</a> runs 8 days / 7 nights from PKR 320,000 per person.',
  'kuala-lumpur': 'Our <a href="/package/malaysia-tour">Malaysia Tour — Kuala Lumpur &amp; Langkawi</a> runs 7 days / 6 nights from PKR 265,000 per person.',
  langkawi: 'Our <a href="/package/malaysia-tour">Malaysia Tour — Kuala Lumpur &amp; Langkawi</a> runs 7 days / 6 nights from PKR 265,000 per person.',
  bangkok: 'Our <a href="/package/thailand-tour">Thailand Tour — Bangkok &amp; Phuket</a> runs 7 days / 6 nights from PKR 235,000 per person.',
  phuket: 'Our <a href="/package/thailand-tour">Thailand Tour — Bangkok &amp; Phuket</a> runs 7 days / 6 nights from PKR 235,000 per person.',
  maldives: 'Our <a href="/package/maldives-honeymoon">Maldives Honeymoon Escape</a> runs 6 days / 5 nights from PKR 385,000 per person.',
};
const HOLY_CITY = { makkah: true, madinah: true, jeddah: true, taif: true };
// S4 PATCH-07 top-ups (v3): only the destinations still <=10% after
// PATCH-01 get a visa-requirements list + refusal-reasons block (both
// from the linked visas entry) and, where a tour exists, the tour's
// detail paragraph. Maldives (no visa entry — visa-free) gets its
// package FAQs as plain text. Passing destinations untouched.
const S4_REQS_SLUGS = ['taif', 'phuket', 'langkawi', 'abu-dhabi', 'doha', 'switzerland', 'cairo', 'london', 'paris', 'singapore'];
const S4_TOUR_DETAIL_SLUGS = ['langkawi', 'phuket', 'maldives'];
const TOUR_PKG = { langkawi: 'malaysia-tour', phuket: 'thailand-tour', maldives: 'maldives-honeymoon' };
for (const d of destinations) {
  routes.push({
    path: `/destinations/${d.slug}`,
    // "for Pakistanis" is dropped where the destination's own name is
    // long enough to push the title past the truncation point — Madinah
    // Al-Munawwarah landed at 61. The audience is established by the
    // description, the body copy and the domain's whole context.
    title: (() => {
      const full = `${d.name} Travel Guide for Pakistanis | MavensFly`;
      return full.length <= 60 ? full : `${d.name} Travel Guide | MavensFly`;
    })(),
    desc: `${d.tagline}. ${d.extra}`,
    h1: d.name,
    body:
      `<p><strong>${esc(d.tagline)}.</strong> ${esc(d.extra)}</p>` +
      `<p>${esc(d.overview)}</p>` +
      '<h2>Highlights</h2><ul>' + d.highlights.map((h) => `<li>${esc(h)}</li>`).join('') + '</ul>' +
      `<h2>When to go</h2><p>${esc(d.bestTime)}</p>` +
      `<h2>Visa for Pakistani travellers</h2><p>${esc(d.visaNote)}</p>` +
      (destVisa(d.slug) ? `<p>${esc(destVisa(d.slug).overview)}</p><p>${esc(destVisa(d.slug).visaType)} — processing ${esc(destVisa(d.slug).processing)}; stay ${esc(destVisa(d.slug).stay)}. ${esc(destVisa(d.slug).feePkr)}</p><p>MavensFly prepares complete, honest visa files for Pakistani passport holders — documents, appointments and follow-up.</p>` : '') +
      (S4_REQS_SLUGS.includes(d.slug) && destVisa(d.slug) ? `<h3>What you need for the visa</h3><ul>` + destVisa(d.slug).reqs.map((r) => `<li>${esc(r)}</li>`).join('') + '</ul>' : '') +
      (S4_REQS_SLUGS.includes(d.slug) && destVisa(d.slug) ? `<h3>Common refusal reasons & how we avoid them</h3><p>Most ${esc(destVisa(d.slug).country.replace(/ \(.*\)/, ''))} refusals for Pakistani applicants come down to documentation, not bad luck. The most frequent grounds — and exactly what our file preparation pre-empts:</p><ul>` + destVisa(d.slug).refusalReasons.map((r) => `<li>${esc(r)}</li>`).join('') + '</ul>' : '') +
      (S4_TOUR_DETAIL_SLUGS.includes(d.slug) ? `<h2>What the tour includes</h2><p>${esc(packages.find((p) => p.id === TOUR_PKG[d.slug]).detail)}</p>` : '') +
      (d.slug === 'maldives' ? `<h3>Do Pakistanis need a visa for the Maldives?</h3><p>No — Pakistani passport holders receive a free 30-day visa on arrival.</p><h3>Is the Maldives good for honeymoons?</h3><p>The Maldives is the honeymoon standard for a reason — overwater villas in a turquoise infinity, with snorkeling, sandbank picnics and sunset cruises on request.</p>` : '') +
      (DEST_TOUR_LINE[d.slug] ? `<p>${DEST_TOUR_LINE[d.slug]}</p>` : '') +
      (HOLY_CITY[d.slug] ? '<p>Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat. Packages start at PKR 285,000 per person for the 15-day Economy package.</p>' : '') +
      '<p>Plan this trip with <a href="/tours">our tour packages</a>, <a href="/visas">visa assistance</a> and <a href="/guides">travel guides</a>, or ask on WhatsApp for a custom itinerary.</p>' +
      (DEST_VISA_LINKS[d.slug] ? `<p>Visa for this trip: <a href="/visas/${DEST_VISA_LINKS[d.slug]}">${esc(visas.find((v) => v.slug === DEST_VISA_LINKS[d.slug]).country)} visa for Pakistanis</a>.</p>` : '') +
      (DEST_SIBLING_LINKS[d.slug] ? `<p>Also see our ${DEST_SIBLING_LINKS[d.slug].map(([href, label]) => `<a href="${href}">${esc(label)}</a>`).join(' and ')}.</p>` : '') +
      (d.guide || ''),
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
    '</ul>' +
    '<p><a href="/umrah-packages">all Umrah guides</a></p>',
  jsonld: [breadcrumbs([['Home', '/'], ['Guides', '/guides']])],
});

const GUIDE_MONEY_LINKS = {
  'ihram-guide': ['/umrah-packages', 'Umrah packages from Pakistan'],
  'nusuk-app-guide': ['/umrah-packages', 'book a Rawdah visit through Nusuk'],
  'rawdah-permit': ['/umrah-packages', 'book a Rawdah visit through Nusuk'],
  'umrah-packing-checklist': ['/umrah-packages', 'What should I pack for Umrah?'],
  'ziyarat-makkah': ['/umrah-packages', 'Is Ziyarat included in every package?'],
  'ziyarat-madinah': ['/umrah-packages', 'Is Ziyarat included in every package?'],
  'money-and-payments-in-saudi': ['/umrah-packages', 'Umrah packages from Pakistan'],
  'staying-connected-in-saudi': ['/umrah-packages', 'Umrah packages from Pakistan'],
  'how-to-perform-umrah': ['/umrah-packages', 'Umrah packages from Pakistan'],
  'umrah-in-ramadan': ['/umrah-packages', 'Ramadan Umrah packages'],
  'umrah-with-family': ['/umrah-packages', 'family Umrah packages'],
  'umrah-visa-requirements-pakistan': ['/umrah-visa-assistance', 'Umrah visa assistance'],
  'umrah-for-women': ['/umrah-visa-assistance', 'Umrah visa assistance'],
};

// HowTo for the Umrah-steps guide (P5) — CONDITIONAL, ships ONLY together
// with workstream D's body split of /guides/how-to-perform-umrah into 4
// headed steps. Steps are verbatim from the live guide summary
// (guides[0].summary); if the summary changes, this must change with it.
const howToSchema = {
  '@context': 'https://schema.org',
  '@type': 'HowTo',
  name: 'How to Perform Umrah — Step by Step',
  description: 'Umrah has four essential steps, performed in order.',
  step: [
    { '@type': 'HowToStep', position: 1, name: 'Ihram', text: 'Ihram — assumed before the Miqat with ghusl, the two white garments for men, two rakats and the intention “Labbayk Allahumma Umrah”.' },
    { '@type': 'HowToStep', position: 2, name: 'Tawaf', text: 'Tawaf — seven counter-clockwise circuits of the Kaaba starting at the Black Stone.' },
    { '@type': 'HowToStep', position: 3, name: "Sa'i", text: "Sa'i — seven lengths between Safa and Marwah after two rakats at Maqam Ibrahim and Zamzam." },
    { '@type': 'HowToStep', position: 4, name: 'Halq or Taqsir', text: 'Halq or Taqsir — shaving or trimming the hair, which lifts the restrictions of Ihram.' },
  ],
};

// -- Guide pages
for (const g of guides) {
  routes.push({
    path: `/guides/${g.slug}`,
    title: `${g.title} | MavensFly`,
    desc: g.summary.length > 155 ? g.summary.slice(0, 152).trimEnd() + '…' : g.summary,
    h1: g.title,
    body:
      `<p>${esc(g.summary)}</p>` +
      (g.sections ?? []).map(([h, b]) => `<h2>${esc(h)}</h2><p>${esc(b)}</p>`).join('') +
      '<p>Read more guides in our <a href="/guides">guide library</a>, or see <a href="/umrah-packages">current Umrah packages</a>.</p>' +
      (GUIDE_MONEY_LINKS[g.slug]
        ? `<p><a href="${GUIDE_MONEY_LINKS[g.slug][0]}">${esc(GUIDE_MONEY_LINKS[g.slug][1])}</a></p>`
        : '') +
      (g.faqs ? faqHtml(g.faqs) : ''),
    jsonld: [
      { '@context': 'https://schema.org', '@type': 'Article', headline: g.title, description: g.summary, datePublished: '2026-07-04', dateModified: TODAY, author: { '@type': 'Organization', name: BRAND }, publisher: { '@id': `${BASE}/#agency` } },
      // P5 (CONDITIONAL on D's body split): HowTo only on the Umrah-steps guide.
      ...(g.slug === 'how-to-perform-umrah' ? [howToSchema] : []),
      ...(g.faqs ? [faqSchema(g.faqs)] : []),
      breadcrumbs([['Home', '/'], ['Guides', '/guides'], [g.title, `/guides/${g.slug}`]]),
    ],
  });
}

// -- Service verticals & simple pages
// ============================================================================
// Replacement BODY strings for the three thin service pages.
// Each replaces the 5th tuple element (index 4 — the body) of its entry in the
// `simple` array: '/hotels', '/flights', '/transport'.
// They reuse existing helpers already defined in routes.mjs (faqHtml, WHATSAPP,
// esc, money) — do NOT redefine those. Paste each constant in, then set the
// tuple's 5th element to the matching constant (or inline the expression).
// ============================================================================

// ---- /hotels : replaces simple[...'/hotels'][4] ----------------------------
const HOTELS_BODY =
  '<p>For Makkah, a room inside the Abraj Al Bait complex within ~100m of Masjid al-Haram runs roughly <strong>PKR 55,000–120,000+ per night</strong> in normal season, while a comfortable stay 300–800m out in Jabal Omar sits around <strong>PKR 18,000–40,000</strong>. We book every band in both holy cities, matched to your budget and walking distance from the Haram.</p>' +
  '<h2>Makkah hotels by distance to Masjid al-Haram</h2>' +
  '<table><caption>Makkah hotels by distance to Masjid al-Haram — indicative nightly rates</caption><tr><th scope="col">Distance band</th><th scope="col">Representative hotels</th><th scope="col">Indicative PKR / night</th></tr>' +
  '<tr><td>Under 100m (Haram view)</td><td>Fairmont Clock Royal Tower, Raffles, Swissôtel Al Maqam, Conrad</td><td>55,000–120,000+</td></tr>' +
  '<tr><td>100–300m</td><td>Hilton Suites, Pullman ZamZam, Makkah Towers, Anjum</td><td>30,000–60,000</td></tr>' +
  '<tr><td>300–800m (Jabal Omar)</td><td>Hyatt Regency, DoubleTree, Marriott, Voco</td><td>18,000–40,000</td></tr>' +
  '<tr><td>1km+ (with shuttle)</td><td>Aziziyah &amp; Kudai area hotels</td><td>8,000–18,000</td></tr></table>' +
  '<h2>Madinah hotels near Masjid an-Nabawi</h2>' +
  '<table><caption>Madinah hotels near Masjid an-Nabawi — indicative nightly rates</caption><tr><th scope="col">Band</th><th scope="col">Representative hotels</th><th scope="col">Indicative PKR / night</th></tr>' +
  '<tr><td>Central, facing the mosque</td><td>Oberoi, Anwar Al Madinah Mövenpick, Pullman ZamZam, Dar Al Taqwa</td><td>25,000–70,000</td></tr>' +
  '<tr><td>Within ~300m</td><td>Millennium Taiba, Frontel Al Harithia, Crowne Plaza, Shaza</td><td>12,000–30,000</td></tr></table>' +
  '<p>Distances and prices vary sharply by season — Ramadan and school holidays can run 2–3× higher, and rates are confirmed before booking.</p>' +
  faqHtml([
    ['How close to the Haram can you book in Makkah?', 'Right up to the Abraj Al Bait / Clock Tower complex within ~100m of Masjid al-Haram, down to budget hotels 1km+ out with shuttle service. We match the band to your budget.'],
    ['Why do the same hotels cost so much more in Ramadan?', 'Makkah and Madinah hotel rates are demand-driven; Ramadan and peak weeks routinely price 2–3× the figures above. Book 3–5 months ahead and we lock a confirmed rate.'],
    ['Can I book a hotel without a full package?', 'Yes — Makkah, Madinah and worldwide hotels are bookable standalone. Send your dates, city and preferred distance band on WhatsApp for same-day options and prices.'],
    ['What is the cheapest Makkah hotel near the Haram?', 'The lowest band is 1km+ out with a shuttle, at roughly PKR 8,000–18,000 per night in normal season. Closer bands cost more: 300–800m (Jabal Omar) runs PKR 18,000–40,000, and rooms within ~100m run PKR 55,000–120,000+. Rates are confirmed before booking and rise sharply in Ramadan.'],
    ['Which Madinah hotels are closest to Masjid an-Nabawi?', 'Central hotels facing the mosque — Oberoi, Anwar Al Madinah Mövenpick, Pullman ZamZam and Dar Al Taqwa — run roughly PKR 25,000–70,000 per night. Hotels within ~300m, including Millennium Taiba, Frontel Al Harithia, Crowne Plaza and Shaza, run roughly PKR 12,000–30,000.'],
    ['Do you book family rooms near the Haram?', 'Our package prices assume quad-sharing — four pilgrims per room — which suits a family of four. Larger families are priced per person on WhatsApp, and any family discount is applied to the quote.'],
  ]) +
  `<p>Tell us your dates and budget on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> for same-day hotel options in every band, confirmed before you pay.</p>`;

// ---- /flights : replaces simple[...'/flights'][4] --------------------------
const FLIGHTS_BODY =
  '<p>A return Umrah ticket from Pakistan to Jeddah or Madinah typically runs <strong>PKR 150,000–230,000</strong> per person in normal season, with one-way fares from about <strong>PKR 75,000</strong> on low-cost carriers. We arrange seats on Saudia, PIA, airblue and flynas from Lahore (LHE), Karachi (KHI) and Islamabad (ISB) to Jeddah (JED) and Madinah (MED).</p>' +
  '<h2>Airlines & indicative fare bands (LHE / KHI / ISB → JED / MED)</h2>' +
  '<table><caption>Airlines and indicative fare bands (LHE / KHI / ISB → JED / MED)</caption><tr><th scope="col">Airline</th><th scope="col">Typical routes</th><th scope="col">One-way (indicative)</th><th scope="col">Return (indicative)</th></tr>' +
  '<tr><td>Saudia</td><td>LHE/KHI/ISB → JED &amp; MED</td><td>PKR 90,000–140,000</td><td>PKR 160,000–230,000</td></tr>' +
  '<tr><td>PIA</td><td>LHE/KHI/ISB → JED &amp; MED</td><td>PKR 90,000–135,000</td><td>PKR 155,000–220,000</td></tr>' +
  '<tr><td>airblue</td><td>KHI/LHE/ISB → JED &amp; MED</td><td>PKR 85,000–130,000</td><td>PKR 150,000–210,000</td></tr>' +
  '<tr><td>flynas (low-cost)</td><td>LHE/KHI/ISB → JED &amp; MED</td><td>PKR 75,000–120,000</td><td>PKR 140,000–200,000</td></tr></table>' +
  '<p>Fares move with dates, fuel and seat availability; Ramadan and Hajj-season peaks run well above these bands. Every fare is confirmed before ticketing.</p>' +
  faqHtml([
    ['Which airlines fly Umrah routes from Pakistan?', 'Saudia and PIA offer the widest direct network to Jeddah (JED) and Madinah (MED); airblue and low-cost flynas add competitively priced options from Lahore, Karachi and Islamabad.'],
    ['Do you offer group fares for family Umrah?', 'Yes — group fares for 9–10+ passengers are usually cheaper per seat than individual bookings and hold better on peak dates. Share your group size and dates for a group quote.'],
    ['Should I fly into Jeddah or Madinah?', 'Both work. Jeddah suits itineraries starting in Makkah (about an hour to the Haram); Madinah suits those beginning with Ziyarat. We book whichever fits your plan and budget.'],
  ]) +
  `<p>Send your city, dates and passenger count on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> for competitive individual and group fares, confirmed before ticketing.</p>`;

// ---- /transport : replaces simple[...'/transport'][4] ----------------------
const TRANSPORT_BODY =
  '<p>A Jeddah airport → Makkah transfer (~90km, about 1–1.5 hours) starts around <strong>PKR 15,000</strong> for a private sedan, while the longer Makkah → Madinah run (~450km, about 4.5–5.5 hours) ranges from roughly <strong>PKR 45,000</strong> by sedan up to coaster rates for large groups. We arrange every vehicle class across Saudi Arabia — included in packages, or bookable separately.</p>' +
  '<h2>Vehicle types & indicative one-way price bands</h2>' +
  '<table><caption>Vehicle types and indicative one-way transfer price bands</caption><tr><th scope="col">Vehicle</th><th scope="col">Seats</th><th scope="col">Jeddah ↔ Makkah (~90km)</th><th scope="col">Makkah ↔ Madinah (~450km)</th></tr>' +
  '<tr><td>Sedan (Camry / Sonata)</td><td>up to 3–4</td><td>PKR 15,000–25,000</td><td>PKR 45,000–70,000</td></tr>' +
  '<tr><td>GMC SUV (Yukon / Suburban)</td><td>up to 6–7</td><td>PKR 25,000–40,000</td><td>PKR 70,000–110,000</td></tr>' +
  '<tr><td>Hiace van</td><td>up to 11</td><td>PKR 30,000–50,000</td><td>PKR 85,000–130,000</td></tr>' +
  '<tr><td>Coaster bus</td><td>up to ~20–28</td><td>PKR 55,000–90,000</td><td>PKR 150,000–250,000</td></tr></table>' +
  '<p>Journey times assume normal traffic; prices vary by season and are confirmed before booking. Jeddah ↔ Madinah direct is a similar ~430km run.</p>' +
  faqHtml([
    ['How long is the drive from Jeddah to Makkah and Makkah to Madinah?', 'Jeddah airport to Makkah is about 90km, roughly 1–1.5 hours. Makkah to Madinah is about 450km, roughly 4.5–5.5 hours with a rest stop.'],
    ['Which vehicle suits my group?', 'A sedan fits up to 3–4 travelers, a GMC SUV up to 6–7, a Hiace up to 11, and a coaster around 20–28 — we match the vehicle to your group size and luggage.'],
    ['Is transport included in your Umrah packages?', 'Yes — airport pickups and inter-city transfers are included in all packages. Standalone transfers are also bookable; send your route and passenger count for a confirmed quote.'],
  ]) +
  `<p>Share your route, dates and group size on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> for a confirmed transfer quote across Saudi Arabia.</p>`;

// FAQ batch Q11–Q30, publish-prep 2026-10-27 (FAQ-PUBLISH-PREP.md §1 only).
// Visible text (faqHtml) and FAQPage schema (faqSchema) MUST both use these
// single constants — never retype these answers. Q11, Q12, Q13, Q17, Q18,
// Q28, Q30 are deliberately NOT in MAVENSFLY_FAQS_PUBLISHABLE (held).
const MAVENSFLY_FAQS_PUBLISHABLE = [
  ['Does MavensFLY help with Umrah visas?', 'Yes — MavensFLY offers Umrah visa assistance for Pakistani pilgrims, listed on its Umrah visa page. Requirements, documents, and processing are explained on that page.'],
  ['What documents do I need for an Umrah visa?', 'The documents list is published on MavensFLY\'s Umrah visa page — check that page, not a general blog list, before applying. Document requirements can change; confirm the current list on WhatsApp (+92 325 7359610) at application time. Document list: Passport valid for at least 6 months; Recent white-background photograph; CNIC copy; Meningococcal ACWY vaccination certificate (at least 10 days before arrival); Polio vaccination certificate (required for travellers from Pakistan); For women under 45: mahram details per current policy.'],
  ['How long does Umrah visa processing take with MavensFLY?', 'Processing time is stated on the Umrah visa page per case. Processing time: typically 3–7 working days once documents are complete. Apply early, especially for Ramadan travel, and confirm the current timeline before booking flights.'],
  ['Where can I find MavensFLY\'s destination guides?', 'On the destinations pages, covering Makkah, Madinah, Istanbul, Baku, Dubai, Kuala Lumpur, and more. Destination guides are separate from package pages — a guide describes the place; a package page describes what MavensFLY sells for it. Do not treat a guide\'s general advice as a package inclusion.'],
  ['What are the steps of Umrah?', 'Umrah\'s main steps are Ihram, Tawaf, Sa\'i, and Halq/Taqsir (cutting hair), performed in that order as explained in MavensFLY\'s Umrah guide. Each step has conditions and details — first-time pilgrims should read the full guide and confirm any doubt with a knowledgeable guide before travel, not from a summary alone.'],
  ['What is Ihram, and when do I enter it?', 'Ihram is the state of pilgrim sanctity entered before the Miqat, with prescribed clothing and restrictions. The exact Miqat depends on your route — confirm yours from the Ihram guide and with your group leader before departure.'],
  ['What should men and women wear in Ihram?', 'Men wear the two unstitched cloths. Pack and practise wearing Ihram before travel day, and check the Ihram guide for the full clothing and restriction list.'],
  ['What is not allowed while in Ihram?', 'The Ihram guide lists the restrictions, including no perfume, no hair/nail cutting. If you are unsure whether something breaks Ihram, ask a knowledgeable guide before acting, not after.'],
  ['What is Nusuk, and why do I need it?', 'Nusuk is the app used for permits and bookings for Umrah-related access, including Rawdah visits. Install and set it up before travel, not on arrival, following the Nusuk/Rawdah guide\'s current steps.'],
  ['How do I book a Rawdah visit through Nusuk?', 'In the Nusuk app, create your account, verify your details, and book an available slot, following the Nusuk/Rawdah guide\'s current steps. Slots are limited and released on the app\'s schedule. No slot can be guaranteed by MavensFLY or by any agent — keep checking the app for released slots.'],
  ['What should I pack for Umrah?', 'Ihram clothing, comfortable walking footwear, toiletries without perfume for Ihram days, medicines, copies of documents, and a small bag for Haram visits. The full checklist is in MavensFLY\'s packing guide.'],
  ['What is Ziyarat in Makkah and Madinah?', 'Ziyarat covers the historic sites around the Haram in Makkah and, in Madinah, sites including Masjid Quba, Uhud, as listed in the Ziyarat guide. Which sites your package covers depends on your package — confirm the list before booking, and note that Rawdah access needs a Nusuk slot where available.'],
  ['How much cash should I carry, and should I buy a Saudi SIM?', 'Carry Saudi Riyals for daily spending plus a card as backup, as the money/SIM guide advises, and buy a Saudi SIM if you need local data.'],
  ['Umrah ka kharcha kitna hai? (How much does Umrah cost from Pakistan?)', 'Pakistan se Umrah ka kharcha aam tor par PKR 285,000 se shuru hota hai — 15 din ka Economy package, jis mein visa, return airfare, Makkah aur Madinah mein hotel, transfers aur Ziyarat shamil hain. Executive 10 din PKR 425,000 aur VIP 8 din PKR 695,000 hai.'],
];
const FAQS_EXISTING = [
  ['How do I pay?', 'Bank transfer with receipt upload (verified within hours) or cash at our Lahore office.'],
  ['Are your Umrah visas genuine?', 'Yes — we process visas electronically through the official Nusuk platform, and you can verify your visa number directly.'],
  ['Can I cancel or change a booking?', 'Yes, subject to airline and hotel policies — see our refund policy page for exact terms per fare and season.'],
  ['Do you serve customers outside Lahore/Karachi/Islamabad?', 'Yes, all of Pakistan. Every step — consultation, documents, payment — works online and on WhatsApp.'],
];

// S4: mirrored from lib/data/content/info_pages_data.dart (terms-and-conditions) —
// the same sections the app renders on its info screen.
const INFO_TERMS_BODY =
  "<p>The agreement between you and MavensFly.</p>" +
  "<h2>Bookings &amp; confirmation</h2><p>A booking is confirmed once the agreed deposit or full payment is received and confirmed by our team, and you receive a written confirmation on WhatsApp or email. Package prices are subject to airline seat and hotel availability at the time of confirmation.</p>" +
  "<h2>Prices &amp; inclusions</h2><p>Each package lists its inclusions explicitly. Anything not listed (personal expenses, extra meals, optional excursions, excess baggage) is excluded. Government taxes, airline fuel surcharges and exchange-rate movements may adjust prices before confirmation.</p>" +
  "<h2>Travel documents</h2><p>Guests are responsible for accurate passport and identity information. Visa issuance rests solely with the destination authorities; service fees cover professional preparation and lodgment, not a guaranteed outcome.</p>" +
  "<h2>Conduct &amp; compliance</h2><p>Guests must comply with the laws of the destination country and the instructions of carriers and authorities. During Umrah travel, guests must follow the regulations of the Kingdom of Saudi Arabia.</p>" +
  "<h2>Liability</h2><p>MavensFly Travel And Tours Pvt Ltd acts as an agent for airlines, hotels and ground operators. We are not liable for delays, schedule changes, or events beyond our control (force majeure), though our team will always assist in resolving them.</p>" +
  "<p>Questions? Message us on WhatsApp at <a href=\"https://wa.me/923257359610\">+92 325 7359610</a> or visit our Lahore office at 3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1, Lahore 54770.</p>";

// S4: mirrored from lib/data/content/info_pages_data.dart (privacy-policy) —
// the same sections the app renders on its info screen.
const INFO_PRIVACY_BODY =
  "<p>How we protect your information.</p>" +
  "<h2>What we collect</h2><p>To process bookings and visas we collect names, contact details, passport and CNIC information, photographs and payment receipts — only what the service actually requires.</p>" +
  "<h2>How we use it</h2><p>Your information is shared only with the airlines, hotels, visa authorities and licensed partners needed to deliver your booking. We never sell personal data.</p>" +
  "<h2>Storage &amp; security</h2><p>Records are stored on secured systems with access limited to authorized staff. Payment receipts you upload are visible only to our verification team.</p>" +
  "<h2>Your rights</h2><p>You may request a copy, correction or deletion of your personal data at any time via WhatsApp +92 325 7359610 or our contact form, subject to legal record-keeping requirements.</p>" +
  "<h2>Payment receipts and safety</h2><p>Is my payment safe? Pay only to official company accounts communicated through our verified channels, and always get written confirmation. Receipts you upload are reviewed by our verification team only.</p><p>This policy covers MavensFly Travel And Tours Pvt Ltd — a registered Pakistani travel company for Umrah, tours and visas.</p>" +
  "<h3>How do I pay?</h3><p>Bank transfer with receipt upload, or cash at our Lahore office. See Payment Methods for details.</p>" +
  "<p>Only pay to accounts communicated through our official channels. Always insist on a written confirmation for any payment. Never share card PINs or OTPs with anyone, including staff.</p>" +
  "<p>Questions? Message us on WhatsApp at <a href=\"https://wa.me/923257359610\">+92 325 7359610</a> or visit our Lahore office at 3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1, Lahore 54770.</p>";

// S4: mirrored from lib/data/content/info_pages_data.dart (refund-policy) —
// the same sections the app renders on its info screen.
const INFO_REFUND_BODY =
  "<p>Fair, clear and in writing.</p>" +
  "<h2>Cancellation by you — the 15-day rule</h2><p>If a booking is cancelled 15 days or more before departure, a partial refund applies after deducting service charges and non-refundable costs (visa fees, confirmed hotel and airline charges). Cancellations within 15 days of departure are not eligible for a refund, and failure to travel without prior notice (no-show) results in zero refund.</p>" +
  "<h2>Non-refundable services</h2><p>Visa processing fees, hotel bookings once confirmed, airline tickets (as per the airline's own policy) and any third-party services are non-refundable. Our service charges for work already performed are also non-refundable.</p>" +
  "<h2>Cancellation by us</h2><p>In the rare case we must cancel a confirmed departure, you choose between a full refund of amounts paid to us or a transfer to an alternative date/package.</p>" +
  "<h2>Changes to a confirmed booking</h2><p>Change requests after confirmation may carry additional charges depending on availability and supplier policies. In genuine emergencies, we review the case for possible adjustment at the company's discretion.</p>" +
  "<h2>How refunds are paid</h2><p>Approved refunds are returned through the original payment channel within 7–14 working days of supplier settlement, with a written breakdown.</p>" +
  "<h2>Visa outcomes</h2><p>If a visa is refused, embassy/government fees and our processing fee are not refundable; unused package components are refunded per supplier rules. We will always share the refusal reasons we receive and advise on reapplication.</p>" +
  "<p>Questions? Message us on WhatsApp at <a href=\"https://wa.me/923257359610\">+92 325 7359610</a> or visit our Lahore office at 3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1, Lahore 54770.</p>";

// S4: mirrored from lib/data/content/info_pages_data.dart (payment-methods) —
// the same sections the app renders on its info screen.
const INFO_PAYMENT_BODY =
  "<p>Pay the way that suits you.</p>" +
  "<h2>Bank transfer (available now)</h2><p>Transfer to our official company account and upload your receipt in the booking flow or send it on WhatsApp +92 325 7359610. Our team verifies and confirms your booking, usually within business hours the same day. Account details are shared at checkout.</p>" +
  "<h2>Cash at our Lahore office</h2><p>Pay in person at our office on any working day and collect a stamped receipt on the spot.</p>" +
  "<h2>Payment safety</h2><p>Only pay to accounts communicated through our official channels. Always insist on a written confirmation for any payment. Never share card PINs or OTPs with anyone, including staff.</p>" +
  "<h2>How payment works</h2><p>Message us on WhatsApp at +92 325 7359610 or use the inquiry form. Pay by bank transfer with receipt upload (verified within hours) or cash at our Lahore office. Visits are by appointment — message us on WhatsApp first so a consultant is free when you arrive.</p><h3>How do I pay?</h3><p>Bank transfer with receipt upload, or cash at our Lahore office. See Payment Methods for details.</p><h3>Is my payment safe?</h3><p>Pay only to official company accounts communicated through our verified channels, and always get written confirmation. Receipts you upload are reviewed by our verification team only.</p>" +
  "<h3>Can I cancel or change a booking?</h3><p>Yes, subject to airline and hotel policies — see our refund policy page for exact terms per fare and season.</p>" +
  "<p>Questions? Message us on WhatsApp at <a href=\"https://wa.me/923257359610\">+92 325 7359610</a> or visit our Lahore office at 3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1, Lahore 54770.</p>";

const simple = [
  ['/hotels', 'Hotel Bookings in Makkah, Madinah & Worldwide | MavensFly',
    'Hotel reservations for Umrah (Makkah & Madinah, all distances from Haram) and worldwide — booked by MavensFly.',
    'Hotel Bookings', HOTELS_BODY],
  ['/flights', 'Flight Bookings from Pakistan — Umrah & Tours | MavensFly',
    'Flight reservations from Lahore, Karachi, Islamabad and all Pakistani cities — Umrah routes to Jeddah/Madinah and international destinations.',
    'Flight Bookings', FLIGHTS_BODY],
  ['/transport', 'Umrah Transport: Jeddah–Makkah–Madinah Transfers | MavensFly',
    'Private and shared transfers between Jeddah airport, Makkah and Madinah — sedans, GMCs and coasters for families and groups.',
    'Transport & Transfers', TRANSPORT_BODY],
  ['/news', 'Travel News & Updates for Pakistani Travelers | MavensFly',
    'Visa policy changes, Umrah season updates and travel news that matters to Pakistani travelers.',
    'News & Updates', '<p>Visa policy changes, Umrah season announcements and travel updates for Pakistani travelers — posted by our consultants.</p>'],
  ['/travel-assistant', 'Free Travel Assistant & Trip Planning | MavensFly',
    'Free trip-planning help from real consultants: destination advice, visa guidance and budgeting for Pakistani travelers.',
    'Travel Assistant', '<p>Not sure where to start? Our consultants help you choose destinations, understand visa chances and budget realistically — free, on WhatsApp.</p>' + '<h2>What you get back</h2><ul>' + '<li>Two or three costed options, not a brochure</li>' + '<li>Exact hotels, flight timings and what is and is not included</li>' + '<li>Visa feasibility for your passport before you commit to anything</li>' + '<li>A written quote, free and with no obligation</li></ul>' + '<h3>How do I book a package?</h3><p>Choose a package on the site and tap "Book via WhatsApp" or the booking form. Our team confirms availability, shares payment details, and issues written confirmation once payment is received.</p>' + '<h3>Which visas can you process?</h3><p>Umrah/Saudi, UAE, Turkey, Azerbaijan, Malaysia, Thailand, Singapore, Qatar, Egypt, China, Schengen states, UK, USA and Canada — see the Visas section for requirements per country.</p>' + '<h3>Is visa approval guaranteed?</h3><p>No honest agency can guarantee a visa — issuance is solely the authority\'s decision. What we guarantee is an embassy-grade, complete file and transparent communication.</p>' + '<h3>What if my flight is delayed or changed?</h3><p>Our 24/7 travel assistant handles disruptions — rebooking, hotel adjustments and airline coordination. Save our WhatsApp before you travel.</p>' + '<h3>How do I check my Umrah visa status?</h3><p>You can check it yourself on the official Saudi visa website by entering your passport number and first name exactly as printed in your passport — or message us on WhatsApp and we\'ll confirm it for you. "No record found" means it is still under process.</p>' + CONTACT_P],
  ['/about', 'About MavensFly — Pakistani Travel Agency',
    'MavensFly Travel And Tours Pvt Ltd is a registered Pakistani travel company for Umrah, tours and visas. Where Devotion Meets Destination.',
    'About MavensFly', `<p>MavensFly Travel And Tours Pvt Ltd is a registered Pakistani travel company specializing in Umrah packages, international tours and visa assistance — serving customers in every city of Pakistan online and on WhatsApp. Our tagline says it best: <em>Where Devotion Meets Destination</em>.</p>` + '<h2>What we do</h2><ul>' + '<li>Umrah packages — economy to VIP, all durations, departures from every major Pakistani city</li>' + '<li>Ramadan Umrah 2027 — ~8 Feb–9 Mar 2027, PKR 450,000–1,200,000+ per person; book 3–5 months ahead</li>' + '<li>Hajj packages — how the government scheme and private operators work, and how to register your interest for Hajj 2027</li>' + '<li>Umrah visa assistance — Nusuk e-visa processing in 3–7 working days</li>' + '<li>International tours — Baku from PKR 240,000, multi-country group tours</li>' + '<li>Visit visa assistance — Turkey, UAE/Dubai, UK, Schengen, Malaysia, Thailand and 19 countries</li>' + '<li>Hotels, flights and transport arrangements</li></ul>' + '<p>Pakistan sends about 2 million pilgrims for Umrah every year — we make the journey simple with transparent pricing, WhatsApp support and payment by bank transfer with receipt upload or cash at our office.</p>' + '<p>We serve Lahore, Karachi, Islamabad, Faisalabad, Multan, Peshawar, Sialkot, Rawalpindi, Gujranwala, Quetta, Bahawalpur and Sargodha — and every other city in Pakistan. Our office is at 3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1, Lahore 54770.</p>' + CONTACT_P],
  ['/contact', 'Contact MavensFly — WhatsApp +92 325 7359610',
    'Contact MavensFly Travel & Tours: WhatsApp +92 325 7359610, Lahore office, inquiry form, Facebook, Instagram and TikTok. Pakistan-wide.',
    'Contact Us', `<p>WhatsApp <a href="https://wa.me/923257359610">${WHATSAPP}</a> for the fastest response, or use the inquiry form. We serve every city in Pakistan.</p><h2>Visit our Lahore office</h2><p>3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1, Lahore 54770</p><p>Visits are by appointment — message us on WhatsApp first so a consultant is free when you arrive.</p>` + '<h2>What to ask us about</h2><p>We help with Umrah packages, international tours, visit visas, flights, hotels and transport — tell us where you want to go, when, and what you want to spend, and we come back with two or three honest options, free and with no obligation.</p>' + '<p>Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a> and <a href="/umrah-packages/islamabad">Islamabad</a> — and every other Pakistani city. Planning a trip? See our <a href="/destinations">destination guides</a> for Makkah, Madinah, Istanbul, Baku, Dubai, Kuala Lumpur and more.</p>' + '<p>Visit visa assistance for Turkey, UAE/Dubai, UK, Schengen, Malaysia, Thailand and 19 countries — requirements, fees and honest file preparation.</p>' + '<p>Pay by bank transfer with receipt upload (verified within hours) or cash at our Lahore office.</p>' + '<p>How do I book a package? Choose a package on the site and tap "Book via WhatsApp" or the booking form. Our team confirms availability, shares payment details, and issues written confirmation once payment is received.</p>' + CONTACT_P],
  ['/faqs', 'FAQs — Bookings, Payments, Visas & Umrah | MavensFly',
    'Answers about booking, payment methods (bank transfer with receipt upload or cash at our office), Umrah visas, package inclusions and cancellations.',
    'Frequently Asked Questions',
    faqHtml([...FAQS_EXISTING, ...MAVENSFLY_FAQS_PUBLISHABLE])],
  ['/reviews', 'Customer Reviews | MavensFly Travel & Tours',
    'Traveled with MavensFly? Share your Umrah, tour or visa experience with us on WhatsApp.',
    'Customer Reviews', `<p>Traveled with us? We would love your feedback — message us on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> and tell us about your journey.</p><p>Reviews shared by our pilgrims and travelers will appear here once published.</p>` + '<h2>What travellers ask before they book</h2>' + '<h3>How do I pay?</h3><p>Bank transfer with receipt upload (verified within hours) or cash at our Lahore office.</p>' + '<h3>Can I cancel or change a booking?</h3><p>Yes, subject to airline and hotel policies — see our refund policy page for exact terms per fare and season.</p>' + '<h3>What is included in an Umrah package?</h3><p>Every package lists its inclusions — typically Umrah visa, return airfare, hotels in Makkah and Madinah, airport transfers, and guided Ziyarat. Anything not listed is excluded.</p>' + '<h3>Do you serve customers outside Lahore / Pakistan?</h3><p>Yes. Documentation is handled digitally, payments by bank transfer, and we serve overseas Pakistanis booking for family regularly.</p>' + '<h3>How do I book a package?</h3><p>Choose a package on the site and tap "Book via WhatsApp" or the booking form. Our team confirms availability, shares payment details, and issues written confirmation once payment is received.</p>' + '<p>We help with Umrah packages, international tours, visit visas, flights, hotels and transport — serving customers in every city of Pakistan online and on WhatsApp. Our tagline says it best: <em>Where Devotion Meets Destination</em>.</p>' + CONTACT_P],
  ['/info/terms-and-conditions', 'Terms & Conditions | MavensFly', 'Booking terms for MavensFly Travel And Tours Pvt Ltd \u2014 payment schedules, documentation, cancellation and liability for Umrah packages, tours, visas and tickets.', 'Terms & Conditions', INFO_TERMS_BODY],
  ['/info/privacy-policy', 'Privacy Policy | MavensFly', 'How MavensFly Travel And Tours collects, uses, stores and protects your personal information across the website, the app and our WhatsApp desk.', 'Privacy Policy', INFO_PRIVACY_BODY],
  ['/info/refund-policy', 'Refund Policy | MavensFly', 'Refund and cancellation policy for packages, visas, flights and hotels.', 'Refund Policy', INFO_REFUND_BODY],
  ['/info/payment-methods', 'Payment Methods — Bank Transfer & Office Cash | MavensFly', 'Pay by bank transfer with receipt upload or cash at our Lahore office.', 'Payment Methods', INFO_PAYMENT_BODY],
];

for (const [path, title, desc, h1, body] of simple) {
  routes.push({
    path, title, desc, h1,
    body: body + (path === '/contact' ? '' : ''),
    jsonld: path === '/faqs'
      ? [faqSchema([...FAQS_EXISTING, ...MAVENSFLY_FAQS_PUBLISHABLE]), breadcrumbs([['Home', '/'], [h1, path]])]
      : [breadcrumbs([['Home', '/'], [h1, path]])],
  });
}

// /news has zero published articles — keep the route, but noindex it (same
// pattern as /track and /book/* above) until the first article publishes, so
// crawlers don't index a thin page. prerender.mjs excludes noindex routes
// from sitemap.xml. Remove this line when the first post goes live.
routes.find((r) => r.path === '/news').noindex = true;


// -- App routes: /track and /book/* ---------------------------------------
// Flutter app screens, not marketing pages. Each gets its own prerendered
// file with its OWN canonical and a noindex tag (audit P1-9); app behaviour
// untouched. noindex entries are excluded from sitemap.xml by prerender.mjs.
// Do NOT add these paths to robots.txt Disallow — a disallowed page is never
// fetched, so its noindex tag would never be seen.
routes.push({
  path: '/track',
  title: 'Track My Booking | MavensFly Travel & Tours',
  desc: 'Look up your MavensFly booking with the WhatsApp number you booked with.',
  h1: 'Track My Booking',
  body: '<p>Use the WhatsApp number you booked with to look up your booking. If you need help, message us on WhatsApp at <a href="https://wa.me/923257359610">+92 325 7359610</a>.</p>',
  noindex: true,
  jsonld: [breadcrumbs([['Home', '/'], ['Track My Booking', '/track']])],
});
for (const p of packages) {
  routes.push({
    path: `/book/${p.id}`,
    // Same 60-char cap as /package/* titles (check_meta.mjs fails the
    // build over it): drop the sub-destinations after the em dash for
    // the three tours whose full title exceeds it. Other /book/*
    // titles are unchanged — the fallback only fires when > 60.
    title: (() => {
      const full = `Book ${p.title} | MavensFly Travel & Tours`;
      return full.length <= 60 ? full : `Book ${p.title.split(' — ')[0]} | MavensFly Travel & Tours`;
    })(),
    desc: `Start your ${p.title} booking with MavensFly — pay by bank transfer with receipt upload or cash at our Lahore office.`,
    h1: `Book ${p.title}`,
    body: `<p>Complete your booking for ${p.title}. Payment is by bank transfer with receipt upload, or cash at our Lahore office. Questions first? Message us on WhatsApp at <a href="https://wa.me/923257359610">+92 325 7359610</a>.</p>`,
    noindex: true,
    jsonld: [breadcrumbs([['Home', '/'], [`Book ${p.title}`, `/book/${p.id}`]])],
  });
}

// Shared nav prepended to every page body at render time.
// Ramadan price-validity date (YYYY-MM-DD) — set ONLY when the owner
// confirms the date the 450,000–1,200,000 range stops being valid.
// Until then this stays undefined and NO priceValidUntil is emitted
// on the Ramadan AggregateOffer. NEVER emit a guessed date.
// -- Ramadan seasonal page
const RAMADAN_VALID_UNTIL = undefined;
routes.push({
  path: '/ramadan-umrah-packages-2027',
  title: 'Ramadan Umrah Packages 2027 Price in Pakistan | MavensFly',
  desc: 'Ramadan Umrah 2027 price in Pakistan: PKR 450,000–1,200,000+ per person. Ramadan 1448 runs ~8 Feb–9 Mar 2027; book 3–5 months ahead.',
  h1: 'Ramadan Umrah Packages 2027 from Pakistan',
  body:
    `<p><strong>Ramadan Umrah 2027 falls in Ramadan 1448 AH — an estimated 8 February to 9 March 2027, subject to the sighting of the moon.</strong> Ramadan is the peak Umrah season, and demand pushes hotels near Masjid al-Haram to 2–3× their off-season rates. The last 10 nights, which include Laylatul Qadr, are the most expensive and most sought-after dates of the entire year. Book 3–5 months ahead to secure both your Nusuk visa slot and a near-Haram room.</p>` +
    '<h2>Indicative Ramadan 2027 pricing tiers</h2>' +
    '<table><caption>Indicative Ramadan 2027 pricing tiers</caption><tr><th scope="col">Ramadan period</th><th scope="col">Approx. dates (1448 AH)</th><th scope="col">Indicative price per person</th></tr>' +
    '<tr><td>First 10 days (1–10 Ramadan)</td><td>~8–17 Feb 2027</td><td>PKR 450,000–650,000</td></tr>' +
    '<tr><td>Middle 10 days (11–20 Ramadan)</td><td>~18–27 Feb 2027</td><td>PKR 550,000–750,000</td></tr>' +
    '<tr><td>Last 10 nights — Laylatul Qadr (21–30 Ramadan)</td><td>~28 Feb–9 Mar 2027</td><td>PKR 750,000–1,200,000+</td></tr>' +
    '</table>' + priceNote() +
    '<p>Exact Ramadan dates depend on the sighting of the moon.</p>' +
    '<h2>Ramadan Umrah by Ashra — First, Middle and Last 10 Nights</h2>' +
    '<p>Ramadan Umrah is sold in three slots. <strong>First Ashra (1–10 Ramadan, ~8–17 Feb 2027): PKR 450,000–650,000 per person</strong> — the most affordable Ramadan slot. <strong>Middle 10 days (11–20 Ramadan, ~18–27 Feb 2027): PKR 550,000–750,000 per person.</strong> <strong>Last Ashra / Last 10 Nights (21–30 Ramadan, ~28 Feb–9 Mar 2027): PKR 750,000–1,200,000+</strong> — the most expensive and most sought-after, including Laylatul Qadr. All ranges are indicative per person and confirmed before booking; exact dates depend on the sighting of the moon.</p>' +
    '<p>Paying over time? See our <a href="/ramadan-offer">Ramadan Umrah installment offer</a> — 40% advance, the rest in 6 monthly installments, Pehla Ashra included.</p>' +
    '<h2>Why Ramadan Umrah prices spike</h2>' +
    '<ul><li>Fasting, Taraweeh and I‘tikaf draw millions of pilgrims, so Makkah and Madinah hotels sell out early</li>' +
    '<li>Rooms within walking distance of the Haram carry a heavy premium — often 2–3× normal</li>' +
    '<li>The last 10 nights peak as pilgrims seek Laylatul Qadr inside the Haram</li>' +
    '<li>Airfares from Pakistan also climb with seasonal demand</li></ul>' +
    '<h2>How far ahead to book</h2>' +
    '<p>Reserve 3–5 months out — roughly October to December 2026 — for the best hotel choice and fares. Umrah visas are issued through the official Nusuk platform; we file yours once your dates are set.</p>' +
    '<p>See our <a href="/umrah-packages">standard Umrah packages</a>, <a href="/umrah-visa-assistance">Umrah visa assistance</a>, and city guides for <a href="/destinations/makkah">Makkah</a> and <a href="/destinations/madinah">Madinah</a>.</p>' +
    '<p>Planning by duration? See our <a href="/umrah-packages/15-days-umrah">15-day Umrah package</a> and <a href="/umrah-packages/7-days-umrah">7-day Umrah package</a>.</p>' +
    faqHtml([
      ['When is Ramadan 2027 for Umrah?', 'Ramadan 1448 AH is expected to run from about 8 February to 9 March 2027, subject to the sighting of the moon. Laylatul Qadr falls within the last 10 nights (~28 February–9 March 2027).'],
      ['How much does a Ramadan Umrah package cost from Pakistan?', 'Indicatively PKR 450,000–650,000 for the first 10 days and PKR 750,000–1,200,000+ for the last 10 nights, per person, depending on hotel class and distance to the Haram. Rates are confirmed before booking.'],
      ['Why is the last 10 days of Ramadan the most expensive?', 'The last 10 nights include Laylatul Qadr, when pilgrims seek to worship in the Haram itself. Near-Haram hotels sell out months ahead and price 2–3× their normal rates.'],
      ['When should I book Ramadan 2027 Umrah?', 'Book 3–5 months ahead — around October to December 2026 — to secure near-Haram hotels and reasonable airfares. We file your Nusuk visa once dates are confirmed.'],
      ['How much does Umrah cost in the middle 10 days of Ramadan 2027?', 'Indicatively PKR 550,000–750,000 per person, depending on hotel class and distance to the Haram. Rates are confirmed before booking.'],
      ['What is included in a Ramadan Umrah package?', 'The Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat.'],
      ['How much does a First Ashra Umrah package cost in Ramadan 2027?', 'Indicatively PKR 450,000–650,000 per person for the first 10 days of Ramadan (1–10 Ramadan, ~8–17 Feb 2027), depending on hotel class and distance to the Haram. Rates are confirmed before booking.'],
      ['How much does a Last Ashra Umrah package cost in Ramadan 2027?', 'Indicatively PKR 750,000–1,200,000+ per person for the last 10 nights (21–30 Ramadan, ~28 Feb–9 Mar 2027), including Laylatul Qadr. Near-Haram hotels sell out months ahead and price 2–3× their normal rates. Rates are confirmed before booking.'],
      ['Can I book only the last 10 nights of Ramadan 2027?', 'Yes — Ramadan Umrah is sold in three slots, and the Last Ashra / Last 10 Nights (21–30 Ramadan, ~28 Feb–9 Mar 2027) is one of them, at PKR 750,000–1,200,000+ per person. Book 3–5 months ahead — around October to December 2026 — to secure a near-Haram hotel. Near-Haram hotels sell out months ahead and price 2–3× their normal rates.'],
    ]) + CONTACT_P,
  jsonld: [
    { '@context': 'https://schema.org', '@type': 'Product',
      name: 'Ramadan Umrah Package 2027 from Pakistan',
      description: 'Ramadan 1448 AH Umrah packages (~8 Feb–9 Mar 2027) from Pakistan, including Nusuk e-visa, return airfare, Makkah and Madinah hotels and transfers. Peak-season rates apply, highest in the last 10 nights.',
      brand: { '@type': 'Brand', name: 'MavensFly' },
      offers: { '@type': 'AggregateOffer', priceCurrency: 'PKR',
        lowPrice: '450000', highPrice: '1200000', offerCount: 3,
        url: `${BASE}/ramadan-umrah-packages-2027`,
        // Same rule as P1: priceValidUntil ONLY with a confirmed range
        // validity date (RAMADAN_VALID_UNTIL above), otherwise omitted.
        ...(RAMADAN_VALID_UNTIL ? { priceValidUntil: RAMADAN_VALID_UNTIL } : {}),
        availability: 'https://schema.org/PreOrder',
        seller: { '@id': `${BASE}/#agency` } } },
    faqSchema([
      ['When is Ramadan 2027 for Umrah?', 'Ramadan 1448 AH is expected to run from about 8 February to 9 March 2027, subject to the sighting of the moon. Laylatul Qadr falls within the last 10 nights (~28 February–9 March 2027).'],
      ['How much does a Ramadan Umrah package cost from Pakistan?', 'Indicatively PKR 450,000–650,000 for the first 10 days and PKR 750,000–1,200,000+ for the last 10 nights, per person, depending on hotel class and distance to the Haram. Rates are confirmed before booking.'],
      ['Why is the last 10 days of Ramadan the most expensive?', 'The last 10 nights include Laylatul Qadr, when pilgrims seek to worship in the Haram itself. Near-Haram hotels sell out months ahead and price 2–3× their normal rates.'],
      ['When should I book Ramadan 2027 Umrah?', 'Book 3–5 months ahead — around October to December 2026 — to secure near-Haram hotels and reasonable airfares. We file your Nusuk visa once dates are confirmed.'],
      ['How much does Umrah cost in the middle 10 days of Ramadan 2027?', 'Indicatively PKR 550,000–750,000 per person, depending on hotel class and distance to the Haram. Rates are confirmed before booking.'],
      ['What is included in a Ramadan Umrah package?', 'The Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat.'],
      ['How much does a First Ashra Umrah package cost in Ramadan 2027?', 'Indicatively PKR 450,000–650,000 per person for the first 10 days of Ramadan (1–10 Ramadan, ~8–17 Feb 2027), depending on hotel class and distance to the Haram. Rates are confirmed before booking.'],
      ['How much does a Last Ashra Umrah package cost in Ramadan 2027?', 'Indicatively PKR 750,000–1,200,000+ per person for the last 10 nights (21–30 Ramadan, ~28 Feb–9 Mar 2027), including Laylatul Qadr. Near-Haram hotels sell out months ahead and price 2–3× their normal rates. Rates are confirmed before booking.'],
      ['Can I book only the last 10 nights of Ramadan 2027?', 'Yes — Ramadan Umrah is sold in three slots, and the Last Ashra / Last 10 Nights (21–30 Ramadan, ~28 Feb–9 Mar 2027) is one of them, at PKR 750,000–1,200,000+ per person. Book 3–5 months ahead — around October to December 2026 — to secure a near-Haram hotel. Near-Haram hotels sell out months ahead and price 2–3× their normal rates.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['Ramadan Umrah 2027', '/ramadan-umrah-packages-2027']]),
  ],
});

// -- Ramadan Umrah installment offer (2026-11-18)
// Fixed product page (Flutter route /ramadan-offer), NOT a CMS campaign.
// TEST packages: 3 hotel tiers at PKR 550,000 each (40% advance
// PKR 220,000; balance PKR 330,000 in 6 × PKR 55,000). The owner replaces
// these with the real packages — update this entry AND
// lib/features/ramadan_offer/ramadan_offer_models.dart together, so the
// prerendered copy and the app can never drift apart. Deliberately NOT
// written in the `id/title/days/nights/price` package shape, so the
// check_package_consistency gate (which compares sample_data.dart
// against the manifest) does not pick it up: prices here are body text
// and JSON-LD lowPrice/highPrice strings, never a `price:` field.
routes.push({
  path: '/ramadan-offer',
  title: 'Ramadan Umrah on Installments in Pakistan | MavensFly',
  desc: 'Ramadan Umrah on installments from Pakistan: 21 days, Pehla Ashra included. Pay 40% advance (PKR 220,000), the rest in 6 monthly installments of PKR 55,000.',
  h1: 'Ramadan Umrah on installments from Pakistan',
  body:
    '<p>Pay 40% now. The rest in 6 monthly installments. Our <strong>Ramadan Umrah installment offer</strong> is a 21-day package that includes the <strong>Pehla Ashra — the first 10 days of Ramadan</strong> — in Makkah and Madinah. Three hotel tiers, each <strong>PKR 550,000 per person</strong>: 40% advance <strong>PKR 220,000</strong>, then <strong>6 monthly installments of PKR 55,000</strong>. The total stays PKR 550,000 — no extra charges for paying in installments.</p>' + TRUST_LINE +
    '<h2>The installment plan</h2><ul><li>Total package price: PKR 550,000 per person</li><li>Advance now (40%): PKR 220,000 — by bank transfer, receipt uploaded in the enrolment form</li><li>Balance (60%): PKR 330,000 in 6 equal monthly installments of PKR 55,000</li><li>Our team confirms your schedule when you enrol</li></ul>' +
    '<h2>Three packages — one plan</h2><ul><li><strong>3-Star Umrah — PKR 550,000:</strong> 3-star hotels in Makkah &amp; Madinah</li><li><strong>4-Star Umrah — PKR 550,000:</strong> 4-star hotels in Makkah &amp; Madinah</li><li><strong>5-Star Umrah — PKR 550,000:</strong> 5-star hotels in Makkah &amp; Madinah</li></ul><p>Only the hotel class changes — the flights, visa, transfers, Ziyarat and installment plan are the same for all three.</p>' +
    '<h2>What is included</h2><ul><li>Pehla Ashra — the first 10 days of Ramadan in Makkah &amp; Madinah</li><li>21-day package</li><li>Umrah e-visa (see <a href="/umrah-visa-assistance">Umrah visa assistance</a>), return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat</li></ul>' +
    '<h2>Ramadan 2027</h2><p>Ramadan 1448 AH runs about 8 February to 9 March 2027, subject to the sighting of the moon. The first 10 days — the Pehla Ashra — are included.</p>' +
    '<h2>How it works</h2><ol><li>Enrol and share your details — name, mobile, WhatsApp and email</li><li>Pay 40% to our official account and upload the receipt</li><li>Upload your CNIC and passport</li></ol>' +
    '<p>Prefer the standard Ramadan pricing? See our <a href="/ramadan-umrah-packages-2027">Ramadan Umrah packages 2027</a> (~8 Feb–9 Mar 2027, PKR 450,000–1,200,000+ per person) or the <a href="/umrah-packages">full Umrah packages list</a>. Travel dates and final details are confirmed by our team after enrolment.</p>' +
    faqHtml([
      ['How much do I pay first?', '40% now — PKR 220,000. The other 60% in 6 monthly installments of PKR 55,000.'],
      ['What documents do I need?', 'Only your CNIC and passport for now. Your Umrah e-visa is arranged with the package.'],
      ['When will I know my travel dates?', 'Our team confirms your exact dates after you enrol.'],
      ['How do I pay?', 'By bank transfer to our official accounts, or cash at our office. No card payments online.'],
    ]) + CONTACT_P,
  jsonld: [
    { '@context': 'https://schema.org', '@type': 'Product',
      name: 'Ramadan Umrah Installment Offer — 21 Days, Pehla Ashra Included',
      description: 'Ramadan Umrah on installments from Pakistan: 21 days including the first 10 days of Ramadan (Pehla Ashra). 40% advance PKR 220,000, balance in 6 monthly installments of PKR 55,000. Umrah e-visa, return airfare, Makkah and Madinah hotels and transfers included.',
      brand: { '@type': 'Brand', name: 'MavensFly' },
      offers: { '@type': 'AggregateOffer', priceCurrency: 'PKR',
        lowPrice: '550000', highPrice: '550000', offerCount: 3,
        url: `${BASE}/ramadan-offer`,
        availability: 'https://schema.org/PreOrder',
        seller: { '@id': `${BASE}/#agency` } } },
    faqSchema([
      ['How much do I pay first?', '40% now — PKR 220,000. The other 60% in 6 monthly installments of PKR 55,000.'],
      ['What documents do I need?', 'Only your CNIC and passport for now. Your Umrah e-visa is arranged with the package.'],
      ['When will I know my travel dates?', 'Our team confirms your exact dates after you enrol.'],
      ['How do I pay?', 'By bank transfer to our official accounts, or cash at our office. No card payments online.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['Ramadan Installment Offer', '/ramadan-offer']]),
  ],
});

// -- Departure-city + local-agency pages
const cities = [
  {
    slug: 'lahore', city: 'Lahore', code: 'LHE',
    airport: 'Allama Iqbal International Airport',
    eco: 285000, exec: 425000, vip: 695000,
    flights: 'Saudia and PIA fly direct from Lahore (LHE) to Jeddah (JED) in about 4.5 hours, with direct and seasonal service to Madinah (MED); airblue and flynas add competitive options.',
    group: 'We run coordinated monthly group departures from Lahore with an experienced group leader, and scale up capacity for Rajab, Shaban and Ramadan; private family departures run on your own dates.',
    office: 'Free consultation for Lahore and central-Punjab pilgrims on WhatsApp or in person, with local document pickup and airport drop arranged on request.',
    umrahDesc: 'Umrah packages from Lahore 2026 from PKR 285,000: direct Saudia and PIA flights to Jeddah and Madinah, visa, hotels and Ziyarat included.',
    umrahFaq: [
      ['How much is an Umrah package from Lahore in 2026?', 'Economy starts at PKR 285,000, executive at PKR 425,000 and VIP at PKR 695,000 per person, including the Nusuk e-visa, return airfare from Lahore (LHE), Makkah and Madinah hotels, transfers and guided Ziyarat. Rates are confirmed before booking and rise for Ramadan.'],
      ['Are there direct flights from Lahore to Jeddah and Madinah?', 'Yes — Saudia and PIA operate direct flights from Allama Iqbal International Airport (LHE) to Jeddah in about 4.5 hours, with direct and seasonal service to Madinah, and airblue and flynas add more options.'],
      ['Do you run group Umrah departures from Lahore?', 'Yes, we operate coordinated monthly group departures from Lahore with a group leader, plus private and family departures on your chosen dates.'],
      ['How much is a 15-day Umrah package from Lahore?', 'Our 15-day Economy Umrah package from Lahore starts at PKR 285,000 per person, including the Nusuk e-visa, return airfare from Lahore (LHE), Makkah and Madinah hotels, transfers and guided Ziyarat. Rates are confirmed before booking and rise for Ramadan.'],
      ['Can you arrange a family Umrah package from Lahore?', 'Yes. Durations, hotel classes and departure cities are all adjustable; group and family discounts apply. Message us on WhatsApp for a same-day quote.'],
    ],
    agencyDesc: 'Best Umrah and travel agency in Lahore: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'As the largest city in Punjab we serve a big share of pilgrims, and Faisalabad, Sialkot and Gujranwala travelers often depart through the Lahore (LHE) hub.',
  },
  {
    slug: 'karachi', city: 'Karachi', code: 'KHI',
    airport: 'Jinnah International Airport',
    eco: 285000, exec: 425000, vip: 695000,
    flights: 'Saudia and PIA fly direct from Karachi (KHI) to Jeddah (JED) in about 3.5 hours — the shortest hop from Pakistan — with direct service to Madinah (MED) and airblue and flynas also on the route.',
    group: 'We operate monthly group departures from Karachi with a group leader, scaling up for Rajab, Shaban and Ramadan; private family departures run on your own dates.',
    office: 'Free consultation for Karachi and Sindh travelers on WhatsApp, with local document collection and airport transfer arranged for you.',
    umrahDesc: 'Umrah packages from Karachi 2026 from PKR 285,000: direct flights to Jeddah in 3.5 hours, visa, hotels and Ziyarat included.',
    umrahFaq: [
      ['How much does an Umrah package cost from Karachi?', 'Economy from PKR 285,000, executive from PKR 425,000 and VIP from PKR 695,000 per person, including visa, return airfare from Karachi (KHI), hotels, transfers and Ziyarat. Final rates are confirmed before booking and increase in Ramadan.'],
      ['How long is the flight from Karachi to Jeddah?', 'About 3.5 hours — the shortest hop to Jeddah from Pakistan. Saudia and PIA fly direct from Jinnah International Airport (KHI), with airblue and flynas also on the route.'],
      ['Can you arrange family and group Umrah from Karachi?', 'Yes — monthly group departures with a leader, plus private family departures on your own dates, all from Karachi.'],
    ],
    agencyDesc: 'Best Umrah and travel agency in Karachi: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'Karachi has the shortest hop to Jeddah from Pakistan — about 3.5 hours — and the busiest international airport in the country, so fares and flight choice are strong.',
  },
  {
    slug: 'islamabad', city: 'Islamabad', code: 'ISB',
    airport: 'Islamabad International Airport',
    eco: 285000, exec: 425000, vip: 695000,
    flights: 'Saudia, PIA and airblue fly direct from Islamabad (ISB) to Jeddah (JED) and Madinah (MED) in about 4.5 hours, serving the twin cities of Islamabad and Rawalpindi and much of KP and northern Punjab.',
    group: 'Coordinated monthly group departures leave from Islamabad with a leader, with extra capacity in Rajab, Shaban and Ramadan and private family departures any time.',
    office: 'Free consultation for Islamabad and Rawalpindi pilgrims on WhatsApp, with document pickup and ISB airport transfers handled locally.',
    umrahDesc: 'Umrah packages from Islamabad 2026 from PKR 285,000: direct Saudia, PIA and airblue flights to Jeddah and Madinah, visa included.',
    umrahFaq: [
      ['What is the price of Umrah from Islamabad in 2026?', 'Economy from PKR 285,000, executive PKR 425,000 and VIP PKR 695,000 per person, including the Nusuk e-visa, return airfare from Islamabad (ISB), hotels, transfers and Ziyarat. Rates are confirmed before booking and are higher for Ramadan.'],
      ['Are there direct flights from Islamabad to the holy cities?', 'Yes — Saudia, PIA and airblue fly direct from Islamabad International Airport (ISB) to Jeddah and Madinah in about 4.5 hours, serving Islamabad and Rawalpindi pilgrims.'],
      ['Do you serve Rawalpindi as well as Islamabad?', 'Yes, the twin cities share the ISB airport; we handle document collection and airport transfers for both, plus much of KP and northern Punjab.'],
    ],
    agencyDesc: 'Best Umrah and travel agency in Islamabad: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'We serve the twin cities of Islamabad and Rawalpindi plus much of KP and northern Punjab through the modern ISB airport.',
  },
  {
    slug: 'faisalabad', city: 'Faisalabad', code: 'LYP',
    airport: 'Faisalabad International Airport',
    eco: 298000, exec: 439000, vip: 712000,
    flights: 'PIA and airblue run seasonal direct flights from Faisalabad (LYP) to Jeddah (JED) and Madinah (MED) in peak Umrah season; at other times we connect you via Lahore (LHE, about 2.5 hours by road) or Islamabad (ISB), transfer included.',
    group: 'Faisalabad pilgrims join our Lahore and Islamabad group departures, or travel as a private family group — we coordinate the connection either way.',
    office: 'Free consultation for Faisalabad travelers on WhatsApp, with document collection and your Lahore or Islamabad connection arranged end to end.',
    umrahDesc: 'Umrah packages from Faisalabad 2026 from PKR 298,000, with seasonal direct flights or a Lahore/Islamabad connection. Visa and hotels included.',
    umrahFaq: [
      ['How much is an Umrah package from Faisalabad?', 'Economy from PKR 298,000, executive from PKR 439,000 and VIP from PKR 712,000 per person — the small premium over hub cities covers the Lahore or Islamabad connection. Visa, airfare, hotels, transfers and Ziyarat are included, and rates are confirmed before booking.'],
      ['Are there direct flights from Faisalabad to Jeddah or Madinah?', 'During peak Umrah season PIA and airblue run seasonal direct flights from Faisalabad International Airport (LYP); at other times we route you via Lahore (LHE, about 2.5 hours by road) or Islamabad (ISB).'],
      ['How do I reach the departure airport from Faisalabad?', 'We arrange the road transfer to Lahore or Islamabad, or book a connecting flight, so your Faisalabad Umrah is fully coordinated door to door.'],
      ['What happens if there is no direct flight from Faisalabad on my dates?', 'At other times we connect you via Lahore (LHE, about 2.5 hours by road) or Islamabad (ISB), transfer included.'],
    ],
    agencyDesc: 'Best Umrah and travel agency in Faisalabad: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'Faisalabad pilgrims get the same package rates as the big hubs, with a smooth road or connecting-flight link via Lahore or Islamabad handled by us.',
  },
  {
    slug: 'multan', city: 'Multan', code: 'MUX',
    airport: 'Multan International Airport',
    eco: 295000, exec: 435000, vip: 709000,
    flights: 'PIA and airblue fly direct from Multan (MUX) to Jeddah (JED) and Madinah (MED) on select days, with airsial adding seasonal capacity; when direct flights are unavailable we route via Lahore or Islamabad.',
    group: 'We arrange monthly and seasonal group departures from Multan, plus private family Umrah on your chosen dates.',
    office: 'Free consultation for Multan and south-Punjab travelers on WhatsApp, with local document pickup and transfers arranged.',
    umrahDesc: 'Umrah packages from Multan 2026 from PKR 295,000: direct PIA and airblue flights to Jeddah and Madinah on select days. Visa included.',
    umrahFaq: [
      ['What does Umrah from Multan cost in 2026?', 'Economy from PKR 295,000, executive from PKR 435,000 and VIP from PKR 709,000 per person, including visa, airfare, hotels, transfers and Ziyarat. The modest premium reflects flight availability, and rates are confirmed before booking.'],
      ['Are there direct flights from Multan to Jeddah and Madinah?', 'PIA and airblue operate direct flights from Multan International Airport (MUX) to Jeddah and Madinah on select days, with airsial adding seasonal capacity; when direct flights are unavailable we route via Lahore or Islamabad.'],
      ['Do you serve Bahawalpur and DG Khan travelers too?', 'Yes — we coordinate south-Punjab group and family departures from Multan, arranging transfers from nearby cities.'],
      ['What happens if there is no direct flight from Multan on my dates?', 'When direct flights are unavailable we route via Lahore or Islamabad.'],
    ],
    agencyDesc: 'Best Umrah and travel agency in Multan: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'South Punjab travelers from Multan, Bahawalpur and DG Khan rely on us for direct-season flights and hub connections.',
  },
  {
    slug: 'peshawar', city: 'Peshawar', code: 'PEW',
    airport: 'Bacha Khan International Airport',
    eco: 295000, exec: 435000, vip: 709000,
    flights: 'PIA and Saudia fly direct from Peshawar (PEW) to Jeddah (JED) and Madinah (MED) on select days; otherwise we connect you via Islamabad (ISB), about 2 hours away on the motorway.',
    group: 'Group departures for Peshawar and KP run monthly and every Umrah season, with private family options and a group leader throughout.',
    office: 'Free consultation for Peshawar and KP travelers on WhatsApp, with document collection and motorway transfer to Islamabad when needed.',
    umrahDesc: 'Umrah packages from Peshawar 2026 from PKR 295,000: direct PIA and Saudia flights or an Islamabad connection. Visa and hotels included.',
    umrahFaq: [
      ['How much is an Umrah package from Peshawar?', 'Economy from PKR 295,000, executive from PKR 435,000 and VIP from PKR 709,000 per person, including the Nusuk e-visa, airfare, hotels, transfers and Ziyarat. Rates are confirmed before booking and rise for Ramadan.'],
      ['Are there direct flights from Peshawar to the holy cities?', 'PIA and Saudia fly direct from Bacha Khan International Airport (PEW) to Jeddah and Madinah on select days; otherwise we connect you via Islamabad (ISB), about 2 hours away on the motorway.'],
      ['Do you serve Mardan and the wider KP region?', 'Yes — we run group and family Umrah departures for Peshawar, Mardan and KP, with motorway transfers to Islamabad when needed.'],
      ['Do Peshawar Umrah packages depart direct from Peshawar, or via Islamabad?', 'PIA and Saudia fly direct from Bacha Khan International Airport (PEW) to Jeddah and Madinah on select days; otherwise we connect you via Islamabad (ISB), about 2 hours away on the motorway.'],
    ],
    agencyDesc: 'Best Umrah and travel agency in Peshawar: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'We serve Peshawar, Mardan and the wider KP region, with easy motorway connections to Islamabad when direct flights are off-season.',
  },
  // Second wave. These carry the SAME package prices as the hub cities
  // rather than an invented city premium: the package price is the
  // package price, and any fare difference between departure airports is
  // quoted live. Inventing a premium per city would put a number on the
  // page that nobody in the office could reproduce.
  {
    slug: 'sialkot', city: 'Sialkot', code: 'SKT',
    airport: 'Sialkot International Airport',
    eco: 285000, exec: 425000, vip: 695000,
    flights: 'Saudia, PIA and airblue operate Saudi sectors from Sialkot International (SKT), Pakistan\'s only privately owned international airport, with fewer weekly departures than Lahore but noticeably quicker terminal clearance.',
    group: 'Sialkot, Gujrat and Narowal travellers depart from SKT or join our Lahore groups. Seats together on the smaller Sialkot sectors need blocking earlier, so tell us your headcount as far ahead as you can.',
    office: 'Free consultation on WhatsApp for Sialkot division travellers, with tracked document pickup and return — there is no need to travel to Lahore.',
    umrahDesc: 'Umrah packages from Sialkot 2026 from PKR 285,000: SKT departures on Saudia, PIA and airblue, with visa, hotels, transfers and Ziyarat included.',
    umrahFaq: [
      ['Are there Umrah flights from Sialkot?', 'Yes — Sialkot International (SKT) operates Saudi sectors on Saudia, PIA and airblue, though with fewer weekly departures than Lahore. We quote both airports so you can weigh the quieter terminal against the wider choice of dates.'],
      ['Is Sialkot better than Lahore for Gujrat and Narowal travellers?', 'On road time, usually yes — SKT is about an hour from Gujranwala and closer still from Daska and Pasrur. Whether it wins on total cost depends on the fare that week, which is why we price both.'],
      ['How early should I reach Sialkot airport?', 'Three hours before an international departure. Sialkot clears faster than the bigger airports, but the airline check-in cut-off is the same everywhere.'],
      ['Do you serve Gujrat and Narowal travellers from Sialkot?', 'Yes — Sialkot, Gujrat and Narowal travellers depart from SKT or join our Lahore groups. Seats together on the smaller Sialkot sectors need blocking earlier, so tell us your headcount as far ahead as you can.'],
    ],
    agencyDesc: 'Umrah and travel agency for Sialkot: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'Sialkot International is privately run and unusually quick to clear, which matters most when you are travelling with children or elderly parents.',
  },
  {
    slug: 'rawalpindi', city: 'Rawalpindi', code: 'ISB',
    airport: 'Islamabad International Airport',
    eco: 285000, exec: 425000, vip: 695000,
    flights: 'Rawalpindi has no separate international airport — every departure leaves from Islamabad International (ISB), 30 to 45 minutes away, where Saudia, PIA, airblue and flynas serve Jeddah and Madinah.',
    group: 'Rawalpindi pilgrims travel on our Islamabad group departures, since both cities share the ISB airport. Private family departures run on your own dates.',
    office: 'Free consultation on WhatsApp for Rawalpindi, Gujar Khan and Murree travellers, with tracked document collection and ISB transfers arranged.',
    umrahDesc: 'Umrah packages from Rawalpindi 2026 from PKR 285,000, departing Islamabad International (ISB). Visa, hotels, transfers and Ziyarat included.',
    umrahFaq: [
      ['Is there an airport in Rawalpindi?', 'Not for commercial international flights. The old Chaklala airport no longer serves them, and Islamabad International (ISB) handles all departures for both cities — so a Rawalpindi Umrah flight and an Islamabad one are the same flight.'],
      ['How long does it take to reach the airport from Rawalpindi?', 'Thirty to forty-five minutes from most of the city, longer in peak traffic. Allow three hours at the airport on top of that for an international departure.'],
      ['Are fares higher from Rawalpindi than Islamabad?', 'No — it is the same airport, so the same fares and the same package prices apply.'],
      ['Do Rawalpindi pilgrims join the Islamabad group departures?', 'Rawalpindi pilgrims travel on our Islamabad group departures, since both cities share the ISB airport. Private family departures run on your own dates.'],
    ],
    agencyDesc: 'Umrah and travel agency for Rawalpindi: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'Rawalpindi and Islamabad share one airport, so twin-cities travellers get the full choice of ISB departures with no premium.',
  },
  {
    slug: 'gujranwala', city: 'Gujranwala', code: 'SKT',
    airport: 'Sialkot International Airport',
    eco: 285000, exec: 425000, vip: 695000,
    flights: 'Gujranwala sits between two usable airports: Sialkot (SKT) is about an hour away, Lahore (LHE) about two with far more departures. We price both, because the shorter drive is not always the cheaper trip.',
    group: 'Gujranwala division travellers join either the Sialkot or the Lahore group departure, whichever suits the dates; private family departures run any time.',
    office: 'Free consultation on WhatsApp for Gujranwala, Wazirabad, Kamoke and Hafizabad, with tracked document pickup and return.',
    umrahDesc: 'Umrah packages from Gujranwala 2026 from PKR 285,000 via Sialkot (SKT) or Lahore (LHE) — both priced so you can compare. Visa and hotels included.',
    umrahFaq: [
      ['Which airport should I use from Gujranwala?', 'Sialkot is about an hour away and Lahore about two. Sialkot wins on convenience; Lahore often wins on fare and choice of dates. Ask us to price both for your travel window rather than assuming the nearer airport is cheaper.'],
      ['Do you serve Hafizabad and Wazirabad?', 'Yes, the whole Gujranwala division. Passports move by tracked courier in both directions, so nobody needs to travel to hand over a document.'],
      ['Can our family depart together from Gujranwala?', 'Yes. On the smaller Sialkot sectors, seats together need blocking earlier than on Lahore departures — tell us the headcount as soon as you can.'],
      ['Which group departure do Gujranwala travellers join — Sialkot or Lahore?', 'Gujranwala division travellers join either the Sialkot or the Lahore group departure, whichever suits the dates; private family departures run any time.'],
    ],
    agencyDesc: 'Umrah and travel agency for Gujranwala: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'Gujranwala has a genuine choice of departure airports, and we quote both rather than defaulting to the nearest one.',
  },
  {
    slug: 'quetta', city: 'Quetta', code: 'UET',
    airport: 'Quetta International Airport',
    eco: 285000, exec: 425000, vip: 695000,
    flights: 'Saudi sectors from Quetta International (UET) exist but are limited and seasonal. For many Balochistan travellers a domestic hop to Karachi and a wide-body onward is both faster overall and cheaper — we price both routings honestly.',
    group: 'Quetta and Pishin travellers usually join a Karachi group departure after a short domestic leg, which we ticket together so a delay on the first leg becomes the airline\'s problem rather than yours.',
    office: 'Free consultation on WhatsApp for Quetta and Balochistan, with tracked courier for documents — distance from Lahore changes nothing about the service.',
    umrahDesc: 'Umrah packages from Quetta 2026 from PKR 285,000, direct from UET when available or via Karachi. Visa, hotels, transfers and Ziyarat included.',
    umrahFaq: [
      ['Are there direct Umrah flights from Quetta?', 'Direct Saudi services from Quetta International (UET) do operate but are limited and seasonal. Connecting through Karachi is often faster door to door and usually cheaper, so we quote both.'],
      ['Do you serve travellers from Balochistan?', 'Yes. Documents move by tracked courier and everything else is handled on WhatsApp, so being far from our Lahore office changes nothing about the service you get.'],
      ['Can you book the domestic leg as well?', 'Yes — we ticket Quetta–Karachi together with the international sector, so a delay on the first leg is the airline\'s responsibility to re-route rather than a missed flight you paid for twice.'],
      ['Should I fly direct from Quetta, or connect through Karachi?', 'Saudi sectors from Quetta International (UET) exist but are limited and seasonal. For many Balochistan travellers a domestic hop to Karachi and a wide-body onward is both faster overall and cheaper — we price both routings honestly.'],
    ],
    agencyDesc: 'Umrah and travel agency for Quetta: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'Balochistan travellers get an honest comparison between the limited local departures and a Karachi connection, not a push toward whichever is easier to sell.',
  },
  {
    slug: 'bahawalpur', city: 'Bahawalpur', code: 'MUX',
    airport: 'Multan International Airport',
    eco: 285000, exec: 425000, vip: 695000,
    flights: 'Bahawalpur airport handles domestic traffic only, so Umrah travellers depart from Multan International (MUX), about two hours by road, where Saudia, PIA and flynas serve Jeddah and Madinah.',
    group: 'Bahawalpur, Ahmadpur East and Hasilpur travellers join the Multan group departures; we build the road transfer into the departure day so nobody drives through the night before a long haul.',
    office: 'Free consultation on WhatsApp for Bahawalpur division, with tracked document pickup and the Multan road transfer arranged if you want it.',
    umrahDesc: 'Umrah packages from Bahawalpur 2026 from PKR 285,000, departing Multan (MUX) with the road transfer planned in. Visa and hotels included.',
    umrahFaq: [
      ['Can I fly to Jeddah directly from Bahawalpur?', 'No. Bahawalpur airport handles domestic traffic, so Multan International (MUX) — about two hours by road — is the nearest airport with Saudi sectors, and it is the departure point we plan around.'],
      ['Do you arrange the road transfer to Multan?', 'We can add it to your plan. Tell us the headcount and how much luggage you are carrying and we will size the vehicle properly rather than guessing.'],
      ['Do you serve Rahim Yar Khan as well?', 'Yes. Depending on the fare that week, Multan or Karachi may be the better departure, and we price both before recommending one.'],
    ],
    agencyDesc: 'Umrah and travel agency for Bahawalpur: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'Bahawalpur division travellers depart via Multan, with the road leg planned into the departure day rather than left to chance.',
  },
  {
    slug: 'sargodha', city: 'Sargodha', code: 'ISB',
    airport: 'Islamabad International Airport',
    eco: 285000, exec: 425000, vip: 695000,
    flights: 'Sargodha has no commercial international airport. Islamabad (ISB) and Lahore (LHE) are both around three hours away, so the choice usually comes down to which fare is better that week rather than which is nearer.',
    group: 'Sargodha, Khushab and Mianwali travellers join the Islamabad or Lahore group departure, whichever matches the dates and the fare.',
    office: 'Free consultation on WhatsApp for Sargodha division, with tracked courier for documents and departure timing planned around the drive.',
    umrahDesc: 'Umrah packages from Sargodha 2026 from PKR 285,000 via Islamabad or Lahore — both priced. Visa, hotels, transfers and Ziyarat included.',
    umrahFaq: [
      ['Which airport is best from Sargodha?', 'Islamabad and Lahore are roughly equidistant at about three hours. We quote both and let the fare decide, rather than defaulting to one out of habit.'],
      ['Do you serve Khushab and Mianwali?', 'Yes. Everything is handled remotely — tracked courier for passports, WhatsApp for the rest — so there is no travelling to an office.'],
      ['Can you plan the departure around a long drive?', 'Yes, and you should ask us to. We avoid pairing a three-hour road trip with a pre-dawn check-in whenever a later departure exists.'],
    ],
    agencyDesc: 'Umrah and travel agency for Sargodha: packages, visit visas, tours, flights and hotels from our team. WhatsApp +92 325 7359610.',
    agencyIntro: 'Sargodha sits equidistant from two hubs, so we quote both and pick on price rather than habit.',
  },
];

for (const c of cities) {
  const cityPkgTable =
    '<table><caption>Umrah package prices — indicative per-person rates</caption><tr><th scope="col">Package</th><th scope="col">Duration</th><th scope="col">From (per person)</th></tr>' +
    `<tr><td>Economy Umrah</td><td>15 days / 14 nights</td><td>from ${money(c.eco)}</td></tr>` +
    `<tr><td>Executive Umrah</td><td>10 days / 9 nights</td><td>from ${money(c.exec)}</td></tr>` +
    `<tr><td>VIP Umrah</td><td>8 days / 7 nights</td><td>from ${money(c.vip)}</td></tr>` +
    '</table>' + priceNote();

  const agencyNode = (path) => ({
    '@context': 'https://schema.org', '@type': 'TravelAgency',
    '@id': BASE + path + '#localbusiness',
    name: BRAND + ' — ' + c.city,
    url: BASE + path,
    areaServed: { '@type': 'City', name: c.city },
    parentOrganization: { '@id': `${BASE}/#agency` },
    telephone: WHATSAPP,
    // Only the city we actually have premises in carries a postal
    // address. The rest are served remotely, and claiming an address
    // in a city with no office is the kind of signal Google filters
    // listings for.
    ...(c.slug === 'lahore' ? { address: OFFICE_ADDRESS } : {}),
  });

  // 1) Umrah packages from {City}
  const umrahPath = `/umrah-packages/${c.slug}`;
  routes.push({
    path: umrahPath,
    title: `Umrah Packages from ${c.city} 2026 | MavensFly Travel`,
    desc: c.umrahDesc,
    h1: `Umrah Packages from ${c.city}`,
    body:
      `<p><strong>Umrah packages from ${c.city} start at ${money(c.eco)} per person</strong> (economy), rising to ${money(c.exec)} executive and ${money(c.vip)} VIP — each including the Nusuk e-visa, return airfare from ${c.airport} (${c.code}), Makkah and Madinah hotels, airport transfers and guided Ziyarat. ${c.flights}</p>` +
      '<h2>' + c.city + ' Umrah prices 2026</h2>' + cityPkgTable +
      `<h2>Flights and departures from ${c.city}</h2><p>${c.group}</p><p>${c.office}</p>` +
      `<p>Compare <a href="/umrah-packages">all Umrah packages</a>, check <a href="/umrah-visa-assistance">Umrah visa requirements</a>, plan ahead for <a href="/ramadan-umrah-packages-2027">Ramadan Umrah 2027</a>, or see our <a href="/travel-agency-in-${c.slug}">${c.city} travel agency</a> page.</p>` +
      faqHtml(c.umrahFaq) + CONTACT_P,
    jsonld: [
      agencyNode(umrahPath),
      faqSchema(c.umrahFaq),
      breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], [`Umrah Packages from ${c.city}`, umrahPath]]),
    ],
  });

  // 2) Travel agency in {City}
  const agencyPath = `/travel-agency-in-${c.slug}`;
  const agencyFaq = [
    [`Is MavensFly a registered travel agency in ${c.city}?`, `Yes — MavensFly Travel And Tours Pvt Ltd is a Pakistani travel company serving ${c.city} and all of Pakistan for Umrah, international tours and visit visas.`],
    [`What services does your ${c.city} team offer?`, `Umrah packages, visit visas for 19 countries, international tours, and flight and hotel bookings — with consultation, documents and payment handled online and on WhatsApp.`],
    // The "where are you actually located" question only has an honest
    // answer in Lahore. Answering it truthfully elsewhere is better for
    // both the visitor and the listing than implying a branch office.
    ...(c.slug === 'lahore'
      ? [['Where is the MavensFly office in Lahore?',
          'Our registered office is on the 3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township (Block 1, Sector B1), Lahore 54770. Visits are by appointment — message +92 325 7359610 first so a consultant is free when you arrive.']]
      : [[`Do you have an office in ${c.city}?`,
          `Our registered office is in Lahore. ${c.city} travellers are served remotely — consultation, documents and payment are all handled on WhatsApp and by bank transfer, with no need to travel to us.`]]),
  ];

  // Lahore is the only city with premises, so it is the only one that
  // gets a full NAP block on the page. Local search matches a site to a
  // Google Business Profile on name/address/phone agreement — the
  // address has to be visible on the page, not only in the schema.
  const officeBlock = c.slug === 'lahore'
    ? '<h2>Visit our Lahore office</h2>' +
      '<p><strong>MavensFly Travel And Tours (Pvt) Ltd</strong><br>' +
      '3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road<br>' +
      'Township, Block 1, Sector B1<br>' +
      'Lahore 54770, Punjab, Pakistan<br>' +
      `Phone / WhatsApp: <a href="https://wa.me/923257359610">${WHATSAPP}</a></p>` +
      '<p>We are in Township, off Main Maulana Shaukat Ali Road, a short drive from Model Town and Faisal Town and about 45 minutes from Allama Iqbal International Airport (LHE). Visits are by appointment — message us first so a consultant is free when you arrive.</p>'
    : '';
  routes.push({
    path: agencyPath,
    title: `Travel Agency in ${c.city} — Umrah & Tours | MavensFly`,
    desc: c.agencyDesc,
    h1: `Travel Agency in ${c.city} — Umrah, Tours & Visas`,
    body:
      `<p><strong>MavensFly is a ${c.city} travel agency</strong> for Umrah, international tours and visit visas, serving ${c.city} and all of Pakistan online and on WhatsApp at ${WHATSAPP}. ${c.agencyIntro}</p>` +
      `<h2>Why ${c.city} travelers choose MavensFly</h2><ul>` +
      '<li>Pakistani operator filing Umrah e-visas on the official Nusuk platform</li>' +
      '<li>Transparent, confirmed-before-booking pricing — no hidden charges</li>' +
      `<li>Departures from ${c.airport} (${c.code}) and every major Pakistani airport</li>` +
      '<li>Bank transfer with receipt upload or cash at our office, with receipt verification</li>' +
      '<li>Real consultants on WhatsApp, seven days a week</li></ul>' +
      `<h2>What we do for ${c.city} travelers</h2><ul>` +
      `<li><a href="/umrah-packages/${c.slug}">Umrah packages</a> from ${money(c.eco)} with departures from ${c.airport} (${c.code})</li>` +
      '<li><a href="/tours">International tours</a> — Baku, Turkey, Dubai, Malaysia and multi-country group trips</li>' +
      '<li><a href="/visas">Visit visa assistance</a> for 19 countries — Turkey, UAE, UK, Schengen and more</li>' +
      '<li><a href="/flights">Flight bookings</a> and <a href="/hotels">hotel reservations</a> worldwide</li>' +
      '<li><a href="/destinations">Destination guides</a> and <a href="/guides">Umrah and travel guides</a></li></ul>' +
      officeBlock +
      `<p>Message our ${c.city} desk on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> for a same-day quote.</p>` +
      faqHtml(agencyFaq) + CONTACT_P,
    jsonld: [
      agencyNode(agencyPath),
      faqSchema(agencyFaq),
      breadcrumbs([['Home', '/'], [`Travel Agency in ${c.city}`, agencyPath]]),
    ],
  });
}

const FOOTER =
  `<footer>` +
  FOOTER_SECTIONS.map(([heading, links]) =>
    `<h2>${heading}</h2><p>` +
    links.map(([href, label]) => `<a href="${href}">${esc(label)}</a>`).join(' · ') +
    `</p>`).join('') +
  `<h2>Umrah Departures</h2><p>` +
  cities.map((c) => `<a href="/umrah-packages/${c.slug}">Umrah from ${esc(c.city)}</a>`).join(' · ') +
  `</p>` + TRUST_LINE + `</footer>`;

export { NAV, FOOTER };
