/// Receive a payment against one invoice: how much, into which cash
/// or bank account, how it came, its reference number and its date.
/// Nothing posts from here; the caller posts what this returns.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_payment.dart';
import '../../data/models/cms_models.dart';
import '../../data/document_vault.dart';
import 'documents/document_widgets.dart';
import 'widgets/entry_shell.dart';

typedef InvoicePayment = ({
  int amountPkr,
  String method,
  DateTime paidAt,
  String reference,

  /// The cash/bank account the money went into.
  String accountId,
  String accountName,

  /// Who handed the money over, and anything to remember. Optional.
  String payerName,
  String remarks,

  /// Receipt files to attach once the payment is posted. Optional.
  List<PickedDoc> attachments,
});

Future<InvoicePayment?> askInvoicePayment(
        BuildContext context, InvoiceDoc doc) =>
    showDialog<InvoicePayment>(
        context: context, builder: (_) => ReceivePaymentForm(invoice: doc));

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

class ReceivePaymentForm extends ConsumerStatefulWidget {
  const ReceivePaymentForm({super.key, required this.invoice});
  final InvoiceDoc invoice;

  @override
  ConsumerState<ReceivePaymentForm> createState() => _ReceiveFormState();
}

class _ReceiveFormState extends ConsumerState<ReceivePaymentForm> {
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _payer = TextEditingController();
  final _remarks = TextEditingController();
  String _method = 'Bank Transfer';
  String _accountId = kBankId;
  bool _accountPicked = false;
  DateTime _paidAt = DateTime.now();
  String _error = '';
  final _attachments = <PickedDoc>[];

