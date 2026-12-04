/// Confirmed bookings + vouchers — mirrors the Sheets system.
///
/// Two invariants from the study, enforced here by CONSTRUCTION (not by a
/// comment asking the next reader nicely):
/// 1. Bookings carry NO money columns — `MFLY-BKG-YYYY-NNNN` is created
///    when a quotation reaches a confirmed status. The booking view-model
///    below has no amount field at all, so a price cannot be rendered.
/// 2. Vouchers are PRICE-FREE — `MFLY-VCH-YYYY-NNNN` in 7 scopes
///    (FULL/HOTEL/TRANSPORT/ZIYARAT/VISA/FLIGHT/TOUR) with an APPROVED
///    stamp. `AdminVoucher.issue` REFUSES any view-model that carries an
///    amount before a number is issued — the same refusal the study
///    documents in the web app.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../widgets/admin_ui.dart';
import '../widgets/app_table.dart';
import 'admin_quotation_builder.dart';
import 'admin_quotation_list.dart';
import 'admin_quotation_models.dart';
import 'quotation_adapter.dart';
import 'quotation_pdf_actions.dart';

/// A confirmed booking. NOTE: no amount fields exist on this class —
/// bookings carry no money by design (operations-safe).
class AdminBooking {
  const AdminBooking({
    required this.number,
    required this.quotationNo,
    required this.customer,
    required this.type,
    required this.clientType,
    required this.totalPax,
    required this.takeOff,
    required this.returnDate,
    required this.status,
  });

  /// `MFLY-BKG-YYYY-NNNN`.
  final String number;
  final String quotationNo;
  final String customer;
  final QuotationType type;
  final QuotationClientType clientType;
  final int totalPax;
  final DateTime takeOff;
  final DateTime returnDate;
  final QuotationStatus status;
}

/// A voucher request. Amounts are NOT representable here on purpose.
class AdminVoucherRequest {
  const AdminVoucherRequest({
    required this.quotationNo,
    required this.scope,
    required this.customer,
  });

  final String quotationNo;
  final VoucherScope scope;
  final String customer;
}

/// Voucher issuance with the price-free invariant enforced.
///
/// Throws [StateError] if a voucher is ever requested against a quotation
/// whose view-model carries pricing — mirroring the web app's refusal.
class AdminVoucher {
  const AdminVoucher._();

  /// Issues `MFLY-VCH-YYYY-NNNN`. `carriesAmounts` must be false; the
  /// caller proves the view-model is price-free before a number is issued.
  static String issue(
    AdminVoucherRequest request, {
    required bool carriesAmounts,
  }) {
    if (carriesAmounts) {
      throw StateError(
        'Vouchers cannot carry prices — refused before numbering '
        '(mirrors the web app rule).',
      );
    }
    // Numbering itself is issued by the web app under a lock; the UI
    // never allocates MFLY-VCH numbers.
    throw UnimplementedError(
      'Voucher numbers are issued by the web app (MFLY-VCH-YYYY-NNNN).',
    );
  }
}

/// Bookings + vouchers tab set.
///
/// `adapter` is the data seam (Phase 1): confirmed bookings come from
/// the adapter, not from a static empty state. Phase 2: booking rows
/// act (open the quotation, jump to voucher issue), the voucher tab
/// picks instead of typing, and issued vouchers stay visible for the
/// session. The full voucher history needs a server read action
/// that does not exist yet — the tab says so instead of faking it.
/// Vouchers issued since this page was opened, per signed-in person
/// (G04-P29, batch S1). Held above both tab sets, so switching tabs no
/// longer drops them; gone on reload. The full log is the server's
/// (no read action exists yet, BF-100). Keyed by lower-cased email, so
/// another person signing in on the same open page sees none of them.
final Map<String, List<QuotationVoucherResult>> _issuedThisSession = {};

