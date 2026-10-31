/// Quotation builder — mirrors the Sheets system's QUOTATION tab form.
///
/// Field inventory (exact, from the study):
/// Header: Client Type (B2C/B2B), Quotation No, Date, Status, Document
/// Title (per type), Readiness check, Proforma theme (per-quotation
/// override of the admin-only DocumentSettings.documentTheme).
/// Customer & trip: Customer, Contact, WhatsApp, Email, Nationality, City,
/// Adults/Children/Infants/Total Pax, Take-off/Return dates, Trip Days,
/// Type, Prepared By, Valid Until, Remarks, Agent/Agency + Agent Code (B2B).
/// Blocks (per type's H/V/T/O sections): Hotel (City, Hotel, Stars, Meters
/// from Haram, Room Type, Rooms, Pax, Check-in/out, Nights auto, Rate,
/// Total SAR, Basis, extra beds count + bed/night rate); Visa (Visa Type,
/// Duration, Category one line per Adult/Child/Infant, Pax, Rate,
/// Total SAR); Transport & Ziyarat (Service, Route, Vehicle, Date, Basis,
/// Qty, Rate, Currency, Total, Category); Flights/Tours/Other (Service,
/// Route, Details, Class, Type, Date, Basis, Qty, Rate, Currency, Total,
/// Category).
/// Price summary: subtotals (SAR) → GROSS TOTAL (SAR) → ROE (1 SAR = PKR,
/// default 77, per quotation) → SAR-in-PKR + PKR items → GROSS TOTAL (PKR)
/// → Discount (None/Percentage/SAR Amount/PKR Amount/Round To Total) →
/// NET TOTAL (PKR) + NET (SAR) + Adult package rate + per-person rate.
/// Payments: Date/Method/Reference/Amount (PKR), Total Received vs
/// Remaining Balance. Terms 1–6 + payment note (from company settings).
/// Actions: New / Save / Open / Duplicate / Update Status / Prepare for
/// Print / Export PDF / Add service from catalog / Print voucher /
/// Bookings & search.
///
/// This screen is presentation + client-side assembly. Saves, numbering,
/// PDFs, and sync stay with the deployed Apps Script web app (the system
/// of record). No email-sending step exists in the real system — none is
/// added here.
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/export/pdf_branding.dart'
    show mfDocSettings, mfLogoBytes;
import '../../../core/utils/export/pdf_deliver.dart';
import '../../../core/utils/export/print_language.dart';
import '../../../data/models/cms_models.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../widgets/admin_ui.dart';
import 'admin_quotation_models.dart';
import 'document/document_models.dart';
import 'document/document_pdf.dart';
import 'document/document_pdf_fonts.dart';
import 'document/document_wiring.dart';

/// Builder for one quotation. `type` selects the visible blocks (H/V/T/O);
/// `header` carries the customer's trip data; `viewer` is for scope notes.
class AdminQuotationBuilder extends StatefulWidget {
  const AdminQuotationBuilder({
    required this.viewer,
    required this.header,
    this.type = QuotationType.umrahFullPackage,
    super.key,
  });

  final StaffMember viewer;
  final QuotationHeader header;
  final QuotationType type;

  @override
  State<AdminQuotationBuilder> createState() => _AdminQuotationBuilderState();
}

class _AdminQuotationBuilderState extends State<AdminQuotationBuilder> {
  late QuotationType _type;
  late QuotationHeader _header;
  late QuotationClientType _clientType;
  late QuotationStatus _status;
  late double _roe;
  late DiscountType _discountType;

  /// Per-quotation proforma theme override. Defaults to the backend's
  /// admin-only `DocumentSettings.documentTheme` (premium); the wired-up
  /// backend passes the setting in and this is only the local override.
  late DocumentTheme _theme;

  /// Per-quotation language override. Defaults to English; Urdu renders
  /// the full document right-to-left in Noto Naskh Arabic (shaped).
  /// The wired-up backend passes this to
  /// `QuotationDocument.fromBuilder(language: ...)` on Export PDF.
  late DocumentLanguage _language;
  int _step = 0;

  // Line blocks (client-side working copies; masters pre-fill in the
  // wired-up backend, overrides recorded in LINE ITEMS + AUDIT LOG).
  final List<HotelLine> _hotels = [];
  final List<VisaLine> _visas = [];
  final List<TransportLine> _transport = [];
  final List<ServiceLine> _services = [];
  final List<QuotationPayment> _payments = [];

