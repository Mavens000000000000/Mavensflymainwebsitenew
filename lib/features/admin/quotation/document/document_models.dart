/// Shared document data model for the MavensFLY quotation documents.
///
/// One model feeds ALL documents: quotation (premium/simple theme),
/// voucher (PRICE-FREE by construction), invoice/receipt (payments-based).
/// Field vocabulary mirrors the live Google Sheets "MavensFLY Quotation &
/// Booking System" v3.6.0 and the two real sample PDFs (see
/// `PDF-THEMES.md`) — no invented fields.
///
/// Numbering (`MFLY-<TYPE>-<YEAR>-<NNNN>`, `MFLY-BKG-…`, `MFLY-VCH-…`) is
/// issued ONLY by the deployed Apps Script web app under its script lock.
/// This model carries numbers for DISPLAY after the web app returns them;
/// it never allocates one.
library;

import '../admin_quotation_models.dart';

/// The proforma theme. Mirrors the two real sample PDFs:
/// - [premium]: 4-page navy+gold magazine layout (MFLY-UMR-2026-0312 sample)
/// - [simple]: 1-page dense table layout (MFLY-UMR-2026-0287 sample)
enum DocumentTheme {
  premium('premium', 'Premium'),
  simple('simple', 'Simple');

  const DocumentTheme(this.code, this.label);

  /// Wire code sent to the web app / stored in settings. Unknown codes
  /// fall back to the default ([premium]) — never throw on bad data.
  final String code;
  final String label;

  static DocumentTheme fromCode(String? code) {
    for (final t in DocumentTheme.values) {
      if (t.code == code) return t;
    }
    return DocumentTheme.premium;
  }
}

/// The document language. Mirrors [DocumentTheme]: per-quotation, default
/// [english]. Urdu renders with full Arabic-script shaping (see
/// `document_strings.dart` for the proven pipeline) and RTL layout.
enum DocumentLanguage {
  english('en', 'English'),
  urdu('ur', 'Urdu');

  const DocumentLanguage(this.code, this.label);

  /// Wire code sent to the web app / stored per quotation. Unknown codes
  /// fall back to the default ([english]) — never throw on bad data.
  final String code;
  final String label;

  static DocumentLanguage fromCode(String? code) {
    for (final l in DocumentLanguage.values) {
      if (l.code == code) return l;
    }
    return DocumentLanguage.english;
  }
}

/// Backend document settings. `documentTheme` is ADMIN-ONLY (staff never
/// see this setting); default is [DocumentTheme.premium].
///
/// Persistence: this is a plain value object. The backend persists it with
/// its admin settings store (the same store that holds company profile,
/// terms and numbering config); the store interface is injected by the
/// app — this file defines the shape, not the storage backend.
class DocumentSettings {
  const DocumentSettings({
    this.documentTheme = DocumentTheme.premium,
  });

  /// Default proforma theme for all new documents. Admin-only.
  final DocumentTheme documentTheme;

  DocumentSettings copyWith({DocumentTheme? documentTheme}) =>
      DocumentSettings(documentTheme: documentTheme ?? this.documentTheme);

  Map<String, Object?> toJson() => {'documentTheme': documentTheme.code};

  factory DocumentSettings.fromJson(Map<String, Object?> json) =>
      DocumentSettings(
          documentTheme: DocumentTheme.fromCode(json['documentTheme'] as String?));
}

/// Company profile printed on every document — fields from SYSTEM/COMPANY
/// SETTINGS in the study (never invented).
class DocumentCompany {
  const DocumentCompany({
    this.name = 'MavensFLY Travel & Tours',
    this.tagline = 'Umrah • Visas • Air Ticketing • Hotels',
    this.address = 'Lahore, Pakistan',
    this.managerPhone = '03115166057',
    this.supportPhone = '03700752804',
    this.email = 'mavensflytravelandtours@gmail.com',
    this.website = 'www.mavensflytravel.com',
    this.logoAsset = 'assets/images/mavensfly_logo.png',
    this.paymentNote = 'Payments: bank transfer / JazzCash / EasyPaisa '
        '(account details shared on request). Booking is confirmed only '
        'after advance payment is received.',
  });

