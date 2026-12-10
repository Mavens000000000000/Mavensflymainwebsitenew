/// Accounts' "Costs and vendors" for one invoice: pick the vendor,
/// enter the actual cost, post it to the vendor's ledger; reverse a
/// wrong line. Accounts and the CEO only.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/models/permissions.dart';
import '../../data/rate_table_repo.dart';
import 'admin_finance.dart' show showPartyDialog;
import 'admin_providers.dart';
import 'invoice_posting_queue.dart' show canPostLedger;
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// Who may allocate costs: a login that can post to the ledger and has
/// been given costing (the CEO always).
bool canAllocateCosts(StaffMember? me) =>
    canPostLedger(me) &&
    (me!.department == Department.superAdmin ||
        staffCan(me, 'accounts.costing'));

class CostPostRefused implements Exception {
  const CostPostRefused(this.message);
  final String message;
}

abstract interface class InvoiceCostWriter {
  /// Posts [txn] once. Refused when its reference is already in the
  /// ledger.
  Future<void> post(FinTxn txn, {required String logAs});
}

class FirestoreInvoiceCostWriter implements InvoiceCostWriter {
  FirestoreInvoiceCostWriter(this._db, this._me);
  final FirebaseFirestore _db;
  final StaffMember? _me;

  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {
    await seedDefaultAccounts();
    final ref = _db.collection('finTxns').doc(costDocId(txn.refNo));
    final refused = await _db.runTransaction<String?>((tx) async {
      if ((await tx.get(ref)).exists) {
        return '${txn.refNo} is already in the ledger. Nothing was posted '
            'again.';
      }
      tx.set(ref, {
        ...txn.toMap()..['attachmentData'] = null,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
      tx.set(
          _db.collection('activity').doc(),
          ActivityEntry(
                  byEmail: _me?.email ?? '',
                  dept: _me?.department.id ?? '',
                  action: 'finance',
                  summary: logAs)
              .toMap());
      return null;
    });
    if (refused != null) throw CostPostRefused(refused);
  }
}

final invoiceCostWriterProvider = Provider<InvoiceCostWriter>((ref) =>
    FirestoreInvoiceCostWriter(
        FirebaseFirestore.instance, ref.watch(staffSelfProvider).value));

/// A cost already worked out elsewhere (Operations' entry on the
/// quotation), offered in the form for Accounts to check and post.
typedef CostPrefill = ({
  String vendorId,
  String service,
  String currency,
  int amount,
  double rate,
  String note
});

Future<void> showInvoiceCosts(BuildContext context, InvoiceDoc invoice,
        {CostPrefill? prefill}) =>
    showDialog<void>(
      context: context,
      builder: (_) => InvoiceCostsDialog(invoice: invoice, prefill: prefill),
    );

class InvoiceCostsDialog extends ConsumerStatefulWidget {
  const InvoiceCostsDialog({super.key, required this.invoice, this.prefill});
  final InvoiceDoc invoice;
  final CostPrefill? prefill;

  @override
  ConsumerState<InvoiceCostsDialog> createState() => _State();
}

class _State extends ConsumerState<InvoiceCostsDialog> {
  String _vendorId = '';
  late String _service =
      kCostServices.containsKey(widget.invoice.dept) ? widget.invoice.dept : '';
  String _currency = 'PKR';
  final _amount = TextEditingController();
  final _rate = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.prefill;
    if (p == null) return;
    _vendorId = p.vendorId;
    if (kCostServices.containsKey(p.service)) _service = p.service;
    _currency = p.currency;
    _amount.text = '${p.amount}';
    if (p.currency != 'PKR') _rate.text = '${p.rate}';
    _note.text = p.note;
  }

  @override
  void dispose() {
    _amount.dispose();
    _rate.dispose();
    _note.dispose();
    super.dispose();
  }

  double _num(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '').trim()) ?? 0;

  int get _pkr =>
      _currency == 'PKR' ? _whole : pkrFor(_whole, _num(_rate));

  /// The amount box as a whole number (rupees, or whole riyals/dollars).
  int get _whole => _num(_amount).round();

