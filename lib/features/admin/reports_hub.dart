/// The Reports dashboard: every report this login can open, as compact
/// cards under their category, searchable. A report the login cannot
/// open is not drawn.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../data/management_reports.dart';
import 'management_reports.dart';
import 'report_charts.dart';
import 'widgets/admin_ui.dart';
import 'widgets/report_filters.dart' show DatePreset;

class ReportCard {
  const ReportCard(this.category, this.title, this.about, this.icon,
      this.section);
  final String category;
  final String title;
  final String about;
  final IconData icon;

  /// The console section the card opens.
  final String section;
}

const kReportCards = <ReportCard>[
  ReportCard('Visa Reports', 'Visa Travel & Return Tracking',
      'Who is travelling, days left to return, overdue and confirmed returns',
      Icons.flight_takeoff_outlined, 'Visa Travel Tracking'),
  ReportCard('Visa Reports', 'Visa Desk',
      'Applications and their stages', Icons.approval_outlined, 'Visas'),
  ReportCard('Service Reports', 'Unposted Entries',
      'Visa, ticket, hotel, transport, Umrah and tour entries not yet posted',
      Icons.pending_actions_outlined, 'Import & Posting'),
  ReportCard('Service Reports', 'Group Tickets',
      'Group seats, holds and sales', Icons.airplane_ticket_outlined,
      'Group Tickets'),
  ReportCard('Operational Reports', 'Bookings',
      'Confirmed bookings and their progress', Icons.event_available_outlined,
      'Booking CRM'),
  ReportCard('Operational Reports', 'Hotel Check-ins',
      'Arrivals and departures by date', Icons.hotel_outlined,
      'Hotel check-ins'),
  ReportCard('Operational Reports', 'Transport Dispatch',
      'Transfers to arrange and dispatched', Icons.directions_bus_outlined,
      'Transport dispatch'),
  ReportCard('Sales Reports', 'CRM Insights',
      'Sources, campaigns, conversion and pipeline value',
      Icons.insights_outlined, 'CRM Insights'),
  ReportCard('Employee Performance', 'Lead Performance',
      'Leads held, contacted, converted and response time per employee',
      Icons.leaderboard_outlined, 'Website Leads'),
  ReportCard('Agent & Customer Reports', 'Party Statements',
      'Agent, customer and vendor statements in PKR and SAR',
      Icons.account_balance_wallet_outlined, 'Statements'),
  ReportCard('Agent & Customer Reports', 'Customers & Agents',
      'Balances and receivables', Icons.groups_outlined, 'Customers'),
  ReportCard('Vendor Reports', 'Vendors',
      'Payables and vendor balances', Icons.storefront_outlined, 'Vendors'),
  ReportCard('Vendor Reports', 'Service Costing',
      'Sales with and without a vendor cost', Icons.calculate_outlined,
      'Service Costing'),
  ReportCard('Accounts & Finance', 'Financial Reports',
      'Profit & loss, trial balance, receivables and payables',
      Icons.assessment_outlined, 'Reports & Statements'),
  ReportCard('Accounts & Finance', 'General Ledger',
      'Every account with opening, running and closing balances',
      Icons.menu_book_outlined, 'General Ledger'),
  ReportCard('Accounts & Finance', 'Bank & Cash',
      'Balances and movements of each bank and cash account',
      Icons.account_balance_outlined, 'Bank & Cash'),
  ReportCard('Management', 'Documents & Audit Trail',
      'Files in Google Drive, pending and failed uploads, who opened what',
      Icons.folder_copy_outlined, 'Documents'),
  ReportCard('Management', 'Service Rates',
      'Current, expired and archived rates with their last update',
      Icons.price_change_outlined, 'Service Rate Management'),
  ReportCard('Outstanding Reports', 'Invoices & Receipts',
      'Unpaid and partly paid invoices', Icons.request_quote_outlined,
      'Invoices & Receipts'),
];

class ReportsHubScreen extends ConsumerStatefulWidget {
  const ReportsHubScreen(
      {super.key, required this.onOpenSection, required this.canOpenSection});
  final void Function(String label) onOpenSection;
  final bool Function(String label) canOpenSection;

  @override
  ConsumerState<ReportsHubScreen> createState() => _ReportsHubState();
}