  final String name;
  final String tagline;
  final String address;
  final String managerPhone;
  final String supportPhone;
  final String email;
  final String website;

  /// Bundled logo asset path used by the local renderer. The live web app
  /// uses its own logo URL from SYSTEM SETTINGS — same artwork, different
  /// storage.
  final String logoAsset;
  final String paymentNote;
}

/// One display row in a document service section. Amounts are optional so
/// the SAME row shape feeds the price-free voucher (amounts absent).
class DocumentLine {
  const DocumentLine({
    required this.title,
    this.subtitle = '',
    this.detail = '',
    this.columns = const <String>[],
    this.amountSar,
    this.rateLabel = '',
    this.amountNote = '',
    this.facts = const <(String, String)>[],
    this.cardNote,
  });

  /// The line under a card's heading; the facts already carry the dates.
  final String? cardNote;

  /// Labelled facts for the card layout (CHECK-IN → 10 Feb 2027 …).
  final List<(String, String)> facts;

  /// Primary label (hotel name, service name, visa type…).
  final String title;

  /// Secondary line (stars + dates, route, category…).
  final String subtitle;

  /// Extra detail line (vehicle info, flight times…).
  final String detail;

  /// Column values in the section's column order (room, nights, qty…).
  final List<String> columns;

  /// Line amount in SAR. NULL = price-free rendering (vouchers).
  final double? amountSar;

  /// Rate display (e.g. "SAR 450" or "PKR 115,000 @ 76.00").
  final String rateLabel;

  /// Small note under the amount: for a line priced in rupees its rupees
  /// ("PKR 230,000"), the amount itself being in riyals.
  final String amountNote;
}

/// One document section (01 Accommodation, 02 Visa, …). `number` drives the
/// premium theme's numbered markers; the simple theme ignores it.
class DocumentSection {
  const DocumentSection({
    required this.number,
    required this.kicker,
    required this.title,
    required this.columns,
    required this.lines,
    this.subtotalSar,
    this.subtotalLabel = '',
    this.footnotes = const <String>[],
    this.layout = 'table',
    this.highlights = const <String>[],
    this.roomsDiffer = false,
  });

  /// True on the hotels of a group that sleeps in rooms of different sizes
  /// on one night (roomsDifferInSize): what one person pays is an average.
  final bool roomsDiffer;

  /// 'table', 'cards' (one card a line) or 'flightCards' (the sector
  /// leads). Cards are drawn for up to three lines; more fall back to
  /// the table, which is the denser of the two.
  final String layout;

  /// Short chips above the lines (MAKKAH · 5 NIGHTS, 20 SEATS …).
  final List<String> highlights;

  /// '01', '02', … — a genuine sequence of the quotation's own sections.
  final String number;

  /// Letterspaced eyebrow (e.g. 'ACCOMMODATION', 'VISA').
  final String kicker;
  final String title;

  /// Column headers for the section table.
  final List<String> columns;
  final List<DocumentLine> lines;

  /// Section subtotal in SAR. NULL = no subtotal row (vouchers).
  final double? subtotalSar;
  final String subtotalLabel;
  final List<String> footnotes;
}

/// Price summary block — the study's pricing grammar, display-ready.
/// All derivations match `QuotationPricing` semantics (SAR calculation
/// currency, per-quotation ROE, discount types).
class DocumentPriceSummary {
  const DocumentPriceSummary({
    this.sectionSubtotalsSar = const <String, double>{},
    this.roe = QuotationPricing.defaultRoe,
    this.pkrItems = 0,
    this.discountType = DiscountType.none,
    this.discountValue,
    this.adultRatePkr,
    this.adultRateSar,
    this.adultCount = 0,
    this.childRatePkr,
    this.childRateSar,
    this.childCount = 0,
    this.payments = const <QuotationPayment>[],
  });

