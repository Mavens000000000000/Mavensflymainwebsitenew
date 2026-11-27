/// Quotation list — mirrors the Sheets system's CENTRAL QUOTATION DATABASE
/// view: one row per quotation, full snapshot semantics (rates + ROE frozen
/// at save time; the list never re-prices).
///
/// Role awareness: ADMIN sees every quotation; STAFF sees only their own
/// (prepared-by). The button that opens this screen is shown to EVERY user
/// (see `admin_quotation_button.dart`); visibility inside is what differs.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../widgets/admin_ui.dart';
import '../widgets/app_table.dart';
import 'admin_quotation_builder.dart';
import 'admin_quotation_models.dart';
import 'document/document_models.dart';
import 'quotation_adapter.dart';
import 'quotation_pdf_actions.dart';

/// A row in the quotation list. In the wired-up backend this is hydrated
/// from the CENTRAL QUOTATION DATABASE (one row per quotation); until the
/// data adapter is connected the screen renders its column grammar and
/// empty states honestly with no invented rows.
class QuotationRow {
  const QuotationRow({
    required this.number,
    required this.date,
    required this.customer,
    required this.type,
    required this.clientType,
    required this.totalPax,
    required this.netTotalPkr,
    required this.status,
    required this.preparedBy,
    this.pdfUrl = '',
    this.driveFileId = '',
    this.theme = DocumentTheme.premium,
  });

  final String number;
  final DateTime date;
  final String customer;
  final QuotationType type;
  final QuotationClientType clientType;
  final int totalPax;
  final double netTotalPkr;
  final QuotationStatus status;

  /// Staff identity from the assignment table (MFLY-Q-NN owner).
  final String preparedBy;

  /// Stored PDF pointer ('' until a PDF is stored) — drives the
  /// row's download/share actions.
  final String pdfUrl;
  final String driveFileId;

  /// Proforma theme the stored PDF was rendered in.
  final DocumentTheme theme;
}

/// Quotation list + entry point to the builder.
///
/// `viewer` decides scope: super-admin (ADMIN) sees all rows; everyone else
/// (STAFF) sees only their own. The section itself is offered to every user.
/// `adapter` is the data seam (Phase 1): rows come from the CENTRAL
/// QUOTATION DATABASE via the adapter, not from a hardcoded empty list.
class AdminQuotationList extends StatefulWidget {
  AdminQuotationList({
    required this.viewer,
    QuotationAdapter? adapter,
    super.key,
  }) : adapter = adapter ?? LiveQuotationAdapter();

  final StaffMember viewer;
  final QuotationAdapter adapter;

  @override
  State<AdminQuotationList> createState() => _AdminQuotationListState();
}

class _AdminQuotationListState extends State<AdminQuotationList> {
  QuotationStatus? _statusFilter;
  QuotationType? _typeFilter;

  bool _loading = true;
  String? _error;
  List<QuotationRow> _rows = const [];

