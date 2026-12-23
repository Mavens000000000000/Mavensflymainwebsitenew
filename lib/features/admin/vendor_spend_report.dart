/// What each vendor was billed for, service by service, and what was
/// paid to them, in one period.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart';
import '../../data/models/finance_models.dart';
import 'widgets/admin_ui.dart';

typedef VendorSpendRow = ({
  Party vendor,

  /// Cost booked in the period by cost service id; '' = anything else.
  Map<String, num> byService,
  num bookedPkr,
  num paidPkr,

  /// Paid in the period by the service the payment named; '' = a
  /// payment that did not say.
  Map<String, num> paidByService,

  /// What is owed to the vendor today, whatever the period.
  num owedPkr,
});

/// Vendors with a cost booked or a payment made from [from] to [to]
/// (both inclusive), the largest cost first. A payment is split by the
/// service it named when it was recorded; older ones named none.
List<VendorSpendRow> vendorSpend(
    List<Party> parties, List<FinTxn> txns, DateTime from, DateTime to) {
  final end = DateTime(to.year, to.month, to.day, 23, 59, 59);
  final reversed = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal && !t.voided) t.refNo,
  };
  final bills = {
    for (final t in txns)
      if (t.voucher == VoucherType.bill) t.id: t,
  };
  final out = <VendorSpendRow>[];
  for (final v in parties.where((p) => p.type == 'vendor')) {
    final by = <String, num>{};
    final paidBy = <String, num>{};
    num paid = 0;
    for (final t in txns) {
      if (t.partyId != v.id || !isLiveTxn(t)) continue;
      if (t.date.isBefore(from) || t.date.isAfter(end)) continue;
      final sign = t.voucher == VoucherType.payment
          ? 1
          : t.voucher == VoucherType.receipt
              ? -1
              : 0;
      if (sign != 0) {
        paid += sign * t.amountPkr;
        // The bill it settles knows its service better than the word
        // the payment was given.
        final bill = bills[t.billId];
        final own = bill == null ? '' : costServiceOf(bill);
        final s = own.isNotEmpty
            ? own
            : kCostServices.containsKey(t.dept)
                ? t.dept!
                : '';
        paidBy[s] = (paidBy[s] ?? 0) + sign * t.amountPkr;
      }
      if (t.voucher == VoucherType.bill &&
          !(t.refNo.isNotEmpty &&
              reversed.contains(costReversalRef(t.refNo)))) {
        final s = costServiceOf(t);
        by[s] = (by[s] ?? 0) + t.amountPkr;
      }
    }
    final booked = by.values.fold<num>(0, (a, b) => a + b);
    if (booked == 0 && paid == 0) continue;
    out.add((
      vendor: v,
      byService: by,
      bookedPkr: booked,
      paidPkr: paid,
      paidByService: paidBy,
      owedPkr: partyBalance(v, txns),
    ));
  }
  return out..sort((a, b) => b.bookedPkr.compareTo(a.bookedPkr));
}

String _serviceLabel(String s) => kCostServices[s] ?? 'Other';

/// More paid than billed is money the vendor holds, not a debt of ours.
String _owedToday(num pkr) => pkr < 0
    ? '${moneyPkr(-pkr)} ${partyBalanceWords(false, pkr)}'
    : 'Owed today ${moneyPkr(pkr)}';

Future<void> showVendorSpend(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const VendorSpendDialog());

class VendorSpendDialog extends ConsumerStatefulWidget {
  const VendorSpendDialog({super.key, this.now});

  /// Today, for tests.
  final DateTime? now;

  @override
  ConsumerState<VendorSpendDialog> createState() => _VendorSpendState();
}

class _VendorSpendState extends ConsumerState<VendorSpendDialog> {
  String _period = 'month';

  static const _periods = [
    ('month', 'This month'),
    ('last', 'Last month'),
    ('year', 'This year'),
  ];

  ({DateTime from, DateTime to}) get _range {
    final n = widget.now ?? DateTime.now();
    return switch (_period) {
      'last' => (
          from: DateTime(n.year, n.month - 1),
          to: DateTime(n.year, n.month, 0)
        ),
      'year' => (from: DateTime(n.year), to: DateTime(n.year, 12, 31)),
      _ => (from: DateTime(n.year, n.month), to: DateTime(n.year, n.month + 1, 0)),
    };
  }

  static String _d(DateTime t) => t.toIso8601String().substring(0, 10);

