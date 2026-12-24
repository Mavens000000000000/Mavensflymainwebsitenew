import 'vendor_bill_trail.dart';
import 'package:flutter/material.dart';
import 'vendor_payment_dialog.dart';
import '../../data/models/permissions.dart' show staffCan;
import 'uncosted_report.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/format.dart' show MoneyFormat, moneyPkr;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../data/booking_costs.dart';
import '../../data/cms_providers.dart';
import '../../data/finance_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/payment_rows.dart'
    show paymentNumbersOnPaper, waitingForApproval;
import '../../data/tax_split.dart';
import 'admin_finance.dart' show showVoucherDialog;
import 'admin_providers.dart';
import 'booking_providers.dart'
    show bookingCostsVisibleProvider, myBookingsProvider;
import 'booking_cost_providers.dart'
    show bookingCostsProvider, watchCostedBookings;
import 'booking_detail.dart' show showBookingDetail;
import '../../data/models/booking_crm.dart'
    show ComponentStatus, ConfirmedBooking;
import '../../data/models/booking_spec.dart' show bookingSpecFor;
import '../../data/service_posting.dart' show postingSummaryProvider;
import 'posting_waiting_bookings.dart';
import 'finance_notes.dart';
import 'service_entry_dialog.dart';
import 'service_posting_screen.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/posting_ui.dart';
import 'widgets/profit_gate.dart';
import 'widgets/recent_entries.dart';

/// SaaS-layer accounting screens: service costing (backend costs hidden
/// from departments), tax & charges, document branding, and finance
/// sub-users with granular permissions.

// See admin_finance.dart — one definition of a rupee, aliased locally.
const _rs = rs;

/// Guard shown when a non-admin opens an Accounts-Admin-only screen.
class _AdminOnly extends StatelessWidget {
  const _AdminOnly()
      : title = 'Accounts Admin only',
        words = 'This section is restricted. Ask your Accounts Admin '
            'for access.';

  /// The settings of the whole company: the Accounts Admin reads that
  /// it is not his, instead of being sent to himself.
  const _AdminOnly.ceo()
      : title = 'Only the CEO changes this.',
        words = 'Ask the CEO when something here has to be changed.';

  final String title, words;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.xl),  // density: generous
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline,
                size: 40, color: cc.textTertiary),
            const SizedBox(height: AppSpace.md),
            Text(title, style: AppType.h3()),
            const SizedBox(height: 4),
            Text(words,
                textAlign: TextAlign.center,
                style: AppType.bodySmall()),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Posting Center — one tile per business posting; each opens the voucher
// dialog preset to the right type, department and party kind. Every
// posting flows into ledgers, statements and reports automatically.
// ---------------------------------------------------------------------------

