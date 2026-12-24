/// Invoices whose services still have no vendor cost: what is sold but
/// not yet costed, so the profit on it is not known.
library;

import 'package:flutter/material.dart';
import '../../data/models/booking_crm.dart';
import 'booking_cost_providers.dart';
import 'booking_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/format.dart';
import '../../data/cost_places.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';
import 'invoice_costs_dialog.dart';
import 'vendor_bill_trail.dart';
import 'widgets/admin_ui.dart';

/// A standing cost that is for no service of its invoice (cost_places.dart);
/// [canSay] while a service that takes it has none.
typedef UnplacedCost = ({FinTxn bill, bool canSay});

typedef UncostedRow = ({
  InvoiceDoc invoice,
  int done,
  int of,

  /// The lines with no cost against them.
  List<InvoiceItem> missing,
  num missingSalePkr,
  List<UnplacedCost> whole,
});

/// An invoice whose costs somebody has to look at: a cost that does not say
/// for which of the services [open] it is, which have none, or that names
/// one which is not on the invoice now; and what stands twice on one.
typedef CostsToCheck = ({
  InvoiceDoc invoice,
  List<UnplacedCost> whole,
  List<InvoiceItem> open,
  List<List<FinTxn>> twice,
});

/// Invoice number to the lines whose cost is an existing vendor bill
/// linked on the booking: costed, though no bill names the invoice. A bill
/// posted against the invoice itself is read from the ledger, by the one
/// rule that tells its line, and not a second time from here.
final linkedInvoiceLinesProvider = Provider<Map<String, Set<int>>>((ref) {
  final costs = ref.watch(bookingCostsProvider).value ?? const {};
  final out = <String, Set<int>>{};
  for (final b
      in ref.watch(confirmedBookingsProvider).value ?? const <ConfirmedBooking>[]) {
    final links = costs[b.number]?.links;
    if (b.invoiceNumber.isEmpty || links == null || links.isEmpty) continue;
    final live = [
      for (final c in b.components)
        if (c.status != ComponentStatus.cancelled) c,
    ];
    for (final (i, c) in live.indexed) {
      if (links[c.id]?.posted ?? true) continue;
      final m = RegExp(r'^inv(\d+)$').firstMatch(c.id);
      (out[b.invoiceNumber] ??= {})
          .add(m == null ? i : int.parse(m.group(1)!) - 1);
    }
  }
  return out;
});

bool _sold(InvoiceDoc d) =>
    d.kind == 'invoice' && d.status != 'cancelled' && d.items.isNotEmpty;

/// The lines (from 0) of [d] that have no cost: neither one of [places] nor a
/// vendor bill linked on the booking.
List<int> _open(
        InvoiceDoc d, CostPlaces places, Map<String, Set<int>> linked) =>
    [
      for (final i in places.noCost)
        if (!(linked[d.number]?.contains(i) ?? false)) i,
    ];

UnplacedCost _unplaced(CostPlaces places, InvoiceCostLine l) =>
    (bill: l.bill, canSay: places.linesFor(l).any((x) => x.free));

/// Every live invoice with at least one service that has no vendor cost
/// standing against it, the largest uncosted sale first. One where each such
/// service can have a cost of the whole invoice ([CostPlaces.mayCover]) is
/// not among them, as if nothing was entered: it stands in [costsToCheck].
List<UncostedRow> uncostedInvoices(List<InvoiceDoc> invoices, List<FinTxn> txns,
    [Map<String, Set<int>> linked = const {}]) {
  final costs = costLinesByInvoice(txns);
  final out = <UncostedRow>[];
  for (final d in invoices) {
    if (!_sold(d)) continue;
    final places = CostPlaces(d, costs[d.number] ?? const []);
    final open = _open(d, places, linked);
    if (open.isEmpty || places.mayCover(open)) continue;
    final missing = [for (final i in open) d.items[i]];
    out.add((
      invoice: d,
      done: d.items.length - missing.length,
      of: d.items.length,
      missing: missing,
      missingSalePkr: missing.fold(0, (s, i) => s + i.totalPkr),
      whole: [for (final l in places.whole) _unplaced(places, l)],
    ));
  }
  return out..sort((a, b) => b.missingSalePkr.compareTo(a.missingSalePkr));
}

