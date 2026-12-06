/// Quotation document localization: English | Urdu.
///
/// Shaping pipeline (PROVEN 2026-12-07 — see [_shapeUrdu]):
///   logical Urdu string -> [_shapeUrdu] (presentation forms + visual
///   order via the pdf package's own Arabic reshaper)
///   -> [pw.Text] with Noto Naskh Arabic font, drawn LTR as-is.
///
/// Hard rules for whoever touches this:
/// * NEVER set textDirection on shaped text — the pdf package's bidi
///   Normalization pass throws RangeError on presentation-form codepoints.
/// * NEVER pass letterSpacing to Urdu text — tracking disconnects joining.
/// * Western digits are kept (standard in Pakistani documents).
library;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
// The pdf package's Arabic reshaper is not exported publicly; it is the
// same convert() the package applies internally for RTL text, and its
// tables cover the Urdu-specific letters. Version is locked by
// pubspec.lock (3.13.0) — a future pdf upgrade that moves this file
// fails loudly at compile, never silently.
// ignore: implementation_imports
import 'package:pdf/src/pdf/font/arabic.dart' as arabic;

import '../admin_quotation_models.dart';
import 'document_models.dart';
import 'document_pdf_fonts.dart';
import 'document_pdf_theme.dart' as th;

/// Urdu shaping (M5 fix, 2026-12-07): reshape logical-order Urdu into
/// presentation forms in visual order so the pdf package — which draws
/// glyphs LTR with no joining of its own — renders joined, correctly
/// ordered Urdu. Verified by codepoint inspection against the bundled
/// Noto Naskh faces (all emitted forms present in cmap). Every Urdu
/// call site already funnels through here (pick/rs/rsAuto).
String _shapeUrdu(String s) => arabic.convert(s);

/// Naskh renders visually smaller than Latin at the same point size.
const double _urduSizeBoost = 1.18;

/// Urdu display/body style (Noto Naskh Arabic). letterSpacing is forced off —
/// any tracking disconnects Arabic joining.
pw.TextStyle u(double size, PdfColor color,
        {bool bold = false, double? height, double boost = _urduSizeBoost}) =>
    pw.TextStyle(
      font: bold ? DocPdfFonts.urduBold : DocPdfFonts.urdu,
      fontSize: size * boost,
      color: color,
      height: height,
    );

/// All user-facing document strings in both languages.
///
/// [pick] returns the render-ready string: English passes through untouched,
/// Urdu is reshaped to presentation forms (logical order — the pdf package's
/// bidi does the visual ordering).
class DocStrings {
  DocStrings(this.language);

  final DocumentLanguage language;

  bool get urdu => language == DocumentLanguage.urdu;
  bool get rtl => urdu;

  /// Render-ready string for the active language.
  String pick(String en, String urLogical) =>
      urdu ?  _shapeUrdu(urLogical) : en;

  /// Reshapes [s] when Urdu, passes through when English.
  String rs(String s) =>
      urdu ?  _shapeUrdu(s) : s;

  /// Reshapes only when the string actually contains Arabic-script text.
  /// Safe for mixed data: Latin hotel names pass through untouched, Urdu
  /// terms get shaped. Use for data-driven strings (never for UI labels —
  /// those go through [pick]).
  String rsAuto(String s) {
    if (!urdu) return s;
    if (!RegExp(r'[\u0600-\u06FF]').hasMatch(s)) return s;
    return  _shapeUrdu(s);
  }

  // ------------------------------------------------------------------
  // Style shorthands mirroring document_pdf_theme.dart (h/t/s/barT).
  // ------------------------------------------------------------------
  pw.TextStyle h(double size, PdfColor color,
          {bool bold = false, double? ls, double? height}) =>
      urdu
          ? u(size, color, bold: bold, height: height)
          : th.h(size, color, bold: bold, ls: ls, height: height);

  pw.TextStyle t(double size, PdfColor color,
          {bool bold = false, double? ls, double? height}) =>
      urdu
          ? u(size, color, bold: bold, height: height)
          : th.t(size, color, bold: bold, ls: ls, height: height);

  pw.TextStyle s(double size, PdfColor color,
          {bool bold = false, double? ls, double? height}) =>
      urdu
          ? u(size, color, bold: bold, height: height)
          : th.s(size, color, bold: bold, ls: ls, height: height);

