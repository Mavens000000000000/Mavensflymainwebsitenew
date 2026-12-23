/// Corrects a receipt: amount, method, date and reference. The ledger
/// entry and the invoice's paid figure follow.
library;

import '../../core/utils/format.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/invoice_payment.dart';
import '../../data/models/cms_models.dart';
import '../../data/safeguards_api.dart';
import 'admin_providers.dart';
import 'combined_receipt_dialog.dart' show otherParts;
import 'widgets/admin_ui.dart'
    show ReadFirst, confirmDialog, failureText, rs;
import 'widgets/entry_shell.dart' show kPaymentMethods;

/// The change was sent for approval instead of being made: the window says
/// so and its Save stays off, so a second press cannot send a second
/// request.
class SentForApproval extends StateError {
  SentForApproval(super.message);
}

/// What went wrong, as the operator reads it: a refusal in its own words, a
/// denial as what to do about it, and anything else (the database did not
/// answer) in plain words, never the database's own text.
String _words(Object e) => e is StateError ||
        e.toString().contains('permission-denied')
    ? failureText(e)
    : 'The database did not answer just now. Close this window, open the '
        'receipt again and check whether the correction was saved before '
        'saving it once more.';

/// What the form needs of the ledger: the amount the receipt stands
/// at, and the invoice's total and paid figure (null for money on
/// account, which is on no invoice). [fixed] says why the amount cannot
/// be corrected, null when it can.
typedef ReceiptFacts = ({
  num amountPkr,
  num? totalPkr,
  num? paidPkr,
  String? fixed
});

typedef ReceiptSave = Future<void> Function(
    {required num amountPkr,
    required String method,
    required DateTime paidAt,
    required String reference});

/// True when the receipt was changed.
Future<bool> showReceiptEditor(
    BuildContext context, WidgetRef ref, InvoiceDoc receipt) async {
  final repo = ref.read(adminRepoProvider);
  // What the window showed when it opened. A correction is refused when the
  // receipt is not that any more: another desk corrected it in the
  // meantime, and this window would write that correction over.
  ReceiptSeen? seen;
  return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => ReceiptEditDialog(
                receipt: receipt,
                others: otherParts(ref, receipt),
                load: () async {
                  final r = await repo.receiptInLedger(receipt);
                  seen = receiptSeen(receipt,
                      amountPkr: r.amountPkr,
                      accountId: '${r.entry['debitAccountId'] ?? ''}');
                  return (
                    amountPkr: r.amountPkr,
                    totalPkr: r.invoice?.totalPkr,
                    paidPkr: r.invoice?.paidPkr,
                    fixed: isSettledAtInvoiceRate(r.entry)
                        ? settledAmountText(
                            receipt.number, '${r.entry['currency']}')
                        : null
                  );
                },
                save: (
                    {required amountPkr,
                    required method,
                    required paidAt,
                    required reference}) async {
                  final books = await fetchBooks();
                  final now = await repo.receiptInLedger(receipt);
                  if (books.isClosed(receipt.paidAt ?? receipt.createdAt)) {
                    throw StateError('The month of this receipt is closed, '
                        'so it cannot be corrected. Ask the CEO to reopen '
                        'the month.');
                  }
                  if (books.isClosed(paidAt)) {
                    throw StateError('${monthName(monthKey(paidAt))} is '
                        'closed, so the receipt cannot be dated there. '
                        'Choose another day, or ask the CEO to reopen the '
                        'month.');
                  }
                  final by = (amountPkr - now.amountPkr).abs();
                  final opened = seen;
                  if (books.needsApproval(by)) {
                    await requestApproval(
                        type: 'receipt',
                        recordId: receipt.id,
                        number: receipt.number,
                        amountPkr: by,
                        summary: 'Receipt ${receipt.number} corrected from '
                            '${formatPkr(now.amountPkr)} to '
                            '${formatPkr(amountPkr)}',
                        payload: {
                          'docId': receipt.id,
                          'doc': receipt.toMap(),
                          'amountPkr': money2(amountPkr),
                          'method': method,
                          'paidAt': paidAt.toIso8601String(),
                          'reference': reference,
                          if (opened != null) 'seen': receiptSeenToMap(opened),
                        });
                    throw SentForApproval('That change is over the limit of '
                        '${formatPkr(books.approvalLimitPkr)}, so it was '
                        'sent for approval. Nothing was changed yet; apply '
                        'it from Approvals once approved.');
                  }
                  await repo.editReceipt(receipt,
                      amountPkr: amountPkr,
                      method: method,
                      paidAt: paidAt,
                      reference: reference,
                      seen: opened);
                },
              )) ??
      false;
}

class ReceiptEditDialog extends StatefulWidget {
  const ReceiptEditDialog(
      {super.key,
      required this.receipt,
      required this.load,
      required this.save,
      this.others = const []});
  final InvoiceDoc receipt;

  /// The other parts of the payment this receipt is a part of. They are not
  /// changed here.
  final List<InvoiceDoc> others;
  final Future<ReceiptFacts> Function() load;
  final ReceiptSave save;

  @override
  State<ReceiptEditDialog> createState() => _ReceiptEditDialogState();
}

class _ReceiptEditDialogState extends State<ReceiptEditDialog> {
  final _amount = TextEditingController();
  late final _reference =
      TextEditingController(text: referenceInNotes(widget.receipt.notes));
  /// The receipt's own method, as recorded ('' when none was). A method
  /// outside the five of the list is shown as its own line, and selected: it
  /// used to open as Cash, and saving the reference alone then moved the
  /// money from the bank to the till.
  late final String _own = widget.receipt.paymentMethod ?? '';
  late String _method = _own;
  late final List<String> _methods = [
    ...kPaymentMethods,
    if (!kPaymentMethods.contains(_own)) _own,
  ];
  late DateTime _paidAt =
      widget.receipt.paidAt ?? widget.receipt.createdAt ?? DateTime.now();
  ReceiptFacts? _facts;
  String? _error;
  bool _busy = false;