class PostingCenterScreen extends ConsumerWidget {
  const PostingCenterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perms = ref.watch(finPermsProvider);
    final posts = perms.can('post');
    if (!posts && !perms.can('journal')) return const _AdminOnly();
    final heading = Padding(
      padding:
          const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.lg, AppSpace.lg, 0),
      child: SectionToolbar(
        title: 'Posting Center',
        subtitle: posts
            ? 'Sales enters a sale once, as a booking. Accounts '
                'posts it here, and records money in, money out and '
                'corrections.'
            : 'Your login writes journals. The other postings are made by '
                'the rest of Accounts.',
      ),
    );
    // The journal has one door (owner, 23 Dec). A login that may write
    // journals and nothing else had the menu's page: it has its tile here.
    if (!posts) {
      return TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [heading, const Expanded(child: _SingleEntries())],
      );
    }
    return DefaultTabController(
      length: 2,
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          heading,
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: EdgeInsets.symmetric(horizontal: AppSpace.md),
            tabs: [
              Tab(key: ValueKey('posting-tab-single'), text: 'Bookings & payments'),
              Tab(key: ValueKey('posting-tab-bulk'), text: 'Sheet import (B2B & B2C)'),
            ],
          ),
          const Expanded(
            child: TabBarView(
              physics: NeverScrollableScrollPhysics(),
              children: [
                _SingleEntries(),
                ServicePostingScreen(embedded: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SingleEntries extends ConsumerWidget {
  const _SingleEntries();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perms = ref.watch(finPermsProvider);
    final posts = perms.can('post');
    if (!posts && !perms.can('journal')) return const _AdminOnly();

    final journal = (
      Icons.edit_note_outlined,
      'Journal voucher',
      'General entry: any client, agent, vendor, bank, cash or '
          'expense account.',
      () => showVoucherDialog(context, VoucherType.journal)
    );
    // One door for each kind of posting. A sale is always ONE entry
    // (its invoice, the customer's account and, when known, the vendor's
    // cost); the rest is money in, money out and corrections.
    final groups =
        <(String, IconData, List<(IconData, String, String, VoidCallback)>)>[
      (
        'MONEY IN',
        Icons.south_west,
        [
          (
            Icons.payments_outlined,
            'Receive payment',
            'B2B agent or B2C customer: one or several invoices, or an '
                'advance on account.',
            () => showReceivePayment(context)
          ),
        ]
      ),
      (
        'MONEY OUT',
        Icons.north_east,
        [
          (
            Icons.account_balance_wallet_outlined,
            'Pay a vendor',
            'Choose the vendor, tick its unpaid bills and share the '
                'payment. New invoice records a new vendor bill.',
            () => showVendorPayment(context)
          ),
          (
            Icons.link,
            'Vendor bills and their bookings',
            'Every vendor bill with the bookings it is linked to, and '
                'what is still not allocated.',
            () => showVendorBillTrail(context)
          ),
          (
            Icons.receipt_long_outlined,
            'Vendor bill without a sale',
            'Stock or a bulk bill. A cost of a sale goes on its entry.',
            () => showVoucherDialog(context, VoucherType.bill)
          ),
          (
            Icons.request_quote_outlined,
            'Office expense',
            'Rent, salaries, utilities, marketing.',
            () => showVoucherDialog(context, VoucherType.expense)
          ),
        ]
      ),
      (
        'CORRECTIONS & TRANSFERS',
        Icons.tune,
        [
          (
            Icons.remove_circle_outline,
            'Credit note',
            'Lower what a customer owes: refund, discount.',
            () => showNoteDialog(context, credit: true)
          ),
          (
            Icons.add_circle_outline,
            'Debit note',
            'Raise what a customer owes: extra charge.',
            () => showNoteDialog(context, credit: false)
          ),
          (
            Icons.swap_horiz,
            'Bank or cash transfer',
            'Move money between your own accounts.',
            () => showVoucherDialog(context, VoucherType.transfer)
          ),
          journal,
        ]
      ),
    ];

    Widget action(
            (IconData, String, String, VoidCallback) a) =>
        InkWell(
          key: ValueKey('posting-action-${a.$2}'),
          borderRadius: BorderRadius.circular(AppRadius.xs),
          onTap: a.$4,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                    color: cc.mist.withValues(alpha: .7),
                    borderRadius: BorderRadius.circular(AppRadius.xs)),
                child: Icon(a.$1, size: 16, color: cc.textPrimary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.$2,
                        style: AppType.body().copyWith(
                            fontSize: 13.5, fontWeight: FontWeight.w600)),
                    Text(a.$3,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textSecondary)
                            .copyWith(fontSize: 11.5)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: cc.textTertiary),
            ]),
          ),
        );

    if (!posts) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: WorkPanel(
              key: const ValueKey('posting-other-work'),
              title: 'Record a journal',
              bodyPadding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
              child: action(journal),
            ),
          ),
        ),
      );
    }

    final waiting = bookingsWaitingToPost(ref.watch(myBookingsProvider));
    final waitingPkr = waiting.fold<num>(0, (a, b) => a + b.sellPkr);
    final oldest = waiting.isEmpty ? null : waiting.first;
    final oldestDays = oldest?.updatedAt == null
        ? null
        : DateTime.now().difference(oldest!.updatedAt!).inDays;
    final txns = ref.watch(finTxnsProvider).value ?? const <FinTxn>[];
    final pending = [
      for (final t in txns)
        if (!t.approved && !t.voided) t,
    ];
    final toApprove = waitingForApproval(pending,
        onPaper: paymentNumbersOnPaper(
            ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[]));
    final cash = [
      for (final a
          in ref.watch(finAccountsProvider).value ?? const <FinAccount>[])
        if (a.isCash && a.enabled) a,
    ];
    final cashTotal =
        cash.fold<num>(0, (s, a) => s + accountLedgerBalance(a, txns));

    final other = WorkPanel(
      key: const ValueKey('posting-other-work'),
      title: 'Record something else',
      subtitle: 'Money in, money out and corrections.',
      bodyPadding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (title, icon, actions) in groups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
            child: Row(children: [
              Icon(icon, size: 13, color: cc.accentStrong),
              const SizedBox(width: 6),
              Text(title,
                  style: AppType.eyebrow(color: cc.textTertiary)
                      .copyWith(fontSize: 10.5)),
            ]),
          ),
          for (final a in actions) action(a),
          const SizedBox(height: 6),
        ],
      ]),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GuidedSteps(
            key: const ValueKey('posting-center-stepper'),
            current: waiting.isEmpty ? 4 : 0,
            steps: const [
              GuidedStep('Pick a booking', 'From the waiting list'),
              GuidedStep('Check the invoice', 'It opens already filled'),
              GuidedStep('Save and post', 'Customer account and ledger'),
              GuidedStep('Done', 'The booking leaves the list'),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          KpiStrip(tiles: [
            KpiTile(
                'Bookings waiting',
                '${waiting.length}',
                waiting.isEmpty
                    ? 'Nothing to post'
                    : '${moneyPkr(waitingPkr)} to invoice',
                Icons.pending_actions_outlined,
                color: waiting.isEmpty ? cc.success : cc.warning,
                id: 'kpi-waiting'),
            KpiTile(
                'Oldest waiting',
                oldestDays == null
                    ? '—'
                    : oldestDays == 0
                        ? 'Today'
                        : '$oldestDays ${oldestDays == 1 ? 'day' : 'days'}',
                oldest == null ? 'No booking is waiting' : oldest.customerName,
                Icons.hourglass_bottom_outlined,
                color: (oldestDays ?? 0) >= 5 ? cc.error : cc.info,
                id: 'kpi-oldest'),
            KpiTile(
                'Cash & bank',
                moneyPkr(cashTotal),
                '${cash.length} ${cash.length == 1 ? 'account' : 'accounts'}',
                Icons.account_balance_outlined,
                id: 'kpi-cash'),
            KpiTile(
                'Awaiting approval',
                '$toApprove',
                pending.isEmpty
                    ? 'Every voucher is approved'
                    : moneyPkr(pending.fold<num>(0, (s, t) => s + t.amountPkr)),
                Icons.fact_check_outlined,
                color: pending.isEmpty ? cc.success : cc.warning,
                id: 'kpi-approval'),
          ]),
          const SizedBox(height: AppSpace.md),
          // Recent 10 entries live here, in Bookings & payments
          // (owner, 22 Dec) — never in Sheet import, whose pinned
          // header they pushed off the screen.
          const RecentEntriesCard(),
          const SizedBox(height: AppSpace.md),
          // The work queue beside everything else Accounts records.
          LayoutBuilder(builder: (context, box) {
            if (box.maxWidth < 1080) {
              return Column(children: [
                const WaitingBookingsPanel(),
                const SizedBox(height: AppSpace.md),
                other,
                const SizedBox(height: AppSpace.md),
                const _BankBalances(),
              ]);
            }
            return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(child: WaitingBookingsPanel()),
                  const SizedBox(width: AppSpace.md),
                  SizedBox(
                    width: 340,
                    child: Column(children: [
                      other,
                      const SizedBox(height: AppSpace.md),
                      const _BankBalances(),
                    ]),
                  ),
                ]);
          }),
          const SizedBox(height: AppSpace.lg),
          const WorkPanel(
            title: 'Sales and payments',
            subtitle: 'Every posted sale with what is paid and what is '
                'still due.',
            bodyPadding: EdgeInsets.zero,
            child: ServiceEntryList(),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Service costing
// ---------------------------------------------------------------------------

/// Two lists in one place (owner, 22 Dec — the Standard costs
/// website-packages system is gone from here; website data itself is
/// untouched). Missing costs: every sold service with no vendor cost
/// yet. Costing report: every vendor bill, vendor-wise, with filters
/// and export. Selling desks never see either.
class ServiceCostingScreen extends ConsumerStatefulWidget {
  const ServiceCostingScreen({super.key, this.onOpenSection});

  /// Opens another console section by its menu label ("Posting
  /// Center"); null where there is no menu to open it from.
  final void Function(String label)? onOpenSection;

  @override
  ConsumerState<ServiceCostingScreen> createState() =>
      _ServiceCostingScreenState();
}

class _ServiceCostingScreenState
    extends ConsumerState<ServiceCostingScreen> {
  String _search = '';

  /// Missing costs first: that is the work waiting here.
  bool _missing = true;

  /// A heading over one part of Missing costs, with its own count.
  Widget _sectionHead(String key, String title, int? count, String note,
          {Widget? action}) =>
      Padding(
        key: ValueKey(key),
        padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.sm),
        child: Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(count == null ? title : '$title ($count)',
                      style: AppType.h3(color: cc.textPrimary)
                          .copyWith(fontSize: 15)),
                  if (note.isNotEmpty)
                    Text(note,
                        style: AppType.bodySmall(color: cc.textTertiary)),
                ],
              ),
            ),
            ?action,
          ],
        ),
      );

  Widget _quiet(String text, {Key? key}) => Padding(
        key: key,
        padding: const EdgeInsets.only(bottom: AppSpace.sm),
        child: Text(text, style: AppType.bodySmall(color: cc.textSecondary)),
      );

  /// Imported in the Posting Center, not posted yet, no vendor cost.
  List<Widget> _importedSection() {
    final open = widget.onOpenSection;
    final button = open == null
        ? null
        : OutlinedButton.icon(
            key: const ValueKey('costing-open-posting'),
            onPressed: () => open('Posting Center'),
            icon: const Icon(Icons.point_of_sale_outlined, size: 18),
            label: const Text('Open Posting Center'),
          );
    const note = 'Imported in the Posting Center and not posted yet, with '
        'no vendor cost entered yet. Once posted, they move to the invoice '
        'list above.';
    final summary = ref.watch(postingSummaryProvider);
    final s = summary.value;
    // An older server does not send the count of rows with no cost.
    final noCost = s?.all.noCost;
    if (s == null || noCost == null) {
      return [
        _sectionHead('costing-missing-imported',
            'Imported entries with no vendor cost', null, note,
            action: button),
        _quiet(
            s != null
                ? 'This count needs the latest server. Open the Posting '
                    'Center to see these entries.'
                : summary.hasError
                    ? 'Could not load the Posting Center counts. Open the '
                        'Posting Center to see them.'
                    : 'Loading the Posting Center counts…',
            key: const ValueKey('costing-imported-status')),
      ];
    }
    final services = [
      for (final e in s.services.entries)
        if ((e.value.noCost ?? 0) > 0) (key: e.key, n: e.value.noCost!),
    ]..sort((a, b) => b.n.compareTo(a.n));
    return [
      _sectionHead('costing-missing-imported',
          'Imported entries with no vendor cost', noCost, note,
          action: button),
      if (noCost == 0)
        _quiet('Every imported entry waiting to post has a vendor cost.')
      else
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
            for (final x in services)
              Container(
                key: ValueKey('costing-imported-${x.key}'),
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.smd, vertical: 6),
                decoration: BoxDecoration(
                  color: cc.surface,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: cc.line),
                ),
                child: Text('${s.labels[x.key] ?? x.key}: ${x.n}',
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w600)),
              ),
          ]),
        ),
    ];
  }

  /// Confirmed bookings with no invoice yet and a service with no cost.
  /// Only for a login that may see booking costs: for anyone else every
  /// cost reads 0 and the list would be every booking.
  List<Widget> _bookingsSection(String q) {
    if (!ref.watch(bookingCostsVisibleProvider)) return const [];
    const title = 'Bookings not invoiced yet with a missing cost';
    const note = 'Confirmed bookings with no invoice yet and a service '
        'with no cost entered. Open one to enter its costs.';
    final costs = ref.watch(bookingCostsProvider);
    if (!costs.hasValue) {
      return [
        _sectionHead('costing-missing-bookings', title, null, note),
        _quiet(
            costs.hasError
                ? 'Could not load the booking costs, so this list cannot '
                    'be shown. Try again later.'
                : 'Loading the booking costs…',
            key: const ValueKey('costing-bookings-status')),
      ];
    }
    // A live (not cancelled) service with no cost. A booking whose every
    // service is cancelled has nothing to cost and is not listed.
    final all = [
      for (final b in bookingsWaitingToPost(
          watchCostedBookings(ref, ref.watch(myBookingsProvider))))
        if (b.components.any((c) =>
            c.status != ComponentStatus.cancelled && c.costPkr <= 0))
          b,
    ];
    final shown = q.isEmpty
        ? all
        : [
            for (final b in all)
              if (b.number.toLowerCase().contains(q) ||
                  b.customerName.toLowerCase().contains(q))
                b,
          ];
    return [
      _sectionHead('costing-missing-bookings', title, all.length, note),
      if (all.isEmpty)
        _quiet('Every booking waiting for an invoice has its costs.')
      else if (shown.isEmpty)
        _quiet('No booking matches the search.')
      else
        for (final b in shown) _bookingRow(b),
    ];
  }

  Widget _bookingRow(ConfirmedBooking b) {
    final noCost = [
      for (final c in b.components)
        if (c.status != ComponentStatus.cancelled && c.costPkr <= 0)
          bookingSpecFor(c.kind).label,
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          key: ValueKey('costing-booking-${b.number}'),
          dense: true,
          onTap: () => showBookingDetail(context, b.number),
          title: Text(
              '${b.number}  ·  '
              '${b.customerName.isEmpty ? 'No name' : b.customerName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.body(color: cc.textPrimary)
                  .copyWith(fontWeight: FontWeight.w700)),
          subtitle: Text('No cost: ${noCost.join(', ')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.bodySmall(color: cc.warning)),
          trailing: const Icon(Icons.chevron_right, size: 18),
        ),
      ),
    );
  }

  /// Every sold service with no vendor cost, and the way in to post it:
  /// invoices first (as before), then imported entries not posted yet,
  /// then bookings not invoiced yet. Each part counts only itself, so
  /// nothing is counted twice: a booking that is invoiced moves up.
  Widget _missingCosts() {
    final invoices = ref.watch(invoicesProvider).value;
    final txns = ref.watch(finTxnsProvider).value;
    final q = _search.trim().toLowerCase();
    final all = invoices == null || txns == null
        ? null
        : uncostedInvoices(
            invoices, txns, ref.watch(linkedInvoiceLinesProvider));
    final rows = all == null || q.isEmpty
        ? all
        : [
            for (final r in all)
              if (r.invoice.number.toLowerCase().contains(q) ||
                  r.invoice.customerName.toLowerCase().contains(q) ||
                  r.missing.any((i) => i.title.toLowerCase().contains(q)))
                r,
          ];
    // A cost is posted, but it does not say for which service, or for one
    // that is not on the invoice now, or twice for one.
    final check = [
      if (invoices != null && txns != null)
        for (final c in costsToCheck(
            invoices, txns, ref.watch(linkedInvoiceLinesProvider)))
          if (q.isEmpty ||
              c.invoice.number.toLowerCase().contains(q) ||
              c.invoice.customerName.toLowerCase().contains(q) ||
              c.open.any((i) => i.title.toLowerCase().contains(q)))
            c,
    ];
    // The CEO decides who enters costs: "View & manage costing".
    final canEnter =
        staffCan(ref.watch(staffSelfProvider).value, 'accounts.costing');
    return CustomScrollView(
      key: const ValueKey('costing-missing-list'),
      slivers: [
        SliverToBoxAdapter(
          child: _sectionHead(
              'costing-missing-invoices',
              'Invoices with a missing cost',
              all?.length,
              'Every sold service with no vendor cost behind it. Enter it '
              'here and it posts to the vendor.'),
        ),
        if (rows == null)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(AppSpace.md),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (rows.isEmpty)
          SliverToBoxAdapter(
            child: _quiet(all!.isEmpty
                ? noneMissingWords(
                    check,
                    'No missing costs. Every service on every invoice has a '
                    'vendor cost.',
                    newest: (ref.watch(invoicesProvider).value ?? const [])
                                .length >=
                            ref.watch(invoicesWindowProvider)
                        ? ref.watch(invoicesWindowProvider)
                        : null)
                : 'No invoice matches the search.'),
          )
        else
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) =>
                UncostedCard(rows[i], canEnter: canEnter),
          ),
        if (check.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _sectionHead('costs-to-check', kCostsToCheckTitle,
                check.length, kCostsToCheckNote),
          ),
          SliverList.builder(
            itemCount: check.length,
            itemBuilder: (context, i) =>
                CostsToCheckCard(check[i], canEnter: canEnter),
          ),
        ],
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ..._importedSection(),
              ..._bookingsSection(q),
              const SizedBox(height: AppSpace.lg),
            ],
          ),
        ),
      ],
    );
  }

  @override
  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    if (!perms.can('costing') && !perms.can('costingView')) {
      return const _AdminOnly();
    }
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: 'Service Costing',
            subtitle: _missing
                ? 'Missing costs: every sold service that has no vendor '
                    'cost yet. Enter it here and it posts to the vendor. '
                    'Selling desks never see costs.'
                : 'Costing report: every vendor bill, vendor-wise, with '
                    'selling, costing, allocated and left. Filter by '
                    'vendor, date or search, and export for working.',
          ),
          const SizedBox(height: AppSpace.smd),
          Builder(builder: (context) {
            final inv = ref.watch(invoicesProvider).value;
            final tx = ref.watch(finTxnsProvider).value;
            final un = inv == null || tx == null
                ? null
                : uncostedInvoices(
                    inv, tx, ref.watch(linkedInvoiceLinesProvider));
            return SegmentedButton<bool>(
              key: const ValueKey('costing-view'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.report_gmailerrorred_outlined,
                        size: 18),
                    label: Text(un == null
                        ? 'Missing costs'
                        : 'Missing costs (${un.length})')),
                const ButtonSegment(
                    value: false,
                    icon: Icon(Icons.fact_check_outlined, size: 18),
                    label: Text('Costing report')),
              ],
              selected: {_missing},
              onSelectionChanged: (v) => setState(() => _missing = v.first),
            );
          }),
          const SizedBox(height: AppSpace.smd),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ToolbarSearch(
                hint: _missing
                    ? 'Search invoice, customer or service…'
                    : 'Search bill, invoice, agent, vendor, passenger…',
                width: 340,
                onChanged: (v) => setState(() => _search = v),
              ),
              OutlinedButton.icon(
                key: const ValueKey('costing-bills-open'),
                onPressed: () => showVendorBillTrail(context),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('Vendor bills sheet'),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: _missing
                ? _missingCosts()
                : _CostingReport(search: _search),
          ),
        ],
      ),
    );
  }
}