  pw.TextStyle barT(double size, PdfColor color) =>
      urdu ? u(size, color, bold: true) : th.barT(size, color);

  pw.TextStyle sI(double size, PdfColor color) =>
      urdu ? u(size, color) : th.sI(size, color);

  // ------------------------------------------------------------------
  // Shared chrome
  // ------------------------------------------------------------------
  String get sampleWatermark =>
      pick('SAMPLE — NOT A REAL QUOTATION', 'نمونہ — یہ اصل کوٹیشن نہیں ہے');

  /// Band printed on a voucher that has not been issued yet (the
  /// builder's local preview) — it must never read as an issued
  /// voucher (Console UX Phase 1, item 17).
  String get previewBandText =>
      pick('PREVIEW — NOT ISSUED', 'پیش نظارہ — یہ واؤچر جاری نہیں ہوا');
  String get preparedBy => pick('PREPARED BY', 'تیار کردہ');
  String get pageContinued => pick('CONTINUED', 'جاری ہے');
  String continuedFooter(String no) => pick(
      'QUOTATION ${no.isEmpty ? '-' : no} · CONTINUED',
      'کوٹیشن ${no.isEmpty ? '-' : no} · جاری ہے');
  String get issuedOnSave =>
      pick('Issued by the MavensFLY system on save', 'تصدیق پر نمبر جاری ہوگا');
  String get subtotal => pick('SUBTOTAL', 'ذیلی مجموعہ');
  String get rate => pick('RATE', 'ریٹ');
  String get scanWhatsapp =>
      pick('SCAN TO CHAT ON WHATSAPP', 'واٹس ایپ پر بات کے لیے اسکین کریں');
  String get whatsappQr => pick('WhatsApp QR', 'واٹس ایپ کیو آر');
  String get labbayk => pick('Labbayk Allahumma Labbayk', 'لبیک اللھم لبیک');
  String get thankYou => pick(
      'Thank you for choosing MavensFLY for your sacred journey.',
      'اپنے مقدس سفر کے لیے میونز فلائی کو منتخب کرنے کا شکریہ۔');
  String get umrahDesk => pick('MavensFLY Umrah Desk', 'میونز فلائی عمرہ ڈیسک');
  String get headerKicker =>
      pick('UMRAH • VISAS • AIR TICKETING • HOTELS', 'عمرہ • ویزے • ہوائی ٹکٹ • ہوٹل');
  String get contactUmrahManager =>
      pick('Umrah Manager', 'عمرہ مینیجر');
  String get contactUmrahSupport =>
      pick('Umrah Support', 'عمرہ سپورٹ');

  /// "Questions? Call or WhatsApp us:" help strip.
  String get helpStrip =>
      pick('Questions? Call or WhatsApp us:', 'کوئی سوال ہو؟ کال یا واٹس ایپ کریں:');

  // ------------------------------------------------------------------
  // Meta strip / customer block
  // ------------------------------------------------------------------
  String get quotationNo => pick('QUOTATION NO.', 'کوٹیشن نمبر');
  String get dateOfIssue => pick('DATE OF ISSUE', 'جاری ہونے کی تاریخ');
  String get validUntil => pick('VALID UNTIL', 'اس تاریخ تک کارآمد');
  String get preparedFor => pick('PREPARED FOR', 'کس کے لیے تیار کیا گیا');
  String get scope => pick('SCOPE', 'دائرہ');
  String get voucherNo => pick('VOUCHER NO.', 'واؤچر نمبر');

  String clientTypeLine(QuotationClientType type) => type == QuotationClientType.b2b
      ? pick('TRAVEL AGENCY', 'ٹریول ایجنسی')
      : pick('DIRECT CLIENT', 'براہِ راست کلائنٹ');