  bool get _isAdmin => widget.viewer.department == Department.superAdmin;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await widget.adapter.listQuotations();
      if (!mounted) return;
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
            'Could not load the quotations. Check the connection '
            'and try again.';
      });
    }
  }

  List<QuotationRow> get _visible {
    // Staff scope is applied here so the rule is in one place.
    return _rows.where((r) {
      if (_statusFilter != null && r.status != _statusFilter) return false;
      if (_typeFilter != null && r.type != _typeFilter) return false;
      if (!_isAdmin && r.preparedBy != widget.viewer.name) return false;
      return true;
    }).toList();
  }

  /// Statuses mapped onto the console's ONE status grammar
  /// (`StatusTone` in `widgets/admin_ui.dart`) instead of a private
  /// colour switch. The comment on that enum exists because four
  /// screens each kept their own switch and the places they disagreed
  /// were the ones that mattered — this screen was one of them.
  ///
  /// Meanings, from the enum's own doc: draft = raised, untouched
  /// (waiting); sent/partiallyPaid = somebody working it (working);
  /// followUp = stopped, awaiting a person (needsReview); confirmed/
  /// fullyPaid/paidClosed = finished as intended (good); cancelled =
  /// over, not a result (idle); expired = finished as it should not
  /// have (bad).
  StatusTone _statusTone(QuotationStatus s) {
    switch (s) {
      case QuotationStatus.draft:
        return StatusTone.waiting;
      case QuotationStatus.sent:
      case QuotationStatus.partiallyPaid:
        return StatusTone.working;
      case QuotationStatus.followUp:
        return StatusTone.needsReview;
      case QuotationStatus.confirmed:
      case QuotationStatus.fullyPaid:
      case QuotationStatus.paidClosed:
        return StatusTone.good;
      case QuotationStatus.cancelled:
        return StatusTone.idle;
      case QuotationStatus.expired:
        return StatusTone.bad;
    }
  }

  Future<void> _openNew() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminQuotationBuilder(
          viewer: widget.viewer,
          adapter: widget.adapter,
          header: QuotationHeader(preparedBy: widget.viewer.name),
        ),
      ),
    );
    // A save inside the builder must show here without a manual
    // refresh (Step E follow-up: the list kept stale totals/status).
    if (mounted) _load();
  }

  Future<void> _openExisting(QuotationRow r) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminQuotationBuilder(
          viewer: widget.viewer,
          adapter: widget.adapter,
          type: r.type,
          header: QuotationHeader(
            quotationNo: r.number,
            status: r.status,
            customer: r.customer,
            preparedBy: r.preparedBy,
          ),
        ),
      ),
    );
    // Status changes / re-saves inside the builder must show here
    // without a manual refresh.
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _visible;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionToolbar(
          title: 'Quotations',
          subtitle: _isAdmin
              ? 'All quotations — ADMIN view'
              : 'Your quotations — STAFF view',
          actions: [
            FilterDropdown<QuotationStatus?>(
              value: _statusFilter,
              label: 'Status',
              items: const [null, ...QuotationStatus.values],
              display: (s) => s?.label ?? 'All statuses',
              onChanged: (v) => setState(() => _statusFilter = v),
            ),
            FilterDropdown<QuotationType?>(
              value: _typeFilter,
              label: 'Type',
              items: const [null, ...QuotationType.values],
              display: (t) => t?.label ?? 'All types',
              onChanged: (v) => setState(() => _typeFilter = v),
            ),
            FilledButton.icon(
              onPressed: _openNew,
              icon: const Icon(Icons.add),
              label: const Text('New quotation'),
            ),
          ],
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: cc.ink50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: cc.line),
          ),
          child: Row(
            children: [
              Icon(Icons.lock_outline, size: 16, color: cc.ink700),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Numbering is issued by the web app as '
                  'MFLY-<TYPE>-<YEAR>-<NNNN> under a lock. This screen '
                  'never invents a number; a new quotation receives its '
                  'number on save. This list shows quotations saved from '
                  'this console — older quotations live in the Sheets '
                  'system until the full-history list lands.',
                  style: AppType.bodySmall(color: cc.ink700),
                ),
              ),
            ],
          ),
        ),
        if (_loading)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_error != null)
          Expanded(
            child: EmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Could not load quotations',
              message: _error!,
              action: FilledButton(
                onPressed: _load,
                child: const Text('Try again'),
              ),
            ),
          )
        else
          Expanded(
            child: AppTable<QuotationRow>(
              stateKey: 'admin.quotations',
              rows: rows,
              rowId: (r) => r.number,
              searchHint: 'Search quotations',
              emptyTitle: 'No quotations',
              emptyHint: _isAdmin
                  ? 'Quotations issued in the system will appear here.'
                  : 'Quotations you prepare will appear here.',
              onOpen: _openExisting,
              // Download / share the stored PDF without opening the
              // builder. Disabled (with the reason as tooltip) until
              // a PDF is stored for the row.
              rowActions: (ctx, r) => [
                QuotationPdfActions(
                  number: r.number,
                  customer: r.customer,
                  pdfUrl: r.pdfUrl,
                  driveFileId: r.driveFileId,
                  compact: true,
                ),
              ],
              columns: [
                AppColumn<QuotationRow>(
                  id: 'number',
                  label: 'Quotation No',
                  text: (r) => r.number,
                  sortKey: (r) => r.number,
                ),
                AppColumn<QuotationRow>(
                  id: 'date',
                  label: 'Date',
                  // `dayOf`: the console's one date shape (21 Oct 2026),
                  // not the ad-hoc 23/10/2026 that was here.
                  text: (r) => dayOf(r.date),
                  sortKey: (r) => r.date,
                ),
                AppColumn<QuotationRow>(
                  id: 'customer',
                  label: 'Customer',
                  text: (r) => r.customer,
                  flex: 2,
                ),
                AppColumn<QuotationRow>(
                  id: 'type',
                  label: 'Type',
                  text: (r) => r.type.label,
                ),
                AppColumn<QuotationRow>(
                  id: 'client',
                  label: 'Client',
                  text: (r) => r.clientType.label,
                ),
                AppColumn<QuotationRow>(
                  id: 'pax',
                  label: 'Pax',
                  text: (r) => '${r.totalPax}',
                  numeric: true,
                  sortKey: (r) => r.totalPax,
                ),
                AppColumn<QuotationRow>(
                  id: 'net',
                  label: 'Net Total (PKR)',
                  text: (r) => r.netTotalPkr.toStringAsFixed(0),
                  numeric: true,
                  sortKey: (r) => r.netTotalPkr,
                  cell: (ctx, r) => Text(
                    // `rs`: the console's one money shape (Rs 45,000),
                    // not the ad-hoc "PKR 45000" that was here.
                    rs(r.netTotalPkr.toInt()),
                    style: AppType.body(color: cc.textPrimary).copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                AppColumn<QuotationRow>(
                  id: 'status',
                  label: 'Status',
                  text: (r) => r.status.label,
                  cell: (ctx, r) =>
                      StatusPill.tone(r.status.label, _statusTone(r.status)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