/// Every live invoice whose costs somebody has to look at, the newest first.
/// A cost on no service is said once: on the card of [uncostedInvoices] as
/// long as the invoice stands there, else here, unless it says itself that
/// it belongs to none.
List<CostsToCheck> costsToCheck(List<InvoiceDoc> invoices, List<FinTxn> txns,
    [Map<String, Set<int>> linked = const {}]) {
  final costs = costLinesByInvoice(txns);
  final out = <CostsToCheck>[];
  for (final d in invoices) {
    if (!_sold(d) || !costs.containsKey(d.number)) continue;
    final places = CostPlaces(d, costs[d.number]!);
    final open = _open(d, places, linked);
    final whole = [
      if (open.isEmpty || places.mayCover(open))
        for (final l in places.whole)
          // Beside services that all have their cost, one more is an extra.
          if (costTitleOf(l.bill).isNotEmpty ||
              open.isNotEmpty && !saysWholeInvoice(l.bill))
            _unplaced(places, l),
    ];
    final twice = [
      for (final group in places.twice) [for (final l in group) l.bill],
    ];
    if (whole.isEmpty && twice.isEmpty) continue;
    out.add((
      invoice: d,
      whole: whole,
      open: [
        if (whole.isNotEmpty)
          for (final i in open) d.items[i],
      ],
      twice: twice,
    ));
  }
  return out
    ..sort((a, b) => (b.invoice.createdAt ?? DateTime(2000))
        .compareTo(a.invoice.createdAt ?? DateTime(2000)));
}

/// What stands in the place of the missing costs when there are none: [said],
/// unless one of [check] has a service without a cost of its own. [newest]
/// is the number of invoices and receipts that were looked at when there are
/// older ones.
String noneMissingWords(List<CostsToCheck> check, String said, {int? newest}) {
  final n = check.where((c) => c.open.isNotEmpty).length;
  if (n == 0) {
    return newest == null
        ? said
        : 'No missing cost in the newest $newest invoices and receipts. Older '
            'ones were not looked at.';
  }
  return 'Every invoice has its costs, but ${n == 1 ? '1 has' : '$n have'} a '
      'cost that does not say which service it paid for: see '
      '“$kCostsToCheckTitle” below.'
      '${newest == null ? '' : ' Only the newest $newest invoices and '
          'receipts were looked at.'}';
}

/// The [costsToCheck] under a heading of their own, in a window; nothing when
/// there are none.
List<Widget> _toCheck(List<CostsToCheck> rows) => [
      if (rows.isNotEmpty) ...[
        Padding(
          key: const ValueKey('costs-to-check'),
          padding:
              const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$kCostsToCheckTitle (${rows.length})',
                  style: AppType.h3(color: cc.textPrimary)
                      .copyWith(fontSize: 15)),
              Text(kCostsToCheckNote,
                  style: AppType.bodySmall(color: cc.textTertiary)),
            ],
          ),
        ),
        for (final r in rows) CostsToCheckCard(r),
      ],
    ];

Future<void> showUncostedReport(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const UncostedReportDialog());

class UncostedReportDialog extends ConsumerWidget {
  const UncostedReportDialog({super.key});

  static String _date(DateTime? d) =>
      d == null ? '' : d.toIso8601String().substring(0, 10);