/// The costing report (owner, 22 Dec): where costing was added and
/// where it was not, A to Z — every vendor bill grouped vendor-wise,
/// all-vendors / one-vendor, date and search filters, Excel and PDF
/// export of exactly what is shown.
class _CostingReport extends ConsumerStatefulWidget {
  const _CostingReport({required this.search});
  final String search;

  @override
  ConsumerState<_CostingReport> createState() => _CostingReportState();
}

class _CostingReportState extends ConsumerState<_CostingReport> {
  List<VendorBill>? _bills;
  String _error = '';
  String _vendor = '';
  String _status = '';
  String _from = '';
  String _to = '';
  final _open = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bills = await ref.read(bookingCostsApiProvider).billTrail();
      if (mounted) setState(() => _bills = bills);
    } on BookingCostsFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Not a cost yet: it stands in the list with its status, and the sums
  /// name it beside them, as Vendor spend leaves it out.
  static bool _waits(VendorBill v) => v.status == 'Pending approval';

  bool _shown(VendorBill v) {
    // A reversed old bill is not standing costing (owner, 22 Dec).
    if (v.status == 'Reversed' || v.status == 'Cancelled') return false;
    if (_status == 'pending' && !_waits(v)) return false;
    if (_vendor.isNotEmpty && v.vendorName != _vendor) return false;
    if (_status == 'open' &&
        !(v.status != 'Cancelled' && v.remainingPkr > 0)) {
      return false;
    }
    if (_status == 'done' && v.status != 'Fully allocated') return false;
    if (_from.isNotEmpty && v.date.compareTo(_from) < 0) return false;
    if (_to.isNotEmpty && v.date.compareTo(_to) > 0) return false;
    final q = widget.search.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      v.refNo, v.invoiceNumber, v.accountName, v.vendorName,
      v.serviceTitle, v.passengers, v.description,
    ].join(' ').toLowerCase().contains(q);
  }

  static List<VendorBill> _counted(List<VendorBill> rows) =>
      [for (final v in rows) if (!_waits(v)) v];

  static const _headers = [
    'Vendor', 'Bill number', 'Invoice', 'Agent / account',
    'Selling (PKR)', 'Service', 'Passengers', 'Currency', 'Cost (FX)',
    'Rate', 'Cost (PKR)', 'Allocated (PKR)', 'Left (PKR)', 'Status',
    'Date',
  ];

  /// The Selling figure is the sale side of a bill: lined up with the
  /// cost it is the profit, which the CEO sees, and whoever the CEO
  /// ticked `accounts.profit` by name — nobody else (owner decision
  /// 2026-12-17; audit 28 F9). Without that, the column is left out of
  /// the Excel and the PDF, as the chip and the summary are left out
  /// of the screen.
  static final _sellingColumn = _headers.indexOf('Selling (PKR)');

  static List<String> _columns(bool profit) => [
        for (var i = 0; i < _headers.length; i++)
          if (profit || i != _sellingColumn) _headers[i],
      ];

  List<List<String>> _table(List<VendorBill> rows, {required bool profit}) => [
        for (final row in [
          for (final v in rows)
            [
              v.vendorName, v.refNo, v.invoiceNumber, v.accountName,
              '${v.sellingPkr}',
              v.serviceTitle.isEmpty ? v.service : v.serviceTitle,
              // A bill in rupees has no foreign amount and no rate.
              v.passengers, v.currency,
              v.currency == 'PKR' ? '' : '${v.amountFx}',
              v.currency == 'PKR' ? '' : '${v.fxRate}',
              '${v.amountPkr}', '${v.allocatedPkr}', '${v.remainingPkr}',
              v.status, v.date,
            ],
          [
            'Total', '', '', '',
            '${sellingOnce(_counted(rows))}',
            [
              if (profit) kSellingTotalNote,
              if (rows.any(_waits)) 'Bills waiting for approval left out',
            ].join('. '),
            '', '', '', '',
            '${_counted(rows).fold<num>(0, (s, v) => s + v.amountPkr)}',
            '${_counted(rows).fold<num>(0, (s, v) => s + v.allocatedPkr)}',
            '${_counted(rows).fold<num>(0, (s, v) => s + v.remainingPkr)}',
            '', '',
          ],
        ])
          [
            for (var i = 0; i < row.length; i++)
              if (profit || i != _sellingColumn) row[i],
          ],
      ];

  Future<void> _pickDate(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 2),
    );
    if (d == null) return;
    final day = '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    setState(() => from ? _from = day : _to = day);
  }

  @override
  Widget build(BuildContext context) {
    final all = _bills;
    if (all == null) {
      return Center(
        child: _error.isEmpty
            ? const CircularProgressIndicator()
            : Text(_error, style: AppType.body(color: cc.error)),
      );
    }
    final rows = [for (final v in all) if (_shown(v)) v];
    final vendors = {
      for (final v in all)
        if (v.vendorName.isNotEmpty) v.vendorName,
    }.toList()
      ..sort();
    final byVendor = <String, List<VendorBill>>{};
    for (final v in rows) {
      byVendor.putIfAbsent(
          v.vendorName.isEmpty ? 'No vendor name' : v.vendorName,
          () => []).add(v);
    }
    final names = byVendor.keys.toList()..sort();
    final f = MoneyFormat();
    final profit = ref.watch(profitVisibleProvider) && sellingSent(all);
    num sum(List<VendorBill> xs, num Function(VendorBill) pick) =>
        _counted(xs).fold<num>(0, (s, v) => s + pick(v));
    String waiting(List<VendorBill> xs) => !xs.any(_waits)
        ? ''
        : ' · PKR ${f.format([
            for (final v in xs)
              if (_waits(v)) v.amountPkr,
          ].fold<num>(0, (s, x) => s + x))} waiting for approval';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        DropdownButton<String>(
          key: const ValueKey('costing-report-vendor'),
          value: _vendor,
          items: [
            const DropdownMenuItem(value: '', child: Text('All vendors')),
            for (final name in vendors)
              DropdownMenuItem(value: name, child: Text(name)),
          ],
          onChanged: (v) => setState(() => _vendor = v ?? ''),
        ),
        DropdownButton<String>(
          key: const ValueKey('costing-report-status'),
          value: _status,
          items: const [
            DropdownMenuItem(value: '', child: Text('All bills')),
            DropdownMenuItem(
                value: 'open', child: Text('Not fully allocated')),
            DropdownMenuItem(value: 'done', child: Text('Fully allocated')),
            DropdownMenuItem(
                value: 'pending', child: Text('Waiting for approval')),
          ],
          onChanged: (v) => setState(() => _status = v ?? ''),
        ),
        OutlinedButton.icon(
          key: const ValueKey('costing-report-from'),
          onPressed: () => _pickDate(true),
          icon: const Icon(Icons.calendar_month_outlined, size: 16),
          label: Text(_from.isEmpty ? 'From date' : 'From $_from'),
        ),
        OutlinedButton.icon(
          key: const ValueKey('costing-report-to'),
          onPressed: () => _pickDate(false),
          icon: const Icon(Icons.calendar_month_outlined, size: 16),
          label: Text(_to.isEmpty ? 'To date' : 'To $_to'),
        ),
        if (_vendor.isNotEmpty || _status.isNotEmpty ||
            _from.isNotEmpty || _to.isNotEmpty)
          TextButton(
            key: const ValueKey('costing-report-clear'),
            onPressed: () => setState(() {
              _vendor = _status = _from = _to = '';
            }),
            child: const Text('Clear filters'),
          ),
        OutlinedButton.icon(
          key: const ValueKey('costing-report-excel'),
          onPressed: rows.isEmpty
              ? null
              : () => exportSheet('mavensfly-costing-report.csv',
                  _columns(profit), _table(rows, profit: profit)),
          icon: const Icon(Icons.grid_on_outlined, size: 16),
          label: const Text('Excel'),
        ),
        OutlinedButton.icon(
          key: const ValueKey('costing-report-pdf'),
          onPressed: rows.isEmpty
              ? null
              : () => runPdfGuarded(() => exportPdf(
                  'Costing report — vendor-wise', _columns(profit),
                  _table(rows, profit: profit))),
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
          label: const Text('PDF'),
        ),
      ]),
      const SizedBox(height: AppSpace.sm),
      Text(
        '${rows.length} bill${rows.length == 1 ? '' : 's'} · '
        '${names.length} vendor${names.length == 1 ? '' : 's'} · '
        '${profit ? 'selling PKR ${f.format(sellingOnce(_counted(rows)))} before discount · ' : ''}'
        'costing PKR ${f.format(sum(rows, (v) => v.amountPkr))} · '
        'left PKR ${f.format(sum(rows, (v) => v.remainingPkr))}'
        '${waiting(rows)}',
        key: const ValueKey('costing-report-summary'),
        style: AppType.bodySmall(color: cc.textSecondary)
            .copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: AppSpace.sm),
      Expanded(
        child: rows.isEmpty
            ? const EmptyState.noneExist(
                icon: Icons.fact_check_outlined,
                title: 'No costing bills match',
                message: 'Clear the filters, or enter a vendor cost '
                    'against a sale and it will show here.',
              )
            : ListView(
                children: [
                  for (final name in names) ...[
                    Container(
                      key: ValueKey('costing-vendor-$name'),
                      margin: const EdgeInsets.only(bottom: 6),
                      decoration: BoxDecoration(
                        color: cc.surface,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: cc.line),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: ListTile(
                          dense: true,
                          onTap: () => setState(() => _open.contains(name)
                              ? _open.remove(name)
                              : _open.add(name)),
                          title: Text(name,
                              style: AppType.body(color: cc.textPrimary)
                                  .copyWith(fontWeight: FontWeight.w800)),
                          subtitle: Text(
                              // No selling here: one vendor's part of a
                              // package never matches the whole sale.
                              '${byVendor[name]!.length} ${byVendor[name]!.length == 1 ? 'bill' : 'bills'} · '
                              'costing PKR ${f.format(sum(byVendor[name]!, (v) => v.amountPkr))} · '
                              'left PKR ${f.format(sum(byVendor[name]!, (v) => v.remainingPkr))}'
                              '${waiting(byVendor[name]!)}',
                              style: AppType.bodySmall(
                                  color: cc.textSecondary)),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            TextButton(
                              key: ValueKey('costing-vendor-bills-$name'),
                              onPressed: () => showVendorBillTrail(context,
                                  vendorId: byVendor[name]!.first.vendorId,
                                  vendorName: name),
                              child: const Text('Bills sheet'),
                            ),
                            Icon(
                                _open.contains(name)
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 20),
                          ]),
                        ),
                      ),
                    ),
                    if (_open.contains(name))
                      Padding(
                        padding: const EdgeInsets.only(
                            left: AppSpace.md, bottom: AppSpace.sm),
                        child: Column(children: [
                          for (final v in byVendor[name]!)
                            ListTile(
                              key: ValueKey('costing-bill-${v.id}'),
                              dense: true,
                              title: Text(
                                  // The account comes only with profit.
                                  [
                                    v.refNo,
                                    v.invoiceNumber,
                                    if (v.accountName.isNotEmpty) v.accountName,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.bodySmall(
                                          color: cc.textPrimary)
                                      .copyWith(fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                  [
                                    v.serviceTitle,
                                    v.passengers,
                                    if (v.currency != 'PKR')
                                      '${v.currency} ${f.format(v.amountFx)}',
                                    'PKR ${f.format(v.amountPkr)}',
                                    v.status,
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.bodySmall(
                                      color: cc.textSecondary)),
                              trailing:
                                  const Icon(Icons.open_in_new, size: 16),
                              onTap: () => showVendorBillTrail(context,
                                  vendorId: v.vendorId,
                                  vendorName: v.vendorName),
                            ),
                        ]),
                      ),
                  ],
                ],
              ),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Tax & charges
// ---------------------------------------------------------------------------

class TaxChargesScreen extends ConsumerStatefulWidget {
  const TaxChargesScreen({super.key});

  @override
  ConsumerState<TaxChargesScreen> createState() =>
      _TaxChargesScreenState();
}

class _TaxChargesScreenState extends ConsumerState<TaxChargesScreen> {
  final _tax = TextEditingController();
  final _discount = TextEditingController();
  bool _loaded = false;
  bool _saving = false;
  String? _taxError;
  String? _discountError;

  /// Judges one percentage field: a usable 0–100 number, or the
  /// reason it cannot go live. An unparseable value used to save as
  /// 0% under a "Saved — live now" message (audit F-8); an empty
  /// field is refused too, with the way out named — type 0 to
  /// disable the line.
  String? _pctError(String label, DecimalParseResult parsed) {
    if (parsed.isEmpty) {
      return '$label is empty — enter 0 to disable this line.';
    }
    if (!parsed.isValid) return parsed.error;
    final v = parsed.value!;
    if (v < 0 || v > 100) return '$label must be between 0 and 100.';
    return null;
  }

  @override
  void dispose() {
    _tax.dispose();
    _discount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    // Both screens write /settings, which firestore.rules reserves for
    // the owner: a finance admin who is not the owner used to get the
    // form and a refusal on Save.
    if (!perms.admin ||
        ref.watch(staffSelfProvider).value?.department !=
            Department.superAdmin) {
      return const _AdminOnly.ceo();
    }
    // The answer is there with a value and also when nothing was ever
    // saved; only until then a save would write over the live settings.
    final saved = ref.watch(pricingSettingsProvider);
    final settings = saved.value;
    if (!_loaded && settings != null) {
      _tax.text = '${(settings['taxPct'] as num?) ?? 0}';
      _discount.text = '${(settings['discountPct'] as num?) ?? 0}';
      _loaded = true;
    }
    final charges = List<Map<String, dynamic>>.from(
        (settings?['charges'] as List? ?? const [])
            .map((c) => Map<String, dynamic>.from(c as Map)));

    // Sticky Save bar (premium pass): Save used to sit at the
    // scroll's bottom under the charges list. The form scrolls;
    // Save stays pinned. Same controllers/handlers.
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionToolbar(
            title: 'Tax & Charges',
            subtitle: 'Applied live in the booking calculator and '
                'available for invoices. Set 0 to disable a line.',
          ),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
            AdaptiveRow(spacing: AppSpace.md, children: [
              Expanded(
                child: TextField(
                  controller: _tax,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() => _taxError = null),
                  decoration: InputDecoration(
                      labelText: 'Tax %',
                      suffixText: '%',
                      errorText: _taxError),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: _discount,
                  keyboardType: TextInputType.number,
                  onChanged: (_) =>
                      setState(() => _discountError = null),
                  decoration: InputDecoration(
                      labelText: 'Discount %',
                      suffixText: '%',
                      errorText: _discountError),
                ),
              ),
            ]),
            const SizedBox(height: AppSpace.lg),
            Row(children: [
              Text('CUSTOM CHARGES',
                  style: AppType.eyebrow(color: cc.textTertiary)),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: saved.hasValue
                    ? () => _editCharge(context, charges, null)
                    : null,
                icon: const Icon(Icons.add, size: 14),
                label: const Text('Add charge'),
              ),
            ]),
            const SizedBox(height: AppSpace.sm),
            if (!saved.hasValue)
              Text(
                  saved.hasError
                      ? 'The saved charges could not be loaded. Check your '
                          'connection and open this page again.'
                      : 'Loading the saved charges…',
                  style: AppType.bodySmall(
                      color: saved.hasError ? cc.error : null))
            else if (charges.isEmpty)
              Text(
                  'No custom charges yet — e.g. "Service Fee 2%", '
                  '"Bank Charges 1%".',
                  style: AppType.bodySmall())
            else
              for (var i = 0; i < charges.length; i++)
                Container(
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.line),
                    boxShadow: AppShadows.e1,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: ListTile(
                    dense: true,
                    title: Text('${charges[i]['name']}',
                        style: AppType.h3().copyWith(fontSize: 14)),
                    subtitle: Text('${charges[i]['pct']}%',
                        style: AppType.bodySmall()),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        iconSize: 16,
                        onPressed: () =>
                            _editCharge(context, charges, i),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        iconSize: 16,
                        onPressed: () async {
                          // Live pricing configuration: a misclick must
                          // not silently change what customers are
                          // charged.
                          final name =
                              (charges[i]['name'] ?? '').toString();
                          final sure = await confirmDialog(context,
                              title: 'Remove charge?',
                              message:
                                  '"$name" will stop being applied to '
                                  'new invoices immediately.',
                              confirmLabel: 'Remove');
                          if (!sure || !context.mounted) return;
                          charges.removeAt(i);
                          await runGuarded(
                              context,
                              () => ref
                                  .read(adminRepoProvider)
                                  .saveSettings('pricing',
                                      {'charges': charges}),
                              success: 'Charge removed.');
                        },
                        icon: Icon(Icons.delete_outline,
                            color: cc.error),
                      ),
                    ]),
                  ),
                
                    ),
                  ),
            const SizedBox(height: AppSpace.xl),
            const _TaxSplitCard(),
                  ],
                ),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(top: AppSpace.smd),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: cc.line)),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () async {
                      final tax = parseDecimalInput(_tax.text);
                      final discount =
                          parseDecimalInput(_discount.text);
                      final taxError = _pctError('Tax %', tax);
                      final discountError =
                          _pctError('Discount %', discount);
                      if (taxError != null || discountError != null) {
                        setState(() {
                          _taxError = taxError;
                          _discountError = discountError;
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Nothing was saved — fix the '
                                    'highlighted percentage.')));
                        return;
                      }
                      setState(() => _saving = true);
                      try {
                        await ref
                            .read(adminRepoProvider)
                            .saveSettings('pricing', {
                          'taxPct': tax.value!,
                          'discountPct': discount.value!,
                        });
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Saved — live now.')));
                        }
                      } catch (e) {
                        // Without this, a denied save vanished into
                        // the void and the operator assumed it took.
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content:
                                      Text('Nothing was saved: $e')));
                        }
                      } finally {
                        if (mounted) setState(() => _saving = false);
                      }
                    },
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving…' : 'Save'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editCharge(BuildContext context,
      List<Map<String, dynamic>> charges, int? index) async {
    final name = TextEditingController(
        text: index == null ? '' : '${charges[index]['name']}');
    final pct = TextEditingController(
        text: index == null ? '' : '${charges[index]['pct']}');
    String? nameError;
    String? pctError;
    var saving = false;
    try {
      await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => PopScope(
          canPop: !saving,
          child: AlertDialog(
        title: Text(index == null ? 'New Charge' : 'Edit Charge'),
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 380),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: name,
                onChanged: (_) =>
                    setDialogState(() => nameError = null),
                decoration: InputDecoration(
                    labelText: 'Charge name (e.g. Service Fee)',
                    errorText: nameError)),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: pct,
                keyboardType: TextInputType.number,
                onChanged: (_) =>
                    setDialogState(() => pctError = null),
                decoration: InputDecoration(
                    labelText: 'Percentage',
                    suffixText: '%',
                    errorText: pctError)),
          ]),
        )),
        actions: [
          TextButton(
              onPressed:
                  saving ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
              // An empty name used to make Save a dead button, and
              // an unparseable percentage saved as a live 0% charge
              // (audit F-8/H-12). Both now refuse with the reason
              // on the field.
              final parsed = parseDecimalInput(pct.text);
              final newNameError = name.text.trim().isEmpty
                  ? 'Give the charge a name.'
                  : null;
              String? newPctError;
              if (parsed.isEmpty) {
                newPctError = 'Enter a percentage, e.g. 2 or 2.5.';
              } else if (!parsed.isValid) {
                newPctError = parsed.error;
              } else if (parsed.value! < 0 || parsed.value! > 100) {
                newPctError =
                    'Percentage must be between 0 and 100.';
              }
              if (newNameError != null || newPctError != null) {
                setDialogState(() {
                  nameError = newNameError;
                  pctError = newPctError;
                });
                return;
              }
              final entry = {
                'name': name.text.trim(),
                'pct': parsed.value!,
              };
              // A fresh list at every press: a save that failed leaves the
              // shown list as it was.
              final next = index == null
                  ? [...charges, entry]
                  : [
                      for (final (i, c) in charges.indexed)
                        i == index ? entry : c,
                    ];
              setDialogState(() => saving = true);
              final ok = await runGuarded(
                  context,
                  () => ref
                      .read(adminRepoProvider)
                      .saveSettings('pricing', {'charges': next}),
                  success: 'Charges saved.');
              if (!context.mounted) return;
              // Closing, the boxes are given up: nothing is drawn again.
              if (ok) return Navigator.pop(context);
              setDialogState(() => saving = false);
            },
            child: Text(saving ? 'Saving…' : 'Save'),
          ),
        ],
          ),
        ),
      ),
      );
    } finally {
      name.dispose();
      pct.dispose();
    }
  }
}

