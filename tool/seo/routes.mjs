// SEO route manifest — single source of truth for prerendered meta, content,
// structured data and the sitemap. Mirrors the app's Dart content
// (lib/data/content/*, lib/data/sample_data.dart); update both when data changes.
//
// TODO(owner): the site used to call itself a "licensed" agency in this
// manifest and in the app's trust badges. No DTS licence number has been
// supplied, so every self-claim of being licensed was removed (see
// docs/COMPLIANCE.md and lib/core/constants/credentials.dart). When the
// real DTS number arrives, restore ONE verifiable form — "DTS Licence
// #<number>" — in credentials.dart and here, never the bare adjective.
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
    id: 'baku-tour', title: 'Azerbaijan Tour Package', days: 5, nights: 4, price: 240000,
    subtitle: 'The Land of Fire — city lights, old town & Caspian shores',
    detail: '4 nights in Baku including visa processing assistance, return airfare, hotel, airport transfers and guided tours — the Old City, Ateshgah Fire Temple, Yanar Dag and a full-day Baku city tour. Azerbaijan is one of the easiest visas for Pakistani travelers. Meals are not included.',
    type: 'tour',
  },
  {
    id: '4-countries-tour', title: '4 Countries Tour', days: 10, nights: 9, price: 475000,
    subtitle: 'Sri Lanka · Thailand · Indonesia · Malaysia — one journey, four countries',
    detail: '9 nights across Sri Lanka, Thailand, Indonesia and Malaysia in one itinerary with visa guidance, flights, premium hotels, daily breakfast and guided sightseeing — our signature multi-country group tour from Pakistan.',
    type: 'tour',
  },
{
    id: 'turkey-tour', title: 'Turkey Tour — Istanbul & Cappadocia', days: 8, nights: 7, price: 320000,
    subtitle: 'Two continents, hot-air balloons and Ottoman grandeur',
    detail: '7 nights split between Istanbul and Cappadocia with return airfare from Pakistan, hotels, daily breakfast, Turkey e-visa/sticker visa assistance, and guided tours of the Blue Mosque, Hagia Sophia, Topkapi Palace, the Bosphorus and the Grand Bazaar — plus the fairy-chimney valleys of Cappadocia with an optional dawn hot-air-balloon add-on. A halal-friendly favorite for families and honeymooners.',
    type: 'tour',
  },
  {
    id: 'dubai-tour', title: 'Dubai City Break', days: 5, nights: 4, price: 245000,
    subtitle: 'Superlatives in the desert — sky, sea and souqs',
    detail: '4 nights in Dubai with return airfare from Pakistan, hotel, daily breakfast, UAE visit-visa processing (3–5 working days, Ok-to-Board where required), airport transfers and a guided city tour taking in Burj Khalifa, Dubai Mall and the fountain show, the Marina and a desert safari with dinner. Easy to combine with Abu Dhabi on the same UAE visa.',
    type: 'tour',
  },
  {
    id: 'maldives-honeymoon', title: 'Maldives Honeymoon Escape', days: 6, nights: 5, price: 385000,
    subtitle: 'Overwater villas in a turquoise infinity',
    detail: '5 nights in the Maldives with return airfare from Pakistan, resort or overwater-villa stay, speedboat or seaplane transfer, daily breakfast and a romantic honeymoon touch. Pakistani passport holders receive a free 30-day visa on arrival — the simplest luxury honeymoon from Pakistan, with snorkeling, sandbank picnics and sunset cruises on request.',
    type: 'tour',
  },
  {
    id: 'malaysia-tour', title: 'Malaysia Tour — Kuala Lumpur & Langkawi', days: 7, nights: 6, price: 265000,
    subtitle: 'Twin towers, street food and island beaches',
    detail: '6 nights across Kuala Lumpur and the island of Langkawi with return airfare from Pakistan, hotels, daily breakfast, Malaysia e-visa assistance (3–5 working days) and guided sightseeing — the Petronas Twin Towers, Batu Caves and KL city tour, then the Langkawi cable car, island-hopping and beaches. Abundant halal food makes it an easy first long-haul trip for families.',
    type: 'tour',
  },
  {
    id: 'thailand-tour', title: 'Thailand Tour — Bangkok & Phuket', days: 7, nights: 6, price: 235000,
    subtitle: 'Golden temples and Andaman islands',
    detail: '6 nights between Bangkok and Phuket with return airfare from Pakistan, hotels, daily breakfast, Thailand tourist-visa assistance and guided tours — the Grand Palace, floating markets and Chao Phraya in Bangkok, then Phi Phi island-hopping and beach time from Phuket. We prepare the financial documents Thai approvals hinge on.',
    type: 'tour',
  },
];