  @override
  void initState() {
    super.initState();
    _type = widget.type;
    _header = widget.header;
    _clientType = widget.header.clientType;
    _status = widget.header.status;
    _roe = QuotationPricing.defaultRoe;
    _discountType = DiscountType.none;
    _theme = DocumentTheme.premium;
    _language = DocumentLanguage.english;
  }

  QuotationPricing get _pricing => QuotationPricing(roe: _roe, discountType: _discountType);

  double get _received =>
      _payments.fold(0.0, (s, p) => s + p.amountPkr);

  /// Readiness check — the checks the QUOTATION tab shows before save.
  List<({String label, bool ok})> get _readiness => [
        (
          label: 'Customer name',
          ok: _header.customer.trim().isNotEmpty
        ),
        (
          label: 'Adults/Children/Infants pax',
          ok: _header.totalPax > 0
        ),
        (
          label: 'Take-off and return dates',
          ok: _header.takeOff != null && _header.returnDate != null
        ),
        (
          label: 'At least one priced line',
          ok: _hotels.isNotEmpty ||
              _visas.isNotEmpty ||
              _transport.isNotEmpty ||
              _services.isNotEmpty
        ),
        (
          label: _clientType == QuotationClientType.b2b
              ? 'Agent / Agency + Agent Code (B2B)'
              : 'Client type B2C',
          ok: _clientType == QuotationClientType.b2c ||
              (_header.agentOrAgency.trim().isNotEmpty &&
                  _header.agentCode.trim().isNotEmpty)
        ),
      ];

  bool get _ready => _readiness.every((r) => r.ok);

  /// Ensures the document renderers' fonts + logos are loaded, then
  /// applies the settings-driven logo override when the admin set a
  /// `logoUrl`. Called once per export; `DocPdfFonts.init` is idempotent
  /// in practice (re-init reloads — cheap enough for a per-export call,
  /// and it keeps the override fresh if the admin changed the URL).
  static bool _fontsReady = false;

  Future<void> _ensurePdfFonts(Map<String, dynamic>? settings) async {
    if (!_fontsReady) {
      await DocPdfFonts.init(
        (name) => rootBundle.load('assets/pdf/$name').then(
              (d) => d.buffer.asUint8List(),
            ),
      );
      _fontsReady = true;
    }
    // Settings-driven logo: when the admin set logoUrl, the fetched
    // bytes replace the bundled lockup for this session's renders.
    final logoBytes = await mfLogoBytes();
    // mfLogoBytes falls back to the bundled asset, which DocPdfFonts
    // already loaded — only override when the URL actually produced
    // something different. We detect that by checking the settings key
    // directly: if logoUrl is set, the bytes came from the URL.
    final url = (settings?['logoUrl'] as String?)?.trim();
    if (url != null && url.isNotEmpty && logoBytes != null) {
      DocPdfFonts.overrideLogos(white: logoBytes);
    }
  }