// ---------------------------------------------------------------------------
// Document branding
// ---------------------------------------------------------------------------

/// Admin-controlled branding for every generated PDF: terms &
/// conditions, invoice/receipt footers and the signature label. The
/// logo comes from Settings → Branding (same logo as the website).
class DocBrandingScreen extends ConsumerStatefulWidget {
  const DocBrandingScreen({super.key});

  @override
  ConsumerState<DocBrandingScreen> createState() =>
      _DocBrandingScreenState();
}

class _DocBrandingScreenState extends ConsumerState<DocBrandingScreen> {
  final _terms = TextEditingController();
  final _invoiceFooter = TextEditingController();
  final _receiptFooter = TextEditingController();
  final _signature = TextEditingController();
  // Quotation engine (§21): the customer proforma's wording — terms,
  // validity fallback and the footer contact block — shared by the
  // desk's Flutter PDF and the server-rendered document (email
  // attachment + WhatsApp media), all off the same settings/docs keys.
  final _quoteTerms = TextEditingController();
  final _quoteFooter = TextEditingController();
  final _quoteValidity = TextEditingController();
  final _footerAddress = TextEditingController();
  final _footerContact = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _terms.dispose();
    _invoiceFooter.dispose();
    _receiptFooter.dispose();
    _signature.dispose();
    _quoteTerms.dispose();
    _quoteFooter.dispose();
    _quoteValidity.dispose();
    _footerAddress.dispose();
    _footerContact.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    // Both screens write /settings, which firestore.rules reserves for
    // the owner: a finance admin who is not the owner used to get the
    // form and a refusal on Save.
    if (!perms.admin ||
        ref.watch(staffSelfProvider).value?.department !=
            Department.superAdmin) {
      return const _AdminOnly.ceo();
    }
    // As on Tax & Charges: no Save until the saved words have come, or
    // the empty boxes were written over them.
    final saved = ref.watch(docSettingsProvider);
    final settings = saved.value;
    if (!_loaded && settings != null) {
      _terms.text = settings['terms'] as String? ?? '';
      _invoiceFooter.text = settings['invoiceFooter'] as String? ?? '';
      _receiptFooter.text = settings['receiptFooter'] as String? ?? '';
      _signature.text = settings['signatureLabel'] as String? ?? '';
      _quoteTerms.text = settings['quotationTerms'] as String? ?? '';
      _quoteFooter.text = settings['quotationFooter'] as String? ?? '';
      _quoteValidity.text =
          settings['quotationValidity'] as String? ?? '';
      _footerAddress.text =
          settings['footerAddressLine'] as String? ?? '';
      _footerContact.text =
          settings['footerContactLine'] as String? ?? '';
      _loaded = true;
    }
    // Sectioned cards + sticky Save (premium pass): the screen
    // was one bare stack of nine fields with Save at the bottom.
    // Same controllers/save — containers only.
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionToolbar(
            title: 'Document Branding',
            subtitle: 'Applied to every invoice, receipt, '
                'statement, report and customer quotation PDF — '
                'including the quotation the server emails and '
                'WhatsApps automatically. The company logo is '
                'taken from Settings › Branding. Leave a field '
                'empty to use the built-in default.',
          ),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('INVOICES & RECEIPTS',
                      style: AppType.eyebrow(color: cc.textTertiary)),
                  const SizedBox(height: AppSpace.smd),
            TextField(
                controller: _terms,
                maxLines: 4,
                decoration: const InputDecoration(
                    // The label sits at the top of a four-line field,
                    // not floating in its middle while it is empty.
                    alignLabelWithHint: true,
                    labelText: 'Terms & conditions (on invoices and '
                        'receipts)')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _invoiceFooter,
                decoration: const InputDecoration(
                    labelText: 'Invoice footer line')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _receiptFooter,
                decoration: const InputDecoration(
                    labelText: 'Receipt footer line')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _signature,
                decoration: const InputDecoration(
                    labelText:
                        'Signature label (default "Authorized '
                        'Signature")')),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('CUSTOMER QUOTATIONS',
                      style: AppType.eyebrow(color: cc.textTertiary)),
                  const SizedBox(height: 4),
                  Text(
                      'The proforma quotation customers receive by '
                      'email and WhatsApp. Changes apply to every '
                      'quotation generated after saving — desk '
                      'downloads and automatic sends alike.',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.md),
            TextField(
                controller: _quoteTerms,
                maxLines: 4,
                decoration: const InputDecoration(
                    alignLabelWithHint: true,
                    labelText: 'Quotation terms & conditions',
                    helperText: 'Printed under "Terms" on the '
                        'quotation PDF. Empty = built-in wording.')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _quoteValidity,
                decoration: const InputDecoration(
                    labelText: 'Default validity',
                    helperText: 'Used when a quote has no validity of '
                        'its own, e.g. "7 days from the date above".')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _quoteFooter,
                decoration: const InputDecoration(
                    labelText: 'Quotation footer line',
                    helperText: 'Closing line on the desk-printed '
                        'quotation.')),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('DOCUMENT FOOTER (ALL PDFS)',
                      style: AppType.eyebrow(color: cc.textTertiary)),
                  const SizedBox(height: 4),
                  Text(
                      'The two contact lines at the bottom of every '
                      'page. Update these when the address, email or '
                      'WhatsApp number changes.',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.md),
            TextField(
                controller: _footerAddress,
                decoration: const InputDecoration(
                    labelText: 'Footer line 1 — company & address')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _footerContact,
                decoration: const InputDecoration(
                    labelText:
                        'Footer line 2 — email · WhatsApp · website')),
                ],
              ),
            ),
                  ],
                ),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(top: AppSpace.smd),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: cc.line)),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
              onPressed: _saving || !saved.hasValue
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      try {
                        await ref
                            .read(adminRepoProvider)
                            .saveSettings('docs', {
                          'terms': _terms.text.trim(),
                          'invoiceFooter': _invoiceFooter.text.trim(),
                          'receiptFooter': _receiptFooter.text.trim(),
                          'signatureLabel': _signature.text.trim(),
                          'quotationTerms': _quoteTerms.text.trim(),
                          'quotationFooter': _quoteFooter.text.trim(),
                          'quotationValidity':
                              _quoteValidity.text.trim(),
                          'footerAddressLine':
                              _footerAddress.text.trim(),
                          'footerContactLine':
                              _footerContact.text.trim(),
                        });
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Saved — applies to all new '
                                      'PDFs.')));
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content:
                                      Text('Nothing was saved: $e')));
                        }
                      } finally {
                        if (mounted) setState(() => _saving = false);
                      }
                    },
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving
                  ? 'Saving…'
                  : saved.hasValue
                      ? 'Save'
                      : saved.hasError
                          ? 'The saved texts could not be loaded'
                          : 'Loading the saved texts…'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