  Future<void> _guard(Future<void> Function() work, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on CostPostRefused catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Nothing was posted. Check your connection and try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _post(List<FinTxn> txns, List<Party> vendors) async {
    final inv = widget.invoice;
    final problem = costLineProblem(
        invoice: inv,
        vendorId: _vendorId,
        service: _service,
        amountPkr: _pkr,
        currency: _currency,
        fxAmount: _whole,
        fxRate: _num(_rate));
    if (problem != null) return setState(() => _error = problem);
    final vendor = vendors.firstWhere((v) => v.id == _vendorId);
    final perms = ref.read(finPermsProvider);
    final bill = buildCostBill(
        invoice: inv,
        n: nextCostNumber(inv.number, txns),
        vendorId: vendor.id,
        vendorName: vendor.name,
        service: _service,
        amountPkr: _pkr,
        by: perms.email,
        approved: perms.can('approve'),
        now: DateTime.now(),
        note: _note.text,
        currency: _currency,
        fxAmount: _whole,
        fxRate: _num(_rate));
    final foreign = _currency == 'PKR'
        ? ''
        : ' ($_currency ${_amount.text.trim()} at ${_rate.text.trim()})';
    final sure = await confirmDialog(context,
        title: 'Post this cost?',
        message: '${moneyPkr(bill.amountPkr)}$foreign will be owed to '
            '${vendor.name} for ${kCostServices[_service]} on invoice '
            '${inv.number}. It goes to the vendor ledger as ${bill.refNo}. '
            'A posted cost is not edited: a mistake is reversed and '
            'entered again.',
        confirmLabel: 'Post cost',
        destructive: false);
    if (!sure || !mounted) return;
    await _guard(
        () => ref.read(invoiceCostWriterProvider).post(bill,
            logAs: 'Cost ${bill.refNo}: ${moneyPkr(bill.amountPkr)} to '
                '${vendor.name}'),
        bill.approved
            ? 'Cost posted to ${vendor.name}.'
            : 'Cost saved. It counts once a finance approver approves it.');
    if (_error == null && mounted) {
      _amount.clear();
      _note.clear();
      setState(() {});
    }
  }

  Future<void> _reverse(InvoiceCostLine l, String vendorName) async {
    final perms = ref.read(finPermsProvider);
    final sure = await confirmDialog(context,
        title: 'Reverse this cost?',
        message: '${l.bill.refNo}, ${moneyPkr(l.bill.amountPkr)} to '
            '$vendorName, will be taken back out of the vendor ledger by a '
            'reversal entry. Both entries stay on record.',
        confirmLabel: 'Reverse cost');
    if (!sure || !mounted) return;
    final rev = buildCostReversal(l.bill,
        by: perms.email, approved: perms.can('approve'), now: DateTime.now());
    await _guard(
        () => ref.read(invoiceCostWriterProvider).post(rev,
            logAs: 'Cost ${l.bill.refNo} reversed: '
                '${moneyPkr(l.bill.amountPkr)} from $vendorName'),
        '${l.bill.refNo} reversed.');
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.invoice;
    final txns = ref.watch(finTxnsProvider).value;
    final parties = ref.watch(partiesProvider).value ?? const <Party>[];
    final vendors = [
      for (final p in parties)
        if (p.type == 'vendor' && p.enabled) p,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final nameOf = {for (final p in parties) p.id: p.name};
    final lines = invoiceCostLines(inv.number, txns ?? const []);
    final t = InvoiceCostTotals(inv, lines);
    final salePosted = (txns ?? const <FinTxn>[]).any(
        (x) => x.voucher == VoucherType.sale && x.refNo == inv.number);
    final rates = ref.watch(rateTableProvider).value;
    Widget fact(String label, String value, {Color? colour, Key? key}) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppType.bodySmall(color: cc.textSecondary)),
            Text(value,
                key: key,
                style: AppType.body(color: colour ?? cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)),
          ],
        );
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Costs and vendors', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text('Invoice ${inv.number} · ${inv.customerName}',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 680),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(spacing: AppSpace.xl, runSpacing: AppSpace.sm, children: [
                fact('Sale (without tax)', moneyPkr(t.salePkr)),
                fact('Actual cost', t.hasCost ? moneyPkr(t.costPkr) : 'Not entered',
                    key: const ValueKey('cost-total'),
                    colour: t.hasCost ? null : cc.warning),
                fact('Profit', t.hasCost ? moneyPkr(t.profitPkr) : 'Not known yet',
                    key: const ValueKey('cost-profit'),
                    colour: !t.hasCost
                        ? cc.warning
                        : t.profitPkr < 0
                            ? cc.error
                            : cc.success),
                if (t.awaitingPkr > 0)
                  fact('Waiting for approval', moneyPkr(t.awaitingPkr),
                      colour: cc.warning),
              ]),
              if (txns != null && !salePosted)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(
                      'This invoice is not in the ledger yet. Post it from '
                      '"Waiting for Accounts" so the sale and its cost are '
                      'both in the books.',
                      key: const ValueKey('cost-sale-missing'),
                      style: AppType.bodySmall(color: cc.warning)),
                ),
              const SizedBox(height: AppSpace.md),
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.sm),
                  child: Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                          [
                            l.bill.refNo,
                            nameOf[l.bill.partyId] ?? 'Vendor removed',
                            moneyPkr(l.bill.amountPkr),
                            if (l.bill.currency != 'PKR')
                              '${l.bill.currency} ${l.bill.amountFx} at '
                                  '${l.bill.fxRate}',
                          ].join(' · '),
                          style: AppType.bodySmall(color: cc.textPrimary)
                              .copyWith(
                                  decoration: l.reversed
                                      ? TextDecoration.lineThrough
                                      : null)),
                      if (l.reversed)
                        const StatusChip.draft('Reversed')
                      else if (l.awaitingApproval)
                        const StatusChip.followUp('Waiting for approval')
                      else
                        const StatusChip.confirmed('Posted'),
                      if (!l.reversed)
                        TextButton(
                          key: ValueKey('cost-reverse-${l.bill.refNo}'),
                          onPressed: _busy
                              ? null
                              : () => _reverse(
                                  l, nameOf[l.bill.partyId] ?? 'the vendor'),
                          child: const Text('Reverse'),
                        ),
                    ],
                  ),
                ),
              if (inv.status == 'cancelled')
                Text('This invoice is cancelled. No cost can be added.',
                    style: AppType.bodySmall(color: cc.textSecondary))
              else ...[
                Text('ADD A COST',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                const SizedBox(height: AppSpace.sm),
                Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
                  SizedBox(
                    width: 280,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('cost-vendor-${vendors.length}-$_vendorId'),
                      initialValue: _vendorId.isEmpty ? null : _vendorId,
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Vendor *', isDense: true),
                      items: [
                        for (final v in vendors)
                          DropdownMenuItem(
                              value: v.id,
                              child: Text(v.name,
                                  overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _vendorId = v ?? ''),
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('cost-new-vendor'),
                    icon: const Icon(Icons.person_add_alt, size: 16),
                    label: const Text('New vendor'),
                    onPressed: _busy
                        ? null
                        : () async {
                            final id = await showPartyDialog(
                                context, ref, null,
                                forceType: 'vendor');
                            if (id != null && mounted) {
                              setState(() => _vendorId = id);
                            }
                          },
                  ),
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('cost-service'),
                      initialValue: _service.isEmpty ? null : _service,
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Service *', isDense: true),
                      items: [
                        for (final e in kCostServices.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _service = v ?? ''),
                    ),
                  ),
                  SizedBox(
                    width: 150,
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('cost-currency'),
                      initialValue: _currency,
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Billed in', isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'PKR', child: Text('PKR')),
                        DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                        DropdownMenuItem(value: 'USD', child: Text('USD')),
                        DropdownMenuItem(value: 'AED', child: Text('AED')),
                      ],
                      onChanged: _busy
                          ? null
                          : (v) => setState(() {
                                _currency = v ?? 'PKR';
                                // Today's rate from the rates screen;
                                // Accounts can overwrite it.
                                final r = rates?.rows[_currency]?.market ?? 0;
                                _rate.text = _currency == 'PKR' || r <= 0
                                    ? ''
                                    : '$r';
                              }),
                    ),
                  ),
                  SizedBox(
                    width: 200,
                    child: TextField(
                      key: const ValueKey('cost-amount'),
                      controller: _amount,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9,]')),
                      ],
                      decoration: InputDecoration(
                          labelText: 'Actual cost ($_currency) *',
                          isDense: true),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  if (_currency != 'PKR')
                    SizedBox(
                      width: 200,
                      child: TextField(
                        key: const ValueKey('cost-rate'),
                        controller: _rate,
                        enabled: !_busy,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        decoration: InputDecoration(
                            labelText: 'Rupees for 1 $_currency *',
                            isDense: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  SizedBox(
                    width: 430,
                    child: TextField(
                      key: const ValueKey('cost-note'),
                      controller: _note,
                      enabled: !_busy,
                      decoration: const InputDecoration(
                          labelText: 'Note (vendor invoice number, traveller)',
                          isDense: true),
                    ),
                  ),
                ]),
                if (_pkr > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.sm),
                    child: Text(
                        'Posts ${moneyPkr(_pkr)} to the vendor. Profit on '
                        'this invoice becomes '
                        '${moneyPkr(t.salePkr - t.costPkr - _pkr)}.',
                        key: const ValueKey('cost-preview'),
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(fontWeight: FontWeight.w600)),
                  ),
              ],
              if (_error != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(_error!,
                    key: const ValueKey('cost-error'),
                    style: AppType.bodySmall(color: cc.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (inv.status != 'cancelled')
          FilledButton(
            key: const ValueKey('cost-post'),
            onPressed: _busy || txns == null
                ? null
                : () => _post(txns, vendors),
            child: Text(_busy ? 'Posting…' : 'Post cost'),
          ),
      ],
    );
  }
}
