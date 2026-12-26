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

/// [_fmt] with thousands separated: 85000 reads 85,000.
String _fmtG(double v) {
  final raw = _fmt(v.abs());
  final dot = raw.indexOf('.');
  final whole = dot < 0 ? raw : raw.substring(0, dot);
  final frac = dot < 0 ? '' : raw.substring(dot);
  final b = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) b.write(',');
    b.write(whole[i]);
  }
  return '${v < 0 ? '-' : ''}$b$frac';
}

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

/// Total for one hotel line IN ITS OWN CURRENCY (SAR, or PKR for a
/// hotel priced in rupees, QA-03). See library docs for the formula.
/// V-19 D2: qty = Per Room ? rooms × nights : pax × nights for EVERY
/// basis (the sheet's `computeQuotation_`); the old perNight ×rooms
/// special case made the wizard PDF disagree with the central DB.
/// V-19 D6: a blank hotel name excludes the line (extra beds too —
/// the sheet gates its extra-bed line on the same name check).
double hotelLineTotal(HotelLine h) {
  if (h.hotel.trim().isEmpty) return 0;
  final nights = h.nights ?? 0;
  final qty = h.basis == RateBasis.perRoom
      ? h.rooms * nights
      : h.pax * nights;
  return h.rateSar * qty + h.extraBeds * h.extraBedRatePerNightSar * nights;
}