  /// The change went to Approvals: Save stays off, or a second press would
  /// send a second request.
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    widget.load().then((f) {
      if (!mounted) return;
      setState(() {
        _facts = f;
        _amount.text = '${f.amountPkr}';
      });
    }).catchError((Object e) {
      // In the operator's words, never the database's own text.
      if (mounted) setState(() => _error = _words(e));
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final f = _facts;
    if (f == null) return;
    final amount = parseAmount(_amount.text) ?? 0;
    final problem = receiptEditError(
        amountPkr: amount,
        oldAmountPkr: f.amountPkr,
        totalPkr: f.totalPkr,
        paidPkr: f.paidPkr);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    // The paper of the payment says the whole amount, and this receipt is one
    // part of it: the whole typed here puts the other parts in the bank again.
    final rest = widget.others.fold<num>(0, (s, r) => s + r.paidPkr);
    if (rest > 0 && amount > f.amountPkr && amount >= f.amountPkr + rest) {
      final sure = await confirmDialog(context,
          title: 'Save ${rs(amount)} on this part?',
          message: 'The whole payment was ${rs(f.amountPkr + rest)}. '
              '${rs(rest)} of it is ${partsStandText(widget.others)} already, '
              'so this part is ${rs(f.amountPkr)}. Saved with ${rs(amount)}, '
              '${rs(amount - f.amountPkr)} more is booked as received.',
          confirmLabel: 'Save ${rs(amount)}',
          cancelLabel: 'Go back',
          maxWidth: 460);
      if (!sure || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save(
          amountPkr: amount,
          method: _method,
          paidAt: _paidAt,
          reference: _reference.text.trim());
      if (!mounted) return;
      Navigator.pop(context, true);
      showRootSnack('${widget.receipt.number} corrected. The ledger '
          '${f.totalPkr == null ? 'follows' : 'and the invoice follow'}.');
    } on SentForApproval catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _sent = true;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _words(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _facts;
    return AlertDialog(
      title: Text('Edit receipt ${widget.receipt.number}'),
      content: SingleChildScrollView(child: SizedBox(
        width: 420,
        child: f == null && _error == null
            ? const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()))
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (f != null) ...[
                    ReadFirst(
                        partOfPaymentText(widget.receipt, widget.others,
                            then: ' and is not changed here'),
                        key: const ValueKey('receipt-edit-part-of')),
                    Text(
                        f.totalPkr == null || f.paidPkr == null
                            ? 'Money on account of '
                                '${widget.receipt.customerName}, on no '
                                'invoice.'
                            : 'Invoice total ${formatPkr(f.totalPkr!)} · '
                                'received so far ${formatPkr(f.paidPkr!)}',
                        style: AppType.bodySmall(color: cc.textSecondary)),
                    const SizedBox(height: AppSpace.md),
                    TextField(
                      key: const ValueKey('receipt-edit-amount'),
                      controller: _amount,
                      enabled: f.fixed == null,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))
                      ],
                      decoration: InputDecoration(
                          labelText: widget.others.isEmpty
                              ? 'Amount received (PKR)'
                              : widget.receipt.moneyOnAccount
                                  ? 'Amount on account (PKR)'
                                  : 'Amount on this invoice (PKR)'),
                    ),
                    if (f.fixed != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpace.sm),
                        child: Text(f.fixed!,
                            key: const ValueKey('receipt-edit-fixed'),
                            style:
                                AppType.bodySmall(color: cc.textSecondary)),
                      ),
                    const SizedBox(height: AppSpace.md),
                    DropdownButtonFormField<String>(
                      key: const ValueKey('receipt-edit-method'),
                      initialValue: _method,
                      decoration: const InputDecoration(
                          labelText: 'Payment method'),
                      items: [
                        for (final m in _methods)
                          DropdownMenuItem(
                              value: m,
                              child: Text(m.isEmpty ? 'Not recorded' : m)),
                      ],
                      onChanged: (v) =>
                          setState(() => _method = v ?? _method),
                    ),
                    const SizedBox(height: AppSpace.md),
                    OutlinedButton.icon(
                      key: const ValueKey('receipt-edit-date'),
                      icon: const Icon(Icons.event_outlined, size: 16),
                      label: Text(
                          'Paid on ${DateFormat('d MMM yyyy').format(_paidAt)}'),
                      onPressed: () async {
                        final d = await showDatePicker(
                            context: context,
                            initialDate: _paidAt,
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now()
                                .add(const Duration(days: 1)));
                        if (d != null) setState(() => _paidAt = d);
                      },
                    ),
                    const SizedBox(height: AppSpace.md),
                    TextField(
                      key: const ValueKey('receipt-edit-reference'),
                      controller: _reference,
                      decoration: const InputDecoration(
                          labelText: 'Reference',
                          hintText: 'Bank reference or cheque number'),
                    ),
                  ],
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.md),
                      child: Text(_error!,
                          key: const ValueKey('receipt-edit-error'),
                          style: AppType.bodySmall(color: cc.error)),
                    ),
                ],
              ),
      )),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            key: const ValueKey('receipt-edit-save'),
            onPressed: _busy || _sent || f == null ? null : _save,
            child: Text(_busy
                ? 'Saving…'
                : _sent
                    ? 'Sent for approval'
                    : 'Save')),
      ],
    );
  }
}