  /// How long a sale has waited for its cost: " (6 days ago)".
  static String _age(DateTime? d) {
    if (d == null) return '';
    final days = DateTime.now().difference(d).inDays;
    return days <= 0 ? ' (today)' : ' ($days day${days == 1 ? '' : 's'} ago)';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = ref.watch(invoicesProvider).value;
    final txns = ref.watch(finTxnsProvider).value;
    final rows = invoices == null || txns == null
        ? null
        : uncostedInvoices(
            invoices, txns, ref.watch(linkedInvoiceLinesProvider));
    final check = invoices == null || txns == null
        ? const <CostsToCheck>[]
        : costsToCheck(invoices, txns, ref.watch(linkedInvoiceLinesProvider));
    final total = (rows ?? const <UncostedRow>[])
        .fold<num>(0, (s, r) => s + r.missingSalePkr);
    const headers = [
      'Invoice', 'Customer', 'Raised', 'Services costed', //
      'Services with no cost', 'Sale not costed (PKR)',
    ];
    List<List<String>> table() => [
          for (final r in rows ?? const <UncostedRow>[])
            [
              r.invoice.number,
              r.invoice.customerName,
              _date(r.invoice.createdAt),
              '${r.done} of ${r.of}',
              r.missing.map((i) => i.title).join('; '),
              '${r.missingSalePkr}',
            ],
        ];
    final phone = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: phone ? const EdgeInsets.all(AppSpace.sm) : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Services with no vendor cost', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
              rows == null
                  ? 'Loading…'
                  : rows.isEmpty
                      ? noneMissingWords(
                          check,
                          'Every service on every invoice has a vendor cost.',
                          newest: invoices!.length >=
                                  ref.watch(invoicesWindowProvider)
                              ? invoices.length
                              : null)
                      : '${rows.length} invoice${rows.length == 1 ? '' : 's'}, '
                          '${moneyPkr(total)} of sales with no cost '
                          'against them. Profit on these is not known.',
              key: const ValueKey('uncosted-summary'),
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 820),
        child: rows == null
            ? const SizedBox(
                height: 80, child: Center(child: CircularProgressIndicator()))
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final r in rows) UncostedCard(r),
                  ..._toCheck(check),
                ],
              ),
      ),
      actions: [
        if (rows != null && rows.isNotEmpty) ...[
          TextButton.icon(
            key: const ValueKey('uncosted-excel'),
            onPressed: () => exportSheet(
                'mavensfly-services-not-costed.csv', headers, table()),
            icon: const Icon(Icons.grid_on_outlined, size: 16),
            label: const Text('Excel'),
          ),
          TextButton.icon(
            key: const ValueKey('uncosted-pdf'),
            onPressed: () => runPdfGuarded(() => exportPdf(
                'Services with no vendor cost', headers, table())),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            label: const Text('PDF'),
          ),
        ],
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}

/// One posted cost and the button that puts it right: side by side where
/// there is room, the button under the words on a phone.
class _CostFact extends StatelessWidget {
  const _CostFact(this.said, this.detail, {super.key, this.button});
  final String said;
  final String detail;
  final Widget? button;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.xs),
        child: LayoutBuilder(builder: (context, box) {
          final words = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(said,
                  style: AppType.bodySmall(color: cc.warning)
                      .copyWith(fontWeight: FontWeight.w700)),
              Text(detail, style: AppType.bodySmall(color: cc.textSecondary)),
            ],
          );
          final button = this.button;
          if (button == null) return words;
          return box.maxWidth < 520
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    words,
                    const SizedBox(height: AppSpace.xs),
                    button,
                  ],
                )
              : Row(children: [
                  Expanded(child: words),
                  const SizedBox(width: AppSpace.sm),
                  button,
                ]);
        }),
      );
}

/// "Say which service it paid for", for [bill] of [d].
Widget _sayWhich(BuildContext context, InvoiceDoc d, FinTxn bill) =>
    OutlinedButton(
      key: ValueKey('costs-say-which-${bill.refNo}'),
      onPressed: () => showInvoiceCosts(context, d, placing: bill.refNo),
      child: const Text('Say which service it paid for'),
    );

/// The name of the vendor a bill is owed to.
String Function(FinTxn bill) _vendorOf(WidgetRef ref) {
  final parties = ref.watch(partiesProvider).value ?? const <Party>[];
  return (b) =>
      parties.where((p) => p.id == b.partyId).firstOrNull?.name ??
      'Vendor removed';
}

