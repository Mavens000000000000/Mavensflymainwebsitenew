/// One quotation's record: the quotation, its invoice, the payments,
/// the vendor costs Operations enters, the booking, the documents sent
/// and everything that happened, in order. The server decides what each
/// login is shown (`functions/quotation-link.js`).
library;

import '../../../data/fx_api.dart';
import '../../../data/document_vault.dart';
import '../documents/document_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/app_messenger.dart';
import '../../../core/utils/format.dart';
import '../../../data/invoice_costs.dart'
    show kCostServices, costServiceForCategory, vendorsForService;
import '../../../data/models/cms_models.dart';
import '../../../data/models/finance_access.dart';
import '../../../data/quotation_link.dart';
import '../admin_finance.dart' show showPartyDialog;
import '../admin_providers.dart';
import '../invoice_costs_dialog.dart';
import '../transaction_panel.dart';
import '../widgets/admin_ui.dart';
import '../widgets/console_components.dart';
import '../widgets/search_picker.dart';
import 'quotation_adapter.dart' show quotationAdapterProvider;
import 'quotation_summary_bars.dart';

/// Opens the record of quotation [number]. [onCreateInvoice] is offered
/// when the quotation has no invoice and the login may raise one.
Future<void> showQuotationDetail(
  BuildContext context,
  String number, {
  Future<void> Function()? onCreateInvoice,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      QuotationDetailDialog(number: number, onCreateInvoice: onCreateInvoice),
);

/// The confirmed quotations, for Accounts to enter vendor costs and
/// Accounts to post them.
Future<void> showQuotationWork(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const QuotationWorkDialog(),
);

/// A phone held upright: rows stack instead of sitting side by side.
bool isPhoneWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 600;

/// The frame of a quotation dialog: a card on a desk screen, the whole
/// screen on a phone.
Widget quotationDialogShell(
  BuildContext context, {
  required double maxHeight,
  required Widget child,
}) {
  final phone = isPhoneWidth(context);
  return Dialog(
    insetPadding: phone ? EdgeInsets.zero : const EdgeInsets.all(AppSpace.md),
    shape: phone ? const RoundedRectangleBorder() : null,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 980,
        maxHeight: phone ? double.infinity : maxHeight,
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(
            phone ? AppSpace.smd : AppSpace.md,
          ), // density: generous
          child: child,
        ),
      ),
    ),
  );
}

/// A figure in a bordered tile: the label above, the value in weight.
class QuotationStat extends StatelessWidget {
  const QuotationStat(
    this.label,
    this.value, {
    super.key,
    this.colour,
    this.width = 190,
    this.big = false,
  });
  final String label;
  final String value;
  final Color? colour;
  final double width;
  final bool big;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpace.smd,
      vertical: AppSpace.sm,
    ),
    decoration: BoxDecoration(
      color: cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      border: Border.all(color: cc.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppType.bodySmall(color: cc.textSecondary)),
        const SizedBox(height: AppSpace.xxs),
        Text(
          value.isEmpty ? '—' : value,
          style: AppType.body(color: colour ?? cc.textPrimary).copyWith(
            fontWeight: FontWeight.w700,
            fontSize: big ? 18 : null,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

/// A section heading: a short accent bar, then the words.
class QuotationSectionTitle extends StatelessWidget {
  const QuotationSectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.sm),
    child: Row(
      children: [
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: cc.accent,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(text, style: AppType.eyebrow(color: cc.textSecondary)),
        ),
      ],
    ),
  );
}

/// The top of a quotation dialog: an icon, the title, what it is
/// about, and the buttons at the right.
class QuotationDialogHeader extends StatelessWidget {
  const QuotationDialogHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.trailing = const [],
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.sm),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(icon, size: 20, color: cc.gold700),
        ),
        const SizedBox(width: AppSpace.smd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppType.h2Page()),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
            ],
          ),
        ),
        ...trailing,
      ],
    ),
  );
}

/// The colour of a quotation badge, from what it says.
Color quotationBadgeColor(String label) => switch (label) {
  'Invoiced' || 'Booked' || 'Voucher issued' || 'Profit' => cc.success,
  'Not invoiced' ||
  'Not posted' ||
  'Cost entered' ||
  'Costs waiting' ||
  'Partly posted' => cc.warning,
  'Duplicate invoices' || 'Loss' => cc.error,
  'No invoice' ||
  'Not booked' ||
  'No cost entered' ||
  'No cost posted' ||
  'Not started' ||
  'Unpaid' => cc.textSecondary,
  _ => badgeColor(label),
};

/// `2026-12-04T05:00:00Z` as `2026-12-04 10:00` on the Pakistan clock.
String pkStamp(String iso) {
  final t = DateTime.tryParse(iso);
  if (t == null) return iso;
  if (iso.length <= 10) return iso;
  final pk = t.toUtc().add(const Duration(hours: 5));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${pk.year}-${two(pk.month)}-${two(pk.day)} '
      '${two(pk.hour)}:${two(pk.minute)}';
}

/// The badges of one quotation, as small pills in a row.
class QuotationBadgeRow extends StatelessWidget {
  const QuotationBadgeRow(
    this.badges, {
    super.key,
    this.headed = false,
    this.max,
  });
  final QuotationBadges badges;

  /// With the kind written above each pill (the detail page); without,
  /// the pills alone (a table row).
  final bool headed;

