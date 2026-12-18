/// H3 (2026-12-07): quotation -> invoice conversion mapping.
///
/// Pure mapping, no writes: turns a SAVED quotation draft into the
/// prefill for the existing invoice editor (`showInvoiceEditor`).
/// Staff review every figure in the editor and press Save there —
/// nothing is posted by this file, and the invoice number still
/// comes from the editor's own allocator (M8).
///
/// Money grammar is NOT reinvented here. Line totals come from the
/// same functions the quotation PDF and the on-screen summary use
/// (`hotelLineTotalSar` / `visaLineTotalSar` / `lineTotal` /
/// `serviceLineTotal` in document_wiring.dart), and gross / discount
/// / NET come from `liveQuotationPricing` — the exact figures the
/// saved quotation stored (PKR rounded to 0dp at save, V-19 D7).
///
/// SAR -> PKR uses the quotation's own FROZEN ROE (snapshot
/// semantics: a saved quotation never re-prices at today's rate).
/// PKR-currency transport/service lines are already PKR and carry
/// over directly, with no /ROE x ROE round trip.
///
/// Rounding: invoice lines are whole rupees. Each line rounds to
/// the nearest rupee; the few rupees of rounding drift that creates
/// are absorbed into the LARGEST line, so the prefilled invoice
/// total equals the quotation NET to the rupee and the discount
/// shown is the quotation's own discount (rounded). The drift is
/// bounded by half a rupee per line — it can never move a total by
/// more than a few rupees, and staff see the final figures in the
/// editor before saving.
///
/// Each quotation line becomes ONE invoice line (qty 1, amount =
/// the line total in PKR) with the breakdown spelled out in the
/// title (nights x rooms @ rate, pax @ rate, ...). Splitting a
/// line into qty x unit price would re-round every unit and drift
/// the total; staff can still split or edit lines in the editor.
///
/// The quotation's discount — whatever its type (percentage, SAR
/// amount, PKR amount, Round To Total) — is carried as the flat
/// PKR figure it already computes to. Carrying a percentage would
/// recompute against a slightly different subtotal and miss the
/// NET; the flat figure lands on it exactly.
library;

import '../../../core/utils/format.dart';
import '../../../data/invoice_service_lines.dart' show serviceDate;
import '../../../data/models/cms_models.dart';
import 'admin_quotation_models.dart';
import 'document/document_wiring.dart';
import 'quotation_adapter.dart' show QuotationDraft;

/// Everything the invoice editor needs to open prefilled from a
/// quotation, plus the verification figures (subtotal / total /
/// quotation NET) so tests can prove the conversion by hand math.
class QuotationInvoicePrefill {
  const QuotationInvoicePrefill({
    required this.partyType,
    required this.customerName,
    required this.agencyName,
    this.agentId = '',
    required this.phone,
    required this.email,
    required this.dept,
    required this.serviceCategory,
    required this.items,
    required this.discountPkr,
    required this.notes,
    required this.subtotalPkr,
    required this.totalPkr,
    required this.quotationNetPkr,
  });

  /// 'b2c' | 'b2b' — the quotation's own client type.
  final String partyType;

  /// B2C: the customer. B2B: the agent (the invoice is issued to
  /// the agent; the traveller rides in [notes]).
  final String customerName;

  /// B2B only ('' for B2C).
  final String agencyName;

  /// The agent's account, for a B2B quotation.
  final String agentId;
  final String phone;
  final String email;

  /// Invoice department id, mapped from the quotation type.
  final String dept;

  /// The quotation type's label, as the invoice category.
  final String serviceCategory;

  /// One invoice line per priced quotation line (qty 1 each).
  final List<InvoiceItem> items;

  /// The quotation's discount as a flat PKR figure (see library
  /// docs for why it is never carried as a percentage).
  final num discountPkr;

  /// Trace back to the source quotation, shown on the invoice PDF.
  final String notes;

  /// Sum of [items] — what the editor's Subtotal will read.
  final num subtotalPkr;

  /// subtotal - discount — what the editor's Total will read.
  /// Equals [quotationNetPkr] by construction.
  final num totalPkr;

  /// The saved quotation's NET TOTAL in PKR (0dp, as stored).
  final num quotationNetPkr;
}

String _num(double v) =>
    v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);

bool _isPkr(String currency) => currency.trim().toUpperCase() == 'PKR';