  // ------------------------------------------------------------------
  // Premium theme
  // ------------------------------------------------------------------
  String get journeyEyebrow =>
      pick('YOUR SACRED JOURNEY', 'آپ کا مقدس سفر');
  String get investmentTitle =>
      pick('YOUR TOTAL COST', 'آپ کی کل لاگت');
  String get investmentSummary =>
      pick('Cost breakdown', 'لاگت کی تفصیل');
  String get totalServicesSar =>
      pick('All services (in riyals)', 'تمام سروسز (ریال میں)');
  String roeLine(double roe) => pick(
      'Exchange rate: 1 riyal = PKR ${th.pdfMoney0(roe)}',
      'ایکسچینج ریٹ: 1 ریال = ${th.pdfMoney0(roe)} روپے');
  String get sarServicesInPkr =>
      pick('Riyal-priced services (in rupees)', 'ریال والی سروسز (روپوں میں)');
  String get pkrPricedItems =>
      pick('Rupee-priced items', 'روپے والی اشیاء');
  String get grossTotal => pick('Gross total', 'مجموعی رقم');
  String discountLine(String label) =>
      pick('Discount ($label)', 'رعایت ($label)');
  String get netLockedNote => pick(
      'This price is locked when your booking is confirmed.',
      'بکنگ پکی ہونے پر یہی قیمت حتمی ہوگی۔');
  String get netInvestment =>
      pick('TOTAL YOU PAY', 'کل واجب الادا رقم');
  String get noHiddenCharges => pick(
      'Quoted at face value — no hidden charges.',
      'اس قیمت میں کوئی پوشیدہ چارجز نہیں ہیں۔');
  String get perTraveller =>
      pick('PER TRAVELLER', 'فی مسافر');
  String get perPerson => pick('/ person', 'فی شخص');

  /// Plain-language "what you pay" summary (client-understanding fix).
  String whatYouPay(String net, String advance, String balance) => pick(
      'You pay $net in total — $advance now to confirm, $balance later.',
      'آپ کو کل $net دینے ہیں — بکنگ پکی کرنے کے لیے $advance ابھی، $balance بعد میں۔');

  String get paymentSchedule =>
      pick('PAYMENT SCHEDULE', 'ادائیگی کا شیڈول');
  String get advancePayment =>
      pick('ADVANCE PAYMENT', 'ایڈوانس ادائیگی');
  String get payableToConfirm => pick(
      'pay now to confirm your booking', 'بکنگ پکی کرنے کے لیے ابھی دیں');
  String get balanceDue => pick('BALANCE DUE', 'باقی واجب الادا رقم');
  String get beforeTicketing => pick(
      'pay before ticketing & visa', 'ٹکٹ اور ویزا سے پہلے ادا کریں');
  String get paid => pick('PAID', 'ادا شدہ');
  String get pending => pick('PENDING', 'باقی');
  String get settled => pick('SETTLED', 'مکمل');
  String get due => pick('DUE', 'واجب الادا');

  String get howToPay => pick('HOW TO PAY — 3 SIMPLE STEPS', 'ادائیگی کیسے کریں — 3 آسان مراحل');
  List<String> get howToPaySteps => [
        pick('1. Pay the advance — your booking is confirmed.',
            '1۔ ایڈوانس دیں — آپ کی بکنگ پکی ہو جائے گی۔'),
        pick('2. Pay the balance before ticketing & visa.',
            '2۔ ٹکٹ اور ویزا سے پہلے باقی رقم ادا کریں۔'),
        pick('3. Receive your voucher and travel.',
            '3۔ اپنا واؤچر حاصل کریں اور سفر کریں۔'),
      ];

  String get whatsIncluded =>
      pick("WHAT'S INCLUDED", 'اس پیکج میں شامل ہے');
  String get notIncluded =>
      pick('NOT INCLUDED', 'اس میں شامل نہیں ہے');
  String get termsTitle =>
      pick('TERMS & CONDITIONS', 'شرائط و ضوابط');

  // ------------------------------------------------------------------
  // Simple theme
  // ------------------------------------------------------------------
  String get customerTripDetails =>
      pick('CUSTOMER & TRIP DETAILS', 'کسٹمر اور سفر کی تفصیل');
  String get clientType => pick('Client Type', 'کلائنٹ کی قسم');
  String get customer => pick('Customer', 'کسٹمر');
  String get nationality => pick('Nationality', 'قومیت');
  String get contact => pick('Contact', 'رابطہ نمبر');
  String get whatsapp => pick('WhatsApp', 'واٹس ایپ');
  String get city => pick('City', 'شہر');
  String get adults => pick('Adults', 'بڑے');
  String get children => pick('Children', 'بچے');
  String get infants => pick('Infants', 'شیر خوار');
  String get takeoff => pick('Take-off', 'روانگی کی تاریخ');
  String get ret => pick('Return', 'واپسی کی تاریخ');
  String get tripDays => pick('Trip Days', 'سفر کے دن');
  String get type => pick('Type', 'قسم');
  String get email => pick('Email', 'ای میل');
  String get remarks => pick('Remarks', 'نوٹ');
  String get status => pick('Status', 'حیثیت');
  String get date => pick('Date', 'تاریخ');

