import '../../core/constants/app_constants.dart';
import 'content_models.dart';

/// Legal / informational pages. Placeholder wording — the owner should
/// review with counsel and refine via the admin panel.
const infoPages = <StaticPage>[
  StaticPage(
    slug: 'terms-and-conditions',
    title: 'Terms & Conditions',
    tagline: 'The agreement between you and MavensFly',
    sections: [
      GuideSection('Bookings & confirmation',
          'A booking is confirmed once the agreed deposit or full payment '
          'is received and confirmed by our team, and you receive a written '
          'confirmation on WhatsApp or email. Package prices are subject '
          'to airline seat and hotel availability at the time of '
          'confirmation.'),
      GuideSection('Prices & inclusions',
          'Each package lists its inclusions explicitly. Anything not '
          'listed (personal expenses, extra meals, optional excursions, '
          'excess baggage) is excluded. Government taxes, airline fuel '
          'surcharges and exchange-rate movements may adjust prices before '
          'confirmation.'),
      GuideSection('Travel documents',
          'Guests are responsible for accurate passport and identity '
          'information. Visa issuance rests solely with the destination '
          'authorities; service fees cover professional preparation and '
          'lodgment, not a guaranteed outcome.'),
      GuideSection('Conduct & compliance',
          'Guests must comply with the laws of the destination country and '
          'the instructions of carriers and authorities. During Umrah '
          'travel, guests must follow the regulations of the Kingdom of '
          'Saudi Arabia.'),
      GuideSection('Liability',
          'MavensFly Travel And Tours Pvt Ltd acts as an agent for '
          'airlines, hotels and ground operators. We are not liable for '
          'delays, schedule changes, or events beyond our control (force '
          'majeure), though our team will always assist in resolving them.'),
    ],
  ),
  StaticPage(
    slug: 'privacy-policy',
    title: 'Privacy Policy',
    tagline: 'How we protect your information',
    sections: [
      GuideSection('What we collect',
          'To process bookings and visas we collect names, contact '
          'details, passport and CNIC information, photographs and '
          'payment receipts — only what the service actually requires.'),
      GuideSection('How we use it',
          'Your information is shared only with the airlines, hotels, '
          'visa authorities and licensed partners needed to deliver your '
          'booking. We never sell personal data.'),
      GuideSection('Storage & security',
          'Records are stored on secured systems with access limited to '
          'authorized staff. Payment receipts you upload are visible only '
          'to our verification team.'),
      GuideSection('Your rights',
          'You may request a copy, correction or deletion of your personal '
          'data at any time via WhatsApp ${AppConstants.whatsappDisplay} '
          'or our contact form, subject to legal record-keeping '
          'requirements.'),
    ],
  ),
  StaticPage(
    slug: 'refund-policy',
    title: 'Refund & Cancellation Policy',
    tagline: 'Fair, clear and in writing',
    sections: [
      GuideSection('Cancellation by you — the 15-day rule',
          'If a booking is cancelled 15 days or more before departure, a '
          'partial refund applies after deducting service charges and '
          'non-refundable costs (visa fees, confirmed hotel and airline '
          'charges). Cancellations within 15 days of departure are not '
          'eligible for a refund, and failure to travel without prior '
          'notice (no-show) results in zero refund.'),
      GuideSection('Non-refundable services',
          'Visa processing fees, hotel bookings once confirmed, airline '
          'tickets (as per the airline\'s own policy) and any third-party '
          'services are non-refundable. Our service charges for work '
          'already performed are also non-refundable.'),
      GuideSection('Cancellation by us',
          'In the rare case we must cancel a confirmed departure, you '
          'choose between a full refund of amounts paid to us or a '
          'transfer to an alternative date/package.'),
      GuideSection('Changes to a confirmed booking',
          'Change requests after confirmation may carry additional '
          'charges depending on availability and supplier policies. In '
          'genuine emergencies, we review the case for possible '
          'adjustment at the company\'s discretion.'),
      GuideSection('How refunds are paid',
          'Approved refunds are returned through the original payment '
          'channel within 7–14 working days of supplier settlement, with '
          'a written breakdown.'),
      GuideSection('Visa outcomes',
          'If a visa is refused, embassy/government fees and our '
          'processing fee are not refundable; unused package components '
          'are refunded per supplier rules. We will always share the '
          'refusal reasons we receive and advise on reapplication.'),
    ],
  ),
  StaticPage(
    slug: 'payment-methods',
    title: 'Payment Methods',
    tagline: 'Pay the way that suits you',
    sections: [
      GuideSection('Bank transfer (available now)',
          'Transfer to our official company account and upload your '
          'receipt in the booking flow or send it on WhatsApp '
          '${AppConstants.whatsappDisplay}. Our team verifies and confirms '
          'your booking, usually within business hours the same day. '
          'Account details are shared at checkout.'),
      GuideSection('Card payments — PayFast (coming soon)',
          'Debit and credit card payments through Pakistan\'s PayFast '
          'gateway are being integrated and will appear at checkout once '
          'live.'),
      GuideSection('JazzCash & EasyPaisa (coming soon)',
          'Mobile wallet payments are on the roadmap for smaller amounts '
          'like visa fees and deposits.'),
      GuideSection('Corporate accounts — advance or credit',
          'Businesses choose between two models. Cash base / advance: '
          'payment before booking confirmation — best for one-time '
          'bookings and urgent travel. Credit base: approved corporate '
          'clients can avail an approximate PKR 2,000,000 credit limit '
          'with payment due 15 days from invoice, plus dedicated '
          'invoicing and account management for teams that travel '
          'frequently.'),
      GuideSection('Payment safety',
          'Only pay to accounts communicated through our official '
          'channels. Always insist on a written confirmation for any '
          'payment. Never share card PINs or OTPs with anyone, including '
          'staff.'),
    ],
  ),
];

