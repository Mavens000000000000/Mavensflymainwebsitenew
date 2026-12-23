/// The reports drawer for the Booking CRM.
///
/// ── ONE BUILDER, TWO DESTINATIONS ──────────────────────────────────────
///
/// The table on screen, the CSV and the PDF are the SAME [ReportTable].
/// That is deliberate: the recurring defect in this codebase is a second
/// copy of a shared decision, and "the export does not match what I was
/// looking at" is that defect wearing a report's clothes. Nothing here
/// re-derives a row.
///
/// The preview is capped; the export never is. A screen that renders
/// four thousand rows is a screen nobody opens twice, and the operator's
/// question at that point is not "what is row 3,000" — it is "give me
/// the file".
library;

import 'widgets/profit_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart';
import 'booking_cost_providers.dart';
import 'booking_providers.dart';
import 'booking_reports.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';

/// How many rows the on-screen preview draws before it stops.
const kReportPreviewRows = 60;

Future<void> showBookingReports(BuildContext context,
        {String initialReportId = 'all'}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _BookingReportsDialog(initialId: initialReportId),
    );

class _BookingReportsDialog extends ConsumerStatefulWidget {
  const _BookingReportsDialog({required this.initialId});
  final String initialId;
  @override
  ConsumerState<_BookingReportsDialog> createState() =>
      _BookingReportsDialogState();
}