/// SAR value of one hotel line: a SAR line as it is; a hotel priced in
/// rupees (QA-03) turned at the quotation's [roe], the same way a
/// rupee transport or service line is. [roe] matters only for a rupee
/// line; every line saved before hotels had a currency is SAR.
double hotelLineTotalSar(HotelLine h, [double roe = 0]) {
  final total = hotelLineTotal(h);
  if (!h.inPkr) return total;
  return roe == 0 ? 0 : total / roe;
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

/// QA-04: the currencies a quotation line may be priced in. A quotation
/// has one rate of exchange (SAR to PKR), so a line is in riyals or in
/// rupees; a rate in dollars or dirhams is turned into rupees at its
/// Daily ROE when it is picked, or refused.
const quotationLineCurrencies = ['SAR', 'PKR'];

/// True when [currency] is one a quotation line may carry. An empty
/// currency reads as SAR, the wire default.
bool quotationCurrencyOk(String currency) {
  final c = currency.trim().toUpperCase();
  return c.isEmpty || quotationLineCurrencies.contains(c);
}

/// The currency a Service Rate Management rate is in, as a quotation
/// reads it: blank and SAR are riyals, PKR (or Rs) rupees, anything
/// else as written (USD, AED, ...). The rates screen keeps the currency
/// as free text, so the quotation reads it forgivingly.
String rateCurrencyOf(String raw) {
  final c = raw.trim().toUpperCase();
  if (c.isEmpty || c == 'SAR' || c == 'SR') return 'SAR';
  if (c == 'PKR' || c == 'RS' || c == 'RS.') return 'PKR';
  return c;
}

/// QA-05: the hotel line's basis for a rate's own Rate Basis, by the
/// console's one rule for a hotel rate (the invoice rate picker's
/// rateBasisId in service_rate_picker.dart, the server and the sheet
/// read it the same way): a rate that names a room ("Per Room") prices
/// by rooms; any other ("Per Person", "Sharing", "Quad", "Per Night")
/// by travellers. Null when the rate names no basis, so the line keeps
/// its own (Per Room for a new line, as before).
RateBasis? hotelBasisOf(String basis) {
  final b = basis.trim();
  if (b.isEmpty) return null;
  return b.toLowerCase().contains('room')
      ? RateBasis.perRoom
      : RateBasis.perPerson;
}

/// QA-04: true while a transport or service line carries a currency a
/// quotation cannot price (a USD or AED line saved before the pick
/// refused them): Save stays off until the line is put in SAR or PKR.
bool quotationHasOtherCurrency({
  required List<TransportLine> transport,
  required List<ServiceLine> services,
}) =>
    transport.any((t) => !quotationCurrencyOk(t.currency)) ||
    services.any((s) => !quotationCurrencyOk(s.currency));

/// QA-02: true when any priced line of the quotation is priced in
/// rupees. Such a quotation is invoiced in rupees: a rupee price never
/// becomes a SAR amount. An all-riyal quotation is invoiced in SAR at
/// its own ROE. (The server decides the same way from the saved lines,
/// functions/quotation-confirm.js quotationInvoiceCurrency.)
bool quotationHasRupeeLine({
  required List<HotelLine> hotels,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
}) =>
    hotels.any((h) => h.inPkr && hotelLineTotal(h) > 0) ||
    transport.any((t) => _isPkr(t.currency) && lineTotal(t) > 0) ||
    services.any((s) => _isPkr(s.currency) && serviceLineTotal(s) > 0);

/// True when any priced line of the quotation is priced in riyals (a visa
/// always is): only then does its Summary say the total in SAR too. One
/// priced in rupees throughout has no SAR amounts (QA-02).
bool quotationHasRiyalLine({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
}) =>
    hotels.any((h) => !h.inPkr && hotelLineTotal(h) > 0) ||
    visas.any((v) => visaLineTotalSar(v) > 0) ||
    transport.any((t) => !_isPkr(t.currency) && lineTotal(t) > 0) ||
    services.any((s) => !_isPkr(s.currency) && serviceLineTotal(s) > 0);

/// Phase 1 (wizard wiring) — a line counts as PRICED only when its
/// computed total is above zero. A blank line (rate 0, qty 0, no nights)
/// totals 0 and must NOT satisfy the "at least one priced line"
/// readiness check (audit §2 F12).
bool hotelLineIsPriced(HotelLine h) => hotelLineTotal(h) > 0;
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
  final hotelSub = hotels.fold(0.0, (a, h) => a + hotelLineTotalSar(h, roe));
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
      final own = hotelLineTotal(h);
      final pkr = h.inPkr;
      final total = hotelLineTotalSar(h, roe);
      final cur = pkr ? 'PKR' : 'SAR';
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
            // The sum the customer can check, in the hotel's own
            // currency.
            if (own > 0 && nights > 0)
              '$cur ${_fmt(h.rateSar)} × '
                  '${h.basis == RateBasis.perRoom ? '${h.rooms} room${h.rooms == 1 ? '' : 's'}' : '${h.pax} guest${h.pax == 1 ? '' : 's'}'}'
                  ' × $nights night${nights == 1 ? '' : 's'}'
                  '${h.extraBeds > 0 ? ' + ${h.extraBeds} extra bed${h.extraBeds == 1 ? '' : 's'} × $cur ${_fmt(h.extraBedRatePerNightSar)} × $nights' : ''}'
                  ' = $cur ${_fmt(own)}',
          ].join(' · '),
          columns: [h.roomType, '$nights', '${h.rooms}'],
          // A hotel priced in rupees reads like a rupee transport or
          // service line: its rate in rupees at the quotation's ROE.
          rateLabel: pkr
              ? 'PKR ${_fmtG(h.rateSar)} @ ${_fmt(roe)}'
              : 'SAR ${_fmt(h.rateSar)}',
          amountNote: pkr ? 'PKR ${_fmtG(own)}' : '',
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
    // Nights in each city, in the order the stay runs. A night counts once,
    // however many rooms the group sleeps in: a double, a triple and a quad
    // for the same five nights are five nights, not fifteen.
    final stay = <String, Set<DateTime>>{};
    for (final h in hotels) {
      final city = h.city.trim().toUpperCase();
      if (city.isEmpty || (h.nights ?? 0) <= 0) continue;
      final from = h.checkIn!;
      (stay[city] ??= {}).addAll([
        for (var n = 0; n < h.nights!; n++)
          DateTime.utc(from.year, from.month, from.day + n),
      ]);
    }
    final allNights = {for (final nights in stay.values) ...nights}.length;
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
          for (final e in stay.entries) '${e.key} · ${e.value.length} NIGHTS',
          if (stay.length > 1) '$allNights NIGHTS TOTAL',
        ],
        roomsDiffer: roomsDifferInSize(hotels),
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
          // QA-09: the RATE column shows the rate per unit; the line
          // total is the amount column.
          rateLabel: pkr
              ? 'PKR ${_fmtG(t.rate)} @ ${_fmt(roe)}'
              : 'SAR ${_fmtG(t.rate)}',
          amountNote: pkr ? 'PKR ${_fmtG(total)}' : '',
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
          // QA-09: the rate per unit, not the line total.
          rateLabel: pkr
              ? 'PKR ${_fmtG(s.rate)} @ ${_fmt(roe)}'
              : '${s.currency} ${_fmtG(s.rate)}',
          amountNote: pkr ? 'PKR ${_fmtG(total)}' : '',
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
  final hotelSub = hotels.fold(0.0, (a, h) => a + hotelLineTotalSar(h, roe));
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

/// The day of a ride, and its time when one is known. A quotation asks for the
/// day only, so midnight is a day without a time; a clock in UTC is a server's
/// and not the ride's. A time is never made up.
String _when(DateTime? d) {
  if (d == null || d.isUtc || d.hour + d.minute == 0) return _date(d);
  String two(int n) => '$n'.padLeft(2, '0');
  return '${_date(d)}, ${two(d.hour)}:${two(d.minute)}';
}