  InvoiceDoc get _doc => widget.invoice;
  int get _typed =>
      int.tryParse(_amount.text.replaceAll(RegExp(r'[,\s]'), '')) ?? 0;

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _payer.dispose();
    _remarks.dispose();
    super.dispose();
  }

  void _submit() {
    final accounts = ref.read(finAccountsProvider).value ?? const [];
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final refusal = _typed <= 0
        ? 'Write the amount received.'
        : paymentAmountError(
            amountPkr: _typed,
            totalPkr: _doc.totalPkr,
            paidPkr: _doc.paidPkr,
            status: _doc.status,
          );
    final problem = refusal ??
        (account == null
            ? 'Choose the cash or bank account the money went into.'
            : _method != 'Cash' && _reference.text.trim().isEmpty
                ? 'Write the reference number: the bank reference, '
                    'transaction ID or cheque number.'
                : null);
    if (problem != null) return setState(() => _error = problem);
    Navigator.pop<InvoicePayment>(context, (
      amountPkr: _typed,
      method: _method,
      paidAt: _paidAt,
      reference: _reference.text.trim(),
      accountId: account!.id,
      accountName: account.name,
      payerName: _payer.text.trim(),
      remarks: _remarks.text.trim(),
      attachments: List.of(_attachments),
    ));
  }

  Widget _figure(String label, int pkr, {Color? color}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 11.5)),
          const SizedBox(height: 2),
          Text(moneyPkr(pkr),
              style: AppType.body(color: color).copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final due = _doc.balancePkr;
    final after = due - _typed;
    return EntryDialogShell(
      icon: Icons.payments_outlined,
      title: 'Receive payment',
      subtitle: '${_doc.customerName}  ·  ${_doc.number}',
      maxWidth: 600,
      error: _error,
      info: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Balance after this payment',
              style: AppType.bodySmall(color: cc.textSecondary)),
          Text(_typed > 0 && after >= 0 ? moneyPkr(after) : 'PKR —',
              key: const ValueKey('receive-balance-after'),
              style: AppType.body().copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton.icon(
          key: const ValueKey('receive-save'),
          onPressed: _submit,
          icon: const Icon(Icons.check, size: 18),
          label: const Text('Record payment'),
        ),
      ],
      body: Theme(
        data: Theme.of(context).copyWith(
            visualDensity: VisualDensity.standard,
            inputDecorationTheme:
                Theme.of(context).inputDecorationTheme.copyWith(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 14),
                      constraints:
                          const BoxConstraints(minHeight: 48, maxHeight: 48),
                    )),
        child: SingleChildScrollView(
          child: LayoutBuilder(builder: (context, box) {
            const gap = 14.0;
            final inner = box.maxWidth - 34;
            final w = inner >= 440 ? (inner - gap) / 2 : inner;
            Widget cell(Widget child) => SizedBox(width: w, child: child);
            return Column(children: [
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 14),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                    color: cc.mist, borderRadius: BorderRadius.circular(12)),
                child: Wrap(spacing: 36, runSpacing: 10, children: [
                  _figure('Invoice total', _doc.totalPkr),
                  _figure('Already received', _doc.paidPkr),
                  _figure('Outstanding', due, color: cc.warning),
                ]),
              ),
              EntrySection(
                'PAYMENT',
                Icons.payments_outlined,
                Wrap(spacing: gap, runSpacing: gap, children: [
                  cell(TextField(
                    key: const ValueKey('receive-amount'),
                    controller: _amount,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9,]')),
                    ],
                    onChanged: (_) => setState(() => _error = ''),
                    style: AppType.body().copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()]),
                    decoration: InputDecoration(
                      labelText: 'Amount received *',
                      prefixText: 'PKR  ',
                      suffixIcon: TextButton(
                        key: const ValueKey('receive-full'),
                        onPressed: () => setState(() {
                          _amount.text = money(due);
                          _error = '';
                        }),
                        child: const Text('Full'),
                      ),
                    ),
                  )),
                  cell(InkWell(
                    key: const ValueKey('receive-date'),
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
                          suffixIcon: Icon(Icons.event_outlined, size: 18)),
                      child: Text(
                          '${_paidAt.day} ${_months[_paidAt.month - 1]} '
                          '${_paidAt.year}',
                          style: AppType.body()),
                    ),
                  )),
                ]),
              ),
              EntrySection(
                'WHERE THE MONEY WENT',
                Icons.account_balance_outlined,
                Wrap(spacing: gap, runSpacing: gap, children: [
                  cell(DropdownMenu<String>(
                    key: const ValueKey('receive-method'),
                    width: w,
                    label: const Text('Received by *'),
                    initialSelection: _method,
                    onSelected: (v) => setState(() {
                      _method = v ?? _method;
                      _error = '';
                      // Until an account is chosen by hand, cash goes to
                      // the till and everything else to the bank.
                      if (!_accountPicked) {
                        _accountId = _method == 'Cash' ? kCashId : kBankId;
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
                  SizedBox(
                    width: inner,
                    child: TextField(
                      key: const ValueKey('receive-reference'),
                      controller: _reference,
                      onChanged: (_) => setState(() => _error = ''),
                      decoration: InputDecoration(
                        labelText: _method == 'Cash'
                            ? 'Reference number (optional)'
                            : _method == 'Cheque'
                                ? 'Cheque number *'
                                : 'Reference number *',
                        hintText: _method == 'Cheque'
                            ? 'The number printed on the cheque'
                            : 'Bank reference or transaction ID',
                      ),
                    ),
                  ),
                ]),
              ),
              EntrySection(
                'WHO PAID',
                Icons.person_outline,
                Wrap(spacing: gap, runSpacing: gap, children: [
                  cell(TextField(
                    key: const ValueKey('receive-payer'),
                    controller: _payer,
                    decoration: InputDecoration(
                        labelText: 'Paid by (optional)',
                        hintText: _doc.customerName),
                  )),
                  cell(TextField(
                    key: const ValueKey('receive-remarks'),
                    controller: _remarks,
                    decoration: const InputDecoration(
                        labelText: 'Remarks (optional)'),
                  )),
                ]),
              ),
              // Never required: the payment posts with or without it.
              AttachDocumentsField(files: _attachments),
            ]);
          }),
        ),
      ),
    );
  }
}