  /// Subtotal per section key ('hotels','visa','transport','other') in SAR.
  final Map<String, double> sectionSubtotalsSar;
  final double roe;
  final double pkrItems;
  final DiscountType discountType;

  /// The discount value as typed, or null while BLANK — blank applies
  /// no discount (sheet `discBlank` guard, V-19 D1; see
  /// [QuotationPricing.discountValue]).
  final double? discountValue;

  /// Per-person package rates shown on the simple theme.
  final double? adultRatePkr;
  final double? adultRateSar;
  final int adultCount;
  final double? childRatePkr;
  final double? childRateSar;
  final int childCount;

  final List<QuotationPayment> payments;

  double get grossTotalSar =>
      sectionSubtotalsSar.values.fold(0, (a, b) => a + b);
  double get sarInPkr => grossTotalSar * roe;
  double get grossTotalPkr => sarInPkr + pkrItems;

  /// The discount exactly as the typed value computes it, BEFORE
  /// the M3 bound below. The formula itself is unchanged.
  double get _rawDiscountPkr {
    final dv = discountValue;
    if (dv == null) return 0; // blank value → no discount (sheet discBlank)
    switch (discountType) {
      case DiscountType.none:
        return 0;
      case DiscountType.percentage:
        return grossTotalPkr * dv / 100;
      case DiscountType.sarAmount:
        return dv * roe;
      case DiscountType.pkrAmount:
        return dv;
      case DiscountType.roundToTotal:
        return grossTotalPkr - dv;
    }
  }

  /// M3 clamp (2026-12-06), mirroring QuotationPricing: a BOUND,
  /// not a formula change. The discount never exceeds the gross
  /// and never goes negative, so the printed NET can never go
  /// below Rs 0. Currently-valid discounts are untouched.
  double get discountPkr {
    final raw = _rawDiscountPkr;
    final gross = grossTotalPkr;
    final cap = gross < 0 ? 0.0 : gross;
    if (raw < 0) return 0;
    if (raw > cap) return cap;
    return raw;
  }

  double get netTotalPkr => grossTotalPkr - discountPkr;
  double get netTotalSar => roe == 0 ? 0 : netTotalPkr / roe;
  double get totalReceivedPkr =>
      payments.fold(0, (a, p) => a + p.amountPkr);
  double get remainingPkr => netTotalPkr - totalReceivedPkr;
}

/// The full quotation document. Built from the builder state at render
/// time; a saved quotation freezes rates + ROE (snapshot semantics).
class QuotationDocument {
  const QuotationDocument({
    required this.theme,
    this.language = DocumentLanguage.english,
    required this.company,
    this.isSample = false,
    this.quotationNo = '',
    this.clientType = QuotationClientType.b2c,
    this.status = QuotationStatus.draft,
    this.documentTitle = 'UMRAH PACKAGE QUOTATION',
    this.customer = '',
    this.contact = '',
    this.whatsapp = '',
    this.email = '',
    this.nationality = '',
    this.city = '',
    this.adults = 0,
    this.children = 0,
    this.infants = 0,
    this.takeOff,
    this.returnDate,
    this.preparedBy = '',
    this.generatedDate,
    this.validUntil,
    this.remarks = '',
    this.agentOrAgency = '',
    this.agentCode = '',
    this.quotationType = QuotationType.umrahFullPackage,
    this.sections = const <DocumentSection>[],
    this.pricing = const DocumentPriceSummary(),
    this.byAge = const [],
    this.perPersonCount,
    this.terms = const <String>[],
    this.included = const <String>[],
    this.excluded = const <String>[],
    this.journeyTitle = '',
    this.journeyRoute = '',
  });

  final DocumentTheme theme;

  /// QA-08: the travellers a "per person" figure is shared over, when
  /// the wiring knows it (infants nobody charges are not counted);
  /// null reads as every traveller ([totalPax]).
  final int? perPersonCount;