// ---------------------------------------------------------------------------
// The tax-split migration
// ---------------------------------------------------------------------------

/// Moves tax out of revenue on invoices raised before it was split.
///
/// ── WHY IT LIVES HERE AND NOT IN THE SIDEBAR ───────────────────────────
///
/// This is a ONE-TIME repair. Giving it its own nav entry would leave a
/// permanent button that does nothing for the rest of the company's
/// life, which is how a console gets crowded. Tax & Charges is where an
/// accountant already goes to think about tax, so it is where the fix
/// for a tax posting belongs — and once every invoice is split, the
/// card says so and offers nothing to press.
class _TaxSplitCard extends ConsumerStatefulWidget {
  const _TaxSplitCard();

  @override
  ConsumerState<_TaxSplitCard> createState() => _TaxSplitCardState();
}

class _TaxSplitCardState extends ConsumerState<_TaxSplitCard> {
  TaxSplitPlan? _plan;
  bool _busy = false;
  String? _error;
  String? _done;

  Future<void> _dryRun() async {
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    try {
      final plan =
          await ref.read(adminRepoProvider).planTaxSplitMigration();
      if (mounted) setState(() => _plan = plan);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    final plan = _plan;
    if (plan == null || plan.isEmpty) return;
    final sure = await confirmDialog(context,
        title: 'Move ${_rs(plan.revenueMovedPkr)} out of Sales?',
        message: '${plan.count} invoice'
            '${plan.count == 1 ? '' : 's'} will be re-posted. Sales '
            'drops by ${_rs(plan.revenueMovedPkr)} and Taxes Payable '
            'rises by the same amount. No customer balance, statement '
            'or aging figure changes, and nothing is deleted — the '
            'existing vouchers are corrected in place and a tax '
            'voucher is added beside each one.',
        confirmLabel: 'Re-post ${plan.count}');
    if (!sure || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final failures =
          await ref.read(adminRepoProvider).applyTaxSplitMigration(plan);
      if (!mounted) return;
      setState(() {
        _done = failures.isEmpty
            ? '${plan.count} invoice${plan.count == 1 ? '' : 's'} '
                're-posted. ${_rs(plan.revenueMovedPkr)} moved from '
                'Sales to Taxes Payable.'
            : '${plan.count - failures.length} of ${plan.count} '
                're-posted. Failed: '
                '${failures.map((f) => '${f.number} (${f.error})')
                    .join('; ')}';
        _plan = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    // AdminPanel (e1, panel padding) instead of a bare flat Card
    // (premium pass) — same content, same buttons.
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('TAX POSTING REPAIR',
                style: AppType.eyebrow(color: cc.textTertiary)),
            const SizedBox(height: 4),
            Text('Tax posting repair', style: AppType.h3()),
            const SizedBox(height: 4),
            Text(
                'Tax charged on an invoice is a government fee the '
                'agency collects and owes onward — never its income. '
                'Invoices raised before August 2026 credited the whole '
                'total to Sales, so revenue reads high by every rupee '
                'of tax ever charged and Taxes Payable shows nothing. '
                'New invoices already post the two separately; this '
                'repairs the older ones.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.md),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.md),
                child: Text('Nothing was changed: $_error',
                    style: AppType.bodySmall(color: cc.error)),
              ),
            if (_done != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.md),
                child: Text(_done!,
                    style: AppType.bodySmall(color: cc.success)),
              ),
            if (plan != null) ...[
              if (plan.isEmpty)
                Text(
                    'Nothing to repair. ${plan.alreadyCorrect} '
                    'invoice${plan.alreadyCorrect == 1 ? '' : 's'} '
                    'already split, ${plan.noTax} with no tax on them.',
                    style: AppType.bodySmall(color: cc.success))
              else ...[
                Text('${plan.count} invoice'
                    '${plan.count == 1 ? '' : 's'} to re-post',
                    style: AppType.h3().copyWith(fontSize: 14)),
                const SizedBox(height: 4),
                Text(
                    '${_rs(plan.revenueMovedPkr)} moves out of Sales; '
                    '${_rs(plan.taxPostedPkr)} appears as Taxes '
                    'Payable. ${plan.alreadyCorrect} already split, '
                    '${plan.noTax} carry no tax.',
                    style: AppType.bodySmall()),
                const SizedBox(height: AppSpace.sm),
                for (final e in plan.byDept.entries)
                  Text('  ${e.key} — ${_rs(e.value)}',
                      style: AppType.bodySmall()),
              ],
              if (plan.skipped.isNotEmpty) ...[
                const SizedBox(height: AppSpace.sm),
                // Named rather than silently dropped: a skipped invoice
                // is a fact about the ledger somebody should see, not
                // tidiness.
                Text('Left alone:',
                    style: AppType.bodySmall(
                        color: cc.textTertiary)),
                for (final sk in plan.skipped)
                  Text('  ${sk.number} — ${sk.why}',
                      style: AppType.bodySmall(
                          color: cc.textTertiary)),
              ],
              const SizedBox(height: AppSpace.md),
            ],
            // Wrap: on a phone the second button — the one that
            // actually re-posts — was drawn past the panel edge.
            Wrap(spacing: AppSpace.md, runSpacing: AppSpace.sm, children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _dryRun,
                icon: const Icon(Icons.fact_check_outlined, size: 16),
                label: Text(_busy && plan == null
                    ? 'Checking…'
                    : 'Check what would change'),
              ),
              if (plan != null && !plan.isEmpty) ...[
                FilledButton.icon(
                  onPressed: _busy ? null : _apply,
                  icon: const Icon(Icons.playlist_add_check, size: 16),
                  label: Text(_busy ? 'Re-posting…' : 'Re-post them'),
                ),
              ],
            ]),
          ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Finance users & permissions
// ---------------------------------------------------------------------------

/// Accounts Admin creates finance sub-users (accounts-department staff)
/// and assigns granular permissions. Sub-users see only what they're
/// allowed; their vouchers post as PENDING unless they can approve.
class FinanceUsersScreen extends ConsumerWidget {
  const FinanceUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perms = ref.watch(finPermsProvider);
    if (!perms.admin) return const _AdminOnly();
    final users = ref.watch(financeUsersProvider).value ?? const [];
    final staff = (ref.watch(staffListProvider).value ?? const [])
        .where((s) => s.worksAccounts)
        .toList();

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Shared SectionToolbar + lg padding (premium pass).
          SectionToolbar(
            title: 'Finance Users & Permissions',
            subtitle: 'Step 1: add the person under Staff with '
                'department "Accounts Department" (they sign up at '
                '/admin with their own password). Step 2: assign '
                'their permissions here. Accounts-dept staff '
                'without a record here get full access until '
                'configured.',
            count: users.length,
            actions: [
              FilledButton.icon(
                onPressed: () => _editUser(context, ref, null, staff),
                icon:
                    const Icon(Icons.person_add_alt_outlined, size: 18),
                label: const Text('Add Finance User'),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: users.isEmpty
                ? const EmptyState.noneExist(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'No finance sub-users yet',
                    message: 'Add the person under Staff first, '
                        'then assign their permissions here with '
                        '"Add Finance User".',
                  )
                : ListView.separated(
                    itemCount: users.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final u = users[i];
                      final grantCount = u.admin
                          ? FinanceUser.allPerms.length
                          : u.perms.values.where((v) => v).length;
                      return Container(
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: cc.line),
                    boxShadow: AppShadows.e1,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: ListTile(
                          dense: true,
                          onTap: () =>
                              _editUser(context, ref, u, staff),
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: u.admin
                                ? cc.gold100
                                : cc.ink100,
                            child: Icon(
                                u.admin
                                    ? Icons.admin_panel_settings_outlined
                                    : Icons.person_outline,
                                size: 16,
                                color: u.admin
                                    ? cc.gold700
                                    : cc.ink800),
                          ),
                          title: Text(u.email,
                              style:
                                  AppType.h3().copyWith(fontSize: 14)),
                          subtitle: Text(
                              '${FinanceUser.rolePresets[u.role]?.$1 ?? 'Custom'}'
                              '${u.admin ? ' — full authority in Accounts & Finance' : ' · $grantCount/${FinanceUser.allPerms.length} permissions'}'
                              '${u.enabled ? '' : ' · DISABLED'}',
                              style: AppType.bodySmall()
                                  .copyWith(fontSize: 11)),
                          trailing:
                              const Icon(Icons.edit_outlined, size: 16),
                        ),
                      
                    ),
                  );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _editUser(BuildContext context, WidgetRef ref,
      FinanceUser? existing, List<StaffMember> staff) async {
    final email = TextEditingController(text: existing?.email);
    var role = existing?.role ??
        (existing?.admin == true ? 'accountsAdmin' : 'custom');
    var enabled = existing?.enabled ?? true;
    final perms = Map<String, bool>.from(existing?.perms ??
        {for (final (key, _) in FinanceUser.allPerms) key: false});
    String? emailError;
    var saving = false;
    bool isAdminRole() =>
        role == 'financeManager' || role == 'accountsAdmin';
    void applyPreset(String r) {
      final preset = FinanceUser.rolePresets[r]!.$2;
      if (preset.contains('*') || preset.isEmpty) return;
      for (final (key, _) in FinanceUser.allPerms) {
        perms[key] = preset.contains(key);
      }
    }

    // Sticky footer (close-out): the permission list is long —
    // Save/Cancel now sit in a pinned e2 footer bar under the
    // scroll, always reachable. Same fields, same save.
    // N-12: email disposed on close; PopScope blocks dismiss
    // while saving.
    try {
      await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => PopScope(
          canPop: !saving,
          child: Dialog(
          child: SizedBox(
            width: dialogWidth(context, 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpace.lg, AppSpace.md, AppSpace.lg, 0),
                  child: Row(children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: cc.gold100,
                        borderRadius:
                            BorderRadius.circular(AppRadius.xs),
                      ),
                      child: Icon(Icons.manage_accounts_outlined,
                          size: 17, color: cc.gold600),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                          existing == null
                              ? 'Add Finance User'
                              : existing.email,
                          style: AppType.h3(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ),
                  ]),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpace.lg, AppSpace.md, AppSpace.lg, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (existing == null) ...[
                    if (staff.isNotEmpty)
                      DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                            labelText:
                                'Accounts & Finance staff member',
                            errorText: emailError),
                        items: [
                          for (final s in staff)
                            DropdownMenuItem(
                                value: s.email, child: Text(s.email)),
                        ],
                        onChanged: (v) => setDialogState(() {
                          email.text = v ?? '';
                          emailError = null;
                        }),
                      )
                    else
                      TextField(
                        controller: email,
                        onChanged: (_) =>
                            setDialogState(() => emailError = null),
                        decoration: InputDecoration(
                            labelText: 'Staff email (add them under '
                                'Staff first, department '
                                '"Accounts & Finance")',
                            errorText: emailError),
                      ),
                    const SizedBox(height: AppSpace.md),
                  ],
                  // Role — presets fill the permission set. Finance
                  // Manager / Accounts Admin = full authority INSIDE
                  // Accounts & Finance only.
                  DropdownButtonFormField<String>(
                    initialValue: role,
                    decoration:
                        const InputDecoration(labelText: 'Role'),
                    items: [
                      for (final e in FinanceUser.rolePresets.entries)
                        DropdownMenuItem(
                            value: e.key, child: Text(e.value.$1)),
                    ],
                    onChanged: (v) => setDialogState(() {
                      role = v ?? 'custom';
                      applyPreset(role);
                    }),
                  ),
                  if (isAdminRole()) ...[
                    const SizedBox(height: AppSpace.sm),
                    Text(
                        'Full authority inside Accounts & Finance: all '
                        'postings, approvals, chart of accounts, '
                        'costing and sub-user management. No authority '
                        'over other departments or the website.',
                        style: AppType.bodySmall()
                            .copyWith(fontSize: 11.5)),
                  ],
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: enabled,
                    activeThumbColor: cc.gold600,
                    onChanged: (v) =>
                        setDialogState(() => enabled = v),
                    title: Text('Account enabled',
                        style: AppType.h3().copyWith(fontSize: 14)),
                  ),
                  if (!isAdminRole()) ...[
                    const Divider(height: AppSpace.lg * 2),
                    Text('PERMISSIONS',
                        style:
                            AppType.eyebrow(color: cc.textTertiary)),
                    const SizedBox(height: AppSpace.sm),
                    for (final (key, label) in FinanceUser.allPerms)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: perms[key] ?? false,
                        onChanged: (v) => setDialogState(() {
                          perms[key] = v ?? false;
                          role = 'custom';
                        }),
                        title: Text(label,
                            style: AppType.bodySmall(
                                color: cc.textPrimary)),
                      ),
                  ],
                ],
                    ),
                  ),
                ),
                // Pinned footer — Save/Cancel never scroll away.
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.lg,
                      vertical: AppSpace.smd),
                  decoration: BoxDecoration(
                    color: cc.surface,
                    border:
                        Border(top: BorderSide(color: cc.line)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14004577),
                        blurRadius: 18,
                        offset: Offset(0, -5),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                          onPressed: saving
                              ? null
                              : () => Navigator.pop(context),
                          child: const Text('Cancel')),
                      const SizedBox(width: AppSpace.sm),
                      FilledButton(
                        onPressed: saving
                            ? null
                            : () async {
                                final e =
                                    email.text.trim().toLowerCase();
                                if (e.isEmpty) {
                                  // Save used to do nothing at all
                                  // here (audit H-12) — say what
                                  // is missing instead.
                                  setDialogState(() =>
                                      emailError =
                                          "Enter the staff member's email.");
                                  return;
                                }
                                setDialogState(
                                    () => saving = true);
                                final saved = await runGuarded(
                                    context,
                                    () => ref
                                        .read(adminRepoProvider)
                                        .saveDoc(
                                            'financeUsers',
                                            e,
                                            FinanceUser(
                                                    email: e,
                                                    admin:
                                                        isAdminRole(),
                                                    role: role,
                                                    perms: perms,
                                                    enabled: enabled)
                                                .toMap(),
                                            logAs:
                                                'Finance user $e updated'),
                                    success: 'Finance user saved.');
                                if (context.mounted) {
                                  setDialogState(
                                      () => saving = false);
                                }
                                if (saved && context.mounted) {
                                  Navigator.pop(context);
                                }
                              },
                        child:
                            Text(saving ? 'Saving…' : 'Save'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ),
        ),
      ),
      );
    } finally {
      email.dispose();
    }
  }
}


