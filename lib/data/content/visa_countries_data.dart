import 'content_models.dart';

/// Visa assistance content per country. Fees and timelines are indicative
/// placeholders — the owner sets current figures via the admin panel
/// (Visas section), where every rate tier, requirement and cover photo
/// is editable per visa.
const _u = 'https://images.unsplash.com';
const _q = '?auto=format&fit=crop&w=1200&q=70';

const visaCountries = <VisaCountry>[
  VisaCountry(
    slug: 'saudi-arabia-umrah',
    country: 'Saudi Arabia (Umrah)',
    visaType: 'Umrah e-visa',
    processingTime: 'Typically 3–7 working days',
    stayLength: 'Up to 90 days',
    imageUrl: '$_u/photo-1591604129939-f1efa4d9f7fa$_q',
    tiers: [
      VisaTier(label: '14 days', pricePkr: 32000),
      VisaTier(label: '30 days', pricePkr: 38000),
      VisaTier(label: '90 days', pricePkr: 55000),
    ],
    overview:
        'The Umrah visa is processed electronically through licensed '
        'operators. As a registered travel company we file your Nusuk '
        'application, handle the approvals and deliver your e-visa — '
        'individually or for whole family groups.',
    requirements: [
      'Passport valid for at least 6 months',
      'Recent white-background photograph',
      'CNIC copy',
      'Polio vaccination certificate (as applicable)',
      'For women under 45: mahram details per current policy',
    ],
    notes: 'Umrah visas are included in all our Umrah packages. '
        'Visa is charged as per the number of days of your stay.',
    popular: true,
  ),
  VisaCountry(
    slug: 'turkey',
    country: 'Turkey',
    visaType: 'e-Visa / sticker visa',
    processingTime: 'e-Visa 2–4 days; sticker visa 10–15 working days',
    stayLength: 'Up to 30 days (single entry)',
    imageUrl: '$_u/photo-1541432901042-2d8bd64b4a9b$_q',
    tiers: [
      VisaTier(label: 'e-Visa · 30 days', pricePkr: 24000),
      VisaTier(label: 'Sticker visa · 90 days', pricePkr: 45000),
    ],
    overview:
        'Pakistani passport holders with a valid US/UK/Schengen visa or '
        'residence can obtain the Turkey e-visa quickly; otherwise a '
        'sticker visa is filed through the application center. We prepare '
        'your file to meet current requirements and book your appointment.',
    requirements: [
      'Passport valid 6+ months with blank pages',
      'Photographs (biometric spec)',
      'Bank statement (last 6 months)',
      'Employment/business proof',
      'Hotel bookings & return tickets',
    ],
    popular: true,
  ),
  VisaCountry(
    slug: 'azerbaijan',
    country: 'Azerbaijan',
    visaType: 'ASAN e-Visa',
    processingTime: '3 working days (standard) / 3 hours (urgent)',
    stayLength: 'Up to 30 days',
    imageUrl: '$_u/photo-1596306499317-8490232098fa$_q',
    tiers: [
      VisaTier(label: 'Standard · 30 days', pricePkr: 18000),
      VisaTier(label: 'Urgent (3 hours) · 30 days', pricePkr: 26000),
    ],
    overview:
        'Azerbaijan\'s ASAN e-visa is one of the easiest for Pakistani '
        'travelers — fully online, fast, and reliable. It is the reason '
        'Baku has become the region\'s favorite quick getaway. We file it '
        'with your Baku tour or standalone.',
    requirements: [
      'Passport scan (valid 6+ months)',
      'Photograph',
      'Basic personal details form',
    ],
    notes: 'Included free with our Baku tour packages.',
    popular: true,
  ),
  VisaCountry(
    slug: 'uae',
    country: 'United Arab Emirates',
    visaType: 'Visit visa (30/60 day)',
    processingTime: '3–5 working days',
    stayLength: '30 or 60 days',
    imageUrl: '$_u/photo-1512453979798-5ea266f8880c$_q',
    tiers: [
      VisaTier(label: '30 days · single entry (adult)', pricePkr: 27000),
      VisaTier(label: '60 days · single entry (adult)', pricePkr: 40000),
      VisaTier(label: '30 days · multiple entry (adult)', pricePkr: 44000),
      VisaTier(label: '60 days · multiple entry (adult)', pricePkr: 61000),
      VisaTier(label: '30 days · child', pricePkr: 10000),
      VisaTier(label: '60 days · child', pricePkr: 15000),
    ],
    overview:
        'UAE visit visas via Dubai Immigration with express 24–48h '
        'processing available — fast, reliable and fully transparent. '
        'Sharjah Immigration and family/45+ options are also arranged; '
        'ask our team for the full rate card. We handle the application '
        'end-to-end, including Ok-to-Board where airlines require it.',
    requirements: [
      'Passport copy — first page (valid 6+ months)',
      'CNIC front & back',
      'Passport-size photograph (white background)',
      'Hotel booking & air ticket (we can arrange)',
      'Bank statement (last 3–6 months)',
    ],
    notes:
        'Child discount applies only when applying with parents. Visa '
        'fee is non-refundable in case of rejection, and travelers must '
        'exit the UAE within visa validity (overstay fines apply). '
        'Immigration rules may change; processing time is not guaranteed.',
    popular: true,
  ),
  VisaCountry(
    slug: 'malaysia',
    country: 'Malaysia',
    visaType: 'e-Visa',
    processingTime: '3–5 working days',
    stayLength: 'Up to 30 days',
    imageUrl: '$_u/photo-1508062878650-88b52897f298$_q',
    tiers: [
      VisaTier(label: '30 days (single entry)', pricePkr: 20000),
    ],
    overview:
        'Malaysia\'s e-visa for Pakistani nationals is applied online with '
        'straightforward requirements — a favorite first long-haul trip '
        'for families.',
    requirements: [
      'Passport scan with 6+ months validity',
      'Photograph',
      'Confirmed return flight booking',
      'Hotel reservation',
      'Bank statement',
    ],
  ),
  VisaCountry(
    slug: 'thailand',
    country: 'Thailand',
    visaType: 'Tourist visa / e-visa',
    processingTime: '5–10 working days',
    stayLength: 'Up to 60 days',
    imageUrl: '$_u/photo-1528181304800-259b08848526$_q',
    tiers: [
      VisaTier(label: '60 days (tourist)', pricePkr: 25000),
    ],
    overview:
        'Thailand\'s tourist visa is filed through the e-visa portal with '
        'biometric submission where required. We prepare the financial and '
        'itinerary documents that approvals hinge on.',
    requirements: [
      'Passport valid 6+ months',
      'Photographs',
      'Bank statement & maintenance letter',
      'Employment proof / NTN',
      'Flight and hotel reservations',
    ],
  ),
  VisaCountry(
    slug: 'singapore',
    country: 'Singapore',
    visaType: 'Visit visa (via authorized agent)',
    processingTime: '5–7 working days',
    stayLength: 'Up to 30 days',
    imageUrl: '$_u/photo-1525625293386-3f8f99389edd$_q',
    tiers: [
      VisaTier(label: '30 days', pricePkr: 28000),
    ],
    overview:
        'Singapore visas for Pakistani passports must be lodged through '
        'authorized agents — exactly what we do. Clean, complete files see '
        'high approval rates.',
    requirements: [
      'Passport & CNIC copies',
      'Form 14A signed',
      'Photograph (35x45mm, white background)',
      'Bank statement (last 3–6 months)',
      'Employment/business documents',
    ],
  ),
  VisaCountry(
    slug: 'indonesia',
    country: 'Indonesia',
    visaType: 'e-Visa on Arrival / B211 visit visa',
    processingTime: 'e-VoA instant–2 days; B211 5–7 days',
    stayLength: '30 days (extendable)',
    imageUrl: '$_u/photo-1537996194471-e657df975ab4$_q',
    tiers: [
      VisaTier(label: 'e-VoA · 30 days', pricePkr: 18000),
      VisaTier(label: 'B211 · 60 days', pricePkr: 35000),
    ],
    overview:
        'Bali and Jakarta are increasingly popular — Indonesia offers '
        'e-visa-on-arrival for eligible travelers and a sponsored visit '
        'visa otherwise. We advise the right route for your passport '
        'profile.',
    requirements: [
      'Passport valid 6+ months',
      'Return ticket',
      'Proof of funds',
      'Sponsor letter (B211 route)',
    ],
    notes: 'Visa is charged as per the number of days of your stay.',
  ),
  VisaCountry(
    slug: 'qatar',
    country: 'Qatar',
    visaType: 'Hayya / tourist visa',
    processingTime: '3–7 working days',
    stayLength: 'Up to 30 days',
    imageUrl: '$_u/photo-1563299796-17596ed6b017$_q',
    tiers: [
      VisaTier(label: '30 days', pricePkr: 26000),
    ],
    overview:
        'Qatar\'s Hayya platform handles tourist entry. With confirmed '
        'hotels and return flights, approval is straightforward — ideal '
        'for a Doha stopover on the way to Europe or a standalone weekend.',
    requirements: [
      'Passport copy',
      'Photograph',
      'Confirmed hotel booking',
      'Return ticket',
    ],
  ),
  VisaCountry(
    slug: 'egypt',
    country: 'Egypt',
    visaType: 'Tourist visa',
    processingTime: '10–15 working days',
    stayLength: 'Up to 30 days',
    imageUrl: '$_u/photo-1568322445389-f64ac2515020$_q',
    tiers: [
      VisaTier(label: '30 days', pricePkr: 25000),
    ],
    overview:
        'Egypt tourist visas for Pakistani nationals are filed through the '
        'embassy with supporting documents. We assemble the file and track '
        'it through approval so your pyramids trip stays on schedule.',
    requirements: [
      'Passport valid 6+ months',
      'Photographs',
      'Bank statement',
      'Employment proof',
      'Hotel & flight reservations',
      'Police character certificate (if requested)',
    ],
  ),
  VisaCountry(
    slug: 'schengen',
    country: 'Schengen States (Europe)',
    visaType: 'Short-stay Schengen visa (Type C)',
    processingTime: '15–45 calendar days',
    stayLength: 'Up to 90 days in 180',
    imageUrl: '$_u/photo-1502602898657-3e91760cbb34$_q',
    tiers: [
      VisaTier(label: 'Type C · up to 90 days', pricePkr: 42000),
    ],
    overview:
        'One visa, 29 European countries. Schengen files are '
        'documentation-heavy and appointment slots are scarce — our team '
        'builds embassy-grade files: itineraries, insurance, cover letters '
        'and financial presentation that consular officers expect.',
    requirements: [
      'Passport (10-year validity rule aware)',
      'Biometric photographs',
      '6-month bank statement with healthy balance',
      'Employment/business + leave letters',
      'Travel insurance (€30,000 coverage)',
      'Full itinerary: flights, hotels, day plans',
      'NTN / tax returns where applicable',
    ],
    notes: 'France, Italy, Spain, Germany, Switzerland & more.',
    popular: true,
  ),
  VisaCountry(
    slug: 'united-kingdom',
    country: 'United Kingdom',
    visaType: 'Standard Visitor visa',
    processingTime: '3–6 weeks (priority options exist)',
    stayLength: 'Up to 6 months',
    imageUrl: '$_u/photo-1513635269975-59663e0ac1ad$_q',
    tiers: [
      VisaTier(label: '6 months', pricePkr: 55000),
      VisaTier(label: '2 years (multiple entry)', pricePkr: 195000),
    ],
    overview:
        'UK visit visas are decided on the strength of your ties and the '
        'clarity of your file. We structure your finances, sponsorship and '
        'travel history into a persuasive application and prepare you for '
        'biometrics.',
    requirements: [
      'Passport & previous passports',
      'Online application + biometrics appointment',
      '6-month bank statements',
      'Employment/business evidence',
      'Sponsor documents (if visiting family)',
      'Property/family ties evidence',
    ],
    popular: true,
  ),
  VisaCountry(
    slug: 'united-states',
    country: 'United States',
    visaType: 'B1/B2 visitor visa',
    processingTime: 'Interview wait varies; plan months ahead',
    stayLength: 'Typically 6 months per entry',
    imageUrl: '$_u/photo-1496442226666-8d4d0e62e6e9$_q',
    tiers: [
      VisaTier(label: 'B1/B2 (fee + our service)', pricePkr: 65000),
    ],
    overview:
        'The US B1/B2 process centers on the DS-160 and the consular '
        'interview. We complete your DS-160 accurately, schedule your '
        'appointment and coach you for the interview with honest, '
        'well-organized answers.',
    requirements: [
      'DS-160 confirmation',
      'MRV fee payment',
      'Passport valid 6+ months',
      'Strong ties documentation',
      'Financial evidence',
      'Interview preparation',
    ],
  ),
  VisaCountry(
    slug: 'canada',
    country: 'Canada',
    visaType: 'Visitor visa (TRV)',
    processingTime: 'Several weeks–months; biometrics required',
    stayLength: 'Up to 6 months',
    imageUrl: '$_u/photo-1517935706615-2717063c2225$_q',
    tiers: [
      VisaTier(label: 'TRV (fee + our service)', pricePkr: 72000),
    ],
    overview:
        'Canada\'s visitor visa is filed online through IRCC with '
        'biometrics at the VAC. Purpose of travel, funds and home ties '
        'drive decisions — we build files that answer those questions '
        'before they\'re asked.',
    requirements: [
      'IRCC online application',
      'Biometrics at VAC',
      'Proof of funds (6-month statements)',
      'Employment/business documents',
      'Invitation letter (if applicable)',
      'Travel history evidence',
    ],
  ),
  VisaCountry(
    slug: 'china',
    country: 'China',
    visaType: 'L (tourist) visa',
    processingTime: '5–10 working days',
    stayLength: '30 days (single/double entry)',
    imageUrl: '$_u/photo-1508804185872-d7badad00f7d$_q',
    tiers: [
      VisaTier(label: '30 days (single entry)', pricePkr: 38000),
    ],
    overview:
        'China\'s L visa is submitted through the visa center with '
        'itinerary and invitation documents. Business travelers and '
        'tourists alike rely on our file preparation for smooth pickup.',
    requirements: [
      'Passport valid 6+ months',
      'Application form + photo',
      'Flight & hotel bookings',
      'Bank statement',
      'Invitation letter (business route)',
    ],
  ),
  VisaCountry(
    slug: 'oman',
    country: 'Oman',
    visaType: 'Tourist visa',
    processingTime: '3–7 working days',
    stayLength: 'Up to 3 months',
    imageUrl: '$_u/photo-1621680751216-8bda3c1fcb85$_q',
    overview:
        'Oman\'s tourist visa opens up Muscat\'s corniche, Nizwa\'s '
        'forts and wadi adventures — an easy Gulf escape processed '
        'through our digital visa hub.',
    requirements: [
      'Passport scan — 1st & 2nd page (valid 6+ months)',
      'Passport-size photograph',
      'CNIC copy',
    ],
    notes: 'Visa validity: 3 months from date of issue.',
  ),
  VisaCountry(
    slug: 'vietnam',
    country: 'Vietnam',
    visaType: 'e-Visa',
    processingTime: '5–10 working days',
    stayLength: 'Up to 30 days',
    imageUrl: '$_u/photo-1528127269322-539801943592$_q',
    overview:
        'Vietnam\'s e-visa covers Hanoi, Ha Long Bay and Ho Chi Minh '
        'City — fast, transparent and fully digital processing through '
        'our visa hub.',
    requirements: [
      'Passport scan (valid 6+ months) with signature page',
      'Passport-size photograph',
      'Company letterhead or bank statement',
      'Hotel booking & flight ticket',
    ],
  ),
  VisaCountry(
    slug: 'cambodia',
    country: 'Cambodia',
    visaType: 'e-Visa',
    processingTime: '3–7 working days',
    stayLength: 'Up to 30 days',
    imageUrl: '$_u/photo-1552465011-b4e21bf6e79a$_q',
    overview:
        'Cambodia\'s e-visa is one of the region\'s simplest — Angkor '
        'Wat and Phnom Penh with a minimal document set, processed '
        'fully online.',
    requirements: [
      'Passport scan — 1st page (valid 6+ months)',
      'CNIC — both sides',
      'Passport-size photograph',
    ],
  ),
  VisaCountry(
    slug: 'sri-lanka',
    country: 'Sri Lanka',
    visaType: 'ETA (electronic travel authorization)',
    processingTime: '2–5 working days',
    stayLength: 'Up to 30 days',
    imageUrl: '$_u/photo-1546708973-b339540b5162$_q',
    overview:
        'Sri Lanka\'s ETA is a quick online authorization — Sigiriya, '
        'Kandy and the Cultural Triangle within days of applying.',
    requirements: [
      'Passport (valid 6+ months) with signature page',
      'Passport-size photograph',
      'Confirmed return ticket',
    ],
  ),
];

VisaCountry? visaCountryBySlug(String slug) {
  for (final v in visaCountries) {
    if (v.slug == slug) return v;
  }
  return null;
}