/// One invoice with services still to cost, and the way in to cost it.
class UncostedCard extends ConsumerWidget {
  const UncostedCard(this.r, {super.key, this.canEnter = true});
  final UncostedRow r;

  /// False for a login that may read the list but not enter costs.
  final bool canEnter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nameOf = _vendorOf(ref);
    return Container(
      key: ValueKey('uncosted-${r.invoice.number}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                  '${r.invoice.number}  ·  '
                  '${r.invoice.customerName}',
                  style: AppType.body(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700)),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${r.done} of ${r.of} costed',
                    style: AppType.bodySmall(
                            color: cc.warning)
                        .copyWith(
                            fontWeight: FontWeight.w700)),
                const SizedBox(width: AppSpace.sm),
                if (canEnter) OutlinedButton(
                  key: ValueKey(
                      'uncosted-open-${r.invoice.number}'),
                  onPressed: () =>
                      showInvoiceCosts(context, r.invoice),
                  child: const Text('Enter costs'),
                ),
              ]),
            ],
          ),
          const SizedBox(height: 2),
          Text(
              [
                if (UncostedReportDialog._date(r.invoice.createdAt).isNotEmpty)
                  'Raised ${UncostedReportDialog._date(r.invoice.createdAt)}'
                      '${UncostedReportDialog._age(r.invoice.createdAt)}',
                '${moneyPkr(r.missingSalePkr)} not costed',
              ].join('  ·  '),
              style:
                  AppType.bodySmall(color: cc.textSecondary)),
          for (final i in r.missing)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                  '• ${i.title}  (${moneyPkr(i.totalPkr)})',
                  style: AppType.bodySmall(
                      color: cc.textPrimary)),
            ),
          for (final (:bill, :canSay) in r.whole)
            _CostFact(
              '${onNoServiceWords(bill)}.',
              '${nameOf(bill)} · ${bill.refNo}',
              key: ValueKey('uncosted-whole-${bill.refNo}'),
              button: canEnter && canSay
                  ? _sayWhich(context, r.invoice, bill)
                  : null,
            ),
        ],
      ),
    );
  }
}

/// What stands over the [costsToCheck], and under it.
const kCostsToCheckTitle = 'Costs to look at';
const kCostsToCheckNote = 'A cost is posted, but it does not say for which '
    'service, or it names one that is not on the invoice now, or one service '
    'has it twice.';

/// One invoice of [costsToCheck]: what is posted, to whom, and the way in to
/// put it right.
class CostsToCheckCard extends ConsumerWidget {
  const CostsToCheckCard(this.r, {super.key, this.canEnter = true});
  final CostsToCheck r;

  /// False for a login that may read the list but not enter costs.
  final bool canEnter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = r.invoice;
    final nameOf = _vendorOf(ref);
    Widget open() => OutlinedButton(
          key: ValueKey('costs-open-${d.number}'),
          onPressed: () => showInvoiceCosts(context, d),
          child: const Text('Open its costs'),
        );
    return Container(
      key: ValueKey('costs-to-check-${d.number}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${d.number}  ·  ${d.customerName}',
              style: AppType.body(color: cc.textPrimary)
                  .copyWith(fontWeight: FontWeight.w700)),
          for (final (:bill, :canSay) in r.whole)
            _CostFact(
              '${onNoServiceWords(bill)}.',
              '${nameOf(bill)} · ${bill.refNo}',
              button: !canEnter
                  ? null
                  : canSay
                  ? _sayWhich(context, d, bill)
                  : open(),
            ),
          if (r.open.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Text('No cost of ${r.open.length == 1 ? 'its' : 'their'} own:',
                style: AppType.bodySmall(color: cc.textSecondary)),
            for (final i in r.open)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('• ${i.title}  (${moneyPkr(i.totalPkr)})',
                    style: AppType.bodySmall(color: cc.textPrimary)),
              ),
          ],
          for (final bills in r.twice)
            _CostFact(
              twiceWords(bills, on: 'one service'),
              '${{for (final b in bills) nameOf(b)}.join(', ')} · '
              '${bills.map((b) => b.refNo).join(', ')}',
              button: canEnter ? open() : null,
            ),
        ],
      ),
    );
  }
}