class _ReportsHubState extends ConsumerState<ReportsHubScreen> {
  String _search = '';

  /// The one category shown; '' for all of them.
  String _cat = '';

  /// The order the categories are listed in: money first.
  static const _order = [
    'Sales Reports', 'Outstanding Reports', 'Agent & Customer Reports',
    'Accounts & Finance', 'Vendor Reports', 'Operational Reports',
    'Service Reports', 'Visa Reports', 'Employee Performance', 'Management',
  ];

  /// The reports the server runs for this login, and its saved views.
  List<ReportInfo> _live = const [];
  List<ReportView> _views = const [];
  Map<String, dynamic> _summary = const {};

  static const _liveIcons = <String, IconData>{
    'quotations': Icons.request_quote_outlined,
    'bookings': Icons.event_available_outlined,
    'invoices': Icons.receipt_long_outlined,
    'receivables': Icons.hourglass_bottom_outlined,
    'collections': Icons.payments_outlined,
    'vendorPayments': Icons.storefront_outlined,
    'agentBusiness': Icons.handshake_outlined,
    'staffSales': Icons.leaderboard_outlined,
    'serviceMix': Icons.pie_chart_outline,
  };

  @override
  void initState() {
    super.initState();
    _loadLive();
  }

  Future<void> _loadLive() async {
    final api = ref.read(managementReportsProvider);
    try {
      final live = await api.catalog();
      final views = live.isEmpty ? const <ReportView>[] : await api.views();
      if (mounted) {
        setState(() {
          _live = live;
          _views = views;
        });
      }
      if (live.isEmpty) return;
      final summary = await api.summary();
      if (mounted) setState(() => _summary = summary);
    } catch (_) {
      // The cards below still open their screens.
    }
  }

  void _openLive(ReportInfo info, {Map<String, String> filters = const {}}) =>
      showManagementReport(context, info,
              all: _live,
              filters: filters,
              // What is owed is owed whenever it was invoiced.
              preset: info.key == 'receivables'
                  ? DatePreset.all
                  : DatePreset.thisMonth,
              canOpenSection: widget.canOpenSection,
              onOpenSection: (l) {
                if (widget.canOpenSection(l)) widget.onOpenSection(l);
              })
          .then((_) => _loadLive());

  Future<void> _deleteView(ReportView v) async {
    try {
      await ref.read(managementReportsProvider).deleteView(v.id);
      showRootSnack('"${v.name}" deleted.');
      await _loadLive();
    } catch (e) {
      showRootSnack('$e');
    }
  }