  String get priceSummary => pick('PRICE SUMMARY', 'قیمت کی تفصیل');
  String get grossTotalSar => pick('GROSS TOTAL (SAR)', 'مجموعی رقم (ریال)');
  String get roe => pick('Exchange rate', 'ایکسچینج ریٹ');
  String get grossTotalPkr => pick('GROSS TOTAL (PKR)', 'مجموعی رقم (روپے)');
  String get discount => pick('Discount', 'رعایت');
  String get adultPackageRate =>
      pick('Adult package rate', 'فی بڑا پیکج ریٹ');
  String get childPackageRate =>
      pick('Child package rate', 'فی بچہ پیکج ریٹ');
  String get payments => pick('PAYMENTS', 'ادائیگیاں');
  String get method => pick('Method', 'طریقہ');
  String get reference => pick('Reference', 'حوالہ');
  String get amountPkr => pick('Amount (PKR)', 'رقم (روپے)');
  String get totalReceived => pick('Total Received', 'موصول شدہ رقم');
  String get remainingBalance => pick('Remaining Balance', 'باقی رقم');
  String get netTotalPkr => pick('NET TOTAL (PKR)', 'کل واجب الادا رقم (روپے)');
  String sarEquivalent(String sar) =>
      pick('(SAR $sar equivalent)', '($sar ریال کے برابر)');

  /// Plain-language one-liner for the dense simple theme.
  String simplePaySummary(String net, String received, String balance) => pick(
      'Total you pay: $net — received $received, balance $balance.',
      'آپ کو کل $net دینے ہیں — $received موصول، $balance باقی۔');

  String get importantNotes =>
      pick('IMPORTANT NOTES & TERMS', 'اہم ہدایات اور شرائط');
  String get computerGenerated => pick(
      'This is a computer-generated quotation.',
      'یہ کمپیوٹر سے تیار کردہ کوٹیشن ہے۔');

  // ------------------------------------------------------------------
  // Voucher
  // ------------------------------------------------------------------
  String get voucherPriceFreeNote => pick(
      'This is a price-free service voucher — no amounts are shown on it.',
      'یہ بغیر قیمت کا سروس واؤچر ہے — اس پر کوئی رقم درج نہیں۔');

  String voucherScopeLabel(VoucherScope scope) {
    const ur = {
      VoucherScope.full: 'مکمل',
      VoucherScope.hotel: 'ہوٹل',
      VoucherScope.transport: 'ٹرانسپورٹ',
      VoucherScope.ziyarat: 'زیارات',
      VoucherScope.visa: 'ویزا',
      VoucherScope.flight: 'پرواز',
      VoucherScope.tour: 'سیر',
    };
    return pick(scope.label, ur[scope]!);
  }

  /// "FULL VOUCHER" / "مکمل واؤچر" — band title (single reshape, no double).
  String voucherTitle(VoucherScope scope) {
    const ur = {
      VoucherScope.full: 'مکمل واؤچر',
      VoucherScope.hotel: 'ہوٹل واؤچر',
      VoucherScope.transport: 'ٹرانسپورٹ واؤچر',
      VoucherScope.ziyarat: 'زیارات واؤچر',
      VoucherScope.visa: 'ویزا واؤچر',
      VoucherScope.flight: 'پرواز واؤچر',
      VoucherScope.tour: 'سیر واؤچر',
    };
    return pick('${scope.label} VOUCHER', ur[scope]!);
  }

  String get voucherWord => pick('Voucher', 'واؤچر');

  // ------------------------------------------------------------------
  // Section kickers (known values localized; unknown pass through)
  // ------------------------------------------------------------------
  String kicker(String kicker) {
    const map = {
      'ACCOMMODATION': 'رہائش',
      'VISA': 'ویزا',
      'GROUND TRANSPORT': 'زمینی سفر',
      'AIR TRAVEL': 'ہوائی سفر',
      'HOTEL': 'ہوٹل',
      'TRANSPORT': 'ٹرانسپورٹ',
      'FLIGHTS': 'پروازیں',
    };
    final ur = map[kicker.toUpperCase()];
    return ur == null ? kicker : pick(kicker, ur);
  }