  /// Per-quotation language (English default). Mirrors [DocumentTheme].
  final DocumentLanguage language;
  final DocumentCompany company;

  /// D-09: true for the Phase 6 sample documents (and for previews of
  /// unsaved drafts) — the renderers print the navy "SAMPLE — NOT A
  /// REAL QUOTATION" banner on every page. False for a saved, numbered
  /// quotation: the Drive PDF is the real document and carries no
  /// banner. A stored PDF is never a sample.
  final bool isSample;

  /// Empty until the web app issues it — renderers print
  /// "Issued on save by the web app" for samples without a number.
  final String quotationNo;
  final QuotationClientType clientType;
  final QuotationStatus status;
  final String documentTitle;

  final String customer;
  final String contact;
  final String whatsapp;
  final String email;
  final String nationality;
  final String city;
  final int adults;
  final int children;
  final int infants;
  final DateTime? takeOff;
  final DateTime? returnDate;
  final String preparedBy;
  final DateTime? generatedDate;
  final DateTime? validUntil;
  final String remarks;
  final String agentOrAgency;
  final String agentCode;
  final QuotationType quotationType;

  final List<DocumentSection> sections;
  final DocumentPriceSummary pricing;

  /// The prices charged by age, when adults, children and infants pay
  /// different rates: printed each with its own rate and subtotal,
  /// never as the total divided equally.
  final List<AgePrice> byAge;

  /// The 6 terms + payment note (company settings).
  final List<String> terms;
  final List<String> included;
  final List<String> excluded;

  /// Premium theme journey hero lines.
  final String journeyTitle;
  final String journeyRoute;

  int get totalPax => adults + children + infants;
  int? get tripDays => takeOff != null && returnDate != null
      ? calendarDaysBetween(takeOff!, returnDate!)
      : null;

  /// True when the group sleeps in rooms of different sizes on one night:
  /// a "per person" figure is then an average.
  bool get roomsDiffer => sections.any((s) => s.roomsDiffer);

  /// Builds a display document from builder models. Pure mapping — no
  /// pricing invented here; subtotals come from the pricing passed in.
  factory QuotationDocument.fromBuilder({
    required DocumentTheme theme,
    DocumentLanguage language = DocumentLanguage.english,
    required DocumentCompany company,
    required QuotationType type,
    required QuotationHeader header,
    required DocumentPriceSummary pricing,
    required List<DocumentSection> sections,
    required List<String> terms,
    List<AgePrice> byAge = const [],
    int? perPersonCount,
    List<String> included = const <String>[],
    List<String> excluded = const <String>[],
    String journeyTitle = '',
    String journeyRoute = '',
  }) {
    return QuotationDocument(
      theme: theme,
      language: language,
      company: company,
      // D-09: a draft with no number yet is a sample preview (banner
      // on); a saved quotation's number makes it the real document
      // (banner off). The adapter stamps the saved number in before
      // building, so a stored PDF is never a sample.
      isSample: header.quotationNo.isEmpty,
      quotationNo: header.quotationNo,
      clientType: header.clientType,
      status: header.status,
      documentTitle: header.documentTitle.isEmpty
          ? '${type.label.toUpperCase()} QUOTATION'
          : header.documentTitle,
      customer: header.customer,
      contact: header.contact,
      whatsapp: header.whatsapp,
      email: header.email,
      nationality: header.nationality,
      city: header.city,
      adults: header.adults,
      children: header.children,
      infants: header.infants,
      takeOff: header.takeOff,
      returnDate: header.returnDate,
      preparedBy: header.preparedBy,
      generatedDate: DateTime.now(),
      validUntil: header.validUntil,
      remarks: header.remarks,
      agentOrAgency: header.agentOrAgency,
      agentCode: header.agentCode,
      quotationType: type,
      sections: sections,
      pricing: pricing,
      byAge: byAge,
      perPersonCount: perPersonCount,
      terms: terms,
      included: included,
      excluded: excluded,
      journeyTitle: journeyTitle,
      journeyRoute: journeyRoute,
    );
  }
}

