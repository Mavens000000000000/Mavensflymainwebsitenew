/// Wires builder state → document models. The missing link the audit found.
///
/// The quotation builder (`admin_quotation_builder.dart`) collects hotels,
/// visas, transport, services, payments, remarks and agent fields in its
/// own line models (`HotelLine`, `VisaLine`, `TransportLine`,
/// `ServiceLine`). Before this file, NOTHING converted those lines into
/// `DocumentSection`s — `QuotationDocument.fromBuilder` was never called
/// and the Export PDF button was a no-op.
///
/// This file is pure mapping: no pricing invented, no numbers allocated.
/// Line totals follow the study's pricing grammar:
/// - SAR is the calculation currency; PKR lines convert at the
///   quotation's own ROE (same as the live web app).
/// - Hotel: rate × rooms × nights (perRoom), rate × pax × nights for
///   EVERY other basis (perPerson/perAdult/perChild/perInfant/perNight/
///   perVehicle/…) — the sheet engine's rule (V-19 D2: `perRoom ?
///   rooms × nights : pax × nights`); extra beds add
///   bedRate × beds × nights.
/// - Visa: rate × pax. Transport/Service: rate × qty (currency-aware).
/// - A line with a BLANK name (hotel / visa type / service) contributes
///   nothing — the sheet excludes it from totals (V-19 D6).
///
/// Anything the builder collects that has no PDF representation is
/// documented in [unmappedBuilderFields], not silently dropped.
library;

import '../../../../data/models/rate_table.dart' show formatRateShort;
import 'document_models.dart';
import '../admin_quotation_models.dart';

/// Builder fields with no PDF representation (documented, not dropped).
///
/// - `HotelLine.basis` beyond the priced quantity is shown in the rate
///   label; the shared-cost-allocation split (study §49) is a per-person
///   breakdown the proforma does not render — the line total is shown.
/// - `TransportLine.category` / `ServiceLine.category` are internal
///   groupings; the PDF shows service + route instead.
/// - `QuotationHeader.documentTitle` IS mapped (falls back to
///   "`<TYPE>` QUOTATION" when empty — see fromBuilder).
const List<String> unmappedBuilderFields = [
  'HotelLine.basis (beyond rate label; shared-cost split not rendered)',
  'TransportLine.category / ServiceLine.category (internal grouping)',
];

String _fmt(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);

String _date(DateTime? d) => d == null
    ? ''
    : '${d.day.toString().padLeft(2, '0')} '
          '${_months[d.month - 1]} ${d.year}';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// SAR total for one hotel line (see library docs for the formula).
/// V-19 D2: qty = Per Room ? rooms × nights : pax × nights for EVERY
/// basis (the sheet's `computeQuotation_`); the old perNight ×rooms
/// special case made the wizard PDF disagree with the central DB.
/// V-19 D6: a blank hotel name excludes the line (extra beds too —
/// the sheet gates its extra-bed line on the same name check).
double hotelLineTotalSar(HotelLine h) {
  if (h.hotel.trim().isEmpty) return 0;
  final nights = h.nights ?? 0;
  final qty = h.basis == RateBasis.perRoom
      ? h.rooms * nights
      : h.pax * nights;
  return h.rateSar * qty + h.extraBeds * h.extraBedRatePerNightSar * nights;
}

/// SAR total for one visa line. Blank visa type → excluded (V-19 D6).
double visaLineTotalSar(VisaLine v) =>
    v.visaType.trim().isEmpty ? 0 : v.rateSar * v.pax;

/// Total for a transport/service line in its own currency. Blank
/// service name → excluded (V-19 D6).
double lineTotal(TransportLine l) => l.service.trim().isEmpty ? 0 : l.rate * l.qty;
double serviceLineTotal(ServiceLine l) =>
    l.service.trim().isEmpty ? 0 : l.rate * l.qty;

bool _isPkr(String currency) => currency.trim().toUpperCase() == 'PKR';