  // ------------------------------------------------------------------
  // Data-driven labels
  // ------------------------------------------------------------------
  String paxBadge(int adults, int children, int infants) {
    final parts = <String>[];
    if (adults > 0) parts.add(pick('$adults ADULTS', '$adults بڑے'));
    if (children > 0) parts.add(pick('$children CHILD', '$children بچہ'));
    if (infants > 0) parts.add(pick('$infants INFANT', '$infants شیر خوار'));
    return parts.join(pick(' · ', ' · '));
  }

  String paxLine(int adults, int children, int infants) {
    final a = pick('$adults A', '$adults بڑے');
    final c = pick('$children C', '$children بچے');
    final i = pick('$infants I', '$infants شیر خوار');
    final total = adults + children + infants;
    final t = pick('$total travellers', '$total مسافر');
    return '$a / $c / $i ($t)';
  }

  String statusLabel(QuotationStatus s) {
    switch (s) {
      case QuotationStatus.draft:
        return pick('Draft', 'مسودہ');
      case QuotationStatus.sent:
        return pick('Sent', 'بھیجا گیا');
      case QuotationStatus.followUp:
        return pick('Follow-up', 'پیروی جاری');
      case QuotationStatus.confirmed:
        return pick('Confirmed', 'پکی');
      case QuotationStatus.partiallyPaid:
        return pick('Partially Paid', 'جزوی ادا شدہ');
      case QuotationStatus.fullyPaid:
        return pick('Fully Paid', 'مکمل ادا شدہ');
      case QuotationStatus.paidClosed:
        return pick('Paid Closed', 'ادائیگی مکمل');
      case QuotationStatus.cancelled:
        return pick('Cancelled', 'منسوخ');
      case QuotationStatus.expired:
        return pick('Expired', 'میعاد ختم');
    }
  }

  String discountTypeLabel(DiscountType t) {
    switch (t) {
      case DiscountType.none:
        return pick('None', 'کوئی نہیں');
      case DiscountType.percentage:
        return pick('Percentage', 'فیصد');
      case DiscountType.sarAmount:
        return pick('SAR Amount', 'ریال میں رقم');
      case DiscountType.pkrAmount:
        return pick('PKR Amount', 'روپے میں رقم');
      case DiscountType.roundToTotal:
        return pick('Round To Total', 'مکمل رقم طے');
    }
  }

  // ------------------------------------------------------------------
  // Money & dates (bidi-safe single strings — proven by render proof)
  // ------------------------------------------------------------------
  String moneySar(double v) =>
      pick('SAR ${th.pdfMoney(v)}', '${th.pdfMoney(v)} ریال');
  String moneySar0(double v) =>
      pick('SAR ${th.pdfMoney0(v)}', '${th.pdfMoney0(v)} ریال');
  String moneyPkr(double v) =>
      pick('PKR ${th.pdfMoney0(v)}', '${th.pdfMoney0(v)} روپے');
  String moneyPkr2(double v) =>
      pick('PKR ${th.pdfMoney(v)}', '${th.pdfMoney(v)} روپے');

  static const _urduMonths = [
    'جنوری',
    'فروری',
    'مارچ',
    'اپریل',
    'مئی',
    'جون',
    'جولائی',
    'اگست',
    'ستمبر',
    'اکتوبر',
    'نومبر',
    'دسمبر'
  ];

  String dateFmt(DateTime? d) {
    if (d == null) return '—';
    if (!urdu) return th.pdfDate(d);
    return pick('', '${d.day} ${_urduMonths[d.month - 1]} ${d.year}');
  }

  String dateRange(DateTime? a, DateTime? b) {
    if (a == null || b == null) return '—';
    return '${dateFmt(a)} – ${dateFmt(b)}';
  }

  // ------------------------------------------------------------------
  // Export renderers (core/utils/export/): invoice, statement, package,
  // group ticket, old quotation. Customer-facing documents get full
  // Urdu; internal ones (costing, guidebooks, generic report tables)
  // are English-only — see the dialog's disabled reasons.
  // ------------------------------------------------------------------