/// Voucher document — PRICE-FREE BY CONSTRUCTION.
///
/// [VoucherDocument.issue] throws if ANY amount is present in the sections
/// (mirrors the existing guard: the web app refuses amounts before a
/// voucher number is issued). Renderers additionally never print an amount
/// column for vouchers.
class VoucherDocument {
  const VoucherDocument._({
    required this.theme,
    this.language = DocumentLanguage.english,
    required this.company,
    required this.voucherNo,
    required this.scope,
    required this.customer,
    required this.adults,
    required this.children,
    required this.infants,
    this.takeOff,
    this.returnDate,
    required this.preparedBy,
    this.generatedDate,
    required this.sections,
    this.isPreview = false,
    this.isSample = false,
  });

  final DocumentTheme theme;

  /// Per-voucher language (English default). Mirrors [DocumentTheme].
  final DocumentLanguage language;
  final DocumentCompany company;
  final String voucherNo;
  final VoucherScope scope;
  final String customer;
  final int adults;
  final int children;
  final int infants;
  final DateTime? takeOff;
  final DateTime? returnDate;
  final String preparedBy;
  final DateTime? generatedDate;
  final List<DocumentSection> sections;

  /// True when this voucher has NOT been issued — the builder's local
  /// preview before a real number exists. Renderers print a
  /// "PREVIEW — NOT ISSUED" band so a preview can never be mistaken
  /// for an issued voucher (Console UX Phase 1, item 17). A voucher
  /// with no number is a preview by construction (see [issue]).
  final bool isPreview;

  /// True for the sample documents only, whose pages say that they are
  /// samples. A voucher that was issued carries no band at all: it is the
  /// paper the hotel and the driver are shown.
  final bool isSample;

  int get totalPax => adults + children + infants;

  /// Issues a voucher view-model. Throws [StateError] if any section or
  /// line carries an amount — vouchers cannot carry prices, enforced in
  /// code (same rule as the live web app).
  factory VoucherDocument.issue({
    required DocumentTheme theme,
    DocumentLanguage language = DocumentLanguage.english,
    required DocumentCompany company,
    required String voucherNo,
    required VoucherScope scope,
    required String customer,
    required int adults,
    required int children,
    required int infants,
    DateTime? takeOff,
    DateTime? returnDate,
    required String preparedBy,
    DateTime? generatedDate,
    required List<DocumentSection> sections,
    bool isPreview = false,
    bool isSample = false,
  }) {
    for (final s in sections) {
      if (s.subtotalSar != null) {
        throw StateError(
            'Voucher refused: section "${s.title}" carries a subtotal.');
      }
      for (final l in s.lines) {
        if (l.amountSar != null) {
          throw StateError(
              'Voucher refused: line "${l.title}" carries an amount.');
        }
      }
    }
    return VoucherDocument._(
      theme: theme,
      language: language,
      company: company,
      voucherNo: voucherNo,
      scope: scope,
      customer: customer,
      adults: adults,
      children: children,
      infants: infants,
      takeOff: takeOff,
      returnDate: returnDate,
      preparedBy: preparedBy,
      generatedDate: generatedDate ?? DateTime.now(),
      sections: sections,
      // A numberless voucher cannot be an issued voucher — it is a
      // preview whatever the caller says.
      isPreview: isPreview || voucherNo.trim().isEmpty,
      isSample: isSample,
    );
  }
}

/// Receipt document — payments-based. Shows what was received against a
/// quotation; never re-prices anything.
class ReceiptDocument {
  const ReceiptDocument({
    required this.theme,
    this.language = DocumentLanguage.english,
    required this.company,
    this.quotationNo = '',
    this.customer = '',
    this.preparedBy = '',
    this.generatedDate,
    this.payments = const <QuotationPayment>[],
    this.netTotalPkr = 0,
  });

  final DocumentTheme theme;

