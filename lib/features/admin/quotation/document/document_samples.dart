/// Sample documents for the Phase 6 PDF renderers.
///
/// Shapes mirror the owner's two REAL sample PDFs (MFLY-UMR-2026-0312
/// premium, MFLY-UMR-2026-0287 simple) so the renders can be compared
/// against them - but customer names are replaced with "Sample Client"
/// and every rendered page carries a "SAMPLE - not a real quotation"
/// banner. Nothing here is business data.
library;

import '../admin_quotation_models.dart';
import 'document_models.dart';

const _company = DocumentCompany();

const _sampleTerms = [
  'This quotation is valid until the date shown above; rates may change after expiry.',
  'Booking is confirmed only after the advance payment is received.',
  'Hotel rooms are subject to availability at the time of booking.',
  'Flight fares are live and may change until tickets are issued.',
  'Visa approval is at the discretion of the Saudi authorities.',
  'Cancellations follow airline, hotel and embassy policies.',
];

/// Urdu translations of [_sampleTerms] — written by hand (simple,
/// respectful Urdu), one-to-one with the English list.
const _sampleTermsUrdu = [
  'یہ کوٹیشن اوپر درج تاریخ تک کارآمد ہے؛ میعاد ختم ہونے کے بعد قیمتیں تبدیل ہو سکتی ہیں۔',
  'بکنگ صرف ایڈوانس ادائیگی موصول ہونے کے بعد پکی ہوگی۔',
  'ہوٹل کے کمرے بکنگ کے وقت دستیابی سے مشروط ہیں۔',
  'فضائی کرائے براہِ راست ہیں اور ٹکٹ جاری ہونے تک تبدیل ہو سکتے ہیں۔',
  'ویزا کی منظوری سعودی حکام کی صوابدید پر ہے۔',
  'منسوخی پر ایئرلائن، ہوٹل اور سفارتخانے کی پالیسی لاگو ہوگی۔',
];

const _sampleIncludedUrdu = [
  'مدینہ میں 4 راتیں + مکہ میں 3 راتیں ہوٹل میں قیام',
  'نسک اجازت نامے کے ساتھ عمرہ ویزا',
  'ایئرپورٹ اور بین شہر نجی ٹرانسپورٹ',
  'آنے جانے کے ہوائی ٹکٹ (اکانومی)',
  'مدینہ اور مکہ میں زیارات',
];

const _sampleExcludedUrdu = [
  'ذاتی اخراجات اور خریداری',
  'وہ کھانے جو پیکج میں درج نہیں',
  'سفری بیمہ (درخواست پر دستیاب)',
  'ہر وہ چیز جو شامل فہرست میں درج نہیں',
];