  /// In a table row: the first [max] pills on one line, the rest
  /// behind a "+N" that names them on hover.
  final int? max;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final k in kQuotationBadgeKinds.entries)
        if (badges[k.key] != null && (headed || badges[k.key] != 'No invoice'))
          (kind: k.value, label: badges[k.key]!),
    ];
    if (headed) {
      return Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          for (final b in shown)
            Container(
              padding: isPhoneWidth(context)
                  ? const EdgeInsets.only(right: AppSpace.xs)
                  : const EdgeInsets.symmetric(
                      horizontal: AppSpace.smd,
                      vertical: AppSpace.sm,
                    ),
              decoration: isPhoneWidth(context)
                  ? null
                  : BoxDecoration(
                      color: cc.paper,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: cc.line),
                    ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    b.kind,
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  StatusPill(
                    b.label,
                    quotationBadgeColor(b.label),
                    showDot: true,
                  ),
                ],
              ),
            ),
        ],
      );
    }
    Widget pill(({String kind, String label}) b) => Tooltip(
      message: b.kind,
      child: StatusPill(b.label, quotationBadgeColor(b.label)),
    );
    final cut = max != null && shown.length > max!;
    final first = cut ? shown.take(max!).toList() : shown;
    final rest = cut ? shown.skip(max!).toList() : const [];
    final pills = [
      for (final b in first) pill(b),
      if (rest.isNotEmpty)
        Tooltip(
          message: [for (final b in rest) '${b.kind}: ${b.label}'].join('\n'),
          child: StatusPill('+${rest.length}', cc.textSecondary),
        ),
    ];
    // A Wrap in both shapes: a Row of pills cannot give on a phone card
    // and overflowed the quotation list by up to 85 px at 360.
    return Wrap(spacing: AppSpace.xs, runSpacing: AppSpace.xs, children: pills);
  }
}

class QuotationDetailDialog extends ConsumerStatefulWidget {
  const QuotationDetailDialog({
    super.key,
    required this.number,
    this.onCreateInvoice,
  });
  final String number;
  final Future<void> Function()? onCreateInvoice;

  @override
  ConsumerState<QuotationDetailDialog> createState() => _DetailState();
}

class _DetailState extends ConsumerState<QuotationDetailDialog> {
  QuotationDetail? _d;
  bool _busy = false;
  String? _error;