  // -- Print-language dialog ------------------------------------------
  String get printLanguageTitle =>
      pick('Print language', 'پرنٹ کی زبان');
  String get printLanguageHint =>
      pick('Choose the language for this document.',
          'اس دستاویز کے لیے زبان منتخب کریں۔');
  String get printLanguageEnglish => 'English';
  String get printLanguageUrdu => pick('Urdu', 'اردو');
  String get dialogCancel => pick('Cancel', 'منسوخ کریں');
  String get englishOnlyInternal => pick(
      'Internal document — English only.',
      'اندرونی دستاویز — صرف انگریزی میں۔');
  String get englishOnlyReport => pick(
      'Report data is English-only.',
      'رپورٹ کا ڈیٹا صرف انگریزی میں ہے۔');
  String get englishOnlyManual => pick(
      'Operational manual — English only.',
      'آپریشنل ہدایات — صرف انگریزی میں۔');

  // -- Invoice / receipt ----------------------------------------------
  String get invoiceTitle => pick('INVOICE', 'انوائس');
  String get receiptTitle => pick('OFFICIAL RECEIPT', 'رسمی رسید');
  String get receivedFrom => pick('RECEIVED FROM', 'موصول از');
  String get billedTo => pick('BILLED TO', 'بل برائے');
  String get agentLabel => pick('AGENT', 'ایجنٹ');
  String get b2bTag => pick('B2B — TRAVEL TRADE', 'بی ٹو بی — ٹریول ٹریڈ');
  String get invDate => pick('Date', 'تاریخ');
  String get invDepartment => pick('Department', 'شعبہ');
  String get invService => pick('Service', 'سروس');
  String get invAgainstInvoice =>
      pick('Against invoice', 'انوائس کے مقابل');
  String get invMethod => pick('Method', 'طریقہ');
  String get invDescription => pick('Description', 'تفصیل');
  String get invQty => pick('Qty', 'تعداد');
  String get invPricePkr => pick('Price (PKR)', 'قیمت (روپے)');
  String get invTotalPkr => pick('Total (PKR)', 'کل (روپے)');
  String get invNotes => pick('Notes', 'نوٹ');
  String get invSubtotal => pick('Subtotal', 'ذیلی مجموعہ');
  String get invDiscount => pick('Discount', 'رعایت');
  String get invServiceCharges => pick('Service charges', 'سروس چارجز');
  String get invTaxFees => pick('Tax & fees', 'ٹیکس و فیس');
  String get invTotal => pick('Total', 'کل رقم');
  String get invAmountReceived =>
      pick('Amount received', 'موصول شدہ رقم');
  String get invPaid => pick('Paid', 'ادا شدہ');
  String get invBalanceDue =>
      pick('Balance due', 'باقی واجب الادا');
  String get invPayBankTransfer =>
      pick('PAYMENT — BANK TRANSFER', 'ادائیگی — بینک ٹرانسفر');
  String get invBank => pick('Bank', 'بینک');
  String get invAccountTitle => pick('Title', 'اکاؤنٹ ٹائٹل');
  String get invIban => pick('IBAN', 'آئی بان');
  String get invTermsTitle =>
      pick('TERMS & CONDITIONS', 'شرائط و ضوابط');
  String get invSignature =>
      pick('Authorized Signature', 'مجاز دستخط');
  String get invReceiptFooter =>
      pick('JazakAllah for your payment.', 'آپ کی ادائیگی کا شکریہ — جزاک اللہ۔');
  String get invInvoiceFooter =>
      pick('This invoice is valid for 7 days.', 'یہ انوائس 7 دن کے لیے کارآمد ہے۔');

