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
QuotationPricing liveQuotationPricing({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
  required double roe,
  required DiscountType discountType,
  required double? discountValue,
}) {
  final hotelSub = hotels.fold(0.0, (a, h) => a + hotelLineTotalSar(h));
  final visaSub = visas.fold(0.0, (a, v) => a + visaLineTotalSar(v));
  double transportSub = 0;
  for (final t in transport) {
    final total = lineTotal(t);
    transportSub += _isPkr(t.currency) ? (roe == 0 ? 0 : total / roe) : total;
  }
  double otherSub = 0;
  for (final s in services) {
    final total = serviceLineTotal(s);
    otherSub += _isPkr(s.currency) ? (roe == 0 ? 0 : total / roe) : total;
  }
  return QuotationPricing(
    hotelSubtotalSar: hotelSub,
    visaSubtotalSar: visaSub,
    transportSubtotalSar: transportSub,
    otherSubtotalSar: otherSub,
    roe: roe,
    discountType: discountType,
    discountValue: discountValue,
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
          ? 'Agent chosen from Agent Management (B2B)'
          : 'Client type B2C',
      ok:
          clientType == QuotationClientType.b2c ||
          quotationAgentReady(header),
    ),
  ];
}

/// Builds the document sections from the builder's line blocks, in the
/// proforma's 01/02/03/04 order. Empty blocks produce no section.
List<DocumentSection> buildQuotationSections({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
  required double roe,
  QuotationType? type,
}) {
  final sections = <DocumentSection>[];
  // The services section is named for what is being sold.
  final (svcKicker, svcTitle, svcColumn) = switch (type) {
    QuotationType.airTicket => ('FLIGHTS', 'Flights', 'CLASS'),
    QuotationType.groupTicket => ('GROUP TICKETS', 'Group Tickets', 'CLASS'),
    QuotationType.tourPackage => ('TOURS', 'Tours', 'TOUR'),
    QuotationType.hajjPackage => ('HAJJ PACKAGE', 'Hajj Package', 'SERVICE'),
    _ => ('SERVICES', 'Services', 'SERVICE'),
  };
  final flight = type?.isFlight ?? false;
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
          detail: [
            if (h.metersFromHaram.isNotEmpty) '${h.metersFromHaram} from Haram',
            if (h.confirmationNo.trim().isNotEmpty)
              'HCN ${h.confirmationNo.trim()}',
            if (h.mealPlan.trim().isNotEmpty) h.mealPlan.trim(),
            if (h.pax > 0) '${h.pax} guest${h.pax == 1 ? '' : 's'}',
            // The sum the customer can check.
            if (total > 0 && nights > 0)
              'SAR ${_fmt(h.rateSar)} × '
                  '${h.basis == RateBasis.perRoom ? '${h.rooms} room${h.rooms == 1 ? '' : 's'}' : '${h.pax} guest${h.pax == 1 ? '' : 's'}'}'
                  ' × $nights night${nights == 1 ? '' : 's'}'
                  '${h.extraBeds > 0 ? ' + ${h.extraBeds} extra bed${h.extraBeds == 1 ? '' : 's'} × SAR ${_fmt(h.extraBedRatePerNightSar)} × $nights' : ''}'
                  ' = SAR ${_fmt(total)}',
          ].join(' · '),
          columns: [h.roomType, '$nights', '${h.rooms}'],
          rateLabel: 'SAR ${_fmt(h.rateSar)}',
          amountSar: total,
          cardNote: [
            h.city,
            h.stars,
            if (h.metersFromHaram.isNotEmpty) '${h.metersFromHaram} from Haram',
          ].where((x) => x.isNotEmpty).join(' · '),
          facts: [
            ('CHECK-IN', _date(h.checkIn)),
            ('CHECK-OUT', _date(h.checkOut)),
            ('NIGHTS', '$nights'),
            if (h.confirmationNo.trim().isNotEmpty)
              ('HCN', h.confirmationNo.trim()),
            ('ROOM', h.rooms > 1 ? '${h.roomType} × ${h.rooms}' : h.roomType),
            if (h.mealPlan.trim().isNotEmpty) ('MEALS', h.mealPlan.trim()),
            if (h.pax > 0) ('GUESTS', '${h.pax}'),
          ],
        ),
      );
    }
    // Nights in each city, in the order the stay runs.
    final stay = <String, int>{};
    for (final h in hotels) {
      final city = h.city.trim().toUpperCase();
      if (city.isEmpty || (h.nights ?? 0) <= 0) continue;
      stay[city] = (stay[city] ?? 0) + h.nights!;
    }
    final allNights = stay.values.fold(0, (a, b) => a + b);
    sections.add(
      DocumentSection(
        number: num(),
        kicker: 'ACCOMMODATION',
        title: 'Accommodation',
        columns: const ['HOTEL & LOCATION', 'ROOM', 'NIGHTS', 'ROOMS'],
        lines: lines,
        subtotalSar: sub,
        subtotalLabel: 'ACCOMMODATION SUBTOTAL',
        layout: 'cards',
        highlights: [
          for (final e in stay.entries) '${e.key} · ${e.value} NIGHTS',
          if (stay.length > 1) '$allNights NIGHTS TOTAL',
        ],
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
          columns: [v.category, '${v.pax}'],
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
        columns: const ['VISA', 'TRAVELLER TYPE', 'TRAVELLERS'],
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
      final double sar = pkr
          ? (roe == 0 ? 0.0 : total / roe)
          : total.toDouble();
      sub += sar;
      lines.add(
        DocumentLine(
          title: t.service.isEmpty ? 'Transport' : t.service,
          subtitle: t.route,
          detail: t.vehicle,
          columns: [t.basis.label, '${t.qty}'],
          rateLabel: pkr
              ? 'PKR ${_fmt(total)} @ ${_fmt(roe)}'
              : 'SAR ${_fmt(total)}',
          amountNote: pkr ? 'SAR ${_fmt(sar)}' : '',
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
      final double sar = pkr
          ? (roe == 0 ? 0.0 : total / roe)
          : total.toDouble();
      sub += sar;
      final detailBits = [
        if (s.date != null) _date(s.date),
        if (s.details.isNotEmpty) s.details,
        if (!flight && s.travelClass.isNotEmpty) s.travelClass,
      ].join(' · ');
      lines.add(
        DocumentLine(
          title: s.service.isEmpty ? 'Service' : s.service,
          subtitle: s.route,
          detail: detailBits,
          columns: [
            flight
                ? (s.travelClass.isEmpty ? 'Economy' : s.travelClass)
                : (s.type.isEmpty ? svcTitle : s.type),
            s.basis.label,
            '${s.qty}',
          ],
          rateLabel: pkr
              ? 'PKR ${_fmt(total)} @ ${_fmt(roe)}'
              : '${s.currency} ${_fmt(total)}',
          amountNote: pkr ? 'SAR ${_fmt(sar)}' : '',
          amountSar: sar,
          cardNote: flight
              ? s.service
              : [s.route, s.details].where((x) => x.isNotEmpty).join(' · '),
          facts: flight
              ? [
                  ('DEPARTURE', _date(s.date)),
                  ('CLASS', s.travelClass.isEmpty ? 'Economy' : s.travelClass),
                  ('SEATS', '${s.qty}'),
                  ('FARE / SEAT', '${s.currency} ${_fmt(s.rate)}'),
                ]
              : type == QuotationType.tourPackage
                  ? [
                      ('START DATE', _date(s.date)),
                      ('TRAVELLERS', '${s.qty}'),
                      ('PRICE', '${s.currency} ${_fmt(s.rate)}'),
                      ('BASIS', s.basis.label),
                    ]
                  : const [],
        ),
      );
    }
    final seats = services.fold(0, (a, s) => a + s.qty);
    sections.add(
      DocumentSection(
        number: num(),
        layout: flight
            ? 'flightCards'
            : (type == QuotationType.tourPackage ? 'cards' : 'table'),
        highlights: [
          if (flight) '$seats SEATS',
          if (type == QuotationType.groupTicket) 'GROUP FARE',
        ],
        footnotes: flight
            ? const ['Seats and fares are confirmed only when tickets are issued.']
            : const [],
        kicker: svcKicker,
        title: svcTitle,
        columns: [
          flight ? 'FLIGHT' : svcColumn,
          flight ? 'CLASS' : 'TYPE',
          'BASIS',
          flight ? 'SEATS' : 'QTY',
        ],
        lines: lines,
        subtotalSar: sub,
        subtotalLabel: '$svcKicker SUBTOTAL',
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
DocumentPriceSummary buildQuotationPricing({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
  required double roe,
  required DiscountType discountType,
  double? discountValue,
  required List<QuotationPayment> payments,
}) {
  final hotelSub = hotels.fold(0.0, (a, h) => a + hotelLineTotalSar(h));
  final visaSub = visas.fold(0.0, (a, v) => a + visaLineTotalSar(v));
  double transportSub = 0;
  for (final t in transport) {
    final total = lineTotal(t);
    transportSub += _isPkr(t.currency) ? (roe == 0 ? 0 : total / roe) : total;
  }
  double otherSub = 0;
  for (final s in services) {
    final total = serviceLineTotal(s);
    otherSub += _isPkr(s.currency) ? (roe == 0 ? 0 : total / roe) : total;
  }
  return DocumentPriceSummary(
    sectionSubtotalsSar: {
      'hotels': hotelSub,
      'visa': visaSub,
      'transport': transportSub,
      'other': otherSub,
    },
    roe: roe,
    discountType: discountType,
    // Phase 1: the builder now tracks a real discount value; pass it
    // through instead of 0.
    discountValue: discountValue,
    payments: payments,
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


/// What the adults, the children and the infants each pay, from the
/// lines priced by age (visa lines by category, service lines charged
/// per adult / per child / per infant). Empty when no line is.
List<AgePrice> ageBreakdown(
    List<VisaLine> visas, List<ServiceLine> services, double roe) {
  const groups = {
    'Adult': ('Adults', RateBasis.perAdult),
    'Child': ('Children', RateBasis.perChild),
    'Infant': ('Infants', RateBasis.perInfant),
  };
  final out = <AgePrice>[];
  for (final e in groups.entries) {
    var qty = 0;
    var sum = 0.0;
    for (final v in visas) {
      if (v.category != e.key || v.pax <= 0) continue;
      qty = v.pax > qty ? v.pax : qty;
      sum += visaLineTotalSar(v) * roe;
    }
    for (final s in services) {
      if (s.basis != e.value.$2 || s.qty <= 0) continue;
      qty = s.qty > qty ? s.qty : qty;
      sum += s.qty * s.rate * (_isPkr(s.currency) ? 1 : roe);
    }
    if (qty > 0 && sum > 0) out.add(AgePrice(e.value.$1, qty, sum));
  }
  // One group alone is not a price by age.
  return out.length < 2 ? const [] : out;
}