/// Mirrors the MFLY-UMR-2026-0312 premium sample: Umrah Full Package,
/// 2 adults, hotels / visa / transport / flights, ROE 76, PKR 680 discount.
QuotationDocument samplePremiumQuotation(
    {DocumentLanguage language = DocumentLanguage.english}) {
  final ur = language == DocumentLanguage.urdu;
  return QuotationDocument(
    theme: DocumentTheme.premium,
    language: language,
    company: _company,
    isSample: true,
    quotationNo: 'MFLY-UMR-2026-0312',
    clientType: QuotationClientType.b2c,
    status: QuotationStatus.sent,
    documentTitle: ur ? 'عمرہ پیکج کوٹیشن' : 'UMRAH PACKAGE QUOTATION',
    customer: 'Sample Client',
    contact: '0300 0000000',
    whatsapp: '0300 0000000',
    email: 'sample.client@example.com',
    nationality: 'Pakistani',
    city: 'Lahore',
    adults: 2,
    children: 0,
    infants: 0,
    takeOff: DateTime(2027, 1, 16),
    returnDate: DateTime(2027, 1, 23),
    preparedBy: 'Mukhtar Ali',
    generatedDate: DateTime(2026, 10, 20),
    validUntil: DateTime(2026, 10, 23),
    quotationType: QuotationType.umrahFullPackage,
    journeyTitle: ur ? 'عمرہ پیکج - 7 راتیں' : 'Umrah Package - 7 Nights',
    journeyRoute: ur
        ? 'مدینہ 4 راتیں · مکہ 3 راتیں · 16 جنوری 2027 - 23 جنوری 2027'
        : '4 Nights Madinah · 3 Nights Makkah · 16 Jan 2027 - 23 Jan 2027',
    sections: const [
      DocumentSection(
        number: '01',
        kicker: 'ACCOMMODATION',
        title: 'Accommodation',
        columns: ['HOTEL & LOCATION', 'ROOM', 'NIGHTS', 'ROOMS'],
        lines: [
          DocumentLine(
            title: 'Al Aqeeq Madinah',
            subtitle: 'Madinah · 5-star · 16 - 20 Jan 2027',
            detail: '350m from Haram',
            columns: ['Deluxe Double', '4', '2'],
            rateLabel: 'SAR 455',
            amountSar: 3640.00,
          ),
          DocumentLine(
            title: 'Swissotel Makkah',
            subtitle: 'Makkah · 5-star · 20 - 23 Jan 2027',
            detail: '80m from Haram',
            columns: ['Deluxe Triple', '3', '1'],
            rateLabel: 'SAR 606.67',
            amountSar: 1820.00,
          ),
        ],
        subtotalSar: 5460,
        subtotalLabel: 'ACCOMMODATION SUBTOTAL',
      ),
      DocumentSection(
        number: '02',
        kicker: 'VISA',
        title: 'Visa',
        columns: ['SERVICE', 'TRAVELLERS', 'QTY'],
        lines: [
          DocumentLine(
            title: 'Umrah Visa',
            subtitle: 'Single entry · 14 days',
            detail: 'With Nusuk permit',
            columns: ['Umrah Visa', 'Adult', '2'],
            rateLabel: 'SAR 480',
            amountSar: 960.00,
          ),
        ],
        subtotalSar: 960,
        subtotalLabel: 'VISA SUBTOTAL',
      ),
      DocumentSection(
        number: '03',
        kicker: 'GROUND TRANSPORT',
        title: 'Ground Transport',
        columns: ['SERVICE', 'BASIS', 'QTY'],
        lines: [
          DocumentLine(
            title: 'Airport Transfer',
            subtitle: 'MED Airport -> Madinah hotel',
            detail: 'With Nusuk permit · Staria 2025',
            columns: ['Private transfer', 'Per Trip', '2'],
            rateLabel: 'SAR 250',
            amountSar: 500.00,
          ),
          DocumentLine(
            title: 'Intercity Transfer',
            subtitle: 'Madinah -> Makkah',
            detail: 'Coaster 2024 · with ziyarat stops',
            columns: ['Private transfer', 'Per Trip', '1'],
            rateLabel: 'SAR 510',
            amountSar: 510.00,
          ),
        ],
        subtotalSar: 1010,
        subtotalLabel: 'TRANSPORT SUBTOTAL',
      ),
      DocumentSection(
        number: '04',
        kicker: 'AIR TRAVEL',
        title: 'Flights',
        columns: ['SERVICE', 'BASIS', 'QTY'],
        lines: [
          DocumentLine(
            title: 'Outbound Flight',
            subtitle: 'LHE -> JED · Economy',
            detail: 'SV 734 · 16 Jan 2027 · 2 travellers',
            columns: ['Air ticket', 'Per Ticket', '2'],
            rateLabel: 'PKR 115,000 @ 76.00',
            amountNote: 'SAR 3,026.32',
            amountSar: 3026.32,
          ),
          DocumentLine(
            title: 'Return Flight',
            subtitle: 'JED -> LHE · Economy',
            detail: 'SV 735 · 23 Jan 2027 · 2 travellers',
            columns: ['Air ticket', 'Per Ticket', '2'],
            rateLabel: 'PKR 62,000 @ 76.00',
            amountNote: 'SAR 1,631.57',
            amountSar: 1631.57,
          ),
        ],
        subtotalSar: 4657.89,
        subtotalLabel: 'AIR TRAVEL SUBTOTAL',
      ),
    ],
    pricing: const DocumentPriceSummary(
      sectionSubtotalsSar: {
        'hotels': 5460,
        'visa': 960,
        'transport': 1010,
        'other': 4657.89,
      },
      roe: 76,
      pkrItems: 0,
      discountType: DiscountType.pkrAmount,
      discountValue: 680,
    ),
    terms: ur ? _sampleTermsUrdu : _sampleTerms,
    included: ur
        ? _sampleIncludedUrdu
        : const [
            '4 nights Madinah + 3 nights Makkah hotel stay',
            'Umrah visa with Nusuk permit',
            'Private airport & intercity transfers',
            'Return air tickets (economy)',
            'Ziyarat in Madinah and Makkah',
          ],
    excluded: ur
        ? _sampleExcludedUrdu
        : const [
            'Personal expenses and shopping',
            'Meals not mentioned in the package',
            'Travel insurance (available on request)',
            'Anything not listed under included',
          ],
  );
}