  @override
  Widget build(BuildContext context) {
    final parties = ref.watch(partiesProvider).value;
    final txns = ref.watch(finTxnsProvider).value;
    final r = _range;
    final rows = parties == null || txns == null
        ? null
        : vendorSpend(parties, txns, r.from, r.to);
    final all = rows ?? const <VendorSpendRow>[];
    final services = [
      for (final s in [...kCostServices.keys, ''])
        if (all.any((x) =>
            (x.byService[s] ?? 0) != 0 || (x.paidByService[s] ?? 0) != 0))
          s,
    ];
    num sum(num Function(VendorSpendRow) f) => all.fold<num>(0, (a, x) => a + f(x));
    final booked = sum((x) => x.bookedPkr);
    final paid = sum((x) => x.paidPkr);
    final headers = [
      'Vendor',
      for (final s in services) ...[
        '${_serviceLabel(s)} cost (PKR)',
        '${_serviceLabel(s)} paid (PKR)',
      ],
      'Cost booked (PKR)',
      'Paid (PKR)',
      'Owed today (PKR)',
    ];
    List<List<String>> table() => [
          for (final x in all)
            [
              x.vendor.name,
              for (final s in services) ...[
                '${x.byService[s] ?? 0}',
                '${x.paidByService[s] ?? 0}',
              ],
              '${x.bookedPkr}',
              '${x.paidPkr}',
              '${x.owedPkr}',
            ],
          [
            'Total',
            for (final s in services) ...[
              '${sum((x) => x.byService[s] ?? 0)}',
              '${sum((x) => x.paidByService[s] ?? 0)}',
            ],
            '$booked',
            '$paid',
            '${sum((x) => x.owedPkr)}',
          ],
        ];
    final title = 'Vendor spend ${_d(r.from)} to ${_d(r.to)}';
    final phone = MediaQuery.sizeOf(context).width < 600;
    Widget fig(String label, String value, {Key? key}) => Container(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.smd, vertical: AppSpace.sm),
          decoration: BoxDecoration(
            color: cc.paper,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: cc.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label.toUpperCase(),
                  style: AppType.eyebrow(color: cc.textTertiary)),
              const SizedBox(height: 2),
              Text(value,
                  key: key,
                  style: AppType.body(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
        );
    return AlertDialog(
      insetPadding: phone ? const EdgeInsets.all(AppSpace.sm) : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Vendor spend', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
              'Cost booked with each vendor by service, and what was '
              'paid to them, ${_d(r.from)} to ${_d(r.to)}. A payment '
              'shows under the service of the bill it settles; one '
              'without a bill under the service chosen for it, or Other.',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 860),
        child: ListView(
          shrinkWrap: true,
          children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in _periods)
                ChoiceChip(
                  key: ValueKey('vendor-spend-${p.$1}'),
                  label: Text(p.$2),
                  selected: _period == p.$1,
                  onSelected: (_) => setState(() => _period = p.$1),
                ),
            ]),
            const SizedBox(height: AppSpace.smd),
            if (rows == null)
              const SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator()))
            else if (rows.isEmpty)
              Text('No vendor cost or payment in this period.',
                  key: const ValueKey('vendor-spend-empty'),
                  style: AppType.body(color: cc.textSecondary))
            else ...[
              Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
                fig('Cost booked', moneyPkr(booked),
                    key: const ValueKey('vendor-spend-booked')),
                fig('Paid to vendors', moneyPkr(paid),
                    key: const ValueKey('vendor-spend-paid')),
                for (final s in services)
                  fig(
                      _serviceLabel(s),
                      '${moneyPkr(sum((x) => x.byService[s] ?? 0))} cost  ·  '
                      '${moneyPkr(sum((x) => x.paidByService[s] ?? 0))} paid'),
              ]),
              const SizedBox(height: AppSpace.smd),
              for (final x in rows)
                Container(
                  key: ValueKey('vendor-spend-row-${x.vendor.id}'),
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
                        spacing: AppSpace.md,
                        runSpacing: 2,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(x.vendor.name,
                              style: AppType.body(color: cc.textPrimary)
                                  .copyWith(fontWeight: FontWeight.w700)),
                          Text(
                              'Booked ${moneyPkr(x.bookedPkr)}  ·  '
                              'Paid ${moneyPkr(x.paidPkr)}  ·  '
                              '${_owedToday(x.owedPkr)}',
                              style: AppType.bodySmall(
                                      color: cc.textPrimary)
                                  .copyWith(fontWeight: FontWeight.w600)),
                        ],
                      ),
                      if (x.byService.isNotEmpty || x.paidByService.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                              [
                                for (final s in services)
                                  if ((x.byService[s] ?? 0) != 0 ||
                                      (x.paidByService[s] ?? 0) != 0)
                                    '${_serviceLabel(s)}: cost '
                                        '${moneyPkr(x.byService[s] ?? 0)}, paid '
                                        '${moneyPkr(x.paidByService[s] ?? 0)}',
                              ].join('  ·  '),
                              style: AppType.bodySmall(
                                  color: cc.textSecondary)),
                        ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        if (all.isNotEmpty) ...[
          TextButton.icon(
            key: const ValueKey('vendor-spend-excel'),
            onPressed: () => exportSheet(
                'mavensfly-vendor-spend-${_d(r.from)}.csv', headers, table()),
            icon: const Icon(Icons.grid_on_outlined, size: 16),
            label: const Text('Excel'),
          ),
          TextButton.icon(
            key: const ValueKey('vendor-spend-pdf'),
            onPressed: () =>
                runPdfGuarded(() => exportPdf(title, headers, table())),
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
