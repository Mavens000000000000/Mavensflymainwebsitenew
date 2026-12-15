/// One payment received for several invoices of the same agent or
/// customer: choose the account, tick its outstanding invoices, write
/// the one amount, and it is shared oldest invoice first (each share
/// can be changed). One receipt number covers the whole payment.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/invoice_pdf.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart';
import 'widgets/entry_shell.dart';

Future<void> showCombinedReceipt(BuildContext context, {InvoiceDoc? startWith}) =>
    showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CombinedReceiptDialog(startWith: startWith));

/// The account an invoice belongs to: the saved agent account when it
/// has one, else the customer's name and phone.
String receiptAccountKey(InvoiceDoc d) => d.agentId.isNotEmpty
    ? 'a:${d.agentId}'
    : 'c:${d.partyType}:${d.customerName.trim().toLowerCase()}:'
        '${d.phone.replaceAll(RegExp(r'[^0-9]'), '')}';

/// Shares [amountPkr] over [dues] (already in the order to pay them):
/// each takes what it is owed until the money runs out.
List<int> shareOldestFirst(int amountPkr, List<int> dues) {
  var left = amountPkr < 0 ? 0 : amountPkr;
  return [
    for (final due in dues)
      () {
        final take = left < due ? left : due;
        left -= take;
        return take;
      }(),
  ];
}