/// Mirrors the MFLY-UMR-2026-0287 simple sample: 2A/1C/0I, ROE 77,
/// PKR 11,000 discount, one payment row of 0.
QuotationDocument sampleSimpleQuotation(
    {DocumentLanguage language = DocumentLanguage.english}) {
  final ur = language == DocumentLanguage.urdu;
  return QuotationDocument(
    theme: DocumentTheme.simple,
    language: language,
    company: _company,
    isSample: true,
    quotationNo: 'MFLY-UMR-2026-0287',
    clientType: QuotationClientType.b2c,
    status: QuotationStatus.sent,
    documentTitle: ur ? 'عمرہ پیکج کوٹیشن' : 'UMRAH PACKAGE QUOTATION',
    customer: 'Sample Client',
    contact: '0300 0000000',
    whatsapp: '0300 0000000',
    email: 'sample.client@example.com',
    nationality: 'Pakistani',
    city: 'Lahore',
    adults: 2,
    children: 1,
    infants: 0,
    takeOff: DateTime(2027, 1, 16),
    returnDate: DateTime(2027, 1, 23),
    preparedBy: 'Mukhtar Ali',
    generatedDate: DateTime(2026, 10, 28),
    validUntil: DateTime(2026, 10, 31),
    remarks: 'Sample remarks line.',
    quotationType: QuotationType.umrahFullPackage,
    sections: const [
      DocumentSection(
        number: '01',
        kicker: 'HOTEL',
        title: 'Hotel Accommodation',
        columns: [
          'HOTEL', 'CITY', 'METERS', 'ROOM TYPE',
          'ROOMS', 'PAX', 'CHECK-IN', 'CHECKOUT', 'NIGHTS', // PAX kept: 11-col table, TRAVELLERS wraps
        ],
        lines: [
          DocumentLine(
            title: 'Al Aqeeq Madinah',
            subtitle: '4-star · 350m from Haram',
            columns: [
              'Madinah', '350m', 'Double', '1', '2',
              '16 Jan', '20 Jan', '4',
            ],
            rateLabel: 'SAR 270',
            amountSar: 1080.00,
          ),
          DocumentLine(
            title: 'Swissotel Makkah',
            subtitle: '5-star · 80m from Haram',
            columns: [
              'Makkah', '80m', 'Triple', '1', '3',
              '20 Jan', '23 Jan', '3',
            ],
            rateLabel: 'SAR 360',
            amountSar: 1080.00,
          ),
        ],
        subtotalSar: 2160.00,
        subtotalLabel: 'Hotels (SAR)',
        footnotes: ['Rate × nights × rooms; travellers = sharing basis.'],
      ),
      DocumentSection(
        number: '02',
        kicker: 'VISA',
        title: 'Visa Services',
        columns: ['VISA', 'DURATION', 'CATEGORY', 'TRAVELLERS'],
        lines: [
          DocumentLine(
            title: 'Umrah Visa',
            subtitle: 'Single entry · 14 days',
            columns: ['14 days', 'Adult', '2'],
            rateLabel: 'SAR 480',
            amountSar: 960.00,
          ),
          DocumentLine(
            title: 'Umrah Visa',
            subtitle: 'Single entry · 14 days',
            columns: ['14 days', 'Child', '1'],
            rateLabel: 'SAR 480',
            amountSar: 480.00,
          ),
        ],
        subtotalSar: 1440.00,
        subtotalLabel: 'Visa (SAR)',
        footnotes: ['Nusuk permit included where applicable.'],
      ),
      DocumentSection(
        number: '03',
        kicker: 'TRANSPORT',
        title: 'Transport & Ziyarat',
        columns: ['SERVICE', 'VEHICLE', 'DATE', 'BASIS', 'QTY'],
        lines: [
          DocumentLine(
            title: 'Airport Transfer',
            subtitle: 'MED Airport -> Madinah hotel · Staria 2025',
            columns: ['Staria 2025', '16 Jan', 'Per Trip', '2'],
            rateLabel: 'SAR 250',
            amountSar: 500.00,
          ),
          DocumentLine(
            title: 'Intercity Transfer',
            subtitle: 'Madinah -> Makkah · Coaster 2024 · ziyarat stops',
            columns: ['Coaster 2024', '20 Jan', 'Per Trip', '1'],
            rateLabel: 'SAR 393.38',
            amountSar: 393.38,
          ),
        ],
        subtotalSar: 893.38,
        subtotalLabel: 'Transport (SAR)',
        footnotes: ['Basis = per trip / per vehicle as shown.'],
      ),
      DocumentSection(
        number: '04',
        kicker: 'FLIGHTS',
        title: 'Flights, Tours & Other Services',
        columns: ['SERVICE', 'ROUTE', 'CLASS', 'DATE', 'BASIS', 'QTY'],
        lines: [
          DocumentLine(
            title: 'Outbound Flight',
            subtitle: 'SV 734 · 2A + 1C',
            columns: [
              'LHE -> JED', 'Economy', '16 Jan', 'Per Ticket', '3',
            ],
            rateLabel: 'SAR 1,493.51',
            amountSar: 4480.52,
          ),
          DocumentLine(
            title: 'Return Flight',
            subtitle: 'SV 735 · 2A + 1C',
            columns: [
              'JED -> LHE', 'Economy', '23 Jan', 'Per Ticket', '3',
            ],
            rateLabel: 'SAR 632.03',
            amountSar: 1896.10,
          ),
        ],
        subtotalSar: 6376.62,
        subtotalLabel: 'Flights (SAR)',
        footnotes: ['Fares are live until ticket issuance.'],
      ),
    ],
    pricing: DocumentPriceSummary(
      sectionSubtotalsSar: const {
        'hotels': 2160.00,
        'visa': 1440.00,
        'transport': 893.38,
        'other': 6376.62,
      },
      roe: 77,
      discountType: DiscountType.pkrAmount,
      discountValue: 11000,
      adultRatePkr: 285000,
      adultRateSar: 3701.30,
      adultCount: 2,
      childRatePkr: 255990,
      childRateSar: 3324.55,
      childCount: 1,
      payments: [
        QuotationPayment(
          date: DateTime(2026, 10, 28),
          amountPkr: 0,
        ),
      ],
    ),
    terms: ur ? _sampleTermsUrdu : _sampleTerms,
  );
}