// ---------------------------------------------------------------- visas
// Condensed from lib/data/content/visa_countries_data.dart
const visas = [
  { slug: 'saudi-arabia-umrah', country: 'Saudi Arabia (Umrah)', visaType: 'Umrah e-visa', processing: '3–7 working days', stay: 'Up to 90 days',
    overview: 'The Umrah visa is processed electronically through operators. As a registered travel company we file your Nusuk application, handle approvals and deliver your e-visa — individually or for whole family groups. Umrah visas are included in all our Umrah packages.',
    reqs: ['Passport valid for at least 6 months', 'Recent white-background photograph', 'CNIC copy', 'Polio vaccination certificate (as applicable)', 'For women under 45: mahram details per current policy'],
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
    overview: 'Italy’s Schengen short-stay (Type C) visa is typically decided in about 15 calendar days for Pakistani tourists, though summer peaks can stretch it to several weeks. Applications go through the VFS Global Italy centres in Islamabad, Lahore and Karachi for the Consulate General of Italy in Karachi and the Embassy in Islamabad — appointment slots fill fast, so book 6–8 weeks ahead. Like every Schengen file it is decided on documentation, not luck; see the shared checklist on our main Schengen visa hub at /visas/schengen. Italy weighs strong ties to Pakistan and a credible, day-by-day itinerary especially heavily.',
    reqs: ['Passport valid 3+ months beyond return, with 2 blank pages', 'Two biometric photos (35×45mm, ICAO standard)', '6-month personal bank statement with salary slips', 'Employment or business proof (NOC / leave letter / company registration)', 'Travel medical insurance covering €30,000 across all Schengen states', 'Confirmed return flights and hotel bookings for the whole stay', 'Cover letter with a detailed day-by-day itinerary'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus VFS Global fee & our service charge; total approx PKR 46,000–72,000 (indicative — confirmed before filing)',
    refusalReasons: ['Itinerary that does not match hotel and flight dates or the main destination', 'Insufficient or unexplained funds in the 6-month statement', 'Weak ties to Pakistan / doubtful intention to return', 'Travel insurance below the €30,000 Schengen minimum', 'Italy not genuinely the main-destination country of the trip'],
    namedSource: 'the VFS Global Italy centre, on behalf of the Consulate General of Italy in Karachi and the Embassy in Islamabad' },
  { slug: 'france', country: 'France', visaType: 'Schengen short-stay (Type C)', processing: '15 working days typically', stay: 'Up to 90 days in any 180',
    overview: 'France’s Schengen short-stay (Type C) visa is usually decided within about 15 working days for Pakistani applicants. Uniquely, France processes its Pakistan visas through TLScontact — not VFS Global — with centres in Islamabad, Lahore and Karachi for the Embassy of France. A clear, well-argued cover letter that explains your trip, how it is funded and your reasons to return is what French officers read first, so we draft it with you line by line. It sits within the wider Schengen system explained on our Schengen visa hub at /visas/schengen, which lists the documentation every consulate shares.',
    reqs: ['Passport valid 3+ months beyond return, with 2 blank pages', 'Two biometric photographs (35×45mm)', '6-month bank statement plus tax return / NTN', 'Employment or business proof', 'Travel insurance covering €30,000 across all Schengen states', 'Confirmed return flights and accommodation for every night', 'Signed cover letter stating purpose, itinerary and ties to Pakistan'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus TLScontact centre fee & service charge; total approx PKR 46,000–74,000 (indicative — confirmed before filing)',
    refusalReasons: ['Missing or unconvincing cover letter / purpose of travel', 'Funds not clearly explained or recent unexplained lump-sum deposits', 'Accommodation not booked for the full stay', 'Insurance not valid across all Schengen states', 'Weak ties to Pakistan'],
    namedSource: 'TLScontact, the appointed centre for the Embassy of France in Islamabad' },
  { slug: 'spain', country: 'Spain', visaType: 'Schengen short-stay (Type C)', processing: '15 calendar days (can extend to 45)', stay: 'Up to 90 days in any 180',
    overview: 'Spain’s Schengen short-stay (Type C) visa is normally decided in about 15 calendar days for Pakistani tourists, though the consulate may lawfully extend this to 45 days in busy periods. Spain’s Pakistan applications are handled by BLS International — not VFS Global — with centres in Islamabad, Karachi and Lahore for the Embassy of Spain. Match your hotel and flight dates exactly and show Spain as your genuine main destination, since Spain refuses files where most nights are spent in another Schengen country. The shared documentation checklist is on our Schengen visa hub at /visas/schengen.',
    reqs: ['Passport valid 3+ months beyond return, with 2 blank pages', 'Two biometric photos (35×45mm)', '6-month personal bank statement', 'Employment or business proof', 'Travel insurance covering €30,000 across all Schengen states', 'Confirmed round-trip flights and hotels for the whole stay', 'Completed national Schengen form and cover letter'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus BLS International fee & service charge; total approx PKR 46,000–73,000 (indicative — confirmed before filing)',
    refusalReasons: ['Spain not clearly the main destination (most nights spent elsewhere)', 'Bank statement showing an insufficient or unstable balance', 'Flights or hotels not confirmed for the full trip', 'Insurance below €30,000 or not valid Schengen-wide', 'Doubt over the intention to leave before the visa expires'],
    namedSource: 'BLS International, the appointed centre for the Embassy of Spain in Islamabad' },
  { slug: 'germany', country: 'Germany', visaType: 'Schengen short-stay (Type C)', processing: '15–20 working days', stay: 'Up to 90 days in any 180',
    overview: 'Germany’s Schengen short-stay (Type C) tourist visa is generally decided in 15–20 working days for Pakistani applicants and filed through the VFS Global Germany centres in Islamabad, Lahore and Karachi for the Embassy in Islamabad and the Consulate General in Karachi. One persistent myth to clear up: a blocked account (Sperrkonto) is only for students and long-stay national visas — it is not required for a short tourist trip, where a healthy 6-month bank statement is what actually matters. It is part of the Schengen system covered on our hub at /visas/schengen.',
    reqs: ['Passport valid 3+ months beyond return, with 2 blank pages', 'Two biometric photos (35×45mm)', '6-month bank statement with salary slips', 'Employment or business proof (NOC / company documents)', 'Travel medical insurance covering €30,000 across all Schengen states', 'Confirmed return flights and hotel bookings', 'Cover letter with a day-by-day itinerary'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus VFS Global fee & service charge; total approx PKR 46,000–72,000 (indicative — confirmed before filing)',
    refusalReasons: ['Bank statement too low or with unexplained deposits', 'Weak ties to Pakistan / doubtful intention to return', 'Itinerary or purpose of visit not clearly documented', 'Insurance below the €30,000 Schengen minimum', 'Incomplete or inconsistent application form'],
    namedSource: 'the VFS Global Germany centre, on behalf of the German Embassy in Islamabad and the Consulate General in Karachi' },
  { slug: 'greece', country: 'Greece', visaType: 'Schengen short-stay (Type C)', processing: '10–15 working days (often faster)', stay: 'Up to 90 days in any 180',
    overview: 'Greece’s Schengen short-stay (Type C) visa is often one of the quicker Schengen decisions for Pakistani tourists — commonly 10–15 working days when the file is complete. Applications are lodged for the Embassy of Greece in Islamabad through its appointed visa centre, and appointment capacity is limited, so apply early for summer island travel. A clean, consistent file — matching flights, hotels and funds — is exactly what keeps Greek decisions fast, and it draws on the same shared checklist as the rest of the bloc, set out on our Schengen visa hub at /visas/schengen.',
    reqs: ['Passport valid 3+ months beyond return, with 2 blank pages', 'Two biometric photos (35×45mm)', '6-month personal bank statement', 'Employment or business proof', 'Travel insurance covering €30,000 across all Schengen states', 'Confirmed return flights and hotels for every night', 'Cover letter with itinerary'],
    feePkr: 'Consular fee EUR 90 (~PKR 28,000) plus visa-centre fee & service charge; total approx PKR 45,000–70,000 (indicative — confirmed before filing)',
    refusalReasons: ['Inconsistent dates between flights, hotels and itinerary', 'Insufficient funds shown across the 6-month period', 'Insurance not valid Schengen-wide or below €30,000', 'Weak ties to Pakistan', 'Greece not the genuine main destination of the trip'],
    namedSource: 'the appointed visa centre for the Embassy of Greece in Islamabad' },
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
  { slug: 'baku', name: 'Baku', tagline: 'The Land of Fire’s windswept capital', extra: 'Our 4-night Baku tour from PKR 240,000 includes visa processing assistance (the ASAN e-visa takes about 3 working days).' },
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
  // Second wave — the questions the desk answers by hand every week.
  // Summaries stay descriptive rather than absolute where a rule is set
  // by Saudi authorities or an airline and can change: a guide that
  // freezes today's answer into copy goes quietly wrong later.
  { slug: 'nusuk-app-guide', title: 'The Nusuk App: What It Is and How to Use It', tagline: 'The official platform for permits, Rawdah and Haram entry',
    summary: 'Nusuk is the Saudi government platform for Rawdah permits, some peak-season Haram entry slots and a growing list of Ziyarat bookings. Register with your passport before you fly, entering your name exactly as printed — a mismatch is the usual cause of rejection. Permits release on a rolling window and popular Rawdah slots go within minutes. No agent can issue a Rawdah permit outside the official system.' },
  { slug: 'rawdah-permit', title: 'How to Get a Rawdah Permit in Madinah', tagline: 'The garden of Paradise, and the booking that gets you in',
    summary: 'The Rawdah, between the Prophet\u2019s \ufdfa pulpit and his blessed chamber, is entered by timed permit only. Permits are free through the Nusuk app on a rolling release — book as soon as your window opens and be ready to accept a 2am slot, which is often the calmest. Arrive at the gate stated on the permit with your QR code on a charged phone.' },
  { slug: 'umrah-visa-requirements-pakistan', title: 'Umrah Visa Requirements for Pakistanis', tagline: 'What is actually needed, and what is not',
    summary: 'You need a machine-readable passport valid six months beyond travel, a white-background photo, proof of meningococcal ACWY vaccination, and confirmed hotel and return flights. The visa is electronic — there is no consulate interview, so anyone offering to arrange one is a warning sign. Women no longer require a mahram under current Saudi rules, though some carriers still ask.' },
  { slug: 'umrah-health-and-vaccinations', title: 'Health and Vaccinations for Umrah', tagline: 'The one required jab, and the things that actually go wrong',
    summary: 'Meningococcal ACWY vaccination is required at least ten days before arrival — leaving it to the final week is the commonest reason a file is not ready. The real risks on the ground are heat and dehydration rather than exotic illness: Makkah exceeds 40\u00b0C much of the year. Carry medication in original packaging with prescriptions, and break in your shoes.' },
  { slug: 'haramain-train-makkah-madinah', title: 'The Haramain Train Between Makkah and Madinah', tagline: 'Two hours instead of five, if you book it right',
    summary: 'The Haramain High Speed Railway links Makkah and Madinah via Jeddah and King Abdulaziz airport in roughly two hours, against four to five by road. Book on the official site weeks ahead — Ramadan departures sell out. The stations are not next to the Harams, so allow an extra hour for transfers at both ends.' },
  { slug: 'makkah-hotel-distance-explained', title: 'What "500m from the Haram" Actually Means', tagline: 'How to read hotel distances before you book',
    summary: 'Hotel listings quote straight-line distance to the Haram boundary, not the walk you will do — treat it as the floor. Which gate the hotel faces matters more than the metres: 300m across a ring road can beat 600m with a direct approach. In Ramadan a ten-minute walk becomes forty at Iftar, which is when distance is worth paying for.' },
  { slug: 'best-time-for-tawaf', title: 'When to Perform Tawaf: Reading the Crowds', tagline: 'The same ritual is a different experience at 3am',
    summary: 'The mataf is calmest roughly 1am to 4am and in the mid-morning lull; busiest in the hour around each prayer and all of Friday. The ground floor is closest to the Kaaba and most crowded — the roof is far calmer at three to four times the walking distance, often a worthwhile trade for elderly pilgrims. Agree a meeting point before you start.' },
  { slug: 'carrying-zamzam-home', title: 'Bringing Zamzam Water Home', tagline: 'What the airlines allow, and how not to lose it',
    summary: 'Pilgrims departing Saudi airports are generally allowed one sealed five-litre container of Zamzam as checked baggage outside the normal weight allowance. It cannot go in hand luggage — it is a liquid like any other at security. Containers bought in city shops are not the sealed airport-issue ones and are routinely refused at check-in.' },
  { slug: 'umrah-for-women', title: 'Umrah for Women: Rules and Practicalities', tagline: 'What changed, what did not, and what to plan for',
    summary: 'Saudi rules were changed to allow women to perform Umrah without a mahram, though some airlines and officials have been slower to catch up — confirm the position for your dates before booking flights. There are no special Ihram garments; ordinary modest clothing, face and hands uncovered. A woman who begins menstruating cannot perform Tawaf until pure but remains in Ihram.' },
  { slug: 'umrah-budget-breakdown', title: 'Where Your Umrah Money Actually Goes', tagline: 'Reading a quote line by line',
    summary: 'Almost every Umrah quote is airfare, hotels, visa and ground transport in that order of size. Hotel distance is the single biggest lever — a room 200m from the Haram can cost several times one at 900m for the same standard. A "from" price is lowest occupancy, lowest season and lowest tier, so ask for an itemised quote for your actual dates before comparing operators.' },
  { slug: 'money-and-payments-in-saudi', title: 'Money, Cards and Payments in Saudi Arabia', tagline: 'How to carry it, where to change it, what actually works',
    summary: 'The Saudi riyal is pegged to the US dollar, so there is rarely anything to gain from timing your exchange. Card acceptance in Makkah, Madinah and Jeddah is excellent — tell your Pakistani bank you are travelling so the first transaction is not blocked. City exchange houses beat airport counters; keep small notes for taxis, porters and charity.' },
  { slug: 'staying-connected-in-saudi', title: 'Phones, SIMs and Internet in Saudi Arabia', tagline: 'Staying reachable without a shock on your bill',
    summary: 'Saudi operators sell tourist SIMs at the airports, and eSIMs let you keep your Pakistani number active alongside — either beats roaming over a two-week trip. Registration is tied to your passport, so buy it yourself. You need data outside the hotel far more than inside it: Nusuk permits, prayer times, maps around the Haram and messaging your group.' },
  { slug: 'forty-prayers-in-madinah', title: 'The Forty Prayers in Madinah', tagline: 'What Arbaeen involves, and how to plan a stay around it',
    summary: 'Forty consecutive congregational prayers in Masjid an-Nabawi is eight full days of praying, and nine or ten once incomplete arrival and departure days are counted. Any missed congregation restarts the count. Most standard packages weight nights toward Makkah, so an Arbaeen stay needs to be planned deliberately — and a hotel close enough to reach Fajr without a taxi.' },
  { slug: 'umrah-in-ramadan', title: 'Umrah in Ramadan: What Is Different', tagline: 'The greatest reward, and the hardest logistics',
    summary: 'Umrah in Ramadan is described in hadith as equivalent in reward to Hajj, which is why prices double and hotels near the Haram sell out months ahead. Serious planning starts six to nine months out, not weeks. Life inverts to the night: Tawaf after Taraweeh is dense until Suhoor, and you will do less each day than outside Ramadan.' },
  { slug: 'luggage-and-baggage-allowance', title: 'Luggage and Baggage Allowance for Umrah', tagline: 'Pack for the return, not the departure',
    summary: 'Allowances differ sharply by carrier and fare class on the Pakistan\u2013Saudi sectors, and the cheapest fare often has the tightest baggage — check your own ticket and weigh at home. Almost everyone returns heavier with dates, gifts and Zamzam, so pack out well under the limit. Keep passport, visa, vaccination certificate, medication and one change of clothes in hand luggage.' },
  { slug: 'common-umrah-mistakes', title: 'Common Umrah Mistakes and How to Avoid Them', tagline: 'The errors we see travelers make every season',
    summary: 'The costliest mistake is crossing the Miqat without Ihram on a flight that passes it while you sleep, which obliges a damm — assume Ihram at the airport if unsure. Others: booking the ACWY vaccination inside the ten-day window, believing a Rawdah permit can be bought (they are free and Nusuk-only), and underestimating 15,000 to 25,000 steps a day on marble in heat.' },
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
  '<p>Prefer to plan by departure city? See Umrah packages from <a href="/umrah-packages/lahore">Lahore</a>, <a href="/umrah-packages/karachi">Karachi</a>, <a href="/umrah-packages/islamabad">Islamabad</a> and other cities for fares matched to your local airport.</p>';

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
  desc: 'Umrah packages from Pakistan with prices — economy to VIP, 7 to 21 days, from Lahore, Karachi & Islamabad. Turkey, Dubai & Schengen visas, Baku tours. WhatsApp +92 325 7359610.',
  h1: 'Umrah Packages, Tours & Visa Assistance from Pakistan',
  body:
    `<p>${BRAND} is a Pakistani travel agency for Umrah packages, Umrah visa processing, international tours and visit visas. Pakistan sends about 2 million pilgrims for Umrah every year — we make the journey simple with transparent pricing, WhatsApp support and payment by bank transfer with receipt upload or cash at our office.</p>` +
    '<h2>Umrah packages</h2>' + umrahTable +
    '<h2>International tours</h2>' + tourTable +
    '<h2>Our services</h2><ul>' +
    '<li><a href="/umrah-packages">Umrah packages</a> — economy to VIP, all durations, departures from every major Pakistani city</li>' +
    '<li><a href="/umrah-visa-assistance">Umrah visa assistance</a> — Nusuk e-visa processing in 3–7 working days</li>' +
    '<li><a href="/tours">International tours</a> — Baku from PKR 240,000, multi-country group tours</li>' +
    '<li><a href="/visas">Visit visa assistance</a> — Turkey, UAE/Dubai, UK, Schengen, Malaysia, Thailand and 15+ countries</li>' +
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
  desc: 'Compare Umrah packages 2026 from Pakistan: 15-day economy PKR 285,000, 10-day executive PKR 425,000, VIP PKR 695,000. Visa, flights, hotels & Ziyarat included. All cities.',
  h1: 'Umrah Packages 2026 from Pakistan',
  body:
    '<p>Every MavensFly Umrah package includes the Umrah e-visa, return airfare from Pakistan, hotels in Makkah and Madinah, airport transfers and guided Ziyarat. Choose by duration and hotel class — prices below are per person.</p>' +
    pkgTable + umrahDetailTable +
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

// -- Hajj
//
// Deliberately publishes NO price. Hajj from Pakistan is regulated by the
// Ministry of Religious Affairs: quota and fares are set per season and
// announced in that year's Hajj Policy, so any figure printed in advance
// would be invented. The page ranks on the mechanics of the scheme —
// which is what the query actually wants — and converts on a written
// quote once the season opens. Fact-dense, source-honest content of this
// shape is also what AI answer engines cite.
routes.push({
  path: '/hajj-packages',
  title: 'Hajj Packages Pakistan — Scheme & Registration | MavensFly',
  desc: 'How Hajj from Pakistan works: government scheme vs private operators, what drives package prices, and how to register early. Straight answers from a Lahore travel agency.',
  h1: 'Hajj Packages from Pakistan',
  body:
    '<p>Hajj from Pakistan is allocated under the Ministry of Religious Affairs (MoRA) Hajj Policy, which is announced fresh each season. Seats are split between the <strong>Government Hajj Scheme</strong> — applied for through designated banks, and balloted when applications exceed the quota — and <strong>licensed private Hajj Group Organisers</strong>, who receive a share of the national quota and sell packages directly. Government seats are normally the cheaper route; private packages cost more and buy shorter walking distances, better hotels and smaller groups.</p>' +
    '<h2>What actually moves a Hajj package price</h2>' +
    '<ul>' +
    '<li><strong>Distance from the Haram</strong> — the single biggest lever. An Aziziyah stay costs far less than a walking-distance Makkah hotel, at the cost of a daily bus transfer.</li>' +
    '<li><strong>Mina and Arafat tent category</strong> — standard versus upgraded camps change the price materially for the five days that define the Hajj.</li>' +
    '<li><strong>Length of stay</strong> — a shorter Hajj saves hotel nights; a longer one allows more time in Madinah and a gentler schedule.</li>' +
    '<li><strong>Departure city and airline</strong> — a direct flight from your own city costs more than a connection or a departure from Lahore, Karachi or Islamabad.</li>' +
    '</ul>' +
    '<h2>Frequently asked questions</h2>' +
    '<h3>How much does Hajj cost from Pakistan?</h3>' +
    '<p>It changes every season. The government scheme fare is announced when that year\'s Hajj Policy is released, and private packages are priced above it depending on hotel proximity, Mina camp category and length of stay. We do not publish a figure we cannot stand behind — tell us your city and preferences and we quote against the current season in writing.</p>' +
    '<h3>When should I register for Hajj?</h3>' +
    '<p>As early as possible. Government applications open for a short window each season and go to ballot if oversubscribed, and private quota is limited and sells out. Registering interest early means being contacted the day the scheme is announced rather than after the window closes.</p>' +
    '<h3>What is the difference between Hajj and Umrah?</h3>' +
    '<p>Hajj is the obligatory once-in-a-lifetime pilgrimage for those able, performed on fixed dates in Dhul Hijjah and including Mina, Arafat and Muzdalifah. Umrah can be performed almost any time of year, takes a few hours of rites, and costs far less. Many pilgrims perform Umrah while waiting for a Hajj seat.</p>' +
    '<h3>Do I need a mahram for Hajj?</h3>' +
    '<p>Saudi rules for women travelling without a mahram have relaxed in recent years, but the requirement Pakistan applies for a given season is set in that season\'s Hajj Policy. We confirm the current position for your specific case before you commit.</p>' +
    '<h3>Can you arrange Hajj if I live outside Pakistan?</h3>' +
    '<p>Hajj quota is allocated by country of residence, so residents of the UK, the Gulf or elsewhere generally apply through an operator in that country. We will say so plainly rather than take a booking we cannot fulfil.</p>' +
    `<p>Planning Umrah instead, or while you wait for a Hajj seat? See our <a href="/umrah-packages">Umrah packages</a> and <a href="/umrah-visa-assistance">Umrah visa assistance</a>. Questions: WhatsApp ${WHATSAPP}.</p>`,
  jsonld: [
    faqSchema([
      ['How much does Hajj cost from Pakistan?',
        'It changes every season. The government scheme fare is announced when that year\'s Hajj Policy is released, and private packages are priced above it depending on hotel proximity, Mina camp category and length of stay. MavensFly quotes against the current season in writing rather than publishing a figure in advance.'],
      ['When should I register for Hajj from Pakistan?',
        'As early as possible. Government applications open for a short window each season and go to ballot if oversubscribed, and private operator quota is limited and sells out.'],
      ['What is the difference between Hajj and Umrah?',
        'Hajj is the obligatory once-in-a-lifetime pilgrimage performed on fixed dates in Dhul Hijjah, including Mina, Arafat and Muzdalifah. Umrah can be performed almost any time of year, takes a few hours of rites, and costs far less.'],
      ['Do I need a mahram for Hajj from Pakistan?',
        'Saudi rules for women travelling without a mahram have relaxed in recent years, but the requirement Pakistan applies for a given season is set in that season\'s Hajj Policy and is confirmed case by case.'],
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
      ['How many passengers are needed for a group air ticket from Pakistan?',
        'Ten or more passengers is the usual threshold for a genuine group fare. Below that, individually booked tickets are often cheaper.'],
      ['Can passenger names be changed on a group booking?',
        'Group blocks are held without names initially and names are submitted before the ticketing deadline. Changes after ticketing follow the airline\'s fare rules.'],
      ['Are group tickets available for Umrah?',
        'Yes. Umrah groups are the most common request, including itineraries flying into Jeddah and home from Madinah, booked alone or as part of a full Umrah package.'],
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
  title: 'International Tour Packages from Pakistan 2026 | MavensFly',
  desc: 'Group and private tour packages from Pakistan: Baku Azerbaijan from PKR 240,000, 4-countries Asia tour (Sri Lanka, Thailand, Indonesia, Malaysia) PKR 475,000. Flights, hotels & guides included.',
  h1: 'International Tour Packages from Pakistan',
  body:
    '<p>MavensFly group and private tours include flights, hotels, visas or visa assistance, and guided sightseeing — departing from Lahore, Karachi and Islamabad.</p>' +
    '<table><caption>International tours — indicative per-person prices</caption><tr><th scope="col">Tour</th><th scope="col">Duration</th><th scope="col">Price per person</th></tr>' +
    priceRows(packages.filter((p) => p.type === 'tour')) +
    '</table>' + priceNote() +
    '<p>The Baku tour is Pakistan’s favorite quick international getaway: the Azerbaijan ASAN e-visa takes just 3 working days and is included in the package. See our <a href="/destinations/baku">Baku destination guide</a> and <a href="/visas/azerbaijan">Azerbaijan visa page</a>.</p>' + CONTACT_P,
  jsonld: [breadcrumbs([['Home', '/'], ['Tours', '/tours']])],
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
    title: (() => {
      const suffix = `${p.type === 'umrah' ? ' 2026' : ''} — ${p.days} Days from ${money(p.price)}`;
      const full = p.title + suffix;
      return full.length <= 60 ? full : p.title.split(' — ')[0] + suffix;
    })(),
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
  title: 'Visit Visas from Pakistan — 15+ Countries | MavensFly',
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
    '<p>Guides written for Pakistani travelers — what to see, visa notes for Pakistani passports, and the packages that take you there.</p><ul>' +
    destinations.map((d) => `<li><a href="/destinations/${d.slug}">${esc(d.name)}</a> — ${esc(d.tagline)}</li>`).join('') +
    '</ul>',
  jsonld: [breadcrumbs([['Home', '/'], ['Destinations', '/destinations']])],
});

// -- Destination pages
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
      '<p>Read more guides in our <a href="/guides">guide library</a>, or see <a href="/umrah-packages">current Umrah packages</a>.</p>' +
      (GUIDE_MONEY_LINKS[g.slug]
        ? `<p><a href="${GUIDE_MONEY_LINKS[g.slug][0]}">${esc(GUIDE_MONEY_LINKS[g.slug][1])}</a></p>`
        : ''),
    jsonld: [
      { '@context': 'https://schema.org', '@type': 'Article', headline: g.title, description: g.summary, datePublished: '2026-07-04', author: { '@type': 'Organization', name: BRAND }, publisher: { '@id': `${BASE}/#agency` } },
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
  ['What documents do I need for an Umrah visa?', 'The documents list is published on MavensFLY\'s Umrah visa page — check that page, not a general blog list, before applying. Document requirements can change; confirm the current list on WhatsApp (+92 325 7359610) at application time. Document list: Passport valid for at least 6 months; Recent white-background photograph; CNIC copy; Polio vaccination certificate (as applicable); For women under 45: mahram details per current policy.'],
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
];
const FAQS_EXISTING = [
  ['How do I pay?', 'Bank transfer with receipt upload (verified within hours) or cash at our Lahore office.'],
  ['Are your Umrah visas genuine?', 'Yes — we process visas electronically through the official Nusuk platform, and you can verify your visa number directly.'],
  ['Can I cancel or change a booking?', 'Yes, subject to airline and hotel policies — see our refund policy page for exact terms per fare and season.'],
  ['Do you serve customers outside Lahore/Karachi/Islamabad?', 'Yes, all of Pakistan. Every step — consultation, documents, payment — works online and on WhatsApp.'],
];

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
  ['/services', 'All Travel Services | MavensFly',
    'Every MavensFly service: Umrah packages, visas, tours, hotels, flights, transport and travel assistance — with current rates.',
    'Our Services', '<p>Browse every service category with current rates — from Umrah packages and visa processing to hotels, flights and transport.</p>'],
  ['/news', 'Travel News & Updates for Pakistani Travelers | MavensFly',
    'Visa policy changes, Umrah season updates and travel news that matters to Pakistani travelers.',
    'News & Updates', '<p>Visa policy changes, Umrah season announcements and travel updates for Pakistani travelers — posted by our consultants.</p>'],
  ['/travel-assistant', 'Free Travel Assistant & Trip Planning | MavensFly',
    'Free trip-planning help from real consultants: destination advice, visa guidance and budgeting for Pakistani travelers.',
    'Travel Assistant', '<p>Not sure where to start? Our consultants help you choose destinations, understand visa chances and budget realistically — free, on WhatsApp.</p>'],
  ['/about', 'About MavensFly — Pakistani Travel Agency',
    'MavensFly Travel And Tours Pvt Ltd is a registered Pakistani travel company for Umrah, tours and visas. Where Devotion Meets Destination.',
    'About MavensFly', `<p>MavensFly Travel And Tours Pvt Ltd is a registered Pakistani travel company specializing in Umrah packages, international tours and visa assistance — serving customers in every city of Pakistan online and on WhatsApp. Our tagline says it best: <em>Where Devotion Meets Destination</em>.</p>`],
  ['/contact', 'Contact MavensFly — WhatsApp +92 325 7359610',
    'Contact MavensFly Travel & Tours: WhatsApp +92 325 7359610, Lahore office, inquiry form, Facebook, Instagram and TikTok. Pakistan-wide.',
    'Contact Us', `<p>WhatsApp <a href="https://wa.me/923257359610">${WHATSAPP}</a> for the fastest response, or use the inquiry form. We serve every city in Pakistan.</p><h2>Visit our Lahore office</h2><p>3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Road, Township, Block 1, Sector B1, Lahore 54770</p><p>Visits are by appointment — message us on WhatsApp first so a consultant is free when you arrive.</p>`],
  ['/faqs', 'FAQs — Bookings, Payments, Visas & Umrah | MavensFly',
    'Answers about booking, payment methods (bank transfer with receipt upload or cash at our office), Umrah visas, package inclusions and cancellations.',
    'Frequently Asked Questions',
    faqHtml([...FAQS_EXISTING, ...MAVENSFLY_FAQS_PUBLISHABLE])],
  ['/reviews', 'Customer Reviews | MavensFly Travel & Tours',
    'Traveled with MavensFly? Share your Umrah, tour or visa experience with us on WhatsApp.',
    'Customer Reviews', `<p>Traveled with us? We would love your feedback — message us on WhatsApp at <a href="https://wa.me/923257359610">${WHATSAPP}</a> and tell us about your journey.</p><p>Reviews shared by our pilgrims and travelers will appear here once published.</p>`],
  ['/info/terms-and-conditions', 'Terms & Conditions | MavensFly', 'Booking terms for MavensFly Travel And Tours Pvt Ltd \u2014 payment schedules, documentation, cancellation and liability for Umrah packages, tours, visas and tickets.', 'Terms & Conditions', '<p>The terms that govern bookings with MavensFly Travel And Tours Pvt Ltd, including payment, documentation and liability terms.</p>'],
  ['/info/privacy-policy', 'Privacy Policy | MavensFly', 'How MavensFly Travel And Tours collects, uses, stores and protects your personal information across the website, the app and our WhatsApp desk.', 'Privacy Policy', '<p>How we collect, use and protect your personal information across our website, apps and WhatsApp service.</p>'],
  ['/info/refund-policy', 'Refund Policy | MavensFly', 'Refund and cancellation policy for packages, visas, flights and hotels.', 'Refund Policy', '<p>Refund and cancellation terms per service type — packages, visa processing, flights and hotels — including season-specific airline and hotel rules.</p>'],
  ['/info/payment-methods', 'Payment Methods — Bank Transfer & Office Cash | MavensFly', 'Pay by bank transfer with receipt upload or cash at our Lahore office.', 'Payment Methods', '<p>Pay by direct bank transfer with in-app receipt upload (verified within hours) or cash at our Lahore office.</p>'],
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
// -- Ramadan seasonal page
routes.push({
  path: '/ramadan-umrah-packages-2027',
  title: 'Ramadan Umrah Packages 2027 from Pakistan | MavensFly',
  desc: 'Ramadan Umrah 2027 from Pakistan — book 3–5 months ahead. Ramadan 1448 runs ~18 Feb–19 Mar 2027; last-10-nights rates run 2–3× normal.',
  h1: 'Ramadan Umrah Packages 2027 from Pakistan',
  body:
    `<p><strong>Ramadan Umrah 2027 falls in Ramadan 1448 AH — an estimated 18 February to 19 March 2027, subject to the sighting of the moon.</strong> Ramadan is the peak Umrah season, and demand pushes hotels near Masjid al-Haram to 2–3× their off-season rates. The last 10 nights, which include Laylatul Qadr, are the most expensive and most sought-after dates of the entire year. Book 3–5 months ahead to secure both your Nusuk visa slot and a near-Haram room.</p>` +
    '<h2>Indicative Ramadan 2027 pricing tiers</h2>' +
    '<table><caption>Indicative Ramadan 2027 pricing tiers</caption><tr><th scope="col">Ramadan period</th><th scope="col">Approx. dates (1448 AH)</th><th scope="col">Indicative price per person</th></tr>' +
    '<tr><td>First 10 days (1–10 Ramadan)</td><td>~18–27 Feb 2027</td><td>PKR 450,000–650,000</td></tr>' +
    '<tr><td>Middle 10 days (11–20 Ramadan)</td><td>~28 Feb–9 Mar 2027</td><td>PKR 550,000–750,000</td></tr>' +
    '<tr><td>Last 10 nights — Laylatul Qadr (21–30 Ramadan)</td><td>~10–19 Mar 2027</td><td>PKR 750,000–1,200,000+</td></tr>' +
    '</table>' + priceNote() +
    '<p>Exact Ramadan dates depend on the sighting of the moon.</p>' +
    '<h2>Why Ramadan Umrah prices spike</h2>' +
    '<ul><li>Fasting, Taraweeh and I‘tikaf draw millions of pilgrims, so Makkah and Madinah hotels sell out early</li>' +
    '<li>Rooms within walking distance of the Haram carry a heavy premium — often 2–3× normal</li>' +
    '<li>The last 10 nights peak as pilgrims seek Laylatul Qadr inside the Haram</li>' +
    '<li>Airfares from Pakistan also climb with seasonal demand</li></ul>' +
    '<h2>How far ahead to book</h2>' +
    '<p>Reserve 3–5 months out — roughly October to December 2026 — for the best hotel choice and fares. Umrah visas are issued through the official Nusuk platform; we file yours once your dates are set.</p>' +
    '<p>See our <a href="/umrah-packages">standard Umrah packages</a>, <a href="/umrah-visa-assistance">Umrah visa assistance</a>, and city guides for <a href="/destinations/makkah">Makkah</a> and <a href="/destinations/madinah">Madinah</a>.</p>' +
    faqHtml([
      ['When is Ramadan 2027 for Umrah?', 'Ramadan 1448 AH is expected to run from about 18 February to 19 March 2027, subject to the sighting of the moon. Laylatul Qadr falls within the last 10 nights (~10–19 March 2027).'],
      ['How much does a Ramadan Umrah package cost from Pakistan?', 'Indicatively PKR 450,000–650,000 for the first 10 days and PKR 750,000–1,200,000+ for the last 10 nights, per person, depending on hotel class and distance to the Haram. Rates are confirmed before booking.'],
      ['Why is the last 10 days of Ramadan the most expensive?', 'The last 10 nights include Laylatul Qadr, when pilgrims seek to worship in the Haram itself. Near-Haram hotels sell out months ahead and price 2–3× their normal rates.'],
      ['When should I book Ramadan 2027 Umrah?', 'Book 3–5 months ahead — around October to December 2026 — to secure near-Haram hotels and reasonable airfares. We file your Nusuk visa once dates are confirmed.'],
    ]) + CONTACT_P,
  jsonld: [
    { '@context': 'https://schema.org', '@type': 'Product',
      name: 'Ramadan Umrah Package 2027 from Pakistan',
      description: 'Ramadan 1448 AH Umrah packages (~18 Feb–19 Mar 2027) from Pakistan, including Nusuk e-visa, return airfare, Makkah and Madinah hotels and transfers. Peak-season rates apply, highest in the last 10 nights.',
      brand: { '@type': 'Brand', name: 'MavensFly' },
      offers: { '@type': 'AggregateOffer', priceCurrency: 'PKR',
        lowPrice: '450000', highPrice: '1200000', offerCount: '3',
        url: `${BASE}/ramadan-umrah-packages-2027`,
        availability: 'https://schema.org/PreOrder',
        seller: { '@id': `${BASE}/#agency` } } },
    faqSchema([
      ['When is Ramadan 2027 for Umrah?', 'Ramadan 1448 AH is expected to run from about 18 February to 19 March 2027, subject to the sighting of the moon. Laylatul Qadr falls within the last 10 nights (~10–19 March 2027).'],
      ['How much does a Ramadan Umrah package cost from Pakistan?', 'Indicatively PKR 450,000–650,000 for the first 10 days and PKR 750,000–1,200,000+ for the last 10 nights, per person, depending on hotel class and distance to the Haram. Rates are confirmed before booking.'],
      ['Why is the last 10 days of Ramadan the most expensive?', 'The last 10 nights include Laylatul Qadr, when pilgrims seek to worship in the Haram itself. Near-Haram hotels sell out months ahead and price 2–3× their normal rates.'],
      ['When should I book Ramadan 2027 Umrah?', 'Book 3–5 months ahead — around October to December 2026 — to secure near-Haram hotels and reasonable airfares. We file your Nusuk visa once dates are confirmed.'],
    ]),
    breadcrumbs([['Home', '/'], ['Umrah Packages', '/umrah-packages'], ['Ramadan Umrah 2027', '/ramadan-umrah-packages-2027']]),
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
    [`What services does your ${c.city} team offer?`, `Umrah packages, visit visas for 15+ countries, international tours, and flight and hotel bookings — with consultation, documents and payment handled online and on WhatsApp.`],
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
      `<h3>Why ${c.city} travelers choose MavensFly</h3><ul>` +
      '<li>Pakistani operator filing Umrah e-visas on the official Nusuk platform</li>' +
      '<li>Transparent, confirmed-before-booking pricing — no hidden charges</li>' +
      `<li>Departures from ${c.airport} (${c.code}) and every major Pakistani airport</li>` +
      '<li>Bank transfer with receipt upload or cash at our office, with receipt verification</li>' +
      '<li>Real consultants on WhatsApp, seven days a week</li></ul>' +
      `<h2>What we do for ${c.city} travelers</h2><ul>` +
      `<li><a href="/umrah-packages">Umrah packages</a> from ${money(c.eco)} with departures from ${c.airport} (${c.code})</li>` +
      '<li><a href="/tours">International tours</a> — Baku, Turkey, Dubai, Malaysia and multi-country group trips</li>' +
      '<li><a href="/visas">Visit visa assistance</a> for 15+ countries — Turkey, UAE, UK, Schengen and more</li>' +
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
  `</p></footer>`;

export { NAV, FOOTER };
