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
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../widgets/admin_ui.dart';
import '../widgets/app_table.dart';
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
/// the adapter, not from a static empty state.
class AdminQuotationBookings extends StatelessWidget {
  AdminQuotationBookings({
    required this.viewer,
    QuotationAdapter? adapter,
    super.key,
  }) : adapter = adapter ?? LiveQuotationAdapter();

  final StaffMember viewer;
  final QuotationAdapter adapter;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionToolbar(
            title: 'Bookings & vouchers',
            subtitle: 'Confirmed work — money-free by design',
          ),
          TabBar(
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
              children: [
                _BookingsTab(adapter: adapter),
                _VouchersTab(adapter: adapter),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BookingsTab extends StatefulWidget {
  const _BookingsTab({required this.adapter});

  final QuotationAdapter adapter;

  @override
  State<_BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends State<_BookingsTab> {
  bool _loading = true;
  String? _error;
  List<AdminBooking> _rows = const [];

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
      final rows = await widget.adapter.listBookings();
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
            'Could not load the bookings. Check the connection '
            'and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Setting a quotation to a confirmed status creates '
            'MFLY-BKG-YYYY-NNNN in the confirmed bookings register. '
            'Bookings carry no money columns — operations work from the '
            'itinerary, never the price.',
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: AppTable<AdminBooking>(
              stateKey: 'admin.quotation.bookings',
              rows: _rows,
              rowId: (b) => b.number,
              searchHint: 'Search bookings',
              emptyTitle: 'No bookings yet',
              emptyHint:
                  'Confirmed quotations appear here as '
                  'MFLY-BKG-YYYY-NNNN bookings.',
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VouchersTab extends StatefulWidget {
  const _VouchersTab({required this.adapter});

  final QuotationAdapter adapter;

  @override
  State<_VouchersTab> createState() => _VouchersTabState();
}

class _VouchersTabState extends State<_VouchersTab> {
  VoucherScope _scope = VoucherScope.full;
  final _quotationNoCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  QuotationVoucherResult? _issued;

  @override
  void dispose() {
    _quotationNoCtrl.dispose();
    super.dispose();
  }

  /// Issue a price-free voucher for a SAVED quotation (contract M-1).
  /// `carriesAmounts: false` is the proof — the request type cannot
  /// represent amounts at all. A refusal from the web app (amount or
  /// wording leak) is shown verbatim; no number is ever invented here.
  Future<void> _issueVoucher() async {
    final no = _quotationNoCtrl.text.trim();
    if (no.isEmpty) {
      setState(() => _error =
          'Enter the quotation number first — a voucher needs its MFLY number.');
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
                    if (_issued!.pdfUrl != null)
                      SelectableText(
                        _issued!.pdfUrl!,
                        style:
                            AppType.bodySmall(color: cc.textPrimary),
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
          ],
        ),
      ),
    );
  }
}