  // -- Statement -------------------------------------------------------
  String get agentStatementTitle =>
      pick('AGENT ACCOUNT STATEMENT', 'ایجنٹ اکاؤنٹ اسٹیٹمنٹ');
  String get customerStatementTitle =>
      pick('CUSTOMER ACCOUNT STATEMENT', 'کسٹمر اکاؤنٹ اسٹیٹمنٹ');
  String printedLabel(DateTime d) => pick(
      'printed ${th.pdfDate(d)}',
      'پرنٹ کی تاریخ: ${dateFmt(d)}');
  String get stmtFor => pick('STATEMENT FOR', 'اسٹیٹمنٹ برائے');
  String get stmtPeriod => pick('PERIOD', 'مدت');
  String get stmtOpeningBalance =>
      pick('Opening balance', 'ابتدائی بیلنس');
  String get stmtInvoiced => pick('Invoiced', 'بل کی گئی رقم');
  String get stmtBilled => pick('Billed', 'بل کی گئی رقم');
  String get stmtReceived => pick('Received', 'موصول شدہ');
  String get stmtPaid => pick('Paid', 'ادا شدہ');
  String get stmtClosingBalance =>
      pick('Closing balance', 'اختتامی بیلنس');
  String get stmtVoucher => pick('Voucher', 'واؤچر');
  String get stmtRef => pick('Ref', 'حوالہ');
  String get stmtDetails => pick('Details', 'تفصیل');
  String get stmtDebit => pick('Debit (Rs)', 'ڈیبٹ (روپے)');
  String get stmtCredit => pick('Credit (Rs)', 'کریڈٹ (روپے)');
  String get stmtBalance => pick('Balance (Rs)', 'بیلنس (روپے)');
  String get stmtOpening => pick('Opening', 'ابتدائی');
  String get stmtBroughtForward =>
      pick('Balance brought forward', 'پچھلا بیلنس آگے لایا گیا');
  String stmtTotalsForPeriod(int n) => pick(
      'Totals for period ($n vouchers)',
      'اس مدت کا مجموعہ ($n واؤچر)');
  String get stmtOutstandingByAge =>
      pick('OUTSTANDING BY AGE', 'واجب الادا رقم (مدت کے حساب سے)');
  String get stmtAge030 => pick('0–30 days', '0 تا 30 دن');
  String get stmtAge3160 => pick('31–60 days', '31 تا 60 دن');
  String get stmtAge6190 => pick('61–90 days', '61 تا 90 دن');
  String get stmtAge90p => pick('90+ days', '90 سے زائد دن');
  String get stmtTerms => pick('TERMS', 'شرائط');
  String pageXofY(int p, int n) =>
      pick('Page $p of $n', 'صفحہ $p از $n');

  // -- Package / booking -----------------------------------------------
  String get bookingSummaryTitle =>
      pick('BOOKING SUMMARY', 'بکنگ کی تفصیل');
  String get pkgBookingRef =>
      pick('Booking reference', 'بکنگ حوالہ نمبر');
  String get pkgPackage => pick('Package', 'پیکج');
  String get pkgDuration => pick('Duration', 'مدت');
  String get pkgTravelers => pick('Travelers', 'مسافر');
  String get pkgTravelWindow => pick('Travel window', 'سفر کی مدت');
  String get pkgPaymentMethod =>
      pick('Payment method', 'ادائیگی کا طریقہ');
  String get pkgTotalPayable =>
      pick('Total payable', 'کل واجب الادا رقم');
  String get pkgIndicative => pick('indicative', 'اندازاً');
  String get pkgIncluded =>
      pick('INCLUDED IN THIS PACKAGE', 'اس پیکج میں شامل ہے');
  String get pkgNotIncluded => pick('NOT INCLUDED', 'شامل نہیں ہے');
  String get pkgItinerary => pick('ITINERARY', 'سفر کا پروگرام');
  String get pkgRequiredDocs =>
      pick('REQUIRED DOCUMENTS', 'درکار دستاویزات');
  String get pkgFaq =>
      pick('FREQUENTLY ASKED QUESTIONS', 'اکثر پوچھے گئے سوالات');
  String get pkgMakkahHotel => pick('Makkah hotel', 'مکہ ہوٹل');
  String get pkgMadinahHotel => pick('Madinah hotel', 'مدینہ ہوٹل');
  String get pkgDestination => pick('Destination', 'منزل');
  String get pkgPricePerPerson =>
      pick('Price per person', 'فی شخص قیمت');
  String get pkgVerifyNote => pick(
      'Our team verifies your payment and documents, then confirms on '
      'WhatsApp. Keep this reference for all communication.',
      'ہماری ٹیم آپ کی ادائیگی اور دستاویزات کی تصدیق کر کے واٹس ایپ پر '
      'پکی کرے گی۔ تمام رابطے کے لیے یہ حوالہ نمبر سنبھال کر رکھیں۔');
  String get pkgDefaultTerms => pick(
      'Prices are indicative and confirmed by our team based on travel '
      'dates, hotel availability and group size. Book on our website or '
      'WhatsApp +92 325 7359610.',
      'قیمتیں اندازاً ہیں — ہماری ٹیم سفر کی تاریخوں، ہوٹل کی دستیابی اور '
      'گروپ کے سائز کے حساب سے حتمی کرے گی۔ ہماری ویب سائٹ یا واٹس ایپ '
      '+92 325 7359610 پر بک کریں۔');