/// The combined receipt as one printable document: a line per invoice.
InvoiceDoc combinedReceiptDoc(String group, List<InvoiceDoc> shares) {
  final first = shares.first;
  return InvoiceDoc(
    number: group,
    kind: 'receipt',
    partyType: first.partyType,
    customerName: first.customerName,
    agencyName: first.agencyName,
    phone: first.phone,
    email: first.email,
    dept: first.dept,
    serviceCategory: first.serviceCategory,
    items: [
      for (final r in shares)
        InvoiceItem(
            title: 'Payment against ${r.relatedNumber ?? ''}',
            unitPkr: r.paidPkr),
    ],
    paidPkr: shares.fold(0, (a, r) => a + r.paidPkr),
    status: 'paid',
    notes: first.notes.replaceFirst('Combined receipt $group · ', ''),
    createdBy: first.createdBy,
    paidAt: first.paidAt,
    paymentMethod: first.paymentMethod,
    relatedNumber: [for (final r in shares) r.relatedNumber ?? ''].join(', '),
    payerName: first.payerName,
  );
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
String _day(DateTime? d) =>
    d == null ? '' : '${d.day} ${_months[d.month - 1]} ${d.year}';
int _pkr(String v) => int.tryParse(v.replaceAll(RegExp(r'[,\s]'), '')) ?? 0;

class CombinedReceiptDialog extends ConsumerStatefulWidget {
  const CombinedReceiptDialog({super.key, this.startWith});

  /// Opens on this invoice's account with the invoice ticked.
  final InvoiceDoc? startWith;

  @override
  ConsumerState<CombinedReceiptDialog> createState() => _State();
}

class _State extends ConsumerState<CombinedReceiptDialog> {
  String _type = 'b2b';
  String _account = '';
  String _q = '';
  final _picked = <String>{};
  final _share = <String, TextEditingController>{};
  bool _manual = false;
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _payer = TextEditingController();
  final _remarks = TextEditingController();
  String _method = 'Bank Transfer';
  String _accountId = kBankId;
  bool _accountPicked = false;
  DateTime _paidAt = DateTime.now();
  String _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final s = widget.startWith;
    if (s != null) {
      _type = s.partyType;
      _account = receiptAccountKey(s);
      _picked.add(s.id);
    }
  }

  @override
  void dispose() {
    for (final c in [..._share.values, _amount, _reference, _payer, _remarks]) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctl(String id) =>
      _share.putIfAbsent(id, TextEditingController.new);

  /// Shares the amount over the ticked invoices, oldest first.
  void _spread(List<InvoiceDoc> ticked) {
    final parts =
        shareOldestFirst(_pkr(_amount.text), [for (final d in ticked) d.balancePkr]);
    for (var i = 0; i < ticked.length; i++) {
      _ctl(ticked[i].id).text = parts[i] > 0 ? money(parts[i]) : '';
    }
    _manual = false;
  }

  Future<void> _post(List<InvoiceDoc> ticked) async {
    final amount = _pkr(_amount.text);
    final shares = [
      for (final d in ticked) (invoice: d, amountPkr: _pkr(_ctl(d.id).text)),
    ];
    final allocated = shares.fold<int>(0, (a, s) => a + s.amountPkr);
    final accounts = ref.read(finAccountsProvider).value ?? const [];
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final over = shares
        .where((s) => s.amountPkr > s.invoice.balancePkr)
        .map((s) => s.invoice.number)
        .firstOrNull;
    final problem = ticked.isEmpty
        ? 'Tick the invoices this payment is for.'
        : amount <= 0
            ? 'Write the amount received.'
            : over != null
                ? '$over: the share is more than the invoice still owes.'
                : allocated != amount
                    ? 'The shares add up to ${moneyPkr(allocated)} but '
                        '${moneyPkr(amount)} was received. Change the shares '
                        'or press Share again.'
                    : account == null
                        ? 'Choose the cash or bank account the money went into.'
                        : _method != 'Cash' && _reference.text.trim().isEmpty
                            ? 'Write the reference number: the bank reference, '
                                'transaction ID or cheque number.'
                            : null;
    if (problem != null) return setState(() => _error = problem);
    final live = [
      for (final s in shares)
        if (s.amountPkr > 0) s,
    ];
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Post this payment?'),
        content: SizedBox(
          width: 420,
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '${moneyPkr(amount)} from ${ticked.first.customerName} by '
                    '$_method into ${account!.name} on ${_day(_paidAt)}. One '
                    'receipt, shared over ${live.length} '
                    'invoice${live.length == 1 ? '' : 's'}:',
                    style: AppType.bodySmall(color: cc.textSecondary)),
                const SizedBox(height: 10),
                for (final s in live)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(
                          child: Text(s.invoice.number,
                              style: AppType.bodySmall())),
                      Text(moneyPkr(s.amountPkr),
                          style: AppType.bodySmall().copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
                    ]),
                  ),
              ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back')),
          FilledButton(
              key: const ValueKey('combined-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Post payment')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final group = 'MF-CRV-${two(now.year % 100)}${two(now.month)}'
        '${two(now.day)}-${two(now.hour)}${two(now.minute)}${two(now.second)}';
    final messenger = ScaffoldMessenger.of(context);
    try {
      final receipts = await ref.read(adminRepoProvider).recordCombinedPayment(
            live,
            group: group,
            method: _method,
            paidAt: _paidAt,
            reference: _reference.text.trim(),
            accountId: account!.id,
            payerName: _payer.text.trim(),
            remarks: _remarks.text.trim(),
          );
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 10),
        content: Text('${moneyPkr(amount)} received into ${account.name} '
            'and shared over ${receipts.length} invoices. Receipt $group.'),
        action: SnackBarAction(
            label: 'Print receipt',
            onPressed: () =>
                printInvoicePdf(combinedReceiptDoc(group, receipts))),
      ));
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
    final open = [
      for (final d
          in ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[])
        if (d.kind == 'invoice' && d.status != 'cancelled' && d.balancePkr > 0)
          d,
    ]..sort((a, b) => (a.createdAt ?? DateTime(2000))
        .compareTo(b.createdAt ?? DateTime(2000)));
    final byAccount = <String, List<InvoiceDoc>>{};
    for (final d in open) {
      if (d.partyType == _type) {
        (byAccount[receiptAccountKey(d)] ??= []).add(d);
      }
    }
    final mine = byAccount[_account] ?? const <InvoiceDoc>[];
    final ticked = [
      for (final d in mine)
        if (_picked.contains(d.id)) d,
    ];
    final amount = _pkr(_amount.text);
    final allocated =
        ticked.fold<int>(0, (a, d) => a + _pkr(_ctl(d.id).text));
    final due = ticked.fold<int>(0, (a, d) => a + d.balancePkr);
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[0-9,]'))];
    final tab = AppType.bodySmall().copyWith(
        fontFeatures: const [FontFeature.tabularFigures()]);

    Widget accountList() {
      final q = _q.trim().toLowerCase();
      final shown = [
        for (final e in byAccount.entries)
          if (q.isEmpty ||
              [
                e.value.first.customerName,
                e.value.first.agencyName,
                e.value.first.phone,
                for (final d in e.value) d.number,
              ].join(' ').toLowerCase().contains(q))
            e,
      ]..sort((a, b) => a.value.first.customerName
          .toLowerCase()
          .compareTo(b.value.first.customerName.toLowerCase()));
      return Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          key: const ValueKey('combined-search'),
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
              isDense: true,
              hintText: _type == 'b2b'
                  ? 'Search agent, phone or invoice number'
                  : 'Search customer, phone or invoice number',
              prefixIcon: const Icon(Icons.search, size: 18)),
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
                byAccount.isEmpty
                    ? 'No ${_type == 'b2b' ? 'agent' : 'customer'} has an '
                        'unpaid invoice.'
                    : 'Nothing matches "$_q".',
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
        for (final e in shown.take(40))
          ListTile(
            key: ValueKey('combined-account-${e.key}'),
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: Icon(
                _type == 'b2b'
                    ? Icons.business_outlined
                    : Icons.person_outline,
                size: 20,
                color: cc.textSecondary),
            title: Text(e.value.first.customerName,
                style: AppType.body().copyWith(fontWeight: FontWeight.w600)),
            subtitle: Text(
                '${e.value.length} unpaid invoice'
                '${e.value.length == 1 ? '' : 's'}'
                '${e.value.first.phone.isEmpty ? '' : ' · ${e.value.first.phone}'}',
                style: AppType.bodySmall(color: cc.textTertiary)),
            trailing: Text(
                moneyPkr(e.value.fold<int>(0, (a, d) => a + d.balancePkr)),
                style: tab.copyWith(
                    fontWeight: FontWeight.w700, color: cc.warning)),
            onTap: () => setState(() {
              _account = e.key;
              _picked
                ..clear()
                ..addAll(e.value.map((d) => d.id));
              _error = '';
            }),
          ),
      ]);
    }

    Widget invoiceRows() => Column(mainAxisSize: MainAxisSize.min, children: [
          for (final d in mine)
            Container(
              key: ValueKey('combined-row-${d.id}'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: cc.line))),
              child: Row(children: [
                Checkbox(
                  key: ValueKey('combined-tick-${d.id}'),
                  value: _picked.contains(d.id),
                  onChanged: (v) => setState(() {
                    v == true ? _picked.add(d.id) : _picked.remove(d.id);
                    if (v != true) _ctl(d.id).clear();
                    _error = '';
                    if (!_manual) {
                      _spread([
                        for (final x in mine)
                          if (_picked.contains(x.id)) x,
                      ]);
                    }
                  }),
                ),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.number,
                            style: AppType.bodySmall()
                                .copyWith(fontWeight: FontWeight.w700)),
                        Text(
                            [
                              _day(d.createdAt),
                              serviceCategoryLabel(d.dept),
                              'owes ${moneyPkr(d.balancePkr)} of '
                                  '${money(d.totalPkr)}',
                            ].where((x) => x.isNotEmpty).join(' · '),
                            style: AppType.bodySmall(color: cc.textTertiary)
                                .copyWith(fontSize: 11.5)),
                      ]),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 128,
                  child: TextField(
                    key: ValueKey('combined-share-${d.id}'),
                    controller: _ctl(d.id),
                    enabled: _picked.contains(d.id),
                    textAlign: TextAlign.right,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    style: tab.copyWith(fontWeight: FontWeight.w700),
                    onChanged: (_) => setState(() {
                      _manual = true;
                      _error = '';
                    }),
                    decoration: const InputDecoration(
                        isDense: true, labelText: 'This payment'),
                  ),
                ),
              ]),
            ),
        ]);

    return EntryDialogShell(
      icon: Icons.payments_outlined,
      title: 'One payment for several invoices',
      subtitle: _account.isEmpty || mine.isEmpty
          ? 'Choose who paid, then tick the invoices the money is for.'
          : '${mine.first.customerName}  ·  ${mine.length} unpaid '
              'invoice${mine.length == 1 ? '' : 's'}',
      maxWidth: 760,
      error: _error,
      canClose: !_busy,
      info: _account.isEmpty
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Shared ${money(allocated)} of ${money(amount)}',
                    key: const ValueKey('combined-allocated'),
                    style: AppType.body().copyWith(
                        fontWeight: FontWeight.w700,
                        color: allocated == amount && amount > 0
                            ? cc.success
                            : cc.warning,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                Text('Still owed after this: ${moneyPkr(due - allocated)}',
                    style: AppType.bodySmall(color: cc.textSecondary)),
              ],
            ),
      actions: [
        if (_account.isNotEmpty && widget.startWith == null)
          TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _account = '';
                        _picked.clear();
                        _error = '';
                      }),
              child: const Text('Change account')),
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        if (_account.isNotEmpty)
          FilledButton.icon(
            key: const ValueKey('combined-post'),
            onPressed: _busy ? null : () => _post(ticked),
            icon: const Icon(Icons.check, size: 18),
            label: Text(_busy ? 'Posting…' : 'Post one receipt'),
          ),
      ],
      body: SingleChildScrollView(
        child: _account.isEmpty || mine.isEmpty
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                SegmentedButton<String>(
                  key: const ValueKey('combined-type'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                        value: 'b2b',
                        icon: Icon(Icons.business_outlined, size: 18),
                        label: Text('B2B · Travel agent')),
                    ButtonSegment(
                        value: 'b2c',
                        icon: Icon(Icons.person_outline, size: 18),
                        label: Text('B2C · Customer')),
                  ],
                  selected: {_type},
                  onSelectionChanged: (v) => setState(() => _type = v.first),
                ),
                const SizedBox(height: 12),
                accountList(),
              ])
            : LayoutBuilder(builder: (context, box) {
                const gap = 14.0;
                final inner = box.maxWidth - 34;
                final w = inner >= 440 ? (inner - gap) / 2 : inner;
                Widget cell(Widget child) => SizedBox(width: w, child: child);
                return Column(children: [
                  EntrySection(
                    'PAYMENT',
                    Icons.payments_outlined,
                    Wrap(spacing: gap, runSpacing: gap, children: [
                      cell(TextField(
                        key: const ValueKey('combined-amount'),
                        controller: _amount,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: digits,
                        onChanged: (_) => setState(() {
                          _error = '';
                          _spread(ticked);
                        }),
                        style: AppType.body().copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ]),
                        decoration: InputDecoration(
                          labelText: 'Amount received *',
                          prefixText: 'PKR  ',
                          suffixIcon: TextButton(
                            key: const ValueKey('combined-full'),
                            onPressed: () => setState(() {
                              _amount.text = money(due);
                              _error = '';
                              _spread(ticked);
                            }),
                            child: const Text('Full'),
                          ),
                        ),
                      )),
                      cell(InkWell(
                        key: const ValueKey('combined-date'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () async {
                          final d = await showDatePicker(
                              context: context,
                              initialDate: _paidAt,
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now());
                          if (d != null) setState(() => _paidAt = d);
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                              labelText: 'Date received *',
                              suffixIcon:
                                  Icon(Icons.event_outlined, size: 18)),
                          child: Text(_day(_paidAt), style: AppType.body()),
                        ),
                      )),
                    ]),
                  ),
                  EntrySection(
                    'INVOICES THIS PAYMENT IS FOR',
                    Icons.receipt_long_outlined,
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      invoiceRows(),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: Text(
                              _manual
                                  ? 'Shares changed by hand.'
                                  : 'Shared oldest invoice first. Each '
                                      'share can be changed.',
                              style:
                                  AppType.bodySmall(color: cc.textTertiary)),
                        ),
                        TextButton.icon(
                          key: const ValueKey('combined-respread'),
                          onPressed: () => setState(() => _spread(ticked)),
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('Share again'),
                        ),
                      ]),
                    ]),
                  ),
                  EntrySection(
                    'WHERE THE MONEY WENT',
                    Icons.account_balance_outlined,
                    Wrap(spacing: gap, runSpacing: gap, children: [
                      cell(DropdownMenu<String>(
                        key: const ValueKey('combined-method'),
                        width: w,
                        label: const Text('Received by *'),
                        initialSelection: _method,
                        onSelected: (v) => setState(() {
                          _method = v ?? _method;
                          _error = '';
                          if (!_accountPicked) {
                            _accountId =
                                _method == 'Cash' ? kCashId : kBankId;
                          }
                        }),
                        dropdownMenuEntries: [
                          for (final m in kPaymentMethods)
                            DropdownMenuEntry(value: m, label: m),
                        ],
                      )),
                      cell(CashAccountField(
                        value: _accountId,
                        label: 'Deposited in *',
                        onChanged: (id) => setState(() {
                          _accountId = id;
                          _accountPicked = true;
                          _error = '';
                        }),
                      )),
                      cell(TextField(
                        key: const ValueKey('combined-reference'),
                        controller: _reference,
                        onChanged: (_) => setState(() => _error = ''),
                        decoration: InputDecoration(
                            labelText: _method == 'Cash'
                                ? 'Reference number (optional)'
                                : 'Reference number *',
                            hintText: 'Bank reference or transaction ID'),
                      )),
                      cell(TextField(
                        key: const ValueKey('combined-payer'),
                        controller: _payer,
                        decoration: InputDecoration(
                            labelText: 'Paid by (optional)',
                            hintText: mine.first.customerName),
                      )),
                      SizedBox(
                        width: inner,
                        child: TextField(
                          key: const ValueKey('combined-remarks'),
                          controller: _remarks,
                          decoration: const InputDecoration(
                              labelText: 'Remarks (optional)'),
                        ),
                      ),
                    ]),
                  ),
                ]);
              }),
      ),
    );
  }
}
