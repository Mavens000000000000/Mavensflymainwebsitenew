/// Excess Amount: money already received against THIS invoice's
/// agent/customer account that was never allocated to an invoice.
/// Only that account's unallocated receipts/vouchers show — never
/// another agent's (owner, 20 Dec) — and fully allocated ones do not
/// appear at all. Allocating links the money to this invoice; the
/// ledger already holds it, so nothing posts twice.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_allocation.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart';

Future<void> showExcessAllocation(BuildContext context, InvoiceDoc invoice) =>
    showDialog<void>(
      context: context,
      builder: (_) => ExcessAllocationDialog(invoice: invoice),
    );

class ExcessAllocationDialog extends ConsumerStatefulWidget {
  const ExcessAllocationDialog({super.key, required this.invoice});
  final InvoiceDoc invoice;

  @override
  ConsumerState<ExcessAllocationDialog> createState() => _State();
}

class _State extends ConsumerState<ExcessAllocationDialog> {
  final _amount = <String, TextEditingController>{};
  String _error = '';
  String _done = '';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _amount.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctl(String id, num suggested) =>
      _amount.putIfAbsent(
          id, () => TextEditingController(text: money(suggested)));

  Future<void> _allocate(ExcessSource source, InvoiceDoc invoice) async {
    final amount = parseAmount(_ctl(source.txn.id, 0).text) ?? 0;
    final error =
        allocationError(source: source, invoice: invoice, amountPkr: amount);
    if (error != null) return setState(() => _error = error);
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await ref.read(adminRepoProvider).allocateExcessAmount(
          txn: source.txn, invoice: invoice, amountPkr: amount);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done = '${moneyPkr(amount)} allocated to ${invoice.number}.';
        _amount.remove(source.txn.id)?.dispose();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is StateError ? e.message : '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final parties = ref.watch(partiesProvider).value ?? const [];
    final txns = ref.watch(finTxnsProvider).value ?? const [];
    final invoices = ref.watch(invoicesProvider).value ?? const [];
    // The live invoice, so paid/remaining move as allocations land.
    final invoice = invoices.where((d) => d.id == widget.invoice.id).firstOrNull ??
        widget.invoice;
    final party = partyForInvoice(invoice, parties);
    // ONLY this invoice's account — another agent's excess never shows.
    final sources = party == null ? const <ExcessSource>[] : excessSources(party, txns);
    final excess = sources.fold<num>(0, (s, e) => s + e.remainingPkr);
    return AlertDialog(
      title: Text('Excess Amount · ${invoice.number}'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                party == null
                    ? 'No agent/customer account is linked to this invoice, '
                        'so no excess payment can be shown for it.'
                    : 'Unallocated payments received on ${party.name} '
                        '(${party.code.isEmpty ? party.type : party.code}) '
                        'only. Allocate them against this invoice; the '
                        'money is already in the ledger, so the statement '
                        'does not change — the invoice catches up.',
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 16, runSpacing: 6, children: [
                _figure('Invoice total', invoice.totalPkr),
                _figure('Allocated / paid', invoice.paidPkr),
                _figure('Remaining', invoice.balancePkr),
                _figure('Excess available', excess),
              ]),
              const SizedBox(height: 12),
              if (_done.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_done,
                      key: const ValueKey('excess-done'),
                      style: AppType.bodySmall(color: cc.success)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error,
                      style: AppType.bodySmall(color: cc.error)),
                ),
              if (party != null && sources.isEmpty)
                Text(
                  'No unallocated payment on this account. Every receipt '
                  'is already allocated to an invoice.',
                  key: const ValueKey('excess-none'),
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
              for (final s in sources)
                Container(
                  key: ValueKey('excess-source-${s.txn.id}'),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: cc.line),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(
                            '${s.txn.voucher.label}'
                            '${s.txn.refNo.isEmpty ? '' : ' · ${s.txn.refNo}'}',
                            style: AppType.bodySmall()
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(moneyPkr(s.remainingPkr),
                            style: AppType.bodySmall()
                                .copyWith(fontWeight: FontWeight.w700)),
                      ]),
                      Text(
                        '${s.txn.date.day}/${s.txn.date.month}/${s.txn.date.year}'
                        ' · received ${moneyPkr(s.amountPkr)}'
                        '${s.allocatedPkr > 0 ? ' · allocated ${moneyPkr(s.allocatedPkr)}' : ''}'
                        '${s.txn.description.isEmpty ? '' : ' · ${s.txn.description}'}',
                        style: AppType.bodySmall(color: cc.textSecondary),
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: TextField(
                            key: ValueKey('excess-amount-${s.txn.id}'),
                            controller: _ctl(
                                s.txn.id,
                                s.remainingPkr < invoice.balancePkr
                                    ? s.remainingPkr
                                    : invoice.balancePkr),
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9,.]')),
                            ],
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Allocate to this invoice (PKR)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          key: ValueKey('excess-allocate-${s.txn.id}'),
                          onPressed: _busy || invoice.balancePkr <= 0
                              ? null
                              : () => _allocate(s, invoice),
                          child: const Text('Allocate'),
                        ),
                      ]),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }

  Widget _figure(String label, num value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label.toUpperCase(),
              style: AppType.eyebrow(color: cc.textTertiary)
                  .copyWith(fontSize: 10)),
          Text(moneyPkr(value),
              style: AppType.bodySmall().copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      );
}
