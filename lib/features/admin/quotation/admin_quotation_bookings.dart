/// Confirmed bookings + vouchers in this system.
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
///    documents in this system.
library;

import '../widgets/admin_responsive.dart';
import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../widgets/admin_ui.dart';
import '../widgets/app_table.dart';
import '../widgets/console_components.dart';
import 'admin_quotation_builder.dart';
import 'admin_quotation_list.dart';
import 'admin_quotation_models.dart';
import 'quotation_adapter.dart';
import 'quotation_pdf_actions.dart';
import 'quotation_detail.dart';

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
/// whose view-model carries pricing — the price-free refusal.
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
        '(price-free voucher rule).',
      );
    }
    // Numbering itself is issued by the system under a lock; the UI
    // never allocates MFLY-VCH numbers.
    throw UnimplementedError(
      'Voucher numbers are issued by the system (MFLY-VCH-YYYY-NNNN).',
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
class AdminQuotationBookings extends StatefulWidget {
  AdminQuotationBookings({
    required this.viewer,
    QuotationAdapter? adapter,
    this.tabControl,
    this.onBookingsLoaded,
    super.key,
  }) : adapter = adapter ?? LiveQuotationAdapter();

  final StaffMember viewer;
  final QuotationAdapter adapter;

  /// The module tab bar, rendered in this screen's header row.
  final Widget? tabControl;

  /// Reports the bookings count after load, for the module tab
  /// bar's count. Display only — never a fetch trigger.
  final ValueChanged<int>? onBookingsLoaded;

  /// Loads the bookings register for the module tab bar's count
  /// and warms the bookings tab's session cache, so the count
  /// shows on first landing and opening the tab within the cache
  /// window does not re-read. This is the SAME single gateway
  /// call the tab itself makes (`listBookings`, ~43 small rows)
  /// — not a second read for the badge. Returns null on failure
  /// (the badge simply stays hidden, as before).
  static Future<int?> primeBookingsCount(
      QuotationAdapter adapter) async {
    final cached = _BookingsTabState._cache;
    final at = _BookingsTabState._cacheAt;
    if (cached != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(seconds: 60)) {
      return cached.length;
    }
    try {
      final rows = await adapter.listBookings();
      _BookingsTabState._cache = rows;
      _BookingsTabState._cacheAt = DateTime.now();
      return rows.length;
    } catch (_) {
      return null;
    }
  }

  @override
  State<AdminQuotationBookings> createState() => _AdminQuotationBookingsState();
}

class _AdminQuotationBookingsState extends State<AdminQuotationBookings>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  /// Set by a booking row's "Issue voucher": the vouchers tab
  /// pre-fills its quotation number from this.
  final _voucherPrefill = ValueNotifier<String?>(null);

  /// Vouchers issued in this session (Phase 2, item 13; S1 case 13).
  /// Held HERE, above the TabBarView, so switching between the
  /// bookings and vouchers tabs can never dispose the list — the
  /// vouchers tab's own state is recreated on every tab switch. The
  /// full history lives in the server voucher log; the console has
  /// no read action for it yet, so this list is session-scoped and
  /// labelled as such.
  final List<QuotationVoucherResult> _sessionIssued = [];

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
          subtitle: 'Confirmed bookings and their vouchers',
          control: widget.tabControl,
        ),
        const SizedBox(height: AppSpace.sm),
        ConsoleTabBar(
          controller: _tabs,
          tabs: const ['Confirmed bookings', 'Vouchers'],
        ),
        const SizedBox(height: AppSpace.sm),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _BookingsTab(
                viewer: widget.viewer,
                adapter: widget.adapter,
                onCountLoaded: widget.onBookingsLoaded,
                onIssueVoucher: (no) {
                  _voucherPrefill.value = no;
                  _tabs.animateTo(1);
                },
              ),
              _VouchersTab(
                adapter: widget.adapter,
                prefill: _voucherPrefill,
                sessionIssued: _sessionIssued,
                onIssued: (r) =>
                    setState(() => _sessionIssued.insert(0, r)),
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
    this.onCountLoaded,
  });

  final StaffMember viewer;
  final QuotationAdapter adapter;
  final void Function(String quotationNo) onIssueVoucher;

  /// Reports the loaded bookings count upward (module tab badge).
  final ValueChanged<int>? onCountLoaded;

  @override
  State<_BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends State<_BookingsTab> {
  bool _loading = true;
  String? _error;
  List<AdminBooking> _rows = const [];

  /// Session cache (plan §5/K4): the register pull is a full script
  /// read, so re-opening the tab reuses the last pull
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
      // Post-frame: reporting upward during initState would setState
      // an ancestor mid-build.
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => widget.onCountLoaded?.call(_rows.length));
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
      widget.onCountLoaded?.call(rows.length);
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const ConsoleTableSkeleton();
    }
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
    return Padding(
      padding: const EdgeInsets.all(16),
      child: TablePageColumn(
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
          Expanded(
            child: AppTable<AdminBooking>(
              stateKey: 'admin.quotation.bookings',
              rows: _rows,
              rowId: (b) => b.number,
              searchHint: 'Search bookings',
              actionsWidth: 560,
              // Sticky header + pinned pager (redesign B6, spec §3,
              // mirroring B4): a long register never loses its column
              // names or its pager (S1's reachable-pager rule).
              stickyHeader: true,
              emptyTitle: 'No bookings yet',
              emptyHint:
                  'Confirmed quotations appear here as '
                  'MFLY-BKG-YYYY-NNNN bookings.',
              onOpen: _openQuotation,
              // Row actions (Phase 2, item 11): open the quotation,
              // or jump to issuing its voucher — no builder
              // round-trip, no retyped numbers.
              rowActions: (ctx, b) => [
                LayoutBuilder(builder: (context, box) {
                  final buttons = [
                    OutlinedButton.icon(
                      onPressed: () => _openQuotation(b),
                      icon: const Icon(Icons.open_in_new_outlined, size: 15),
                      label: const Text('Open quotation'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: AppType.button().copyWith(fontSize: 12.5),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: ValueKey('booking-progress-${b.number}'),
                      onPressed: b.quotationNo.isEmpty
                          ? null
                          : () => showQuotationDetail(ctx, b.quotationNo),
                      icon: const Icon(Icons.account_tree_outlined, size: 15),
                      label: const Text('Costs and progress'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: AppType.button().copyWith(fontSize: 12.5),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => widget.onIssueVoucher(b.quotationNo),
                      icon: const Icon(Icons.receipt_long_outlined, size: 15),
                      label: const Text('Issue voucher'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: AppType.button().copyWith(fontSize: 12.5),
                      ),
                    ),
                  ];
                  // On a phone card the slot has a width, so the
                  // three buttons wrap to new lines (the old
                  // fixed-width FittedBox shrank them to slivers).
                  // In the table row the slot is a Row with no width
                  // to give: there they fit by scaling a touch.
                  if (box.maxWidth.isFinite) {
                    return Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: buttons,
                    );
                  }
                  return SizedBox(
                    width: 520,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          buttons[0],
                          const SizedBox(width: 6),
                          buttons[1],
                          const SizedBox(width: 6),
                          buttons[2],
                        ],
                      ),
                    ),
                  );
                }),
              ],
              columns: [
                AppColumn<AdminBooking>(
                  id: 'number',
                  label: 'Booking No',
                  text: (b) => b.number,
                  sortKey: (b) => b.number,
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
                  // Spec §4.4: the status reads as a StatusChip (B2),
                  // the same mapping the quotations list uses (B4) —
                  // one status grammar across the console. `text`
                  // still carries the label for search/export.
                  cell: (ctx, b) => _bookingStatusChip(b.status),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Statuses mapped onto the redesign spec's StatusChip states
/// (console_components.dart) — the same mapping the quotations list
/// uses (B4, `admin_quotation_list.dart`): draft = raised,
/// untouched; sent = with the customer, working; followUp =
/// stopped, awaiting a person; the confirmed/paid family = finished
/// as intended; cancelled = over, not a result; expired = finished
/// as it should not have (the red pair, named custom so the code
/// does not call an expiry a cancellation).
Widget _bookingStatusChip(QuotationStatus s) {
  switch (s) {
    case QuotationStatus.draft:
      return StatusChip.draft(s.label);
    case QuotationStatus.sent:
      return StatusChip.sent(s.label);
    case QuotationStatus.followUp:
    case QuotationStatus.underDiscussion:
    case QuotationStatus.revised:
      return StatusChip.followUp(s.label);
    case QuotationStatus.confirmed:
    case QuotationStatus.partiallyPaid:
    case QuotationStatus.fullyPaid:
    case QuotationStatus.paidClosed:
      return StatusChip.confirmed(s.label);
    case QuotationStatus.cancelled:
    case QuotationStatus.rejected:
      return StatusChip.cancelled(s.label);
    case QuotationStatus.expired:
      return StatusChip.custom(
        s.label,
        foreground: cc.error,
        background: cc.error.withValues(alpha: .09),
      );
  }
}

class _VouchersTab extends StatefulWidget {
  const _VouchersTab({
    required this.adapter,
    required this.prefill,
    required this.sessionIssued,
    required this.onIssued,
  });

  final QuotationAdapter adapter;

  /// A booking row's "Issue voucher" lands its quotation number here.
  final ValueNotifier<String?> prefill;

  /// Vouchers issued this session — owned by the parent tab set so
  /// the list survives tab switches (S1 case 13).
  final List<QuotationVoucherResult> sessionIssued;

  /// Reports a fresh issuance to the parent, which owns the list.
  final void Function(QuotationVoucherResult) onIssued;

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
  /// represent amounts at all. A refusal from the system (amount or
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
      });
      widget.onIssued(result);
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
            // "Pick a confirmed quotation" card (redesign B6, spec
            // §4.4): the picker is the primary path — a confirmed
            // quotation is picked, never hand-typed. The number
            // field below stays as the fallback.
            Container(
              padding: const EdgeInsets.all(AppSpace.md),
              decoration: BoxDecoration(
                color: cc.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: cc.line),
                boxShadow: AppShadows.e1,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.search, size: 18, color: cc.ink500),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text('Pick a confirmed quotation',
                          style: AppType.h3()),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    'Pick from confirmed quotations and bookings — no need '
                    'to type the number by hand.',
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  _picker(),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text('QUOTATION NUMBER',
                style: AppType.eyebrow(color: cc.textTertiary)),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: TextField(
                controller: _quotationNoCtrl,
                decoration: InputDecoration(
                  hintText: 'MFLY-UMR-2026-0001',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    borderSide: BorderSide(color: cc.line),
                  ),
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
            ),
            const SizedBox(height: 12),
            Text('VOUCHER SCOPE',
                style: AppType.eyebrow(color: cc.textTertiary)),
            const SizedBox(height: 8),
            // Scope pills (redesign B6, spec §4.4): the B2
            // SegmentedFilter — one scope is always selected, and
            // the track scrolls sideways on a phone instead of
            // clipping the last scope.
            SegmentedFilter(
              options: [
                for (final s in VoucherScope.values) SegmentedOption(s.label),
              ],
              selectedIndex: VoucherScope.values.indexOf(_scope),
              onChanged: (i) =>
                  setState(() => _scope = VoucherScope.values[i]),
            ),
            const SizedBox(height: 12),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cc.ink50,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: cc.line),
              ),
              child: Row(
                children: [
                  Icon(Icons.verified_outlined,
                      size: 16, color: cc.ink700),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'A voucher shows the services only, never a price.',
                      style: AppType.bodySmall(color: cc.ink700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm, vertical: AppSpace.sm),
              decoration: BoxDecoration(
                color: cc.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: cc.line),
                boxShadow: AppShadows.e2,
              ),
              child: Row(children: [
                Expanded(
                  child: Text(
                    _quotationNoCtrl.text.trim().isEmpty
                        ? 'No quotation selected yet'
                        : '${_quotationNoCtrl.text.trim()} · ${_scope.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall(color: cc.textSecondary)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                FilledButton.icon(
                  onPressed: _busy ? null : _issueVoucher,
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text(_busy ? 'Issuing…' : 'Issue voucher'),
                ),
              ]),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.sm),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.sm, vertical: 8),
                  decoration: BoxDecoration(
                    color: cc.error.withValues(alpha: .08),
                    border: Border.all(
                        color: cc.error.withValues(alpha: .45)),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(children: [
                    Icon(Icons.error_outline, size: 16, color: cc.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_error!,
                          style: AppType.bodySmall(color: cc.error)
                              .copyWith(fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
              ),
            if (_issued != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.sm, vertical: 8),
                      decoration: BoxDecoration(
                        color: cc.success.withValues(alpha: .1),
                        border: Border.all(
                            color: cc.success.withValues(alpha: .4)),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Row(children: [
                        Icon(Icons.check_circle_outline,
                            size: 16, color: cc.success),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Voucher issued: ${_issued!.voucherNo}',
                            style: AppType.bodySmall(color: cc.success)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ]),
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
                      onDemandTitle: _issued!.voucherNo,
                      onDemandPdfBytes: () => renderSavedVoucherPdf(
                        widget.adapter,
                        quotationNo: _issued!.quotationNo,
                        voucherNo: _issued!.voucherNo,
                        scope: _issued!.scope,
                      ),
                    ),
                  ],
                ),
              ),
            if (widget.sessionIssued.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Vouchers issued just now', style: AppType.h3()),
              const SizedBox(height: 8),
              for (final v in widget.sessionIssued)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.line),
                    boxShadow: AppShadows.e1,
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
                          StatusChip.confirmed(v.scope.label),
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
                        onDemandTitle: v.voucherNo,
                        onDemandPdfBytes: () => renderSavedVoucherPdf(
                          widget.adapter,
                          quotationNo: v.quotationNo,
                          voucherNo: v.voucherNo,
                          scope: v.scope,
                        ),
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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LinearProgressIndicator(),
          const SizedBox(height: AppSpace.sm),
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: cc.mist,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
              ),
            ),
          Text('Loading confirmed quotations…',
              style: AppType.bodySmall(color: cc.textTertiary)),
        ],
      );
    }
    if (_pickError != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: 8),
        decoration: BoxDecoration(
          color: cc.warning.withValues(alpha: .1),
          border: Border.all(color: cc.warning.withValues(alpha: .45)),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Row(children: [
          Icon(Icons.warning_amber_outlined, size: 16, color: cc.warning),
          const SizedBox(width: 8),
          Expanded(child: Text(_pickError!, style: AppType.bodySmall(color: cc.textPrimary).copyWith(fontWeight: FontWeight.w600))),
        ]),
      );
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
                borderRadius: BorderRadius.circular(AppRadius.sm),
                borderSide: BorderSide(color: cc.line),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Empty states (redesign B6, spec §3 / S2 rule): "none
        // exist" and "none match" are different events and must not
        // read as one. No create action in either — issuing needs
        // an existing confirmed quotation, and the typed-number
        // fallback below stays the way forward.
        if (rows.isEmpty && _confirmed.isEmpty && _bookings.isEmpty)
          const EmptyState.noneExist(
            icon: Icons.inbox_outlined,
            title: 'No confirmed quotations yet',
            message: 'Confirm a quotation first — it will appear here '
                'for voucher issue. You can also type its number below.',
          )
        else if (rows.isEmpty)
          const EmptyState.noMatch(
            title: 'No matches',
            message: 'No confirmed quotations match your search. Try a '
                'different search, or type the number below.',
          )
        else
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              border: Border.all(color: cc.line),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            // The rows paint their picked highlight and tap ripple on
            // the nearest Material. Without one of its own here, that
            // was the page behind the card's fill, so neither showed.
            // Clipped to the inside of the rounded border (its radius
            // less the 1px line), so a highlighted row at the top or
            // the bottom edge cannot paint over the corners.
            child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(AppRadius.sm - 1),
              clipBehavior: Clip.antiAlias,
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
          ),
      ],
    );
  }
}