/// One account (agent or customer) and what was sold to it with no cost.
typedef UncostedAccount = ({
  String account,
  bool b2b,
  int invoices,
  int services,
  num salePkr,
  List<UncostedRow> rows,
});

/// The uncosted invoices grouped by the account they were sold to,
/// the largest uncosted sale first.
List<UncostedAccount> uncostedByAccount(List<UncostedRow> rows) {
  final by = <String, List<UncostedRow>>{};
  for (final r in rows) {
    final i = r.invoice;
    final name = (i.isB2b && i.agencyName.trim().isNotEmpty
            ? i.agencyName
            : i.customerName)
        .trim();
    by.putIfAbsent('${i.isB2b ? 'b' : 'c'}|${name.toLowerCase()}', () => [])
        .add(r);
  }
  return [
    for (final e in by.entries)
      (
        account: e.value.first.invoice.isB2b &&
                e.value.first.invoice.agencyName.trim().isNotEmpty
            ? e.value.first.invoice.agencyName.trim()
            : e.value.first.invoice.customerName.trim(),
        b2b: e.key.startsWith('b'),
        invoices: e.value.length,
        services: e.value.fold(0, (s, r) => s + r.missing.length),
        salePkr: e.value.fold<num>(0, (s, r) => s + r.missingSalePkr),
        rows: e.value,
      ),
  ]..sort((a, b) => b.salePkr.compareTo(a.salePkr));
}

Future<void> showCostingReport(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const CostingReportDialog());

/// The CEO's costing report: every sale in the console that has no
/// vendor cost, by account or by invoice, with Excel and PDF.
class CostingReportDialog extends ConsumerStatefulWidget {
  const CostingReportDialog({super.key});

  @override
  ConsumerState<CostingReportDialog> createState() => _CostingReportState();
}

class _CostingReportState extends ConsumerState<CostingReportDialog> {
  bool _byAccount = true;
  String _open = '';