  /// Per-receipt language (English default). Mirrors [DocumentTheme].
  final DocumentLanguage language;
  final DocumentCompany company;
  final String quotationNo;
  final String customer;
  final String preparedBy;
  final DateTime? generatedDate;
  final List<QuotationPayment> payments;
  final double netTotalPkr;

  double get totalReceivedPkr =>
      payments.fold(0, (a, p) => a + p.amountPkr);
  double get remainingPkr => netTotalPkr - totalReceivedPkr;
}


/// One age group's price on a quotation: how many, the rate each, and
/// what they come to together.
class AgePrice {
  const AgePrice(this.label, this.qty, this.subtotalPkr,
      {this.parts = const []});
  final String label;

  /// The people in the group: its largest line.
  final int qty;
  final double subtotalPkr;

  /// QA-11: (people, rupees per head) for each set of lines covering
  /// that many people of the group, largest first. One part when every
  /// line covers the whole group. Empty for a group not charged.
  final List<(int, double)> parts;

  double get ratePkr => qty == 0 ? 0 : subtotalPkr / qty;

  /// QA-08: a group listed by age that pays nothing (a free infant).
  bool get isFree => subtotalPkr <= 0;

  /// True when every person in the group pays the same: one rate.
  bool get uniform =>
      parts.isEmpty || (parts.length == 1 && parts.first.$1 == qty);

  /// The line the document prints, adding up to [subtotalPkr]. [money]
  /// formats a whole-rupee figure ("150,000"), as the document prints
  /// its amounts; [cents], when given, a figure to the paisa
  /// ("23,668.50").
  ///
  /// QR-5 (the QA-12 rule, as on the invoice): "n × PKR rate" is
  /// printed only when it multiplies out exactly to the subtotal
  /// printed. A riyal rate at a fractional ROE often does not (3 × SAR
  /// 485 at 76.35 is PKR 111,089.25, so "3 × PKR 37,030" would be
  /// 111,090): the line then says what the group comes to in all and
  /// about how much each.
  String describe(String Function(double) money,
      {String Function(double)? cents}) {
    if (isFree) return '$label: $qty, not charged';
    final steps = uniform ? [(qty, ratePkr)] : parts;
    // A rate printed exactly: in whole rupees, or to the paisa.
    String? exact(double r) {
      if ((r - r.roundToDouble()).abs() < 0.005) {
        return money(r.roundToDouble());
      }
      final paisa = r * 100;
      if (cents != null && (paisa - paisa.roundToDouble()).abs() < 0.0005) {
        return cents(paisa.roundToDouble() / 100);
      }
      return null;
    }

    final shown = [for (final (_, r) in steps) exact(r)];
    final printed = subtotalPkr.roundToDouble();
    var product = 0.0;
    for (final (n, r) in steps) {
      product += n * ((r * 100).roundToDouble() / 100);
    }
    if ((subtotalPkr - printed).abs() < 0.005 &&
        shown.every((s) => s != null) &&
        (product - printed).abs() < 0.005) {
      final sum = [
        for (var i = 0; i < steps.length; i++)
          '${steps[i].$1} × PKR ${shown[i]}',
      ].join(' + ');
      return '$label: $sum = PKR ${money(subtotalPkr)}';
    }
    if (steps.length == 1) {
      return '$label: $qty, PKR ${money(subtotalPkr)} in all '
          '(about PKR ${money(ratePkr)} each)';
    }
    // A part is said exactly when it comes to whole rupees itself.
    bool wholePart(int i) {
      final (n, r) = steps[i];
      final v = n * ((r * 100).roundToDouble() / 100);
      return shown[i] != null && (v - v.roundToDouble()).abs() < 0.005;
    }

    final each = [
      for (var i = 0; i < steps.length; i++)
        wholePart(i)
            ? '${steps[i].$1} at PKR ${shown[i]} each'
            : '${steps[i].$1} at about PKR ${money(steps[i].$2)} each',
    ].join(', ');
    return '$label: PKR ${money(subtotalPkr)} in all ($each)';
  }
}