/// What is in each cash and bank account right now, from the ledger.
class _BankBalances extends ConsumerWidget {
  const _BankBalances();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = [
      for (final a
          in ref.watch(finAccountsProvider).value ?? const <FinAccount>[])
        if (a.isCash && a.enabled) a,
    ];
    final txns = ref.watch(finTxnsProvider).value;
    if (accounts.isEmpty || txns == null) return const SizedBox.shrink();
    final balances = [
      for (final a in accounts) (a, accountLedgerBalance(a, txns)),
    ];
    final total = balances.fold<num>(0, (sum, b) => sum + b.$2);
    Widget line(IconData icon, String name, num pkr, {bool strong = false}) =>
        Container(
          key: ValueKey('bank-balance-$name'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
              color: strong ? cc.mist.withValues(alpha: .6) : null,
              border: Border(top: BorderSide(color: cc.line))),
          child: Row(children: [
            Icon(icon, size: 16, color: cc.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: cc.textPrimary).copyWith(
                      fontWeight: strong ? FontWeight.w700 : FontWeight.w500)),
            ),
            Text(moneyPkr(pkr),
                style: moneyStyle(
                    color: pkr < 0 ? cc.error : null,
                    size: 13,
                    weight: FontWeight.w700)),
          ]),
        );
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Text('Cash & bank balances',
              style: AppType.h3().copyWith(fontSize: 15.5)),
        ),
        for (final (a, pkr) in balances)
          line(
              a.id == kCashId || a.name.toLowerCase().contains('cash')
                  ? Icons.payments_outlined
                  : Icons.account_balance_outlined,
              a.name,
              pkr),
        if (balances.length > 1)
          line(Icons.functions, 'Total', total, strong: true),
      ]),
    );
  }
}