/// A line's currency as every step-1 reader reads it (design 2.2): an
/// old `usd` line is a USD line.
String _code(String currency) => currency.trim().toUpperCase();

/// The ROE a transport or service line converts at on its own, or null
/// when it is counted on the riyal side (design 2.3): only USD and AED,
/// and only with an ROE above 0 for that code. A dollar or dirham line
/// without one is priced exactly as before, as riyals.
double? _ownRoe(String currency, Map<String, double> currencyRoe) {
  final c = _code(currency);
  if (!kOwnRoeCurrencies.contains(c)) return null;
  final r = currencyRoe[c];
  return r != null && r > 0 ? r : null;
}

/// Whole rupees, grouped: 140000 -> "140,000".
String _wholeGrouped(double v) {
  final n = v.round();
  final digits = n.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return n < 0 ? '-$buf' : '$buf';
}

/// The riyal side and the foreign part of the transport and service
/// lines (design 2.3). PKR lines go to riyals at the riyal ROE, as
/// before; a USD or AED line with an ROE of its own goes to
/// [others] (USD then AED); any other line is riyals, as before. The
/// riyal sums add the same lines in the same order as before, so a
/// riyal and rupee quotation keeps every figure bit for bit.
({
  double transportSub,
  double otherSub,
  List<CurrencySubtotal> others,
}) _routeLines({
  required List<TransportLine> transport,
  required List<ServiceLine> services,
  required double roe,
  required Map<String, double> currencyRoe,
}) {
  final foreign = <String, double>{};
  double transportSub = 0;
  for (final t in transport) {
    final total = lineTotal(t);
    if (_ownRoe(t.currency, currencyRoe) != null) {
      final c = _code(t.currency);
      foreign[c] = (foreign[c] ?? 0) + total;
      continue;
    }
    transportSub += _isPkr(t.currency) ? (roe == 0 ? 0 : total / roe) : total;
  }
  double otherSub = 0;
  for (final s in services) {
    final total = serviceLineTotal(s);
    if (_ownRoe(s.currency, currencyRoe) != null) {
      final c = _code(s.currency);
      foreign[c] = (foreign[c] ?? 0) + total;
      continue;
    }
    otherSub += _isPkr(s.currency) ? (roe == 0 ? 0 : total / roe) : total;
  }
  return (
    transportSub: transportSub,
    otherSub: otherSub,
    others: [
      for (final c in kOwnRoeCurrencies)
        if ((foreign[c] ?? 0) != 0)
          CurrencySubtotal(
              code: c, subtotal: foreign[c]!, roe: currencyRoe[c]!),
    ],
  );
}

/// The codes outside SAR and PKR that the quotation's named transport
/// and service lines use (design 2.3), codes normalised: USD, AED, then
/// any other A-Z. A line with a blank name is left out, as it is from
/// the totals (V-19 D6).
List<String> foreignCurrenciesInUse({
  required List<TransportLine> transport,
  required List<ServiceLine> services,
}) {
  final codes = <String>{};
  void add(String name, String currency) {
    if (name.trim().isEmpty) return;
    final c = _code(currency);
    if (c.isEmpty || c == 'SAR' || c == 'PKR') return;
    codes.add(c);
  }

  for (final t in transport) {
    add(t.service, t.currency);
  }
  for (final s in services) {
    add(s.service, s.currency);
  }
  final others = [
    for (final c in codes)
      if (!kOwnRoeCurrencies.contains(c)) c,
  ]..sort();
  return [
    for (final c in kOwnRoeCurrencies)
      if (codes.contains(c)) c,
    ...others,
  ];
}

/// The dollar and dirham codes in use that have no ROE above 0 in
/// [currencyRoe]: their lines are counted as riyals (design 2.3, 2.7).
List<String> currenciesWithoutRoe({
  required List<TransportLine> transport,
  required List<ServiceLine> services,
  required Map<String, double> currencyRoe,
}) =>
    [
      for (final c in foreignCurrenciesInUse(
          transport: transport, services: services))
        if (kOwnRoeCurrencies.contains(c) && !((currencyRoe[c] ?? 0) > 0)) c,
    ];