const _voucherSections = [
  DocumentSection(
    number: '01',
    kicker: 'ACCOMMODATION',
    title: 'Hotel Stay',
    columns: ['HOTEL & LOCATION', 'ROOM', 'CHECK-IN', 'CHECKOUT', 'NIGHTS'],
    lines: [
      DocumentLine(
        title: 'Al Aqeeq Madinah',
        subtitle: 'Madinah · 5-star',
        detail: '350m from Haram',
        columns: ['Deluxe Double', '16 Jan 2027', '20 Jan 2027', '4'],
      ),
      DocumentLine(
        title: 'Swissotel Makkah',
        subtitle: 'Makkah · 5-star',
        detail: '80m from Haram',
        columns: ['Deluxe Triple', '20 Jan 2027', '23 Jan 2027', '3'],
      ),
    ],
  ),
  DocumentSection(
    number: '02',
    kicker: 'AIR TRAVEL',
    title: 'Flights',
    columns: ['SERVICE', 'ROUTE', 'DATE'],
    lines: [
      DocumentLine(
        title: 'Outbound Flight',
        subtitle: 'LHE -> JED · Economy',
        detail: 'SV 734 · 2 travellers',
        columns: ['LHE -> JED', '16 Jan 2027'],
      ),
      DocumentLine(
        title: 'Return Flight',
        subtitle: 'JED -> LHE · Economy',
        detail: 'SV 735 · 2 travellers',
        columns: ['JED -> LHE', '23 Jan 2027'],
      ),
    ],
  ),
  DocumentSection(
    number: '03',
    kicker: 'GROUND TRANSPORT',
    title: 'Ground Transport',
    columns: ['SERVICE', 'ROUTE', 'VEHICLE'],
    lines: [
      DocumentLine(
        title: 'Airport Transfer',
        subtitle: 'MED Airport -> Madinah hotel',
        detail: 'With Nusuk permit',
        columns: ['MED -> Madinah Hotel', 'Staria 2025'],
      ),
      DocumentLine(
        title: 'Intercity Transfer',
        subtitle: 'Madinah -> Makkah',
        detail: 'With ziyarat stops',
        columns: ['Madinah -> Makkah', 'Coaster 2024'],
      ),
    ],
  ),
];

/// FULL-scope price-free voucher in the premium shell.
VoucherDocument samplePremiumVoucher(
        {DocumentLanguage language = DocumentLanguage.english}) =>
    VoucherDocument.issue(
      theme: DocumentTheme.premium,
      language: language,
      company: _company,
      voucherNo: 'MFLY-VCH-2026-0042',
      scope: VoucherScope.full,
      customer: 'Sample Client',
      adults: 2,
      children: 0,
      infants: 0,
      takeOff: DateTime(2027, 1, 16),
      returnDate: DateTime(2027, 1, 23),
      preparedBy: 'Mukhtar Ali',
      generatedDate: DateTime(2026, 10, 20),
      sections: _voucherSections,
    );

/// FULL-scope price-free voucher in the simple shell.
VoucherDocument sampleSimpleVoucher(
        {DocumentLanguage language = DocumentLanguage.english}) =>
    VoucherDocument.issue(
      theme: DocumentTheme.simple,
      language: language,
      company: _company,
      voucherNo: 'MFLY-VCH-2026-0042',
      scope: VoucherScope.full,
      customer: 'Sample Client',
      adults: 2,
      children: 0,
      infants: 0,
      takeOff: DateTime(2027, 1, 16),
      returnDate: DateTime(2027, 1, 23),
      preparedBy: 'Mukhtar Ali',
      generatedDate: DateTime(2026, 10, 20),
      sections: _voucherSections,
    );