  // -- Group ticket ------------------------------------------------------
  String get gtTitle => pick('GROUP FARE', 'گروپ کرایہ');
  String get gtAirline => pick('Airline', 'ایئر لائن');
  String get gtFlight => pick('Flight', 'پرواز');
  String get gtFrom => pick('From', 'روانگی');
  String get gtTo => pick('To', 'آمد');
  String get gtDeparts => pick('Departs', 'روانگی کا وقت');
  String get gtArrives => pick('Arrives', 'آمد کا وقت');
  String get gtBaggage => pick('Baggage', 'سامان');
  String get gtSeatsAvailable =>
      pick('Seats available', 'دستیاب نشستیں');
  String seatsOf(int a, int t) =>
      pick('$a of $t', '$a از $t');
  String get gtStatus => pick('Status', 'حیثیت');
  String get gtPerSeat => pick('PER SEAT', 'فی سیٹ');
  String get gtSeatsNote =>
      pick('Seats are subject to availability.', 'نشستیں دستیابی سے مشروط ہیں۔');

  // -- Old (procurement) quotation -----------------------------------------
  String get oqTitle => pick('QUOTATION', 'کوٹیشن');
  String get oqFlightItinerary =>
      pick('FLIGHT ITINERARY', 'پرواز کا پروگرام');
  String get oqDirect => pick('Direct', 'براہِ راست');
  String oqStops(int n) =>
      pick('$n stop${n == 1 ? '' : 's'}', '$n قیام');
  String get oqDetail => pick('Detail', 'تفصیل');
  String get oqDescription => pick('Description', 'وضاحت');
  String oqTotal(String service) =>
      pick('TOTAL — ${service.toUpperCase()}', 'کل رقم — $service');
  String get oqRequestNo => pick('Request No', 'درخواست نمبر');
  String get oqHotel => pick('Hotel', 'ہوٹل');
  String get oqCheckIn => pick('Check-in', 'آمد کی تاریخ');
  String get oqCheckOut => pick('Check-out', 'روانگی کی تاریخ');
  String get oqNights => pick('Nights', 'راتیں');
  String get oqRooms => pick('Rooms', 'کمرے');
  String get oqGuests => pick('Guests', 'مہمان');
  String get oqRoomType => pick('Room type', 'کمرے کی قسم');
  String get oqMealPlan => pick('Meal plan', 'کھانے کا انتظام');
  String get oqCategory => pick('Category', 'درجہ');
  String oqStars(int n) => pick('$n-star', '$n اسٹار');
  String get oqDistance => pick('Distance', 'فاصلہ');
  String get oqTravelDate => pick('Travel date', 'سفر کی تاریخ');
  String get oqTravellers => pick('Travellers', 'مسافر');
  String oqAdults(int n) =>
      pick('$n adult${n == 1 ? '' : 's'}', '$n بڑے');
  String oqChildren(int n) =>
      pick('$n child${n == 1 ? '' : 'ren'}', '$n بچے');
  String get oqValid => pick('Valid', 'کارآمد');
  String get oqServiceTransport => pick('Transport', 'ٹرانسپورٹ');
  String get oqServiceFlight => pick('Air Tickets', 'ہوائی ٹکٹ');
  String get oqServiceGroupTicket => pick('Group Tickets', 'گروپ ٹکٹ');
  String get oqServiceHotel => pick('Hotel Reservation', 'ہوٹل بکنگ');
  String get oqStatusQuoted => pick('QUOTED', 'کوٹیشن جاری');
  String get oqStatusConfirmed => pick('CONFIRMED', 'پکی');
  String get oqStatusPending => pick('PENDING', 'زیر التواء');
  String get oqStatusCancelled => pick('CANCELLED', 'منسوخ');
  String get oqDefaultTerms => pick(
      'This quotation is indicative until confirmed in writing and is '
      'subject to availability at the time of booking. No payment is due '
      'until MavensFly confirms your booking in writing.',
      'یہ کوٹیشن تحریری تصدیق تک اندازاً ہے اور بکنگ کے وقت دستیابی سے '
      'مشروط ہے۔ میونز فلائی کی تحریری تصدیق سے پہلے کوئی ادائیگی واجب نہیں۔');
  String get oqFooter => pick(
      'Reply on WhatsApp to confirm — we hold nothing without your word.',
      'تصدیق کے لیے واٹس ایپ پر جواب دیں — آپ کی ہاں کے بغیر کچھ پکا نہیں ہوتا۔');
}