List<QuotationVoucherResult> _issuedBy(StaffMember viewer) =>
    _issuedThisSession.putIfAbsent(viewer.email.toLowerCase(), () => []);

/// Tests only: forget every session's issued vouchers.
@visibleForTesting
void resetIssuedThisSession() => _issuedThisSession.clear();

class AdminQuotationBookings extends StatefulWidget {
  AdminQuotationBookings({
    required this.viewer,
    QuotationAdapter? adapter,
    super.key,
  }) : adapter = adapter ?? LiveQuotationAdapter();

  final StaffMember viewer;
  final QuotationAdapter adapter;

  @override
  State<AdminQuotationBookings> createState() => _AdminQuotationBookingsState();
}

class _AdminQuotationBookingsState extends State<AdminQuotationBookings>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  /// Set by a booking row's "Issue voucher": the vouchers tab
  /// pre-fills its quotation number from this.
  final _voucherPrefill = ValueNotifier<String?>(null);

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _voucherPrefill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionToolbar(
          title: 'Bookings & vouchers',
          subtitle: 'Confirmed work — money-free by design',
        ),
        TabBar(
          controller: _tabs,
          labelColor: cc.ink800,
          unselectedLabelColor: cc.textSecondary,
          indicatorColor: cc.ink500,
          tabs: const [
            Tab(text: 'CONFIRMED BOOKINGS'),
            Tab(text: 'VOUCHERS'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _BookingsTab(
                viewer: widget.viewer,
                adapter: widget.adapter,
                onIssueVoucher: (no) {
                  _voucherPrefill.value = no;
                  _tabs.animateTo(1);
                },
              ),
              _VouchersTab(
                adapter: widget.adapter,
                prefill: _voucherPrefill,
                issued: _issuedBy(widget.viewer),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BookingsTab extends StatefulWidget {
  const _BookingsTab({
    required this.viewer,
    required this.adapter,
    required this.onIssueVoucher,
  });

  final StaffMember viewer;
  final QuotationAdapter adapter;
  final void Function(String quotationNo) onIssueVoucher;

  @override
  State<_BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends State<_BookingsTab> {
  bool _loading = true;
  String? _error;
  List<AdminBooking> _rows = const [];

  /// Session cache (plan §5/K4): the register pull is a full script
  /// read in sheet mode, so re-opening the tab reuses the last pull
  /// for a minute; Refresh always re-reads.
  static List<AdminBooking>? _cache;
  static DateTime? _cacheAt;

  @override
  void initState() {
    super.initState();
    final at = _cacheAt;
    if (_cache != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(seconds: 60)) {
      _rows = _cache!;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await widget.adapter.listBookings();
      if (!mounted) return;
      _cache = rows;
      _cacheAt = DateTime.now();
      setState(() {
        _loading = false;
        _rows = rows;
      });
    } on QuotationAdapterException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Could not load the bookings. Check the connection '
            'and try again.';
      });
    }
  }

  /// Open the booking's quotation in the builder (Phase 2, item 11).
  Future<void> _openQuotation(AdminBooking b) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminQuotationBuilder(
          viewer: widget.viewer,
          adapter: widget.adapter,
          type: b.type,
          header: QuotationHeader(
            quotationNo: b.quotationNo,
            status: b.status,
            customer: b.customer,
            preparedBy: widget.viewer.name,
          ),
        ),
      ),
    );
    if (mounted) _load();
  }

  /// Today's text for the booking number; under it, the last voucher
  /// issued for the booking this session, if any.
  Widget _bookingNo(AdminBooking b, List<QuotationVoucherResult> issued) {
    final number = Text(b.number,
        overflow: TextOverflow.ellipsis,
        style: AppType.bodyDense(color: cc.textPrimary));
    for (final v in issued) {
      if (v.quotationNo != b.quotationNo) continue;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          number,
          // The column cuts the number short at every width, so the
          // tooltip carries it whole.
          Tooltip(
            message: 'Voucher ${v.voucherNo} issued this session',
            child: Text(v.voucherNo,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodyDense(color: cc.success)),
          ),
        ],
      );
    }
    return number;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const ConsoleTableSkeleton();
    }
    final issued = _issuedBy(widget.viewer);
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load bookings',
          message: _error!,
          action: FilledButton(
            onPressed: _load,
            child: const Text('Try again'),
          ),
        ),
      );
    }
    // G04-P2 (batch S1): the intro and the table scroll together, so
    // every booking and the pager can be reached at any window height;
    // the module header and the tab bar above stay put.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Setting a quotation to a confirmed status creates '
                  'MFLY-BKG-YYYY-NNNN in the confirmed bookings register. '
                  'Bookings carry no money columns — operations work from the '
                  'itinerary, never the price.',
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh',
                onPressed: _load,
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppTable<AdminBooking>(
            stateKey: 'admin.quotation.bookings',
            rows: _rows,
            rowId: (b) => b.number,
            searchHint: 'Search bookings',
            actionsWidth: 420,
            emptyTitle: 'No bookings yet',
            emptyHint:
                'Confirmed quotations appear here as '
                'MFLY-BKG-YYYY-NNNN bookings.',
            onOpen: _openQuotation,
            // Row actions (Phase 2, item 11): open the quotation,
            // or jump to issuing its voucher — no builder
            // round-trip, no retyped numbers.
            rowActions: (ctx, b) => [
              SizedBox(
                width: 380,
                child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _openQuotation(b),
                      icon: const Icon(Icons.open_in_new_outlined, size: 15),
                      label: const Text('Open quotation'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.icon(
                      onPressed: () => widget.onIssueVoucher(b.quotationNo),
                      icon: const Icon(Icons.receipt_long_outlined, size: 15),
                      label: const Text('Issue voucher'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
                ),
              ),
            ],
            columns: [
              AppColumn<AdminBooking>(
                id: 'number',
                label: 'Booking No',
                text: (b) => b.number,
                sortKey: (b) => b.number,
                // The last voucher issued for this booking since the
                // page opened sits under its number (G04-S8, batch S1).
                cell: (_, b) => _bookingNo(b, issued),
              ),
              AppColumn<AdminBooking>(
                id: 'quotation',
                label: 'Quotation',
                text: (b) => b.quotationNo,
                sortKey: (b) => b.quotationNo,
              ),
              AppColumn<AdminBooking>(
                id: 'customer',
                label: 'Customer',
                text: (b) => b.customer,
                flex: 2,
              ),
              AppColumn<AdminBooking>(
                id: 'type',
                label: 'Type',
                text: (b) => b.type.label,
              ),
              AppColumn<AdminBooking>(
                id: 'pax',
                label: 'Pax',
                text: (b) => '${b.totalPax}',
                numeric: true,
                sortKey: (b) => b.totalPax,
              ),
              AppColumn<AdminBooking>(
                id: 'takeoff',
                label: 'Take-off',
                text: (b) => dayOf(b.takeOff),
                sortKey: (b) => b.takeOff,
              ),
              AppColumn<AdminBooking>(
                id: 'return',
                label: 'Return',
                text: (b) => dayOf(b.returnDate),
                sortKey: (b) => b.returnDate,
              ),
              AppColumn<AdminBooking>(
                id: 'status',
                label: 'Status',
                text: (b) => b.status.label,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VouchersTab extends StatefulWidget {
  const _VouchersTab({
    required this.adapter,
    required this.prefill,
    required this.issued,
  });

  final QuotationAdapter adapter;

  /// This person's vouchers issued since the page opened (newest first).
  final List<QuotationVoucherResult> issued;

  /// A booking row's "Issue voucher" lands its quotation number here.
  final ValueNotifier<String?> prefill;

  @override
  State<_VouchersTab> createState() => _VouchersTabState();
}

class _VouchersTabState extends State<_VouchersTab> {
  VoucherScope _scope = VoucherScope.full;
  final _quotationNoCtrl = TextEditingController();
  final _pickSearchCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  QuotationVoucherResult? _issued;

  /// Picker candidates (Phase 2, item 12): confirmed quotations +
  /// bookings, so staff pick instead of hand-typing an MFLY number.
  bool _pickLoading = true;
  String? _pickError;
  List<QuotationRow> _confirmed = const [];
  List<AdminBooking> _bookings = const [];
  String _pickQuery = '';

  /// Vouchers issued in this session (Phase 2, item 13). The full
  /// history lives in the server voucher log; the console has no
  /// read action for it yet, so this list is session-scoped and
  /// labelled as such. Kept above the tabs since batch S1.
  List<QuotationVoucherResult> get _sessionIssued => widget.issued;

  @override
  void initState() {
    super.initState();
    widget.prefill.addListener(_applyPrefill);
    _applyPrefill();
    _loadPickList();
  }

  void _applyPrefill() {
    final no = widget.prefill.value;
    if (no != null && no.isNotEmpty) {
      _quotationNoCtrl.text = no;
      if (mounted) setState(() => _error = null);
    }
  }

  @override
  void dispose() {
    widget.prefill.removeListener(_applyPrefill);
    _quotationNoCtrl.dispose();
    _pickSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPickList() async {
    try {
      final results = await Future.wait([
        widget.adapter.listQuotations(),
        widget.adapter.listBookings(),
      ]);
      if (!mounted) return;
      setState(() {
        _pickLoading = false;
        _confirmed = (results[0] as List<QuotationRow>)
            .where((r) => r.status.isConfirmedFamily)
            .toList();
        _bookings = results[1] as List<AdminBooking>;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pickLoading = false;
        _pickError =
            'Could not load the confirmed list — type the number below.';
      });
    }
  }

  /// Issue a price-free voucher for a SAVED quotation (contract M-1).
  /// `carriesAmounts: false` is the proof — the request type cannot
  /// represent amounts at all. A refusal from the web app (amount or
  /// wording leak) is shown verbatim; no number is ever invented here.
  Future<void> _issueVoucher() async {
    final no = _quotationNoCtrl.text.trim();
    if (no.isEmpty) {
      setState(() => _error =
          'Pick a quotation above, or enter its number — a voucher needs its MFLY number.');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _issued = null;
    });
    try {
      final result = await widget.adapter.issueVoucher(
        quotationNo: no,
        scope: _scope,
        carriesAmounts: false,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _issued = result;
        _sessionIssued.insert(0, result);
      });
    } on QuotationAdapterException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error =
            'Could not issue the voucher. Nothing was issued. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pick a confirmed quotation', style: AppType.h3()),
            const SizedBox(height: 4),
            Text(
              'Pick from confirmed quotations and bookings — no need '
              'to type the number by hand.',
              style: AppType.bodySmall(color: cc.textSecondary),
            ),
            const SizedBox(height: 8),
            _picker(),
            const SizedBox(height: 16),
            Text('Quotation number', style: AppType.h3()),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: TextField(
                controller: _quotationNoCtrl,
                decoration: InputDecoration(
                  hintText: 'MFLY-UMR-2026-0001',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: cc.line),
                  ),
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
            ),
            const SizedBox(height: 12),
            Text('Voucher scope', style: AppType.h3()),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final s in VoucherScope.values)
                  ConsoleSelectCard(
                    label: s.label,
                    selected: _scope == s,
                    stretch: false,
                    onSelected: (_) => setState(() => _scope = s),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cc.ink50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cc.line),
              ),
              child: Row(
                children: [
                  Icon(Icons.verified_outlined,
                      size: 16, color: cc.ink700),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Vouchers are price-free with an APPROVED stamp. Any '
                      'amount in the voucher view-model is refused before a '
                      'MFLY-VCH-YYYY-NNNN number is issued.',
                      style: AppType.bodySmall(color: cc.ink700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _issueVoucher,
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(_busy ? 'Issuing…' : 'Issue voucher'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style: AppType.bodySmall(color: cc.error)),
              ),
            if (_issued != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Voucher issued: ${_issued!.voucherNo}',
                      style: AppType.bodySmall(color: cc.success)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                    // Download / share the voucher PDF (owner order
                    // 2026-11-28). The voucher number is real; the
                    // actions enable only when the PDF link came
                    // back with the issuance.
                    const SizedBox(height: 8),
                    QuotationPdfActions(
                      number: _issued!.voucherNo,
                      customer: '',
                      kindLabel: 'Voucher',
                      pdfUrl: _issued!.pdfUrl,
                    ),
                  ],
                ),
              ),
            if (_sessionIssued.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Issued this session', style: AppType.h3()),
              const SizedBox(height: 4),
              Text(
                'Vouchers issued here stay listed for re-download and '
                'sharing until this page is reloaded. The full voucher log '
                'stays in the system '
                'record — a console history view needs a read action '
                'that does not exist yet.',
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
              const SizedBox(height: 8),
              for (final v in _sessionIssued)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: cc.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            v.voucherNo,
                            style: AppType.body(color: cc.textPrimary)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 8),
                          StatusPill.tone(v.scope.label, StatusTone.good),
                          const SizedBox(width: 8),
                          Text(
                            'for ${v.quotationNo}',
                            style: AppType.bodySmall(color: cc.textSecondary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      QuotationPdfActions(
                        number: v.voucherNo,
                        customer: '',
                        kindLabel: 'Voucher',
                        pdfUrl: v.pdfUrl,
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  /// Searchable pick-list over confirmed quotations + bookings.
  /// Selecting a row fills the number field — the typed path stays
  /// as the fallback (item 12).
  Widget _picker() {
    if (_pickLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: LinearProgressIndicator(),
      );
    }
    if (_pickError != null) {
      return Text(_pickError!, style: AppType.bodySmall(color: cc.warning));
    }
    final q = _pickQuery.trim().toLowerCase();
    bool hit(String s) => q.isEmpty || s.toLowerCase().contains(q);
    final rows = <({String no, String label, String sub})>[
      for (final r in _confirmed)
        if (hit(r.number) || hit(r.customer))
          (
            no: r.number,
            label: r.number,
            sub: '${r.customer} · ${r.type.label} · ${r.status.label}',
          ),
      for (final b in _bookings)
        if (hit(b.number) || hit(b.quotationNo) || hit(b.customer))
          (
            no: b.quotationNo,
            label: '${b.number} › ${b.quotationNo}',
            sub: '${b.customer} · ${b.type.label} · booking',
          ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 44,
          child: TextField(
            controller: _pickSearchCtrl,
            onChanged: (v) => setState(() => _pickQuery = v),
            decoration: InputDecoration(
              hintText: 'Search number or customer…',
              prefixIcon: const Icon(Icons.search, size: 18),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: cc.line),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          Text(
            'No confirmed quotations match — type the number below.',
            style: AppType.bodySmall(color: cc.textSecondary),
          )
        else
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              border: Border.all(color: cc.line),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: rows.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: cc.line),
              itemBuilder: (_, i) {
                final row = rows[i];
                final selected = _quotationNoCtrl.text.trim() == row.no;
                return ListTile(
                  dense: true,
                  selected: selected,
                  selectedTileColor: cc.ink50,
                  leading: Icon(
                    selected
                        ? Icons.check_circle_outlined
                        : Icons.description_outlined,
                    size: 18,
                    color: selected ? cc.success : cc.textSecondary,
                  ),
                  title: Text(
                    row.label,
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    row.sub,
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                  onTap: () => setState(() {
                    _quotationNoCtrl.text = row.no;
                    _error = null;
                  }),
                );
              },
            ),
          ),
      ],
    );
  }
}