class _BookingReportsDialogState
    extends ConsumerState<_BookingReportsDialog> {
  late BookingReport _report =
      bookingReportById(widget.initialId) ?? kBookingReports.first;
  ReportPeriod _period = ReportPeriod.any;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    // Department-scoped, exactly as the list is. A report is the
    // easiest place to leak another desk's bookings, because nobody
    // reads a CSV expecting it to be filtered.
    // Costing is Accounts' and Admin's. Every report that needs what we
    // PAID disappears from the list for everyone else — including the
    // one the dialog opened on, if a caller asked for it by id.
    final showCosts = ref.watch(bookingCostsVisibleProvider) &&
        ref.watch(profitReportsVisibleProvider);
    if (_report.needsCosts && !showCosts) {
      _report = kBookingReports.firstWhere((r) => !r.needsCosts);
    }
    final bookings =
        watchCostedBookings(ref, ref.watch(myBookingsProvider));
    final invoices =
        ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final now = DateTime.now().toUtc();
    // Selling is REVENUE (net of tax) and cancelled invoices are out —
    // see invoiceSellingTotals for both decisions.
    final totals = invoiceSellingTotals(invoices);
    final paid = invoicePaidTotals(invoices);
    // Gross against gross. Selling is net of tax and Received is the
    // tax-inclusive cash, so Outstanding cannot be the difference
    // between them — see invoiceOutstandingTotals.
    final owing = invoiceOutstandingTotals(invoices);
    final table = buildBookingReport(_report, bookings, now,
        invoiceTotals: totals, invoicePaid: paid,
        invoiceOutstanding: owing, period: _period);
    final note = reportNote(_report, _period, table.rows.length, now);

    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.md),
      child: SizedBox(
        width: dialogWidth(context, 1100),
        height: MediaQuery.sizeOf(context).height * .86,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.lg, AppSpace.md, AppSpace.sm, 0),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Booking reports', style: AppType.h2Page()),
                    Text(
                        'Run over the ${bookings.length} bookings loaded '
                        'in this console, within your department.',
                        style:
                            AppType.bodySmall(color: cc.textTertiary)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]),
          ),
          const Divider(height: AppSpace.lg),
          Expanded(
            // Report picker + report body sit side by side on desktop
            // and stack (picker capped, scrolls internally) on phones.
            child: DualPane(
              side: _picker(),
              main: _body(context, table, note, now),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _picker() {
    final showCosts = ref.watch(bookingCostsVisibleProvider) &&
        ref.watch(profitReportsVisibleProvider);
    const moneyIds = {
      'margin', 'profitService', 'profitDay', 'profitMonth',
      'nopaper', 'refunds', 'cancelled',
    };
    final operational = [
      for (final r in kBookingReports)
        if (!r.isServiceReport && !moneyIds.contains(r.id)) r,
    ];
    final money = [
      for (final r in kBookingReports)
        if (moneyIds.contains(r.id) && (showCosts || !r.needsCosts)) r,
    ];
    final services = [
      for (final r in kBookingReports)
        if (r.isServiceReport) r,
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      children: [
        _heading('Operations'),
        for (final r in operational) _tile(r),
        _heading('Money'),
        for (final r in money) _tile(r),
        _heading('By service'),
        for (final r in services) _tile(r),
      ],
    );
  }

  Widget _heading(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.md, AppSpace.smd, AppSpace.md, 4),
        child: Text(s.toUpperCase(),
            style: AppType.eyebrow(color: cc.textTertiary)),
      );

  Widget _tile(BookingReport r) {
    final on = r.id == _report.id;
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm, vertical: 2),
      child: InkWell(
        onTap: () => setState(() => _report = r),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm, vertical: 9),
          decoration: BoxDecoration(
            color: on ? cc.gold100 : null,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
                color: on ? cc.gold500 : Colors.transparent),
            boxShadow: on ? AppShadows.e1 : const <BoxShadow>[],
          ),
          child: Row(children: [
            Container(
              width: 3,
              height: 18,
              decoration: BoxDecoration(
                color: on ? cc.ink800 : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(r.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body(
                      color: on ? cc.ink800 : cc.textSecondary)
                      .copyWith(
                          fontSize: 13,
                          fontWeight:
                              on ? FontWeight.w700 : FontWeight.w500)),
            ),
            if (on)
              Icon(Icons.check_circle_outline, size: 16, color: cc.gold600),
          ]),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, ReportTable table, String note, DateTime now) {
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_report.title, style: AppType.h3()),
                const SizedBox(height: 2),
                Text(_report.blurb,
                    style: AppType.bodySmall(color: cc.textTertiary)),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          FilterDropdown<ReportPeriod>(
            label: 'Booked',
            value: _period,
            items: ReportPeriod.values,
            display: (p) => p.label,
            onChanged: (v) => setState(() => _period = v),
          ),
        ]),
        const SizedBox(height: AppSpace.smd),
        Row(children: [
          // Expanded rather than a Spacer: a Spacer cannot go negative,
          // and on a narrow console the export buttons would be the
          // part clipped off the edge.
          Expanded(
            child: Row(children: [
              Flexible(
                child: Text(
                    '${table.rows.length} '
                    '${table.rows.length == 1 ? "row" : "rows"}',
                    overflow: TextOverflow.ellipsis,
                    style: AppType.h3(color: cc.gold700)
                        .copyWith(fontSize: 15)),
              ),
              const InfoHint(
                  'Reports run over the bookings currently loaded in the '
                  'console (the newest 300 by default — "Load more" on '
                  'the list widens it), and only over the departments '
                  'you can see.'),
            ]),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.grid_on, size: 16),
            label: const Text('Excel / CSV'),
            onPressed: _busy
                ? null
                : table.isEmpty
                    ? () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Nothing to export: no rows match.')))
                    : () => _export(() => exportSheet(
                    reportFileName(_report, _period, now),
                    table.headers,
                    table.rows)),
          ),
          const SizedBox(width: AppSpace.sm),
          FilledButton.icon(
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            label: const Text('PDF'),
            // An empty report still prints: title, period and the note.
            onPressed: _busy
                ? null
                : () => _export(() => exportPdf(
                    _report.title, table.headers, table.rows,
                    note: note)),
          ),
        ]),
        const SizedBox(height: AppSpace.sm),
        Expanded(
          child: table.isEmpty
              ? EmptyState(
                  icon: Icons.summarize_outlined,
                  title: 'Nothing in this report',
                  message: '${_report.blurb} Nothing currently matches — '
                      'which for most of these is the state to aim for.',
                )
              : _preview(table),
        ),
      ]),
    );
  }

  Widget _preview(ReportTable table) {
    final shown = table.rows.take(kReportPreviewRows).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: AdminPanel(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SingleChildScrollView(
              child: DataTable(
                headingRowHeight: 38,
                dataRowMinHeight: 34,
                dataRowMaxHeight: 44,
                columnSpacing: 22,
                headingRowColor:
                    WidgetStatePropertyAll(AppColors.ink800),
                columns: [
                  for (final h in table.headers)
                    DataColumn(
                        label: Text(h,
                            style: AppType.bodySmall(
                                    color: Colors.white)
                                .copyWith(fontWeight: FontWeight.w700))),
                ],
                rows: [
                  for (final r in shown)
                    DataRow(cells: [
                      for (final c in r)
                        DataCell(Text(c,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodySmall().copyWith(
                                fontSize: 11.5,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ]))),
                    ]),
                ],
              ),
            ),
          ),
        ),
      ),
      if (shown.length < table.rows.length) ...[
        const SizedBox(height: 6),
        Text(
            'Showing the first ${shown.length} of ${table.rows.length}. '
            'The export contains all of them.',
            style: AppType.bodySmall(color: cc.textTertiary)),
      ],
    ]);
  }

  Future<void> _export(Future<void> Function() op) async {
    setState(() => _busy = true);
    await runPdfGuarded(op);
    if (mounted) setState(() => _busy = false);
  }
}