  @override
  Widget build(BuildContext context) {
    final invoices = ref.watch(invoicesProvider).value;
    final txns = ref.watch(finTxnsProvider).value;
    final rows = invoices == null || txns == null
        ? null
        : uncostedInvoices(
            invoices, txns, ref.watch(linkedInvoiceLinesProvider));
    final check = invoices == null || txns == null
        ? const <CostsToCheck>[]
        : costsToCheck(invoices, txns, ref.watch(linkedInvoiceLinesProvider));
    final accounts = uncostedByAccount(rows ?? const []);
    final total = (rows ?? const <UncostedRow>[])
        .fold<num>(0, (s, r) => s + r.missingSalePkr);
    final headers = _byAccount
        ? const [
            'Account', 'Type', 'Invoices', 'Services with no cost', //
            'Sale not costed (PKR)',
          ]
        : const [
            'Invoice', 'Account', 'Raised', 'Services costed', //
            'Services with no cost', 'Sale not costed (PKR)',
          ];
    List<List<String>> table() => _byAccount
        ? [
            for (final a in accounts)
              [
                a.account,
                a.b2b ? 'Agent' : 'Customer',
                '${a.invoices}',
                '${a.services}',
                '${a.salePkr}',
              ],
            ['Total', '', '${rows?.length ?? 0}', '', '$total'],
          ]
        : [
            for (final r in rows ?? const <UncostedRow>[])
              [
                r.invoice.number,
                r.invoice.customerName,
                UncostedReportDialog._date(r.invoice.createdAt),
                '${r.done} of ${r.of}',
                r.missing.map((i) => i.title).join('; '),
                '${r.missingSalePkr}',
              ],
          ];
    final phone = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: phone ? const EdgeInsets.all(AppSpace.sm) : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Costing report: sales with no cost', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
              rows == null
                  ? 'Loading…'
                  : rows.isEmpty
                      ? noneMissingWords(
                          check,
                          'Every service on every invoice in the console '
                          'has a vendor cost.')
                      : '${accounts.length} account'
                          '${accounts.length == 1 ? '' : 's'}, '
                          '${rows.length} invoice'
                          '${rows.length == 1 ? '' : 's'}, '
                          '${moneyPkr(total)} sold with no cost entered. '
                          'Every department and every way of posting is '
                          'counted.',
              key: const ValueKey('costing-report-summary'),
              style: AppType.bodySmall(color: cc.textSecondary)),
          const SizedBox(height: AppSpace.sm),
          SegmentedButton<bool>(
            key: const ValueKey('costing-report-mode'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('By account')),
              ButtonSegment(value: false, label: Text('By invoice')),
            ],
            selected: {_byAccount},
            onSelectionChanged: (v) => setState(() => _byAccount = v.first),
          ),
          const SizedBox(height: AppSpace.xs),
          TextButton.icon(
              key: const ValueKey('costing-report-bill-trail'),
              icon: const Icon(Icons.link, size: 16),
              label: const Text('Vendor bills and their bookings'),
              onPressed: () => showVendorBillTrail(context)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 820),
        child: rows == null
            ? const SizedBox(
                height: 80, child: Center(child: CircularProgressIndicator()))
            : ListView(
                shrinkWrap: true,
                children: [
                  if (!_byAccount)
                    for (final r in rows) UncostedCard(r)
                  else
                    for (final a in accounts) ...[
                      Container(
                        key: ValueKey('costing-account-${a.account}'),
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: cc.surface,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: cc.line),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: ListTile(
                          dense: true,
                          onTap: () => setState(() =>
                              _open = _open == a.account ? '' : a.account),
                          title: Text(a.account,
                              style: AppType.body(color: cc.textPrimary)
                                  .copyWith(fontWeight: FontWeight.w700)),
                          subtitle: Text(
                              '${a.b2b ? 'Agent' : 'Customer'}  ·  '
                              '${a.invoices} invoice'
                              '${a.invoices == 1 ? '' : 's'}  ·  '
                              '${a.services} service'
                              '${a.services == 1 ? '' : 's'} with no cost',
                              style: AppType.bodySmall(
                                  color: cc.textSecondary)),
                          trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(moneyPkr(a.salePkr),
                                    style: AppType.body(color: cc.warning)
                                        .copyWith(
                                            fontWeight: FontWeight.w700)),
                                Icon(
                                    _open == a.account
                                        ? Icons.expand_less
                                        : Icons.expand_more,
                                    size: 20),
                              ]),
                          ),
                        ),
                      ),
                      if (_open == a.account)
                        Padding(
                          padding: const EdgeInsets.only(left: AppSpace.md),
                          child: Column(children: [
                            for (final r in a.rows) UncostedCard(r),
                          ]),
                        ),
                    ],
                  ..._toCheck(check),
                ],
              ),
      ),
      actions: [
        if (rows != null && rows.isNotEmpty) ...[
          TextButton.icon(
            key: const ValueKey('costing-report-excel'),
            onPressed: () => exportSheet(
                _byAccount
                    ? 'mavensfly-costing-report-by-account.csv'
                    : 'mavensfly-costing-report-by-invoice.csv',
                headers,
                table()),
            icon: const Icon(Icons.grid_on_outlined, size: 16),
            label: const Text('Excel'),
          ),
          TextButton.icon(
            key: const ValueKey('costing-report-pdf'),
            onPressed: () => runPdfGuarded(() => exportPdf(
                _byAccount
                    ? 'Costing report: sales with no cost, by account'
                    : 'Costing report: sales with no cost, by invoice',
                headers,
                table())),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            label: const Text('PDF'),
          ),
        ],
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}
