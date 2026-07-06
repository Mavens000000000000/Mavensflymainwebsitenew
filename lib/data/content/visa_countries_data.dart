import 'content_models.dart';

/// Visa assistance content per country. Fees and timelines are indicative
/// placeholders — the owner sets current figures via the admin panel.
const visaCountries = <VisaCountry>[
  VisaCountry(
    slug: 'saudi-arabia-umrah',
    country: 'Saudi Arabia (Umrah)',
    visaType: 'Umrah e-visa',
    processingTime: 'Typically 3–7 working days',
    stayLength: 'Up to 90 days',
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
    notes: 'Umrah visas are included in all our Umrah packages.',
    popular: true,
  ),
  VisaCountry(
    slug: 'turkey',
    country: 'Turkey',
    visaType: 'e-Visa / sticker visa',
    processingTime: 'e-Visa 2–4 days; sticker visa 10–15 working days',
    stayLength: 'Up to 30 days (single entry)',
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
    overview:
        'UAE visit visas for Dubai and Abu Dhabi are processed online '
        'through sponsors. We handle the application end-to-end, including '
        'Ok-to-Board where airlines require it.',
    requirements: [
      'Passport copy (valid 6+ months)',
      'Photograph (white background)',
      'CNIC copy',
      'Confirmed return ticket (we can arrange)',
    ],
    popular: true,
  ),
  VisaCountry(
    slug: 'malaysia',
    country: 'Malaysia',
    visaType: 'e-Visa',
    processingTime: '3–5 working days',
    stayLength: 'Up to 30 days',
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
  ),
  VisaCountry(
    slug: 'qatar',
    country: 'Qatar',
    visaType: 'Hayya / tourist visa',
    processingTime: '3–7 working days',
    stayLength: 'Up to 30 days',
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
];

VisaCountry? visaCountryBySlug(String slug) {
  for (final v in visaCountries) {
    if (v.slug == slug) return v;
  }
  return null;
}