  /// Export PDF — the wired path the audit found missing. Builds a real
  /// [QuotationDocument] from the builder's own state (lines, header,
  /// pricing, settings), asks the print-language gate first, then renders
  /// through the theme dispatch and downloads the file.
  Future<void> _exportPdf() async {
    final lang = await showPrintLanguageDialog(context);
    if (lang == null) return; // user cancelled — no document.
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final settings = await mfDocSettings();
      await _ensurePdfFonts(settings);
      final company = DocumentCompany.fromSettings(settings);
      final sections = buildQuotationSections(
        hotels: _hotels,
        visas: _visas,
        transport: _transport,
        services: _services,
        roe: _roe,
      );
      final pricing = buildQuotationPricing(
        hotels: _hotels,
        visas: _visas,
        transport: _transport,
        services: _services,
        roe: _roe,
        discountType: _discountType,
        payments: _payments,
      );
      final doc = QuotationDocument.fromBuilder(
        theme: _theme,
        language: lang,
        company: company,
        type: _type,
        header: _header,
        pricing: pricing,
        sections: sections,
        terms: loadQuotationTerms(settings, lang),
        included: loadIncluded(settings),
        excluded: loadExcluded(settings),
        journeyTitle: _journeyTitle(),
        journeyRoute: _journeyRoute(),
      );
      final bytes = await renderQuotationPdf(doc);
      final title =
          '${doc.quotationNo.isEmpty ? 'quotation' : doc.quotationNo}-${_header.customer}';
      await deliverPdf(bytes, title);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not build the PDF: $e')),
      );
    }
  }

  /// Print voucher — price-free by construction. Builds the voucher from
  /// the builder's lines with amounts stripped (the issue guard throws if
  /// any amount slips through), then the same language gate + download.
  Future<void> _printVoucher() async {
    final lang = await showPrintLanguageDialog(context);
    if (lang == null) return;
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final settings = await mfDocSettings();
      await _ensurePdfFonts(settings);
      final company = DocumentCompany.fromSettings(settings);
      final sections = buildVoucherSections(
        hotels: _hotels,
        visas: _visas,
        transport: _transport,
        services: _services,
        roe: _roe,
      );
      final doc = VoucherDocument.issue(
        theme: _theme,
        language: lang,
        company: company,
        // Voucher numbers are issued by the web app under its lock; a
        // builder preview carries no number yet.
        voucherNo: '',
        scope: _voucherScope(),
        customer: _header.customer,
        adults: _header.adults,
        children: _header.children,
        infants: _header.infants,
        takeOff: _header.takeOff,
        returnDate: _header.returnDate,
        preparedBy: _header.preparedBy,
        sections: sections,
      );
      final bytes = await renderVoucherPdf(doc);
      final title =
          'voucher-${_header.customer.isEmpty ? 'draft' : _header.customer}';
      await deliverPdf(bytes, title);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not build the voucher: $e')),
      );
    }
  }

  /// The voucher scope follows the quotation type: a full package gets a
  /// FULL voucher; single-block types map to their block's scope.
  VoucherScope _voucherScope() {
    switch (_type) {
      case QuotationType.umrahFullPackage:
      case QuotationType.tourPackage:
      case QuotationType.customOther:
        return VoucherScope.full;
      case QuotationType.hotel:
        return VoucherScope.hotel;
      case QuotationType.umrahVisa:
      case QuotationType.visitVisa:
        return VoucherScope.visa;
      case QuotationType.transportZiyarat:
        return VoucherScope.transport;
      case QuotationType.airTicket:
        return VoucherScope.flight;
    }
  }

  String _journeyTitle() {
    final days = _header.tripDays;
    final pax = _header.totalPax;
    final bits = <String>[];
    if (days != null) bits.add('$days days');
    if (pax > 0) bits.add('$pax travellers');
    return bits.join(' · ');
  }

  String _journeyRoute() {
    // Route is derived from the transport lines when present.
    final routes =
        _transport.map((t) => t.route).where((r) => r.isNotEmpty).toList();
    return routes.isEmpty ? '' : routes.first;
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps();
    final step = steps[_step.clamp(0, steps.length - 1)];
    final isLast = _step == steps.length - 1;
    return Scaffold(
      backgroundColor: cc.paper,
      appBar: AppBar(
        backgroundColor: cc.surface,
        elevation: 0,
        title: Text(
          _header.quotationNo.isEmpty
              ? 'New quotation — ${_type.label}'
              : '${_header.quotationNo} — ${_type.label}',
          style: AppType.h3(color: cc.textPrimary),
        ),
        actions: [
          _actionMenu(),
        ],
      ),
      body: Column(
        children: [
          // Custom step rail — the builder's signature. Numbered markers
          // are legitimate here: the quotation flow is a genuine
          // sequence where order carries information.
          _StepRail(
            steps: steps,
            current: _step,
            onTap: (i) => setState(() => _step = i),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  // E1: the working surface sits ON the page.
                  child: Container(
                    padding: const EdgeInsets.all(AppSpace.xl),
                    decoration: BoxDecoration(
                      color: cc.surface,
                      borderRadius:
                          BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: cc.line),
                      boxShadow: AppShadows.e1,
                    ),
                    child: step.content,
                  ),
                ),
              ),
            ),
          ),
          // Sticky action bar (E2): the quotation's actions are always
          // one tap away, never scrolled out of reach.
          _ActionBar(
            canGoBack: _step > 0,
            onBack: () => setState(() => _step--),
            isLast: isLast,
            onNext: () => setState(() => _step++),
            ready: _ready,
            onSave: () {},
            onExportPdf: _exportPdf,
            onPrintVoucher: _printVoucher,
          ),
        ],
      ),
    );
  }

  /// The MavensFLY menu actions, in the study's order.
  Widget _actionMenu() {
    return PopupMenuButton<QuotationAction>(
      icon: const Icon(Icons.more_vert),
      tooltip: 'Quotation actions',
      onSelected: (a) {
        // Wired-up backend: these call the web app (save/numbering/PDF)
        // or open the matching screen (open/duplicate/status/voucher).
        // This build presents the action grammar; side effects stay
        // with the system of record.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${a.label} — connects to the web app')),
        );
      },
      itemBuilder: (_) => [
        for (final a in QuotationAction.values)
          PopupMenuItem(value: a, child: Text(a.label)),
      ],
    );
  }

  /// The builder's steps as (title, icon, content) — the rail renders
  /// the titles + icons, the panel renders the content.
  List<({String title, IconData icon, Widget content})> _steps() {
    return [
      (
        title: 'Type & customer',
        icon: Icons.person_outline,
        content: _typeAndCustomer(),
      ),
      if (_type.showsHotels)
        (
          title: 'Hotels',
          icon: Icons.hotel_outlined,
          content: _hotelBlock(),
        ),
      if (_type.showsVisas)
        (
          title: 'Visas',
          icon: Icons.badge_outlined,
          content: _visaBlock(),
        ),
      if (_type.showsTransport)
        (
          title: 'Transport & Ziyarat',
          icon: Icons.directions_bus_outlined,
          content: _transportBlock(),
        ),
      if (_type.showsOther)
        (
          title: 'Flights / Tours / Other',
          icon: Icons.flight_outlined,
          content: _serviceBlock(),
        ),
      (
        title: 'Price summary',
        icon: Icons.payments_outlined,
        content: _priceSummary(),
      ),
      (
        title: 'Payments & review',
        icon: Icons.receipt_long_outlined,
        content: _paymentsAndReview(),
      ),
    ];
  }

  // ── Step 1: type & customer ──────────────────────────────────────────

  Widget _typeAndCustomer() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Quotation type'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in QuotationType.values)
              _choiceChip(
                label: '${t.label} (${t.code})',
                selected: _type == t,
                onSelected: (_) => setState(() => _type = t),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _blockTitle('Header'),
        _kv('Client Type', _clientType.label),
        _kv('Quotation No',
            _header.quotationNo.isEmpty
                ? 'Issued on save by the web app'
                : _header.quotationNo),
        _kv('Status', _status.label),
        _kv('Document Title',
            _header.documentTitle.isEmpty ? 'Per type' : _header.documentTitle),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final c in QuotationClientType.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _choiceChip(
                  label: c.label,
                  selected: _clientType == c,
                  onSelected: (_) =>
                      setState(() => _clientType = c),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _blockTitle('Customer & trip'),
        _kv('Customer', _header.customer),
        _kv('Contact', _header.contact),
        _kv('WhatsApp', _header.whatsapp),
        _kv('Email', _header.email),
        _kv('Nationality', _header.nationality),
        _kv('City', _header.city),
        _kv('Adults', '${_header.adults}'),
        _kv('Children', '${_header.children}'),
        _kv('Infants', '${_header.infants}'),
        _kv('Total Pax', '${_header.totalPax}'),
        _kv('Trip Days', '${_header.tripDays ?? '—'}'),
        _kv('Prepared By', _header.preparedBy),
        _kv('Valid Until', 'Defaults to 3 days from date'),
        _kv('Remarks', _header.remarks),
        if (_clientType == QuotationClientType.b2b) ...[
          _kv('Agent / Agency', _header.agentOrAgency),
          _kv('Agent Code', _header.agentCode),
        ],
      ],
    );
  }

  // ── Blocks ───────────────────────────────────────────────────────────

  Widget _hotelBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Hotel lines'),
        _blockNote(
            'City, Hotel, Stars, Meters from Haram, Room Type, Rooms, Pax, '
            'Check-in/out, Nights (auto from dates), Rate, Total (SAR), '
            'Basis (Per Person/Per Room from master, editable), extra beds '
            '(count + bed/night rate). Master rate pre-fills; overrides are '
            'recorded in LINE ITEMS + AUDIT LOG.'),
        if (_hotels.isEmpty)
          _emptyBlock('No hotel lines yet — add the first from the catalog.'),
        for (var i = 0; i < _hotels.length; i++) _hotelRow(_hotels[i], i),
        _addLineButton('Add hotel line', () {
          setState(() => _hotels.add(const HotelLine()));
        }),
      ],
    );

  }
  Widget _hotelRow(HotelLine h, int i) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        side: BorderSide(color: cc.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Hotel line ${i + 1}',
                      style: AppType.body(color: cc.textPrimary)
                          .copyWith(fontWeight: FontWeight.w600)),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  tooltip: 'Remove line',
                  onPressed: () => setState(() => _hotels.removeAt(i)),
                ),
              ],
            ),
            _kv('Hotel', h.hotel.isEmpty ? '—' : h.hotel),
            _kv('City / Stars / Meters',
                '${h.city} / ${h.stars} / ${h.metersFromHaram}'),
            _kv('Room Type / Rooms / Pax',
                '${h.roomType} / ${h.rooms} / ${h.pax}'),
            _kv('Nights (auto)', '${h.nights ?? '—'}'),
            _kv('Rate (SAR)', '${h.rateSar}'),
            _kv('Basis', h.basis.label),
            _kv('Extra beds',
                '${h.extraBeds} × ${h.extraBedRatePerNightSar}/night'),
          ],
        ),
      ),
    );
  }

  Widget _visaBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Visa lines'),
        _blockNote(
            'Visa Type, Duration, Category (one line per Adult/Child/Infant), '
            'Pax, Rate, Total (SAR).'),
        if (_visas.isEmpty)
          _emptyBlock('No visa lines yet.'),
        for (var i = 0; i < _visas.length; i++)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              side: BorderSide(color: cc.line),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Visa line ${i + 1} — ${_visas[i].category}',
                            style: AppType.body(color: cc.textPrimary)
                                .copyWith(fontWeight: FontWeight.w600)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 18),
                        tooltip: 'Remove line',
                        onPressed: () => setState(() => _visas.removeAt(i)),
                      ),
                    ],
                  ),
                  _kv('Visa Type / Duration',
                      '${_visas[i].visaType} / ${_visas[i].duration}'),
                  _kv('Pax', '${_visas[i].pax}'),
                  _kv('Rate (SAR)', '${_visas[i].rateSar}'),
                ],
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            for (final cat in ['Adult', 'Child', 'Infant'])
              OutlinedButton(
                onPressed: () => setState(
                    () => _visas.add(VisaLine(category: cat))),
                child: Text('Add $cat line'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _transportBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Transport & Ziyarat lines'),
        _blockNote(
            'Service, Route, Vehicle, Date, Basis, Qty, Rate, Currency, '
            'Total, Category.'),
        if (_transport.isEmpty) _emptyBlock('No transport lines yet.'),
        for (var i = 0; i < _transport.length; i++)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              side: BorderSide(color: cc.line),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                            'Line ${i + 1} — ${_transport[i].service.isEmpty ? '—' : _transport[i].service}',
                            style: AppType.body(color: cc.textPrimary)
                                .copyWith(fontWeight: FontWeight.w600)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 18),
                        tooltip: 'Remove line',
                        onPressed: () =>
                            setState(() => _transport.removeAt(i)),
                      ),
                    ],
                  ),
                  _kv('Route / Vehicle',
                      '${_transport[i].route} / ${_transport[i].vehicle}'),
                  _kv('Basis / Qty',
                      '${_transport[i].basis.label} / ${_transport[i].qty}'),
                  _kv('Rate',
                      '${_transport[i].rate} ${_transport[i].currency}'),
                  _kv('Category', _transport[i].category),
                ],
              ),
            ),
          ),
        _addLineButton('Add transport / ziyarat line', () {
          setState(() => _transport.add(const TransportLine()));
        }),
      ],
    );
  }

  Widget _serviceBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Flights / Tours / Other services'),
        _blockNote(
            'Service, Route, Details, Class, Type, Date, Basis, Qty, Rate, '
            'Currency, Total, Category — from the SERVICE CATALOG.'),
        if (_services.isEmpty) _emptyBlock('No service lines yet.'),
        for (var i = 0; i < _services.length; i++)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              side: BorderSide(color: cc.line),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                            'Line ${i + 1} — ${_services[i].service.isEmpty ? '—' : _services[i].service}',
                            style: AppType.body(color: cc.textPrimary)
                                .copyWith(fontWeight: FontWeight.w600)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 18),
                        tooltip: 'Remove line',
                        onPressed: () =>
                            setState(() => _services.removeAt(i)),
                      ),
                    ],
                  ),
                  _kv('Route / Details',
                      '${_services[i].route} / ${_services[i].details}'),
                  _kv('Class / Type',
                      '${_services[i].travelClass} / ${_services[i].type}'),
                  _kv('Basis / Qty',
                      '${_services[i].basis.label} / ${_services[i].qty}'),
                  _kv('Rate',
                      '${_services[i].rate} ${_services[i].currency}'),
                  _kv('Category', _services[i].category),
                ],
              ),
            ),
          ),
        _addLineButton('Add service from catalog', () {
          setState(() => _services.add(const ServiceLine()));
        }),
      ],
    );
  }

  // ── Price summary ────────────────────────────────────────────────────

  Widget _priceSummary() {
    final p = _pricing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Price summary'),
        _blockNote(
            'SAR is the calculation currency. A saved quotation FREEZES its '
            'rates + ROE — later master changes never re-price old quotes.'),
        Card(
          elevation: 0,
          // E2: the price panel is the most important object on the
          // step — border + ink-tinted shadow lift it off the page.
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: cc.line),
          ),
          shadowColor: cc.ink800.withValues(alpha: .16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _moneyRow('Subtotal — Hotels (SAR)', p.hotelSubtotalSar, 'SAR'),
                _moneyRow('Subtotal — Visas (SAR)', p.visaSubtotalSar, 'SAR'),
                _moneyRow('Subtotal — Transport (SAR)',
                    p.transportSubtotalSar, 'SAR'),
                _moneyRow('Subtotal — Other (SAR)', p.otherSubtotalSar, 'SAR'),
                const Divider(),
                _moneyRow('GROSS TOTAL (SAR)', p.grossTotalSar, 'SAR',
                    strong: true),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('ROE (1 SAR = PKR)',
                        style: AppType.body(color: cc.textPrimary)),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 96,
                      height: 40,
                      child: TextFormField(
                        initialValue: '$_roe',
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        // 40px field with a visible focus ring (E3).
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                            borderSide: BorderSide(color: cc.line),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                            borderSide: BorderSide(color: cc.line),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                            borderSide:
                                BorderSide(color: cc.ink500, width: 2),
                          ),
                        ),
                        onChanged: (v) => setState(
                            () => _roe = double.tryParse(v) ?? _roe),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('per quotation',
                        style: AppType.bodySmall(color: cc.textTertiary)),
                  ],
                ),
                const SizedBox(height: 12),
                _moneyRow('SAR in PKR', p.sarInPkr, 'PKR'),
                _moneyRow('PKR items', p.pkrItems, 'PKR'),
                _moneyRow('GROSS TOTAL (PKR)', p.grossTotalPkr, 'PKR',
                    strong: true),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Discount',
                        style: AppType.body(color: cc.textPrimary)),
                    const SizedBox(width: 12),
                    Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        border: Border.all(color: cc.line),
                        borderRadius:
                            BorderRadius.circular(AppRadius.xs),
                      ),
                      child: DropdownButton<DiscountType>(
                        value: _discountType,
                        underline: const SizedBox.shrink(),
                        items: [
                          for (final d in DiscountType.values)
                            DropdownMenuItem(
                                value: d, child: Text(d.label)),
                        ],
                        onChanged: (d) =>
                            setState(() => _discountType = d ?? _discountType),
                      ),
                    ),
                  ],
                ),
                _moneyRow('Discount (PKR)', p.discountPkr, 'PKR'),
                const SizedBox(height: 12),
                // NET TOTAL hero band — the single most important number
                // on the step gets its own signature moment: deep-navy
                // gradient, white tabular price type, ROE context line.
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.lg, vertical: AppSpace.lg),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [cc.ink800, cc.ink500],
                    ),
                    borderRadius:
                        BorderRadius.circular(AppRadius.sm),
                    boxShadow: AppShadows.e2,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'NET TOTAL (PKR)',
                        style: AppType.eyebrow(
                                color: Colors.white
                                    .withValues(alpha: .72))
                            .copyWith(
                                fontSize: 11,
                                letterSpacing: 1.4),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'PKR ${p.netTotalPkr.toStringAsFixed(0)}',
                        style: AppType.price(color: Colors.white)
                            .copyWith(fontSize: 34),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'NET (SAR) ${p.netTotalSar.toStringAsFixed(0)} · '
                        'ROE $_roe',
                        style: AppType.bodySmall(
                                color: Colors.white
                                    .withValues(alpha: .78))
                            .copyWith(fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _moneyRow(String label, double value, String ccy,
      {bool strong = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
              child: Text(label,
                  style: AppType.bodySmall(color: cc.textSecondary))),
          // Tabular figures keep money columns aligned as they change.
          Text(
            '$ccy ${value.toStringAsFixed(0)}',
            style: AppType.body(color: cc.textPrimary).copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [
                ui.FontFeature.tabularFigures()
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Payments & review ────────────────────────────────────────────────

  Widget _paymentsAndReview() {
    final p = _pricing;
    final remaining = p.netTotalPkr - _received;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Payments'),
        _blockNote(
            'Date / Method / Reference / Amount (PKR) / Recorded By — '
            'recorded against the quotation.'),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            side: BorderSide(color: cc.line),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (_payments.isEmpty)
                  Text('No payments recorded.',
                      style: AppType.bodySmall(color: cc.textTertiary)),
                for (final pay in _payments)
                  _kv('${pay.date ?? '—'} — ${pay.method}',
                      'PKR ${pay.amountPkr.toStringAsFixed(0)}'
                      '${pay.reference.isEmpty ? '' : ' (${pay.reference})'}'),
                const Divider(),
                _moneyRow('Total Received (PKR)', _received, 'PKR'),
                _moneyRow('Remaining Balance (PKR)', remaining, 'PKR',
                    strong: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _blockTitle('Review before save'),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            side: BorderSide(color: cc.line),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _kv('Type', '${_type.label} (${_type.code})'),
                _kv('Client', _clientType.label),
                _kv('Pax',
                    '${_header.adults}A / ${_header.children}C / ${_header.infants}I'),
                _kv('Status', _status.label),
                _kv('NET TOTAL',
                    'PKR ${p.netTotalPkr.toStringAsFixed(0)}'),
                _kv('Readiness',
                    _ready ? 'All checks pass' : 'Some checks incomplete'),
                _kv('Terms', 'Terms 1–6 + payment note (company settings)'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _blockTitle('Proforma theme'),
        _blockNote(
            'Which proforma renders on Export PDF. Defaults to the '
            'admin-only backend setting (Premium); this overrides it for '
            'this quotation only.'),
        Row(
          children: [
            for (final t in DocumentTheme.values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ConsoleSelectCard(
                    label: t == DocumentTheme.premium
                        ? 'Premium — 4-page magazine'
                        : 'Simple — 1-page dense',
                    selected: _theme == t,
                    onSelected: (v) {
                      if (v) setState(() => _theme = t);
                    },
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _blockTitle('Document language'),
        _blockNote(
            'Which language renders on Export PDF. Urdu is fully '
            'right-to-left in Naskh type — for clients who read Urdu. '
            'Defaults to English; this overrides it for this quotation only.'),
        Row(
          children: [
            for (final l in DocumentLanguage.values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ConsoleSelectCard(
                    label: l == DocumentLanguage.english
                        ? 'English'
                        : 'Urdu — اردو',
                    selected: _language == l,
                    onSelected: (v) {
                      if (v) setState(() => _language = l);
                    },
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _readinessCard(),
        const SizedBox(height: 8),
        Text(
          'Save issues the MFLY-<TYPE>-<YEAR>-<NNNN> number via the web app '
          'and stores the full JSON snapshot (rates + ROE frozen). Export '
          'PDF renders via PDFShift to Drive — no email step exists in the '
          'system.',
          style: AppType.bodySmall(color: cc.textTertiary),
        ),
      ],
    );
  }

  // ── Small builders ───────────────────────────────────────────────────

  Widget _blockTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t,
            style: AppType.h3(color: cc.textPrimary)),
      );

  /// Brand-styled choice chip: navy fill when selected, no checkmark
  /// (the fill IS the state), pill radius from the token scale.
  Widget _choiceChip({
    required String label,
    required bool selected,
    required ValueChanged<bool> onSelected,
  }) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: onSelected,
      showCheckmark: false,
      selectedColor: cc.ink800,
      backgroundColor: cc.surface,
      side: BorderSide(color: selected ? cc.ink800 : cc.line),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill)),
      labelStyle: AppType.bodySmall(
        color: selected ? Colors.white : cc.textSecondary,
      ).copyWith(
        fontSize: 13,
        fontWeight:
            selected ? FontWeight.w700 : FontWeight.w500,
      ),
      padding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }

  /// Readiness checklist as real checklist UI: a bordered card with an
  /// "X/5 ready" status pill, a progress bar, and checkbox rows. Every
  /// rule is still the same _readiness data that gates the final save —
  /// presentation only.
  Widget _readinessCard() {
    final checks = _readiness;
    final done = checks.where((r) => r.ok).length;
    final allDone = done == checks.length;
    return Container(
      padding: const EdgeInsets.all(AppSpace.md + 4),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Readiness check',
                  style: AppType.h3(color: cc.textPrimary)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (allDone ? cc.success : cc.warning)
                      .withValues(alpha: .14),
                  borderRadius:
                      BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '$done/${checks.length} ready',
                  style: AppType.bodySmall(
                          color:
                              allDone ? cc.success : cc.warning)
                      .copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.smd),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: checks.isEmpty ? 0 : done / checks.length,
              minHeight: 6,
              backgroundColor: cc.mist,
              valueColor: AlwaysStoppedAnimation(
                  allDone ? cc.success : cc.ink500),
            ),
          ),
          const SizedBox(height: AppSpace.smd),
          for (final r in checks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ConsoleSelectCard(
                label: r.label,
                selected: r.ok,
                // Display-only: readiness is computed from the form, so
                // there is no tap target — the button IS the state
                // (navy = ready, ring = pending).
              ),
            ),
        ],
      ),
    );
  }

  Widget _blockNote(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(t, style: AppType.bodySmall(color: cc.textTertiary)),
      );

  Widget _emptyBlock(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(t,
            style: AppType.bodySmall(color: cc.textTertiary)
                .copyWith(fontStyle: FontStyle.italic)),
      );

  Widget _addLineButton(String label, VoidCallback onPressed) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.add, size: 18),
          label: Text(label),
        ),
      );

  Widget _kv(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 170,
            child: Text(label,
                style: AppType.bodySmall(color: cc.textTertiary)),
          ),
          Expanded(
            child: Text(value,
                style: AppType.bodySmall(color: cc.textPrimary)),
          ),
        ],
      ),
    );
  }
}