/// The "Riyal services" figure (design 2.3, 2.8): hotels, visas and the
/// riyal transport and service lines (with an old dollar or dirham line
/// that has no ROE, counted as riyals), without the rupee lines and
/// without the lines that convert at an ROE of their own.
double riyalLinesSubtotal({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
  Map<String, double> currencyRoe = const {},
}) {
  var sub = hotels.fold(0.0, (a, h) => a + hotelLineTotalSar(h)) +
      visas.fold(0.0, (a, v) => a + visaLineTotalSar(v));
  for (final t in transport) {
    if (_isPkr(t.currency) || _ownRoe(t.currency, currencyRoe) != null) {
      continue;
    }
    sub += lineTotal(t);
  }
  for (final s in services) {
    if (_isPkr(s.currency) || _ownRoe(s.currency, currencyRoe) != null) {
      continue;
    }
    sub += serviceLineTotal(s);
  }
  return sub;
}

/// Phase 1 (wizard wiring) — a line counts as PRICED only when its
/// computed total is above zero. A blank line (rate 0, qty 0, no nights)
/// totals 0 and must NOT satisfy the "at least one priced line"
/// readiness check (audit §2 F12).
bool hotelLineIsPriced(HotelLine h) => hotelLineTotalSar(h) > 0;
bool visaLineIsPriced(VisaLine v) => visaLineTotalSar(v) > 0;
bool transportLineIsPriced(TransportLine l) => lineTotal(l) > 0;
bool serviceLineIsPriced(ServiceLine l) => serviceLineTotal(l) > 0;

/// H1 (2026-12-06): true when BOTH stay dates are set and check-out
/// is not after check-in (reversed or same-day). Compared on the
/// raw dates, not on [HotelLine.nights] — nights now clamps a
/// reversed span to 0, which is indistinguishable from a same-day
/// stay. A line missing either date is NOT invalid here (it simply
/// prices 0, as before). The builder blocks Save while any hotel
/// line is invalid; the step rail mirrors it. Pricing is untouched.
bool hotelLineDatesInvalid(HotelLine h) {
  final inDate = h.checkIn;
  final outDate = h.checkOut;
  if (inDate == null || outDate == null) return false;
  return !outDate.isAfter(inDate);
}

/// Live on-screen pricing: the same line-total functions the PDF path
/// uses, applied to the builder's current lines. The old builder kept an
/// all-zero [QuotationPricing] on screen, so the summary always read
/// PKR 0 (audit §2 F5). PKR transport/service lines convert to SAR at
/// ROE, matching [buildQuotationPricing].
///
/// Multi-currency step 1 (design 2.3): [currencyRoe] holds the ROE of
/// each dollar or dirham code; those lines convert at it
/// ([QuotationPricing.otherCurrencies]). Without it every figure is
/// exactly as before.
QuotationPricing liveQuotationPricing({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
  required double roe,
  required DiscountType discountType,
  required double? discountValue,
  Map<String, double> currencyRoe = const {},
}) {
  final hotelSub = hotels.fold(0.0, (a, h) => a + hotelLineTotalSar(h));
  final visaSub = visas.fold(0.0, (a, v) => a + visaLineTotalSar(v));
  final routed = _routeLines(
    transport: transport,
    services: services,
    roe: roe,
    currencyRoe: currencyRoe,
  );
  return QuotationPricing(
    hotelSubtotalSar: hotelSub,
    visaSubtotalSar: visaSub,
    transportSubtotalSar: routed.transportSub,
    otherSubtotalSar: routed.otherSub,
    roe: roe,
    discountType: discountType,
    discountValue: discountValue,
    otherCurrencies: routed.others,
  );
}