StaticPage? infoPageBySlug(String slug) {
  for (final p in infoPages) {
    if (p.slug == slug) return p;
  }
  return null;
}

/// FAQ content grouped by category.
const faqs = <FaqItem>[
  FaqItem('How do I book a package?',
      'Choose a package on the site and tap "Book via WhatsApp" or the '
      'booking form. Our team confirms availability, shares payment '
      'details, and issues written confirmation once payment is received.',
      category: 'Bookings'),
  FaqItem('Can I customize a package?',
      'Yes — hotels, nights, airlines and add-ons are all adjustable. '
      'Message us on WhatsApp with your dates and preferences for a '
      'custom quote.',
      category: 'Bookings'),
  FaqItem('Do you serve customers outside Lahore / Pakistan?',
      'Yes. Documentation is handled digitally, payments by bank '
      'transfer, and we serve overseas Pakistanis booking for family '
      'regularly.',
      category: 'Bookings'),
  FaqItem('What is included in an Umrah package?',
      'Every package lists its inclusions — typically Umrah visa, return '
      'airfare, hotels in Makkah and Madinah, airport transfers, and '
      'guided Ziyarat. Anything not listed is excluded.',
      category: 'Umrah'),
  FaqItem('What does an Umrah package from Pakistan cost?',
      'It depends on duration, hotel category (3/4/5-star), airline and '
      'season. Typical range: PKR 230,000 – 400,000+ per person. Use the '
      'package customizer for a quote matched to your budget.',
      category: 'Umrah'),
  FaqItem('Which documents are required for an Umrah visa?',
      'A passport valid for at least 6 months, CNIC number, a '
      'passport-size photo, and your bank payment receipt. Where KSA '
      'rules require it, a confirmed hotel voucher and flight receipt '
      'are added — we prepare the full file for you.',
      category: 'Umrah'),
  FaqItem('How do I check my Umrah visa status?',
      'You can check it yourself on the official Saudi visa website by '
      'entering your passport number and first name exactly as printed '
      'in your passport — or message us on WhatsApp and we\'ll confirm '
      'it for you. "No record found" means it is still under process.',
      category: 'Umrah'),
  FaqItem('What do Sharing, Quad, Triple and Double rooms mean?',
      'Sharing places solo travelers in a clean multi-guest room (most '
      'affordable). Quad is a private room for 4, Triple for 3 — ideal '
      'for families — and Double is a private room for two, our '
      'best-seller for couples and companions.',
      category: 'Umrah'),
  FaqItem('How long does an Umrah visa take?',
      'Typically 3–7 working days once documents are complete. Ramadan '
      'season can take longer — apply early.',
      category: 'Umrah'),
  FaqItem('Can women travel for Umrah without a mahram?',
      'Saudi policy has relaxed mahram rules for many age groups, but '
      'requirements change — ask our team for the current policy for '
      'your case.',
      category: 'Umrah'),
  FaqItem('Is Zamzam water included in baggage?',
      'Most airlines flying the Umrah routes allow one 5-litre Zamzam '
      'per passenger checked separately — we confirm your airline\'s '
      'rule with your ticket.',
      category: 'Umrah'),
  FaqItem('Which visas can you process?',
      'Umrah/Saudi, UAE, Turkey, Azerbaijan, Malaysia, Thailand, '
      'Singapore, Qatar, Egypt, China, Schengen states, UK, USA and '
      'Canada — see the Visas section for requirements per country.',
      category: 'Visas'),
  FaqItem('Is visa approval guaranteed?',
      'No honest agency can guarantee a visa — issuance is solely the '
      'authority\'s decision. What we guarantee is an embassy-grade, '
      'complete file and transparent communication.',
      category: 'Visas'),
  FaqItem('How do I pay?',
      'Bank transfer with receipt upload today; card payments (PayFast) '
      'and JazzCash/EasyPaisa are being integrated. See Payment Methods '
      'for details.',
      category: 'Payments'),
  FaqItem('Is my payment safe?',
      'Pay only to official company accounts communicated through our '
      'verified channels, and always get written confirmation. Receipts '
      'you upload are reviewed by our verification team only.',
      category: 'Payments'),
  FaqItem('What if my flight is delayed or changed?',
      'Our 24/7 travel assistant handles disruptions — rebooking, hotel '
      'adjustments and airline coordination. Save our WhatsApp before '
      'you travel.',
      category: 'Support'),
];