  QuotationLinkApi get _api => ref.read(quotationLinkApiProvider);
  bool get _phone => isPhoneWidth(context);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _busy = true);
    try {
      _d = await _api.detail(widget.number);
      _error = null;
    } on QuotationLinkFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The record could not be loaded. Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  /// The invoice document, when this login may read invoices.
  InvoiceDoc? _invoiceDoc(String number) {
    final all = ref.read(invoicesProvider).value ?? const <InvoiceDoc>[];
    for (final d in all) {
      if (d.id == number || d.number == number) return d;
    }
    return null;
  }

  Future<void> _act(Future<void> Function() work) async {
    setState(() => _busy = true);
    try {
      await work();
    } on QuotationLinkFailure catch (e) {
      showRootSnack(e.message, error: true);
    } catch (_) {
      showRootSnack('That did not work. Try again.', error: true);
    }
    if (mounted) await _load();
  }

  Future<void> _addCost([String? lineKey]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => CostEntryDialog(
        quotation: widget.number,
        lines: _d!.lines,
        api: _api,
        initialLine: lineKey,
      ),
    );
    if (saved == true) {
      showRootSnack('Vendor cost entered. Post it to the vendor ledger next.');
      await _load();
    }
  }

  Future<void> _withdraw(QuotationCost c) async {
    final sure = await confirmDialog(
      context,
      title: 'Withdraw this cost?',
      message:
          '${moneyPkr(c.amountPkr)} to ${c.vendorName} will be taken '
          'off this quotation. It stays in the history.',
      confirmLabel: 'Withdraw',
    );
    if (!sure) return;
    await _act(() async {
      await _api.costAction(c.id, 'withdraw');
      showRootSnack('Cost withdrawn.');
    });
  }

  /// Accounts posts the vendor bill on the invoice, then the entry is
  /// marked posted once the ledger holds that bill.
  Future<void> _post(QuotationCost c) async {
    final linked = _d!.invoice;
    final doc = linked == null ? null : _invoiceDoc(linked.number);
    if (doc == null) {
      showRootSnack(
        'A vendor bill is posted on the invoice. Create the invoice for '
        'this quotation first.',
        error: true,
      );
      return;
    }
    await _act(() async {
      var r = await _api.costAction(c.id, 'posted');
      if (r.needsPosting && mounted) {
        await showInvoiceCosts(
          context,
          doc,
          prefill: (
            vendorId: c.vendorId,
            service: c.service,
            currency: c.currency,
            amount: c.amount,
            rate: c.rate,
            note: c.billNote,
            lineTitle: c.lineTitle,
          ),
        );
        r = await _api.costAction(c.id, 'posted');
      }
      showRootSnack(
        r.posted
            ? 'Posted to ${c.vendorName}.'
            : 'Not posted yet. Post the cost on the invoice and keep '
                  '${c.id} in the note.',
        error: !r.posted,
      );
    });
  }

  Widget _h(String t) => QuotationSectionTitle(t);

  Widget _fact(String label, String value, {Color? colour}) =>
      QuotationStat(label, value, colour: colour, width: _phone ? 156 : 190);

  /// [lead] with [trail] at its right; on a phone [trail] goes under it.
  Widget _stackOnPhone(Widget lead, Widget trail) => _phone
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            lead,
            const SizedBox(height: AppSpace.xxs),
            trail,
          ],
        )
      : Row(
          children: [
            Expanded(child: lead),
            const SizedBox(width: AppSpace.sm),
            trail,
          ],
        );

  Widget _empty(String words) => Container(
    margin: const EdgeInsets.symmetric(vertical: AppSpace.sm),
    padding: const EdgeInsets.all(AppSpace.md),
    decoration: BoxDecoration(
      color: cc.paper,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      border: Border.all(color: cc.line),
    ),
    child: Row(
      children: [
        Icon(Icons.inbox_outlined, size: 20, color: cc.textTertiary),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(words, style: AppType.body(color: cc.textSecondary)),
        ),
      ],
    ),
  );

  Widget _card(Widget child, {Key? key}) => Container(
    key: key,
    margin: const EdgeInsets.only(bottom: AppSpace.sm),
    padding: const EdgeInsets.all(AppSpace.smd),
    decoration: BoxDecoration(
      color: cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      border: Border.all(color: cc.line),
    ),
    child: child,
  );

  Widget _overview(QuotationDetail d) => ListView(
    children: [
      _h('QUOTATION'),
      Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.sm,
        children: [
          _fact('Customer', d.customer),
          _fact('Client', d.clientType),
          if (d.agent.isNotEmpty)
            _fact(
              'Agent',
              d.agentCode.isEmpty ? d.agent : '${d.agent} (${d.agentCode})',
            ),
          _fact('Prepared by', d.preparedBy),
          if (d.revision > 0)
            _fact(
              'Revision',
              '${d.revision}  ·  earlier versions are kept; see History',
            ),
          _fact('Date', d.date),
          _fact('Travellers', '${d.totalPax}'),
        ],
      ),
      if (d.showsMoney) ...[
        _h('SUMMARY'),
        SavedQuotationSummary(
          key: ValueKey('summary-of-${d.number}'),
          adapter: ref.read(quotationAdapterProvider),
          number: d.number,
          netTotalPkr: d.netTotalPkr,
          columns: _phone ? 1 : 2,
        ),
      ],
      _h('SERVICES ON THIS QUOTATION'),
      if (d.lines.isEmpty)
        _empty('No service lines are saved on this quotation.')
      else
        for (final l in d.lines)
          Container(
            margin: const EdgeInsets.only(bottom: AppSpace.xs),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.smd,
              vertical: AppSpace.sm,
            ),
            decoration: BoxDecoration(
              color: cc.surface,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: cc.line),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    l.category,
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                ),
                Expanded(
                  child: Text(
                    l.title,
                    style: AppType.body(color: cc.textPrimary),
                  ),
                ),
              ],
            ),
          ),
    ],
  );

  Widget _invoiceTab(QuotationDetail d) {
    if (d.invoices.isEmpty) {
      return ListView(
        children: [
          _empty('This quotation is still a proposal: no invoice has been '
              'made from it. Confirm it when the customer accepts.'),
          if (d.canInvoice && widget.onCreateInvoice != null)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const ValueKey('quotation-detail-create-invoice'),
                onPressed: _busy
                    ? null
                    : () async {
                        await widget.onCreateInvoice!();
                        if (mounted) await _load();
                      },
                icon: const Icon(Icons.verified_outlined, size: 18),
                label: const Text('Confirm quotation'),
              ),
            ),
        ],
      );
    }
    return ListView(
      children: [
        if (d.badges['invoice'] == 'Duplicate invoices')
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Text(
              'More than one invoice stands for this quotation. Accounts '
              'should cancel the extra one.',
              style: AppType.body(color: cc.error),
            ),
          ),
        for (final i in d.invoices) ...[
          _h('INVOICE ${i.number}'),
          Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.sm,
            children: [
              if (d.showsMoney) ...[
                _fact('Invoiced', moneyPkr(i.status.totalPkr)),
                _fact(
                  'Received (verified)',
                  moneyPkr(i.status.paidPkr),
                  colour: cc.success,
                ),
                _fact(
                  'Waiting for verification',
                  moneyPkr(i.status.pendingPkr),
                  colour: i.status.pendingPkr > 0 ? cc.warning : null,
                ),
                _fact(
                  'Outstanding',
                  moneyPkr(i.status.outstandingPkr),
                  colour: i.status.outstandingPkr > 0 ? cc.error : null,
                ),
              ],
              if (i.status.costPkr != null)
                _fact('Vendor cost posted', moneyPkr(i.status.costPkr)),
              if (i.status.profitPkr != null)
                _fact('Sale less cost', moneyPkr(i.status.profitPkr)),
              _fact('Created', pkStamp(i.createdAt)),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.xs,
            children: [
              for (final b in i.status.badges.values)
                StatusPill(b, badgeColor(b), showDot: true),
            ],
          ),
          if ((i.status.problems ?? const []).isNotEmpty) ...[
            _h('TO LOOK AT'),
            for (final p in i.status.problems!)
              Text('• $p', style: AppType.body(color: cc.warning)),
          ],
          if (_invoiceDoc(i.number) != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.smd),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await showTransaction(context, _invoiceDoc(i.number)!);
                    if (mounted) await _load();
                  },
                  icon: const Icon(Icons.task_alt_outlined, size: 18),
                  label: const Text('Payments and status'),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _paymentsTab(QuotationDetail d) => ListView(
    children: [
      if (d.payments.isEmpty)
        _empty(
          d.invoices.isEmpty
              ? 'Payments are submitted against the invoice. This quotation '
                    'has no invoice yet.'
              : 'No payment has been submitted.',
        )
      else
        for (final p in d.payments)
          _card(
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          moneyPkr(p.amountPkr),
                          p.method,
                          if (p.reference.isNotEmpty) 'Ref ${p.reference}',
                        ].join('  ·  '),
                        style: AppType.body(
                          color: cc.textPrimary,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        [
                          'Paid on ${p.paidOn}',
                          'Submitted by ${p.submittedByName}',
                          p.id,
                          if (p.receiptNumber.isNotEmpty)
                            'Receipt ${p.receiptNumber}',
                          if (p.note.isNotEmpty) p.note,
                        ].join('  ·  '),
                        style: AppType.bodySmall(color: cc.textSecondary),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  p.statusLabel,
                  badgeColor(p.statusLabel),
                  showDot: true,
                ),
              ],
            ),
          ),
      if (d.invoice != null && _invoiceDoc(d.invoice!.number) != null)
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () async {
              await showTransaction(context, _invoiceDoc(d.invoice!.number)!);
              if (mounted) await _load();
            },
            icon: const Icon(Icons.payments_outlined, size: 18),
            // Accounts verifies there; a selling desk hands its money in.
            label: Text(
              showsFinance(
                    ref.watch(staffSelfProvider).value,
                    FinanceOption.desk,
                  )
                  ? 'Submit or verify a payment'
                  : 'Submit a payment',
            ),
          ),
        ),
    ],
  );

  Widget _costsTab(QuotationDetail d) {
    final costs = d.costs!;
    return ListView(
      children: [
        if (d.lines.isNotEmpty) ...[
          _h(
            'SERVICES ON THIS QUOTATION  ·  '
            '${d.lines.where((l) => costs.any((c) => c.lineKey == l.key && c.status != 'withdrawn')).length}'
            ' OF ${d.lines.length} COSTED',
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: Text(
              'Each service is costed on its own, with the vendor that '
              'supplied it.',
              style: AppType.bodySmall(color: cc.textSecondary),
            ),
          ),
          for (final l in d.lines)
            Builder(
              builder: (context) {
                final own = [
                  for (final c in costs)
                    if (c.lineKey == l.key && c.status != 'withdrawn') c,
                ];
                final service = lineService(l);
                return _card(
                  key: ValueKey('quotation-cost-row-${l.key}'),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.title,
                              style: AppType.body(
                                color: cc.textPrimary,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              [
                                kCostServices[service] ?? l.category,
                                if (own.isEmpty)
                                  'no cost yet'
                                else
                                  for (final c in own)
                                    '${c.vendorName} ${moneyPkr(c.amountPkr)}'
                                        ' (${c.statusLabel})',
                              ].join('  ·  '),
                              style: AppType.bodySmall(
                                color: own.isEmpty ? cc.warning : cc.success,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (d.canEnterCost)
                        OutlinedButton(
                          key: ValueKey('quotation-cost-line-${l.key}'),
                          // One costing per service: already costed
                          // is edited from its row, never added again.
                          onPressed:
                              _busy || own.isNotEmpty ? null : () => _addCost(l.key),
                          child: Text(
                            own.isEmpty ? 'Enter cost' : 'Costing added',
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
        if (d.canEnterCost)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('quotation-detail-add-cost'),
              onPressed: _busy ? null : _addCost,
              icon: const Icon(Icons.add, size: 18),
              label: Text(
                d.lines.isEmpty
                    ? 'Enter vendor cost'
                    : 'A cost not listed above',
              ),
            ),
          ),
        if ((d.vendors ?? const []).isNotEmpty) ...[
          _h('VENDOR BY VENDOR'),
          for (final v in d.vendors!)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.xs),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.md,
                children: [
                  Text(
                    v.vendor,
                    style: AppType.body(
                      color: cc.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                  Wrap(
                    spacing: AppSpace.md,
                    children: [
                      Text(
                        'Entered ${moneyPkr(v.enteredPkr)}',
                        style: AppType.bodySmall(color: cc.textSecondary),
                      ),
                      Text(
                        'Posted ${moneyPkr(v.postedPkr)}',
                        style: AppType.bodySmall(
                          color: v.postedPkr >= v.enteredPkr
                              ? cc.success
                              : cc.warning,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
        _h('COST ENTRIES'),
        if (costs.isEmpty)
          _empty('No vendor cost has been entered for this quotation.')
        else
          for (final c in costs)
            _card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${c.vendorName}  ·  ${moneyPkr(c.amountPkr)}'
                          '${c.currency == 'PKR' ? '' : '  (${c.currency} ${c.amount} at ${c.rate})'}',
                          style: AppType.body(
                            color: cc.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      StatusPill(
                        c.statusLabel,
                        quotationBadgeColor(c.statusLabel),
                        showDot: true,
                      ),
                    ],
                  ),
                  Text(
                    [
                      kCostServices[c.service] ?? c.service,
                      c.lineTitle,
                      if (c.reference.isNotEmpty) 'Ref ${c.reference}',
                      if (c.note.isNotEmpty) c.note,
                    ].join('  ·  '),
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                  Text(
                    [
                      'Entered by ${c.enteredBy} on ${pkStamp(c.enteredAt)}',
                      c.id,
                      if (c.postedRef.isNotEmpty)
                        'Vendor bill ${c.postedRef} by ${c.postedBy}',
                    ].join('  ·  '),
                    style: AppType.bodySmall(color: cc.textTertiary),
                  ),
                  if (c.status == 'entered')
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.xs),
                      child: Wrap(
                        spacing: AppSpace.sm,
                        children: [
                          if (d.canPostCost)
                            FilledButton(
                              onPressed: _busy ? null : () => _post(c),
                              child: const Text('Post to vendor ledger'),
                            ),
                          if (d.canEnterCost)
                            TextButton(
                              onPressed: _busy ? null : () => _withdraw(c),
                              child: const Text('Withdraw'),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _opsTab(QuotationDetail d) {
    final b = d.booking;
    if (b == null) {
      return ListView(
        children: [
          _empty(
            'No booking yet. A booking is made when the quotation is '
            'confirmed.',
          ),
        ],
      );
    }
    return ListView(
      children: [
        _h('BOOKING ${b.number}'),
        Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.sm,
          children: [
            _fact('Booking status', b.status),
            _fact('Payment', b.paymentStatus),
            _fact('Voucher', b.voucherStatus),
            if (b.lastVoucherNo.isNotEmpty)
              _fact('Last voucher', b.lastVoucherNo),
            _fact('Travel', '${b.takeOff} to ${b.returnDate}'),
            _fact('Confirmed on', b.confirmationDate),
          ],
        ),
        _h('SERVICES TO DELIVER'),
        if (b.services.isEmpty)
          _empty('No services are listed on the booking.')
        else
          for (final s in b.services)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: _stackOnPhone(
                Row(
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(
                        s.category,
                        style: AppType.bodySmall(color: cc.textSecondary),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        [
                          s.service,
                          if (s.checkIn.isNotEmpty)
                            s.checkOut.isEmpty
                                ? s.checkIn
                                : '${s.checkIn} to ${s.checkOut}',
                        ].join('  ·  '),
                        style: AppType.body(color: cc.textPrimary),
                      ),
                    ),
                  ],
                ),
                StatusPill(
                  s.confirmationNo.isEmpty
                      ? 'No confirmation number'
                      : 'Confirmed ${s.confirmationNo}',
                  s.confirmationNo.isEmpty ? cc.warning : cc.success,
                ),
              ),
            ),
      ],
    );
  }

  Widget _docsTab(QuotationDetail d) => ListView(
    children: [
      _h('DOCUMENTS'),
      _fact('Quotation', d.number),
      for (final i in d.invoices)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.sm),
          child: _fact('Invoice', i.number),
        ),
      if (d.booking != null && d.booking!.lastVoucherNo.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.sm),
          child: _fact('Booking voucher', d.booking!.lastVoucherNo),
        ),
      _h('FILES'),
      DocumentsButton(
          link: DocLink('quotation', d.number, d.number),
          category: 'quotation',
          title: 'Files · ${d.number}'),
      if (d.booking != null && d.booking!.number.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.sm),
          child: DocumentsButton(
              link: DocLink('booking', d.booking!.number, d.booking!.number),
              category: 'passenger',
              title: 'Booking files · ${d.booking!.number}',
              bookingId: d.booking!.number),
        ),
      _h('SENT BY EMAIL'),
      if (d.emails.isEmpty)
        _empty('Nothing has been emailed from the company mailbox.')
      else
        for (final e in d.emails)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xs),
            child: Text(
              '${pkStamp(e.at)}  ·  ${e.kind} ${e.number} to ${e.to}  ·  '
              'by ${e.by}',
              style: AppType.body(color: cc.textPrimary),
            ),
          ),
    ],
  );

  Color _deptColour(String dept) => switch (dept) {
    'Accounts' => cc.success,
    'Operations' => cc.warning,
    _ => cc.info,
  };

  List<Widget> _event(TimelineEvent e) => [
    Text(
      e.what,
      style: AppType.body(
        color: cc.textPrimary,
      ).copyWith(fontWeight: FontWeight.w600),
    ),
    if (e.by.isNotEmpty || e.ref.isNotEmpty || e.note.isNotEmpty)
      Text(
        [
          if (e.by.isNotEmpty) e.by,
          if (e.ref.isNotEmpty) e.ref,
          if (e.note.isNotEmpty) e.note,
        ].join('  ·  '),
        style: AppType.bodySmall(color: cc.textSecondary),
      ),
  ];

  /// Sale against posted vendor cost. Only sent to the CEO, and to
  /// Accounts with costing.
  Widget _profitTab(QuotationDetail d) {
    final p = d.profit!;
    final share = p.invoicedPkr <= 0
        ? 0.0
        : (p.postedCostPkr / p.invoicedPkr).clamp(0.0, 1.0);
    return ListView(
      children: [
        _h('WHAT THIS QUOTATION EARNED'),
        Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            _fact('Invoiced', moneyPkr(p.invoicedPkr)),
            _fact('Vendor cost posted', moneyPkr(p.postedCostPkr)),
            _fact(
              'Profit',
              moneyPkr(p.profitPkr),
              colour: p.profitPkr < 0 ? cc.error : cc.success,
            ),
            _fact('Margin', p.marginLabel),
            StatusPill(p.state, quotationBadgeColor(p.state), showDot: true),
          ],
        ),
        if (p.invoicedPkr > 0) ...[
          const SizedBox(height: AppSpace.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: SizedBox(
              key: const ValueKey('quotation-profit-bar'),
              height: 12,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (share > 0)
                    Expanded(
                      flex: (share * 1000).round(),
                      child: ColoredBox(color: cc.warning),
                    ),
                  if (share < 1)
                    Expanded(
                      flex: ((1 - share) * 1000).round(),
                      child: ColoredBox(color: cc.success),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            p.profitPkr < 0
                ? 'The vendor cost posted is more than what was invoiced.'
                : 'Of every PKR 100 invoiced, PKR '
                      '${(share * 100).round()} went to vendors.',
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
        ],
        _h('STILL TO COME'),
        Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.sm,
          children: [
            _fact(
              'Cost entered, not posted',
              moneyPkr(p.waitingCostPkr),
              colour: p.waitingCostPkr > 0 ? cc.warning : null,
            ),
            _fact('Profit after those costs', moneyPkr(p.expectedProfitPkr)),
            _fact('Collected so far', moneyPkr(p.collectedPkr)),
            _fact(
              'Still to collect',
              moneyPkr(
                p.invoicedPkr > p.collectedPkr
                    ? p.invoicedPkr - p.collectedPkr
                    : 0,
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.md),
          child: Text(
            p.state == 'Not invoiced'
                ? 'Nothing is invoiced on this quotation, so there is no '
                      'profit to show yet.'
                : 'Profit is what was invoiced less the vendor bills '
                      'Accounts has posted. A cost that is entered counts '
                      'only once it is posted.',
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _historyTab(QuotationDetail d) => ListView(
    children: [
      if (d.timeline.isEmpty)
        _empty('Nothing is recorded yet.')
      else
        for (final (i, e) in d.timeline.reversed.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    children: [
                      const SizedBox(height: AppSpace.xs),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: i == 0 ? cc.accent : cc.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: cc.accent, width: 2),
                        ),
                      ),
                      if (i < d.timeline.length - 1)
                        Expanded(child: Container(width: 2, color: cc.gold200)),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.smd),
                    child: _phone
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${pkStamp(e.at)}  ·  ${e.dept}',
                                style: AppType.bodySmall(
                                  color: cc.textSecondary,
                                ),
                              ),
                              ..._event(e),
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: _event(e),
                                ),
                              ),
                              const SizedBox(width: AppSpace.sm),
                              StatusPill(e.dept, _deptColour(e.dept)),
                              const SizedBox(width: AppSpace.sm),
                              SizedBox(
                                width: 118,
                                child: Text(
                                  pkStamp(e.at),
                                  textAlign: TextAlign.right,
                                  style: AppType.bodySmall(
                                    color: cc.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    // Keeps the invoice list warm for the buttons that open an invoice.
    ref.watch(invoicesProvider);
    final d = _d;
    final tabs = <(String, Widget)>[
      if (d != null) ...[
        ('Overview', _overview(d)),
        ('Invoice', _invoiceTab(d)),
        ('Payments', _paymentsTab(d)),
        if (d.costs != null) ('Vendor costs', _costsTab(d)),
        // The server sends it to the CEO and to whoever holds
        // "profit in reports"; nobody else has the tab.
        if (d.profit != null) ('Profit', _profitTab(d)),
        ('Operations', _opsTab(d)),
        ('Documents', _docsTab(d)),
        ('History', _historyTab(d)),
      ],
    ];
    final phone = _phone;
    final pill = d == null
        ? null
        : StatusPill(d.status, quotationBadgeColor(d.status), showDot: true);
    return quotationDialogShell(
      context,
      maxHeight: 860,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          QuotationDialogHeader(
            icon: Icons.description_outlined,
            title: 'Quotation ${widget.number}',
            subtitle: d == null
                ? ''
                : [
                    d.customer,
                    if (d.clientType.isNotEmpty) d.clientType,
                    '${d.totalPax} travellers',
                    if (d.preparedBy.isNotEmpty) 'by ${d.preparedBy}',
                  ].join('  ·  '),
            trailing: [
              if (pill != null && !phone)
                Padding(
                  padding: const EdgeInsets.only(
                    top: AppSpace.sm,
                    right: AppSpace.xs,
                  ),
                  child: pill,
                ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _busy ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (pill != null && phone)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.xs),
              child: pill,
            ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text(_error!, style: AppType.body(color: cc.error)),
            ),
          if (d != null) ...[
            const SizedBox(height: AppSpace.xs),
            QuotationBadgeRow(d.badges, headed: true),
            const SizedBox(height: AppSpace.smd),
            Expanded(
              child: DefaultTabController(
                length: tabs.length,
                child: Column(
                  children: [
                    ConsoleTabBar(tabs: [for (final t in tabs) t.$1]),
                    Expanded(
                      child: TabBarView(children: [for (final t in tabs) t.$2]),
                    ),
                  ],
                ),
              ),
            ),
          ] else if (_error == null)
            const Expanded(child: SizedBox.shrink()),
        ],
      ),
    );
  }
}

/// Operations enters what a line costs and whom it is owed to.
class CostEntryDialog extends StatefulWidget {
  const CostEntryDialog({
    super.key,
    required this.quotation,
    required this.lines,
    required this.api,
    this.initialLine,
  });
  final String quotation;
  final List<QuotationLineRef> lines;
  final QuotationLinkApi api;

  /// The line the dialog opens on; null = a cost on no listed line.
  final String? initialLine;

  @override
  State<CostEntryDialog> createState() => _CostEntryState();
}

/// The one service a quotation line is costed as, else ''.
String lineService(QuotationLineRef l) => l.service.isNotEmpty
    ? l.service
    : costServiceForCategory(l.category, l.title);

class _CostEntryState extends State<CostEntryDialog> {
  late String _line = widget.initialLine ?? 'general';
  String _vendor = '';
  late String _service = _fixed;

  /// True while the vendor list is cut down to the service's vendors.
  bool get _narrowed {
    final all = _vendors ?? const <QuotationVendor>[];
    return !_allVendors &&
        vendorsForService(
              all,
              _service,
              servicesOf: (v) => v.services,
              keep: (v) => v.id == _vendor,
            ).length <
            all.length;
  }

  /// The service of the chosen line, when the line has one of its own.
  String get _fixed {
    for (final l in widget.lines) {
      if (l.key == _line) return lineService(l);
    }
    return '';
  }

  String _currency = 'PKR';
  final _amount = TextEditingController();
  final _persons = TextEditingController(text: '1');
  final _rate = TextEditingController();
  final _reference = TextEditingController();
  final _note = TextEditingController();
  List<QuotationVendor>? _vendors;
  bool _allVendors = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    const FxApi().overview().then((o) {
      final codes = [
        for (final c in o.currencies)
          if (c.active) c.code
      ];
      if (mounted && codes.isNotEmpty) setState(() => _currencies = codes);
    }).catchError((Object _) {});
    widget.api
        .vendors()
        .then((v) {
          if (mounted) setState(() => _vendors = v);
        })
        .catchError((Object e) {
          if (mounted) {
            setState(() {
              _vendors = const [];
              _error = e is QuotationLinkFailure
                  ? e.message
                  : 'The vendor list could not be loaded.';
            });
          }
        });
  }

  @override
  void dispose() {
    _amount.dispose();
    _persons.dispose();
    _rate.dispose();
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  /// The currencies switched on in Daily ROE Management.
  List<String> _currencies = kCostCurrencies;
  String _rateNote = '';

  /// Fills the rate from the daily rate of exchange; it stays editable.
  Future<void> _autoRate() async {
    final cur = _currency;
    if (cur == 'PKR') return;
    setState(() => _rateNote = 'Looking up the daily rate…');
    try {
      final r = await const FxApi().rate(cur);
      if (!mounted || _currency != cur) return;
      setState(() {
        if (r.missing) {
          _rate.clear();
          _rateNote = r.canManage
              ? 'No daily $cur rate. Add it in Daily ROE Management, '
                  'or type the rate agreed with the vendor.'
              : 'No daily $cur rate. Type the rate agreed with the vendor.';
        } else {
          _rate.text = r.rate;
          _rateNote = 'Daily rate ${r.rate}'
              '${r.rateDate.isEmpty ? '' : ' from ${r.rateDate}'}. '
              'A different rate is recorded as a manual override.';
        }
      });
    } catch (_) {
      if (mounted) setState(() => _rateNote = '');
    }
  }

  Future<void> _save() async {
    // Entered per person everywhere (transport per vehicle); the
    // stored cost is the total, with the working in the note.
    final perUnit = parseAmount(_amount.text) ?? 0;
    final persons = int.tryParse(_persons.text.trim()) ?? 0;
    if (perUnit > 0 && persons < 1) {
      return setState(() => _error = 'Write how many persons.');
    }
    final amount = perUnit * (persons < 1 ? 1 : persons);
    final rate = _currency == 'PKR'
        ? 1.0
        : double.tryParse(_rate.text.replaceAll(',', '').trim()) ?? 0;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.saveCost(
        quotation: widget.quotation,
        lineKey: _line,
        vendorId: _vendor,
        service: _service,
        currency: _currency,
        amount: amount,
        rate: rate,
        reference: _reference.text.trim(),
        note: [
          if (perUnit > 0)
            '$_currency $perUnit per ${_service == 'transport' ? 'vehicle' : 'person'}'
                ' × ${persons < 1 ? 1 : persons} = $_currency $amount',
          if (_note.text.trim().isNotEmpty) _note.text.trim(),
        ].join(' — '),
      );
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on QuotationLinkFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Nothing was saved. Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration dec(String label) => InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      isDense: true,
    );
    const gap = SizedBox(height: AppSpace.smd);
    final phone = isPhoneWidth(context);
    final rateField = TextField(
      key: const ValueKey('cost-rate'),
      controller: _rate,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: dec('Rupees per $_currency').copyWith(
        helperText: _rateNote.isEmpty ? null : _rateNote,
        helperMaxLines: 3,
      ),
    );
    return AlertDialog(
      insetPadding: phone
          ? const EdgeInsets.symmetric(
              horizontal: AppSpace.smd,
              vertical: AppSpace.md,
            )
          : null,
      title: const Text('Enter vendor cost'),
      content: SizedBox(
        width: dialogWidth(context, 520),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                key: const ValueKey('cost-line'),
                initialValue: _line,
                isExpanded: true,
                decoration: dec('Line'),
                items: [
                  const DropdownMenuItem(
                    value: 'general',
                    child: Text('Not a listed service'),
                  ),
                  for (final l in widget.lines)
                    DropdownMenuItem(
                      value: l.key,
                      child: Text(
                        '${l.category}: ${l.title}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _line = v ?? 'general';
                  _service = _fixed;
                }),
              ),
              gap,
              SearchPickerField(
                key: const ValueKey('cost-vendor'),
                label: _vendors == null ? 'Loading vendors…' : 'Vendor',
                hint: 'Search and choose the vendor',
                icon: Icons.storefront_outlined,
                value: _vendor,
                options: [
                  for (final v in vendorsForService(
                    _vendors ?? const <QuotationVendor>[],
                    _service,
                    servicesOf: (v) => v.services,
                    all: _allVendors,
                    keep: (v) => v.id == _vendor,
                  ))
                    PickOption(v.id, v.name),
                ],
                onChanged: (v) => setState(() => _vendor = v),
              ),
              // A vendor that has no account yet is opened from here.
              Align(
                alignment: Alignment.centerLeft,
                child: Consumer(
                  builder: (context, ref, _) => TextButton.icon(
                    key: const ValueKey('cost-new-vendor'),
                    icon: const Icon(Icons.person_add_alt, size: 16),
                    label: const Text('New vendor'),
                    onPressed: _busy
                        ? null
                        : () async {
                            final id = await showPartyDialog(
                              context,
                              ref,
                              null,
                              forceType: 'vendor',
                              prefillServices: [
                                if (_service.isNotEmpty) _service,
                              ],
                            );
                            if (id == null || !mounted) return;
                            try {
                              final v = await widget.api.vendors();
                              if (mounted) {
                                setState(() {
                                  _vendors = v;
                                  _allVendors = true;
                                  _vendor = id;
                                });
                              }
                            } catch (_) {}
                          },
                  ),
                ),
              ),
              if (_narrowed)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: const ValueKey('cost-all-vendors'),
                    onPressed: () => setState(() => _allVendors = true),
                    child: Text(
                      'Only ${kCostServices[_service]} vendors are shown. '
                      'Show all vendors',
                    ),
                  ),
                ),
              gap,
              if (_fixed.isNotEmpty)
                // The service is the line's own: shown, not chosen.
                InputDecorator(
                  key: const ValueKey('cost-service-fixed'),
                  decoration: dec('Service'),
                  child: Text(kCostServices[_fixed] ?? _fixed),
                )
              else
                DropdownButtonFormField<String>(
                  key: const ValueKey('cost-service'),
                  initialValue: _service.isEmpty ? null : _service,
                  isExpanded: true,
                  decoration: dec('Service'),
                  items: [
                    for (final s in kCostServices.entries)
                      DropdownMenuItem(value: s.key, child: Text(s.value)),
                  ],
                  onChanged: (v) => setState(() => _service = v ?? ''),
                ),
              gap,
              Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('cost-currency'),
                      initialValue: _currency,
                      decoration: dec('Currency'),
                      items: [
                        for (final c in _currencies)
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: (v) {
                        setState(() => _currency = v ?? 'PKR');
                        _autoRate();
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('cost-amount'),
                      controller: _amount,
                      keyboardType: TextInputType.number,
                      decoration: dec(
                          'Cost per ${_service == 'transport' ? 'vehicle' : 'person'}'),
                    ),
                  ),
                  if (_currency != 'PKR' && !phone) ...[
                    const SizedBox(width: AppSpace.sm),
                    Expanded(child: rateField),
                  ],
                ],
              ),
              if (_currency != 'PKR' && phone) ...[gap, rateField],
              gap,
              TextField(
                key: const ValueKey('cost-persons'),
                controller: _persons,
                keyboardType: TextInputType.number,
                decoration: dec(
                    _service == 'transport' ? 'Vehicles' : 'Persons'),
              ),
              gap,
              TextField(
                controller: _reference,
                decoration: dec('Vendor reference or confirmation number'),
              ),
              gap,
              TextField(controller: _note, decoration: dec('Note')),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error!,
                      key: const ValueKey('cost-error'),
                      style: AppType.body(color: cc.error),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('cost-save'),
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Saving…' : 'Save cost'),
        ),
      ],
    );
  }
}

/// Confirmed quotations with their badges; a row opens the record.
class QuotationWorkDialog extends ConsumerStatefulWidget {
  const QuotationWorkDialog({super.key});

  @override
  ConsumerState<QuotationWorkDialog> createState() => _WorkState();
}

class _WorkState extends ConsumerState<QuotationWorkDialog> {
  List<QuotationWorkRow>? _rows;
  String? _error;
  String _show = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _rows = await ref.read(quotationLinkApiProvider).work();
      _error = null;
    } on QuotationLinkFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The list could not be loaded. Try again.';
    }
    if (mounted) setState(() {});
  }

  Future<void> _cost(QuotationWorkRow r, String lineKey) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => CostEntryDialog(
        quotation: r.number,
        lines: [for (final l in r.lines) l.ref],
        api: ref.read(quotationLinkApiProvider),
        initialLine: lineKey,
      ),
    );
    if (saved == true) {
      showRootSnack('Vendor cost entered. Accounts posts it to the vendor '
          'ledger next.');
      await _load();
    }
  }

  /// Every line of the quotation: the supplier and actual cost on it,
  /// or the button to enter them.
  Widget _lines(QuotationWorkRow r) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpace.smd, 0, AppSpace.smd, AppSpace.sm),
    child: Column(
      children: [
        for (final l in r.lines)
          Container(
            key: ValueKey('work-line-${r.number}-${l.ref.key}'),
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: cc.mist,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: cc.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.ref.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        [
                          kCostServices[lineService(l.ref)] ?? l.ref.category,
                          if (l.costs.isEmpty)
                            'no supplier or cost yet'
                          else
                            for (final c in l.costs)
                              '${c.vendorName} ${moneyPkr(c.amountPkr)}'
                                  ' (${c.statusLabel})',
                        ].join('  ·  '),
                        style: AppType.bodySmall(
                          color: l.costs.isEmpty ? cc.warning : cc.success,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                OutlinedButton(
                  key: ValueKey('work-cost-${r.number}-${l.ref.key}'),
                  onPressed:
                      l.costs.isEmpty ? () => _cost(r, l.ref.key) : null,
                  child:
                      Text(l.costs.isEmpty ? 'Enter cost' : 'Costing added'),
                ),
              ],
            ),
          ),
        if (r.otherCosts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Other costs: ${[
                  for (final c in r.otherCosts)
                    '${c.vendorName} ${moneyPkr(c.amountPkr)} '
                        '(${c.statusLabel})',
                ].join('  ·  ')}',
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _who(QuotationWorkRow r) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${r.number}  ·  ${r.customer}',
        style: AppType.body(
          color: cc.textPrimary,
        ).copyWith(fontWeight: FontWeight.w700),
      ),
      Text(
        [
          if (r.takeOff.isNotEmpty) 'Travel ${r.takeOff}',
          'By ${r.preparedBy}',
          if (r.invoiceNumber.isNotEmpty) 'Invoice ${r.invoiceNumber}',
        ].join('  ·  '),
        style: AppType.bodySmall(color: cc.textSecondary),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final all = _rows ?? const <QuotationWorkRow>[];
    final rows = [
      for (final r in all)
        if (_show.isEmpty || r.badges['vendor'] == _show) r,
    ];
    // Vendor costs are for Accounts and the CEO: the gateway sends the
    // cost badge to nobody else, and without it this is a plain list.
    final costs = all.any((r) => r.badges['vendor'] != null);
    final phone = isPhoneWidth(context);
    return quotationDialogShell(
      context,
      maxHeight: 820,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          QuotationDialogHeader(
            icon: Icons.account_tree_outlined,
            title: costs
                ? 'Confirmed quotations and vendor costs'
                : 'Confirmed quotations',
            subtitle: costs
                ? 'Every confirmed quotation line. Enter the supplier and '
                      'the actual cost on each; Accounts then posts it to '
                      'the vendor ledger.'
                : 'Every confirmed quotation with its invoice, booking '
                      'and voucher status.',
            trailing: [
              IconButton(
                tooltip: 'Refresh',
                onPressed: _load,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          if (costs)
            Builder(builder: (_) {
              final n = all.fold<int>(0,
                  (a, r) => a + r.lines.where((l) => l.costs.isEmpty).length);
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: Text(
                  n == 0
                      ? 'Every confirmed line has its supplier and cost.'
                      : '$n confirmed ${n == 1 ? 'line is' : 'lines are'} '
                          'waiting for a supplier and cost.',
                  key: const ValueKey('work-waiting-count'),
                  style: AppType.body(
                          color: n == 0 ? cc.success : cc.warning)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              );
            }),
          if (costs)
            Wrap(
              spacing: AppSpace.xs,
              children: [
                for (final f in const [
                  ('', 'All'),
                  ('No cost entered', 'No cost entered'),
                  ('Cost entered', 'To post'),
                  ('Cost posted', 'Posted'),
                ])
                  ChoiceChip(
                    label: Text(f.$2),
                    selected: _show == f.$1,
                    onSelected: (_) => setState(() => _show = f.$1),
                  ),
              ],
            ),
          const SizedBox(height: AppSpace.sm),
          if (_error != null)
            Text(_error!, style: AppType.body(color: cc.error))
          else if (_rows == null)
            const LinearProgressIndicator(minHeight: 2)
          else if (rows.isEmpty)
            Text(
              all.isEmpty
                  ? 'No quotation is confirmed yet.'
                  : 'No quotation matches this filter.',
              style: AppType.body(color: cc.textSecondary),
            )
          else
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: cc.surface,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: cc.line),
                ),
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: cc.line),
                  itemBuilder: (ctx, i) {
                    final r = rows[i];
                    return Column(children: [InkWell(
                      key: ValueKey('quotation-work-${r.number}'),
                      onTap: () async {
                        await showQuotationDetail(context, r.number);
                        if (mounted) await _load();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpace.sm,
                          horizontal: AppSpace.smd,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: phone
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _who(r),
                                        const SizedBox(height: AppSpace.xs),
                                        QuotationBadgeRow(r.badges),
                                      ],
                                    )
                                  : Row(
                                      children: [
                                        Expanded(flex: 3, child: _who(r)),
                                        Expanded(
                                          flex: 4,
                                          child: QuotationBadgeRow(r.badges),
                                        ),
                                      ],
                                    ),
                            ),
                            Icon(Icons.chevron_right, color: cc.textTertiary),
                          ],
                        ),
                      ),
                    ),
                    if (r.lines.isNotEmpty || r.otherCosts.isNotEmpty)
                      _lines(r),
                    ]);
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}