/// Readiness checks that gate Save — the same five checks the QUOTATION
/// tab shows, computed from live builder state. Pure function so tests
/// can prove the gate without pumping widgets.
List<({String label, bool ok})> quotationReadinessChecks({
  required QuotationHeader header,
  required QuotationClientType clientType,
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
}) {
  return [
    (label: 'Customer name', ok: header.customer.trim().isNotEmpty),
    (label: 'Adults/Children/Infants pax', ok: header.totalPax > 0),
    (
      label: 'Take-off and return dates',
      ok: header.takeOff != null && header.returnDate != null,
    ),
    (
      label: 'At least one priced line',
      ok:
          hotels.any(hotelLineIsPriced) ||
          visas.any(visaLineIsPriced) ||
          transport.any(transportLineIsPriced) ||
          services.any(serviceLineIsPriced),
    ),
    (
      label: clientType == QuotationClientType.b2b
          ? 'Agent / Agency + Agent Code (B2B)'
          : 'Client type B2C',
      ok:
          clientType == QuotationClientType.b2c ||
          (header.agentOrAgency.trim().isNotEmpty &&
              header.agentCode.trim().isNotEmpty),
    ),
  ];
}

/// Builds the document sections from the builder's line blocks, in the
/// proforma's 01/02/03/04 order. Empty blocks produce no section.
///
/// Multi-currency step 1 (design 2.3): a USD or AED line with an ROE in
/// [currencyRoe] reads "USD 500 @ 280", its amount is its riyal
/// equivalent (total × its ROE / the riyal ROE) and its note the
/// rupees; the rupee label prints the riyal ROE as typed
/// ([formatRateShort], the same text as before for every rate with at
/// most 2 decimals).
List<DocumentSection> buildQuotationSections({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
  required double roe,
  Map<String, double> currencyRoe = const {},
}) {
  final sections = <DocumentSection>[];
  var n = 0;
  String num() => (++n).toString().padLeft(2, '0');

  if (hotels.isNotEmpty) {
    var sub = 0.0;
    final lines = <DocumentLine>[];
    for (final h in hotels) {
      final total = hotelLineTotalSar(h);
      sub += total;
      final nights = h.nights ?? 0;
      lines.add(
        DocumentLine(
          title: h.hotel.isEmpty ? 'Hotel' : h.hotel,
          subtitle:
              '${h.city} · ${h.stars} · ${_date(h.checkIn)} - ${_date(h.checkOut)}',
          detail: h.metersFromHaram.isEmpty
              ? ''
              : '${h.metersFromHaram} from Haram',
          columns: [h.roomType, '$nights', '${h.rooms}'],
          rateLabel: 'SAR ${_fmt(h.rateSar)}',
          amountSar: total,
        ),
      );
    }
    sections.add(
      DocumentSection(
        number: num(),
        kicker: 'ACCOMMODATION',
        title: 'Accommodation',
        columns: const ['HOTEL & LOCATION', 'ROOM', 'NIGHTS', 'ROOMS'],
        lines: lines,
        subtotalSar: sub,
        subtotalLabel: 'ACCOMMODATION SUBTOTAL',
      ),
    );
  }

  if (visas.isNotEmpty) {
    var sub = 0.0;
    final lines = <DocumentLine>[];
    for (final v in visas) {
      final total = visaLineTotalSar(v);
      sub += total;
      lines.add(
        DocumentLine(
          title: v.visaType.isEmpty ? 'Visa' : v.visaType,
          subtitle: v.duration,
          columns: [v.visaType, v.category, '${v.pax}'],
          rateLabel: 'SAR ${_fmt(v.rateSar)}',
          amountSar: total,
        ),
      );
    }
    sections.add(
      DocumentSection(
        number: num(),
        kicker: 'VISA',
        title: 'Visa',
        columns: const ['SERVICE', 'TRAVELLERS', 'QTY'],
        lines: lines,
        subtotalSar: sub,
        subtotalLabel: 'VISA SUBTOTAL',
      ),
    );
  }

  if (transport.isNotEmpty) {
    var sub = 0.0;
    final lines = <DocumentLine>[];
    for (final t in transport) {
      final total = lineTotal(t);
      final pkr = _isPkr(t.currency);
      final own = _ownRoe(t.currency, currencyRoe);
      final double sar = own != null
          ? (roe == 0 ? 0.0 : total * own / roe)
          : pkr
              ? (roe == 0 ? 0.0 : total / roe)
              : total.toDouble();
      sub += sar;
      lines.add(
        DocumentLine(
          title: t.service.isEmpty ? 'Transport' : t.service,
          subtitle: t.route,
          detail: t.vehicle,
          columns: [t.service, t.basis.label, '${t.qty}'],
          rateLabel: own != null
              ? '${_code(t.currency)} ${_fmt(total)} @ ${formatRateShort(own)}'
              : pkr
                  ? 'PKR ${_fmt(total)} @ ${formatRateShort(roe)}'
                  : 'SAR ${_fmt(total)}',
          amountNote: own != null
              ? 'PKR ${_wholeGrouped(total * own)}'
              : pkr
                  ? 'SAR ${_fmt(sar)}'
                  : '',
          amountSar: sar,
        ),
      );
    }
    sections.add(
      DocumentSection(
        number: num(),
        kicker: 'GROUND TRANSPORT',
        title: 'Ground Transport',
        columns: const ['SERVICE', 'BASIS', 'QTY'],
        lines: lines,
        subtotalSar: sub,
        subtotalLabel: 'TRANSPORT SUBTOTAL',
      ),
    );
  }

  if (services.isNotEmpty) {
    var sub = 0.0;
    final lines = <DocumentLine>[];
    for (final s in services) {
      final total = serviceLineTotal(s);
      final pkr = _isPkr(s.currency);
      final own = _ownRoe(s.currency, currencyRoe);
      final double sar = own != null
          ? (roe == 0 ? 0.0 : total * own / roe)
          : pkr
              ? (roe == 0 ? 0.0 : total / roe)
              : total.toDouble();
      sub += sar;
      final detailBits = [
        if (s.details.isNotEmpty) s.details,
        if (s.travelClass.isNotEmpty) s.travelClass,
      ].join(' · ');
      lines.add(
        DocumentLine(
          title: s.service.isEmpty ? 'Service' : s.service,
          subtitle: s.route,
          detail: detailBits,
          columns: [
            s.type.isEmpty ? 'Service' : s.type,
            s.basis.label,
            '${s.qty}',
          ],
          rateLabel: own != null
              ? '${_code(s.currency)} ${_fmt(total)} @ ${formatRateShort(own)}'
              : pkr
                  ? 'PKR ${_fmt(total)} @ ${formatRateShort(roe)}'
                  : '${s.currency} ${_fmt(total)}',
          amountNote: own != null
              ? 'PKR ${_wholeGrouped(total * own)}'
              : pkr
                  ? 'SAR ${_fmt(sar)}'
                  : '',
          amountSar: sar,
        ),
      );
    }
    sections.add(
      DocumentSection(
        number: num(),
        kicker: 'SERVICES',
        title: 'Services',
        columns: const ['SERVICE', 'BASIS', 'QTY'],
        lines: lines,
        subtotalSar: sub,
        subtotalLabel: 'SERVICES SUBTOTAL',
      ),
    );
  }

  return sections;
}