/// Quotation type -> invoice department. Mirrors the departments
/// the editor offers; Custom/Other falls back to Umrah, the
/// editor's own default.
String _deptFor(QuotationType type) => switch (type) {
      QuotationType.umrahFullPackage => 'umrah',
      QuotationType.hotel => 'hotels',
      QuotationType.umrahVisa => 'visas',
      QuotationType.transportZiyarat => 'transport',
      QuotationType.tourPackage => 'tours',
      QuotationType.visitVisa => 'visas',
      QuotationType.airTicket => 'ticketing',
      QuotationType.groupTicket => 'ticketing',
      QuotationType.hajjPackage => 'umrah',
      QuotationType.customOther => 'umrah',
    };

String _hotelTitle(HotelLine h) {
  final nights = h.nights ?? 0;
  final qty = h.basis == RateBasis.perRoom
      ? '$nights nights x ${h.rooms} rooms'
      : '$nights nights x ${h.pax} pax';
  final beds = h.extraBeds > 0
      ? ' + ${h.extraBeds} extra beds @ SAR '
          '${_num(h.extraBedRatePerNightSar)}/night'
      : '';
  final where = [
    if (h.city.isNotEmpty) h.city,
    if (h.roomType.isNotEmpty) h.roomType,
  ].join(', ');
  return 'Hotel: ${h.hotel}${where.isEmpty ? '' : ' ($where)'} - '
      '$qty @ SAR ${_num(h.rateSar)}$beds';
}

String _visaTitle(VisaLine v) =>
    'Visa: ${v.visaType} - ${v.category} x ${v.pax} @ SAR '
    '${_num(v.rateSar)}${v.duration.isEmpty ? '' : ' (${v.duration})'}';

String _transportTitle(TransportLine t) {
  final bits = [
    if (t.route.isNotEmpty) t.route,
    if (t.vehicle.isNotEmpty) t.vehicle,
  ].join(' - ');
  return 'Transport: ${t.service}${bits.isEmpty ? '' : ' - $bits'} '
      'x ${t.qty} @ ${t.currency} ${_num(t.rate)}';
}

String _serviceTitle(ServiceLine s) {
  final bits = [
    if (s.route.isNotEmpty) s.route,
    if (s.details.isNotEmpty) s.details,
    if (s.travelClass.isNotEmpty) s.travelClass,
  ].join(' - ');
  return 'Service: ${s.service}${bits.isEmpty ? '' : ' - $bits'} '
      'x ${s.qty} @ ${s.currency} ${_num(s.rate)}';
}