  Widget _viewChip(ReportView v) {
    ReportInfo? info;
    for (final r in _live) {
      if (r.key == v.report) info = r;
    }
    final scheduled = v.frequency != 'none';
    return InputChip(
      key: ValueKey('report-view-${v.id}'),
      avatar: Icon(
          scheduled ? Icons.schedule_send_outlined : Icons.bookmark_outline,
          size: 16,
          color: v.lastError.isEmpty ? cc.ink800 : cc.error),
      label: Text(v.name),
      tooltip: [
        info?.title ?? v.report,
        if (scheduled) 'emailed ${v.frequency} to ${v.emails.join(', ')}',
        if (v.lastSentDay.isNotEmpty) 'last sent ${v.lastSentDay}',
        if (v.lastError.isNotEmpty) 'last try failed: ${v.lastError}',
      ].join(' · '),
      onPressed: info == null
          ? null
          : () => _openLive(info!, filters: v.filters),
      onDeleted: () => _deleteView(v),
      deleteButtonTooltipMessage: 'Delete this saved view',
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final cards = [
      for (final c in kReportCards)
        if (widget.canOpenSection(c.section) &&
            (q.isEmpty ||
                c.title.toLowerCase().contains(q) ||
                c.category.toLowerCase().contains(q) ||
                c.about.toLowerCase().contains(q)))
          c,
    ];
    final live = [
      for (final r in _live)
        if (q.isEmpty ||
            r.title.toLowerCase().contains(q) ||
            r.category.toLowerCase().contains(q) ||
            r.about.toLowerCase().contains(q))
          r,
    ];
    final categories = <String>[];
    for (final c in live) {
      if (!categories.contains(c.category)) categories.add(c.category);
    }
    for (final c in cards) {
      if (!categories.contains(c.category)) categories.add(c.category);
    }
    int rank(String c) {
      final i = _order.indexOf(c);
      return i < 0 ? _order.length : i;
    }

    categories.sort((a, b) => rank(a).compareTo(rank(b)));
    int countOf(String c) =>
        live.where((r) => r.category == c).length +
        cards.where((r) => r.category == c).length;
    final shownCats = _cat.isEmpty || !categories.contains(_cat)
        ? categories
        : [_cat];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionToolbar(
          title: 'Reports',
          subtitle: 'Every report your login can open',
          count: cards.length + live.length,
          actions: const [],
        ),
        const SizedBox(height: AppSpace.smd),
        ToolbarSearch(
            hint: 'Search reports…',
            width: 300,
            onChanged: (v) => setState(() => _search = v)),
        if (categories.length > 1) ...[
          const SizedBox(height: AppSpace.smd),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
            ChoiceChip(
              key: const ValueKey('report-cat-all'),
              label: Text('All  ${cards.length + live.length}'),
              selected: shownCats.length == categories.length,
              onSelected: (_) => setState(() => _cat = ''),
            ),
            for (final c in categories)
              ChoiceChip(
                key: ValueKey('report-cat-$c'),
                label: Text('$c  ${countOf(c)}'),
                selected: shownCats.length == 1 && shownCats.first == c,
                onSelected: (_) => setState(() => _cat = c),
              ),
          ]),
        ],
        if (_summary.isNotEmpty && q.isEmpty && _cat.isEmpty) ...[
          const SizedBox(height: AppSpace.md),
          ReportCharts(
              summary: _summary,
              onOpen: (key, filters) {
                for (final r in _live) {
                  if (r.key == key) _openLive(r, filters: filters);
                }
              }),
        ],
        if (_views.isNotEmpty) ...[
          const SizedBox(height: AppSpace.md),
          Text('SAVED VIEWS', style: AppType.eyebrow(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.sm),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
            for (final v in _views) _viewChip(v),
          ]),
        ],
        if (cards.isEmpty && live.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xl),
            child: Text(
                q.isEmpty
                    ? 'No report is open to your login.'
                    : 'No report matches "$_search".',
                style: AppType.body(color: cc.textTertiary)),
          ),
        for (final cat in shownCats) ...[
          const SizedBox(height: AppSpace.lg),
          Text(cat.toUpperCase(),
              style: AppType.eyebrow(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.sm),
          Wrap(spacing: AppSpace.smd, runSpacing: AppSpace.smd, children: [
            for (final r in live)
              if (r.category == cat)
                _tile(
                    key: ValueKey('report-live-${r.key}'),
                    title: r.title,
                    about: r.about,
                    icon: _liveIcons[r.key] ?? Icons.assessment_outlined,
                    onTap: () => _openLive(r)),
            for (final c in cards)
              if (c.category == cat) _card(c),
          ]),
        ],
      ]),
    );
  }

  Widget _card(ReportCard c) => _tile(
      key: ValueKey('report-${c.section}'),
      title: c.title,
      about: c.about,
      icon: c.icon,
      onTap: () => widget.onOpenSection(c.section));

  Widget _tile(
          {required Key key,
          required String title,
          required String about,
          required IconData icon,
          required VoidCallback onTap}) =>
      Material(
        color: cc.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: cc.line)),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(AppRadius.md),
          hoverColor: cc.mist,
          onTap: onTap,
          // 292 px side by side on a desk; where only one card fits a
          // row (a phone) it takes the whole width instead of stopping
          // 80 px short of the right edge.
          child: LayoutBuilder(builder: (context, box) => SizedBox(
            width: box.maxWidth.isFinite &&
                    box.maxWidth < 2 * 292 + AppSpace.smd
                ? box.maxWidth
                : 292,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.smd),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                      color: cc.mist,
                      borderRadius: BorderRadius.circular(AppRadius.sm)),
                  child: Icon(icon, size: 19, color: cc.ink800),
                ),
                const SizedBox(width: AppSpace.smd),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.body(color: cc.textPrimary)
                                .copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(about,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodySmall(color: cc.textTertiary)),
                      ]),
                ),
                Icon(Icons.chevron_right, size: 18, color: cc.textTertiary),
              ]),
            ),
          )),
        ),
      );
}