/// Builds the price summary from the same lines. PKR transport/service
/// lines are converted to SAR at ROE (matching the sample proformas);
/// `pkrItems` stays 0 because nothing is kept in PKR past conversion.
///
/// Phase 1: `discountValue` is now a real parameter (it was hardcoded to
/// 0, so every discount rendered as PKR 0 — audit §2 F13). It is
/// nullable: null = the field is blank = NO discount (the sheet's
/// `discBlank` guard, V-19 D1). Callers that omit it get blank.
///
/// Multi-currency step 1 (design 2.3): [currencyRoe] as in
/// [liveQuotationPricing], so the stored total always equals the
/// printed total.
DocumentPriceSummary buildQuotationPricing({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
  required double roe,
  required DiscountType discountType,
  double? discountValue,
  required List<QuotationPayment> payments,
  Map<String, double> currencyRoe = const {},
}) {
  final hotelSub = hotels.fold(0.0, (a, h) => a + hotelLineTotalSar(h));
  final visaSub = visas.fold(0.0, (a, v) => a + visaLineTotalSar(v));
  final routed = _routeLines(
    transport: transport,
    services: services,
    roe: roe,
    currencyRoe: currencyRoe,
  );
  return DocumentPriceSummary(
    sectionSubtotalsSar: {
      'hotels': hotelSub,
      'visa': visaSub,
      'transport': routed.transportSub,
      'other': routed.otherSub,
    },
    roe: roe,
    discountType: discountType,
    // Phase 1: the builder now tracks a real discount value; pass it
    // through instead of 0.
    discountValue: discountValue,
    payments: payments,
    otherCurrencies: routed.others,
  );
}