/// The services of a voucher, in the order of the quotation, each line built
/// from what was typed for it. Not from the priced line of the quotation: its
/// words hold the sum ("SAR 300 × 2 rooms × 5 nights = SAR 3000"), and that
/// stood on the paper the traveller shows at the hotel. No price is read here,
/// and [VoucherDocument.issue] still refuses a line with an amount.
List<DocumentSection> buildVoucherSections({
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
}) {
  var number = 0;
  DocumentSection section(
    String title,
    List<String> columns,
    List<DocumentLine> lines,
  ) => DocumentSection(
    number: '${++number}'.padLeft(2, '0'),
    kicker: title.toUpperCase(),
    title: title,
    columns: columns,
    lines: lines,
  );
  String said(List<String> parts) =>
      parts.where((part) => part.trim().isNotEmpty).join(' · ');
  String count(int n, String one) => n > 0 ? '$n $one${n == 1 ? '' : 's'}' : '';

  return [
    if (hotels.isNotEmpty)
      section(
        'Accommodation',
        const ['HOTEL & LOCATION', 'ROOM', 'NIGHTS', 'ROOMS'],
        [
          for (final h in hotels)
            DocumentLine(
              title: h.hotel.isEmpty ? 'Hotel' : h.hotel,
              subtitle: said([
                h.city,
                h.stars,
                [
                  _date(h.checkIn),
                  _date(h.checkOut),
                ].where((day) => day.isNotEmpty).join(' - '),
              ]),
              detail: said([
                if (h.metersFromHaram.isNotEmpty)
                  '${h.metersFromHaram} from Haram',
                if (h.confirmationNo.trim().isNotEmpty)
                  'HCN ${h.confirmationNo.trim()}',
                h.mealPlan.trim(),
                count(h.pax, 'guest'),
                count(h.extraBeds, 'extra bed'),
              ]),
              columns: [h.roomType, '${h.nights ?? 0}', '${h.rooms}'],
            ),
        ],
      ),
    if (visas.isNotEmpty)
      section(
        'Visa',
        const ['VISA', 'TRAVELLER TYPE', 'TRAVELLERS'],
        [
          for (final v in visas)
            DocumentLine(
              title: v.visaType.isEmpty ? 'Visa' : v.visaType,
              subtitle: v.duration,
              columns: [v.category, '${v.pax}'],
            ),
        ],
      ),
    if (transport.isNotEmpty)
      section(
        'Ground Transport',
        const ['SERVICE', 'BASIS', 'QTY'],
        [
          for (final t in transport)
            DocumentLine(
              title: t.service.isEmpty ? 'Transport' : t.service,
              subtitle: said([_when(t.date), t.route]),
              detail: t.vehicle,
              columns: [t.basis.label, '${t.qty}'],
            ),
        ],
      ),
    if (services.isNotEmpty)
      section(
        'Services',
        const ['SERVICE', 'TYPE', 'BASIS', 'QTY'],
        [
          for (final s in services)
            DocumentLine(
              title: s.service.isEmpty ? 'Service' : s.service,
              subtitle: s.route,
              detail: said([_date(s.date), s.details, s.travelClass]),
              columns: [
                s.type.isEmpty ? 'Services' : s.type,
                s.basis.label,
                '${s.qty}',
              ],
            ),
        ],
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
/// per adult / per child / per infant). Empty when fewer than two age
/// groups have such a line, or when none of them pays anything.
///
/// QA-10: a line counts here exactly as it counts in the totals: a
/// line with a blank name is left out of both (V-19 D6).
/// QA-08: a group whose lines are all at 0 (a free infant visa) is
/// listed as not charged, so nobody's share is spread over it.
/// QA-11: the parts of a group are kept by how many people each line
/// covers, so an add-on taken by one adult of two is printed as its
/// own part, not averaged into a rate no adult pays.
List<AgePrice> ageBreakdown(
    List<VisaLine> visas, List<ServiceLine> services, double roe) {
  const groups = {
    'Adult': ('Adults', RateBasis.perAdult),
    'Child': ('Children', RateBasis.perChild),
    'Infant': ('Infants', RateBasis.perInfant),
  };
  final out = <AgePrice>[];
  for (final e in groups.entries) {
    var people = 0;
    var sum = 0.0;
    var listed = false;
    // Rupees per head, summed over the lines that cover this many.
    final perHead = <int, double>{};
    void add(int qty, double linePkr) {
      listed = true;
      if (qty > people) people = qty;
      sum += linePkr;
      if (linePkr > 0) perHead[qty] = (perHead[qty] ?? 0) + linePkr / qty;
    }

    for (final v in visas) {
      if (v.category != e.key || v.pax <= 0) continue;
      if (v.visaType.trim().isEmpty) continue;
      add(v.pax, visaLineTotalSar(v) * roe);
    }
    for (final s in services) {
      if (s.basis != e.value.$2 || s.qty <= 0) continue;
      if (s.service.trim().isEmpty) continue;
      final total = serviceLineTotal(s);
      add(s.qty, _isPkr(s.currency) ? total : total * roe);
    }
    if (listed && people > 0) {
      final qtys = perHead.keys.toList()..sort((a, b) => b.compareTo(a));
      out.add(AgePrice(e.value.$1, people, sum,
          parts: [for (final q in qtys) (q, perHead[q]!)]));
    }
  }
  // One group alone is not a price by age; nor is nobody paying.
  if (out.length < 2 || !out.any((a) => a.subtotalPkr > 0)) return const [];
  return out;
}

/// True when the age groups of [byAge] do not all pay one price: then no
/// one price per person can be given.
///
/// Two lines are not two prices. The children of a family often pay what
/// the adults pay ("Same as adult" in the visa list), on a line of their
/// own. When every head of every group that pays, pays the same to the
/// paisa, and those heads are all the travellers the total is shared over
/// ([sharedBy]), there is one price per person after all. A child without
/// a visa, or an extra that one adult of two takes, and there is none.
bool pricesDifferByAge(List<AgePrice> byAge, int sharedBy) {
  final paying = [
    for (final a in byAge)
      if (!a.isFree) a,
  ];
  if (paying.isEmpty) return false;
  final each = paying.first.ratePkr;
  return paying.fold<int>(0, (n, a) => n + a.qty) != sharedBy ||
      paying.any((a) => !a.uniform || (a.ratePkr - each).abs() >= 0.005);
}

/// QA-08: true when a priced line charges the infants of the trip:
///  * an infant visa, or a Per Infant line, with a price; or
///  * QR-1: a line priced per traveller that covers more travellers
///    than the adults and children, so the infants are in it: a Per
///    Person or Per Ticket transport or service line (Per Person is a
///    service line's default), a Per Person hotel line, or a visa line
///    of no age group.
/// When no line charges them, the infants of the trip are not counted
/// in a "per person" figure, so the total is never shared out over
/// travellers who pay nothing.
bool infantsCharged(
  QuotationHeader header, {
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
}) {
  final others = header.adults + header.children;
  bool perHead(RateBasis b) =>
      b == RateBasis.perPerson || b == RateBasis.perTicket;
  return visas.any((v) =>
          visaLineTotalSar(v) > 0 &&
          (v.category == 'Infant' ||
              (v.category != 'Adult' &&
                  v.category != 'Child' &&
                  v.pax > others))) ||
      services.any((s) =>
          serviceLineTotal(s) > 0 &&
          (s.basis == RateBasis.perInfant ||
              (perHead(s.basis) && s.qty > others))) ||
      transport.any(
          (t) => lineTotal(t) > 0 && perHead(t.basis) && t.qty > others) ||
      hotels.any((h) =>
          hotelLineTotal(h) > 0 &&
          h.basis == RateBasis.perPerson &&
          h.pax > others);
}

/// How many people a room of this type is for: 4 for "Quad", "quad room"
/// and "Quad sea view". A type that does not say how many ("Suite", "4 bed")
/// is a size of its own, by its name; null when none is typed.
Object? _roomSize(String roomType) {
  final t = roomType.trim().toLowerCase();
  if (t.isEmpty) return null;
  const sizes = {
    'sing': 1,
    'doub': 2,
    'twin': 2,
    'trip': 3,
    'quad': 4,
    'quin': 5,
  };
  for (final e in sizes.entries) {
    if (t.startsWith(e.key)) return e.value;
  }
  return t.replaceFirst(RegExp(r'\s+rooms?$'), '');
}

/// True when the group sleeps in rooms of different sizes on one and the
/// same night: the couple in the double pays more than each of the four in
/// the quad, so the total shared out is an average and says so. A quad in
/// Makkah and then two doubles in Madinah is no such thing: everybody
/// moves, and everybody pays the same.
bool roomsDifferInSize(List<HotelLine> hotels) {
  final priced = [
    for (final h in hotels)
      if (hotelLineTotal(h) > 0 && _roomSize(h.roomType) != null) h,
  ];
  bool sameNight(HotelLine a, HotelLine b) =>
      calendarDaysBetween(a.checkIn!, b.checkOut!) > 0 &&
      calendarDaysBetween(b.checkIn!, a.checkOut!) > 0;
  return priced.any((a) => priced.any((b) =>
      _roomSize(a.roomType) != _roomSize(b.roomType) && sameNight(a, b)));
}

/// How many travellers a "per person" figure is shared over: everyone
/// but infants no priced line charges (QA-08, QR-1).
int perPersonTravellers(
  QuotationHeader header, {
  required List<HotelLine> hotels,
  required List<VisaLine> visas,
  required List<TransportLine> transport,
  required List<ServiceLine> services,
}) =>
    header.adults +
    header.children +
    (infantsCharged(header,
            hotels: hotels,
            visas: visas,
            transport: transport,
            services: services)
        ? header.infants
        : 0);