/// Builds the invoice prefill for [draft] (a saved quotation;
/// [quotationNo] is its issued MFLY number, used in the trace
/// note). Lines with a blank name or a zero total contribute
/// nothing to the quotation and are left out here too — the same
/// exclusion the pricing grammar applies (V-19 D6).
QuotationInvoicePrefill quotationToInvoicePrefill(
  QuotationDraft draft, {
  required String quotationNo,
}) {
  final roe = draft.roe;
  final pricing = liveQuotationPricing(
    hotels: draft.hotels,
    visas: draft.visas,
    transport: draft.transport,
    services: draft.services,
    roe: roe,
    discountType: draft.discountType,
    discountValue: draft.discountValue,
  );
  final netInt = pricing.netTotalPkr.round();
  final discountInt = pricing.discountPkr.round();

  final items = <InvoiceItem>[];
  void addLine(String title, num pkr, [List<(String, String)> facts = const []]) {
    if (pkr <= 0) return;
    items.add(InvoiceItem(title: title, qty: 1, unitPkr: pkr, details: [
      for (final (l, v) in facts)
        if (v.trim().isNotEmpty && v.trim() != '0') ItemDetail(l, v.trim()),
    ]));
  }

  String day(DateTime? d) => d == null ? '' : serviceDate(d);

  for (final h in draft.hotels) {
    addLine(_hotelTitle(h), (hotelLineTotalSar(h) * roe).round(), [
      ('Hotel', h.hotel),
      ('City', h.city),
      ('Room type', h.roomType),
      ('Check-in', day(h.checkIn)),
      ('Check-out', day(h.checkOut)),
      ('Nights', '${h.nights ?? 0}'),
      ('Rooms', '${h.rooms}'),
      ('Guests', '${h.pax}'),
      ('Hotel confirmation no. (HCN)', h.confirmationNo),
    ]);
  }
  for (final v in draft.visas) {
    addLine(_visaTitle(v), (visaLineTotalSar(v) * roe).round(), [
      ('Visa type', v.visaType),
      ('Category', v.category),
      ('Duration', v.duration),
      ('Travellers', '${v.pax}'),
      // The rate each traveller of this category pays stays visible.
      if (v.pax > 0)
        (
          'Calculation',
          '${v.pax} × PKR ${MoneyFormat().format((visaLineTotalSar(v) * roe / v.pax).round())} '
              'per ${v.category.isEmpty ? 'traveller' : v.category.toLowerCase()} '
              '= PKR ${MoneyFormat().format((visaLineTotalSar(v) * roe).round())}'
        ),
    ]);
  }
  for (final t in draft.transport) {
    final total = lineTotal(t);
    addLine(
        _transportTitle(t),
        _isPkr(t.currency) ? total.round() : money2(total * roe),
        [
          ('Service', t.service),
          ('Route', t.route),
          ('Vehicle', t.vehicle),
          ('Quantity', '${t.qty}'),
        ]);
  }
  for (final s in draft.services) {
    final total = serviceLineTotal(s);
    addLine(
        _serviceTitle(s),
        _isPkr(s.currency) ? total.round() : money2(total * roe),
        [
          ('Service', s.service),
          ('Sector', s.route),
          ('Details', s.details),
          ('Class', s.travelClass),
          ('Quantity', '${s.qty}'),
          if (s.qty > 0 && (s.qty * s.rate - total).abs() < 0.01)
            (
              'Calculation',
              '${s.qty} × PKR ${MoneyFormat().format((_isPkr(s.currency) ? s.rate : s.rate * roe).round())} '
                  '(${s.basis.label.toLowerCase()}) = PKR '
                  '${MoneyFormat().format((_isPkr(s.currency) ? total : total * roe).round())}'
            ),
        ]);
  }

  // Absorb per-line rounding drift into the largest line so the
  // invoice total lands on the quotation NET exactly (see library
  // docs). Drift is a few rupees at most; the guard keeps the
  // adjusted line positive — if it ever could not be, the
  // discount absorbs the difference instead and the total still
  // equals the NET.
  num discount = discountInt;
  if (items.isNotEmpty) {
    final rawSubtotal = items.fold<num>(0, (sum, i) => sum + i.totalPkr);
    final drift = (netInt + discountInt) - rawSubtotal;
    if (drift != 0) {
      int largest = 0;
      for (var i = 1; i < items.length; i++) {
        if (items[i].unitPkr > items[largest].unitPkr) largest = i;
      }
      final adjusted = items[largest].unitPkr + drift;
      if (adjusted > 0) {
        items[largest] = InvoiceItem(
          details: items[largest].details,
          title: items[largest].title,
          qty: items[largest].qty,
          unitPkr: adjusted,
        );
      } else {
        discount = rawSubtotal - netInt;
        if (discount < 0) discount = 0;
      }
    }
  }

  final subtotal = items.fold<num>(0, (sum, i) => sum + i.totalPkr);
  final header = draft.header;
  final isB2b = draft.clientType == QuotationClientType.b2b;
  final phone = header.contact.isNotEmpty
      ? header.contact
      : header.whatsapp;
  final notes = StringBuffer(
      'Created from quotation $quotationNo - '
      'ROE 1 SAR = PKR ${_num(roe)}.');
  if (isB2b) {
    notes.write(' Traveller: ${header.customer}');
    if (header.agentCode.isNotEmpty) {
      notes.write(' - Agent code: ${header.agentCode}');
    }
    notes.write('.');
  }

  return QuotationInvoicePrefill(
    partyType: isB2b ? 'b2b' : 'b2c',
    customerName: isB2b && header.agentOrAgency.isNotEmpty
        ? header.agentOrAgency
        : header.customer,
    agencyName: isB2b ? header.agentOrAgency : '',
    agentId: isB2b ? header.agentId : '',
    phone: phone,
    email: header.email,
    dept: _deptFor(draft.type),
    serviceCategory: draft.type.label,
    items: items,
    discountPkr: discount,
    notes: notes.toString(),
    subtotalPkr: subtotal,
    totalPkr: subtotal - discount,
    quotationNetPkr: netInt,
  );
}