/// Price-free sections for vouchers: same lines, amounts stripped.
/// [VoucherDocument.issue] re-verifies the strip and throws on any
/// amount that slips through.
List<DocumentSection> buildVoucherSections({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
  required double roe,
}) {
  final priced = buildQuotationSections(
    hotels: hotels,
    visas: visas,
    transport: transport,
    services: services,
    roe: roe,
  );
  return [
    for (final s in priced)
      DocumentSection(
        number: s.number,
        kicker: s.kicker,
        title: s.title,
        columns: s.columns,
        lines: [
          for (final l in s.lines)
            DocumentLine(
              title: l.title,
              subtitle: l.subtitle,
              detail: l.detail,
              columns: l.columns,
              rateLabel: '',
            ),
        ],
        footnotes: s.footnotes,
      ),
  ];
}

/// Loads quotation terms: settings `quotationTerms` (one per line) first,
/// then `terms`, then the hardcoded fallback. Urdu pulls
/// `quotationTermsUrdu` when the language is Urdu and the admin set it.
List<String> loadQuotationTerms(
  Map<String, dynamic>? settings,
  DocumentLanguage language,
) {
  List<String>? split(String? raw) {
    if (raw == null) return null;
    final lines = raw
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    return lines.isEmpty ? null : lines;
  }

  if (language == DocumentLanguage.urdu) {
    final ur = split(settings?['quotationTermsUrdu'] as String?);
    if (ur != null) return ur;
  }
  final en =
      split(settings?['quotationTerms'] as String?) ??
      split(settings?['terms'] as String?);
  return en ?? const <String>[];
}

/// Included/excluded lists: settings keys when present, else empty
/// (renderers hide empty lists).
List<String> loadIncluded(Map<String, dynamic>? settings) {
  final raw = settings?['quotationIncluded'] as String?;
  if (raw == null) return const <String>[];
  return raw
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
}

List<String> loadExcluded(Map<String, dynamic>? settings) {
  final raw = settings?['quotationExcluded'] as String?;
  if (raw == null) return const <String>[];
  return raw
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
}

/// Document company profile keys in settings/docs. The branding editor
/// writes footer/terms keys today; these company keys are read when
/// present (set directly in Firestore or by a future editor field) and
/// fall back to the built-in defaults otherwise.
const List<String> companySettingsKeys = [
  'companyName',
  'companyTagline',
  'companyAddress',
  'companyPhone',
  'companySupportPhone',
  'companyEmail',
  'companyWebsite',
  'companyPaymentNote',
  'logoUrl',
  'quotationTerms',
  'quotationTermsUrdu',
  'quotationIncluded',
  'quotationExcluded',
];