/// Horizontal step rail for the quotation builder — numbered markers
/// for a genuine sequence. Done = success check, current = navy fill,
/// todo = muted. Tappable; 160ms transitions, no layout shift.
class _StepRail extends StatelessWidget {
  const _StepRail({
    required this.steps,
    required this.current,
    required this.onTap,
  });

  final List<({String title, IconData icon, Widget content})> steps;
  final int current;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg, vertical: AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.surface,
        border: Border(bottom: BorderSide(color: cc.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0)
                Container(
                  width: 28,
                  height: 2,
                  margin:
                      const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                  decoration: BoxDecoration(
                    color: i <= current ? cc.ink500 : cc.line,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              _RailStep(
                index: i,
                title: steps[i].title,
                state: i < current
                    ? _RailState.done
                    : i == current
                        ? _RailState.current
                        : _RailState.todo,
                onTap: () => onTap(i),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _RailState { done, current, todo }

class _RailStep extends StatelessWidget {
  const _RailStep({
    required this.index,
    required this.title,
    required this.state,
    required this.onTap,
  });

  final int index;
  final String title;
  final _RailState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final done = state == _RailState.done;
    final current = state == _RailState.current;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm, vertical: AppSpace.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done
                    ? cc.success
                    : current
                        ? cc.ink800
                        : cc.mist,
              ),
              alignment: Alignment.center,
              child: done
                  ? const Icon(Icons.check,
                      size: 16, color: Colors.white)
                  : Text(
                      '${index + 1}',
                      style: AppType.bodySmall(
                              color: current
                                  ? Colors.white
                                  : cc.textSecondary)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
            ),
            const SizedBox(width: AppSpace.sm),
            Text(
              title,
              style: AppType.bodySmall(
                color: current
                    ? cc.ink800
                    : done
                        ? cc.textPrimary
                        : cc.textTertiary,
              ).copyWith(
                fontSize: 12.5,
                fontWeight: current
                    ? FontWeight.w700
                    : done
                        ? FontWeight.w600
                        : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sticky action bar (E2) pinned to the bottom of the builder: the
/// quotation's actions are always one tap away. Exactly one primary
/// action per view — Next while building, Save on the review step
/// (enabled only when every readiness check passes).
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.canGoBack,
    required this.onBack,
    required this.isLast,
    required this.onNext,
    required this.ready,
    required this.onSave,
    required this.onExportPdf,
    required this.onPrintVoucher,
  });

  final bool canGoBack;
  final VoidCallback onBack;
  final bool isLast;
  final VoidCallback onNext;
  final bool ready;
  final VoidCallback onSave;
  final VoidCallback onExportPdf;
  final VoidCallback onPrintVoucher;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg, vertical: AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.surface,
        border: Border(top: BorderSide(color: cc.line)),
        // E2, lifted upward: the bar floats above the page.
        boxShadow: const [
          BoxShadow(
            color: Color(0x14004577),
            blurRadius: 18,
            offset: Offset(0, -5),
          ),
        ],
      ),
      child: Row(
        children: [
          if (canGoBack)
            TextButton(onPressed: onBack, child: const Text('Back')),
          // Wrap (not Row+Spacer): the trailing buttons wrap instead of
          // clipping on a narrow console. Build check: check_toolbars.mjs.
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              children: [
                if (isLast) ...[
                  OutlinedButton.icon(
                    onPressed: onPrintVoucher,
                    icon:
                        const Icon(Icons.receipt_long_outlined, size: 18),
                    label: const Text('Print voucher'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onExportPdf,
                    icon: const Icon(Icons.picture_as_pdf_outlined,
                        size: 18),
                    label: const Text('Export PDF'),
                  ),
                  FilledButton.icon(
                    onPressed: ready ? onSave : null,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Save quotation'),
                  ),
                ] else
                  FilledButton(
                    onPressed: onNext,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Next'),
                        SizedBox(width: 6),
                        Icon(Icons.arrow_forward, size: 16),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
