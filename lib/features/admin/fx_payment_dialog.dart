/// A payment received on an invoice issued in SAR or USD: the amount
/// in that currency, today's rate, and what the difference from the
/// invoice's rate comes to before anything is posted.
library;

import '../../core/utils/format.dart';
import 'package:flutter/material.dart';

import '../../data/finance_providers.dart' show kBankId, kCashId;
import 'widgets/entry_shell.dart' show CashAccountField;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/fx_api.dart';
import '../../data/models/cms_models.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/fx_convert.dart';

final _n = MoneyFormat();

/// True when a payment was posted.
Future<bool> showForeignPayment(BuildContext context, InvoiceDoc doc) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ForeignPayment(doc),
    ) ??
    false;

class _ForeignPayment extends ConsumerStatefulWidget {
  const _ForeignPayment(this.doc);
  final InvoiceDoc doc;
  @override
  ConsumerState<_ForeignPayment> createState() => _State();
}

class _State extends ConsumerState<_ForeignPayment> {
  late final _amount = TextEditingController(text: '${widget.doc.balanceFx}');
  final _rate = TextEditingController();
  final _reason = TextEditingController();
  String _method = 'Bank Transfer';
  String _accountId = kBankId;
  DateTime _paidOn = DateTime.now();
  FxStamp? _stamp;
  bool _busy = false;
  String? _error;
  String? _done;

  @override
  void initState() {
    super.initState();
    ref
        .read(fxApiProvider)
        .rate(widget.doc.currency)
        .then((s) {
          if (mounted) setState(() => _stamp = s);
        })
        .catchError((_) {
          if (mounted) {
            setState(() => _error = 'Could not get today\'s rate. Try again.');
          }
        });
  }

  @override
  void dispose() {
    _amount.dispose();
    _rate.dispose();
    _reason.dispose();
    super.dispose();
  }

  double get _today {
    final typed = parseDecimalInput(_rate.text);
    if (_rate.text.trim().isNotEmpty && typed.isValid) return typed.value ?? 0;
    return _stamp?.value ?? 0;
  }

  Future<void> _post() async {
    final units = parseMoneyInput(_amount.text).value ?? 0;
    final cur = widget.doc.currency;
    if (units <= 0) {
      setState(() => _error = 'Write the $cur received.');
      return;
    }
    if (_today <= 0) {
      setState(
        () => _error =
            'There is no $cur rate for today. Add it in '
            'Daily ROE Management first.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final m = await ref
          .read(fxApiProvider)
          .settle(
            widget.doc.id,
            receivedFx: units,
            method: _method,
            accountId: _accountId,
            rate: _rate.text.trim(),
            reason: _reason.text.trim(),
            date: _paidOn.toIso8601String().substring(0, 10),
          );
      final diff = (m['differencePkr'] as num?) ?? 0;
      final left = (m['remainingFx'] as num?) ?? 0;
      setState(
        () => _done =
            'Receipt ${m['receipt']} is posted: $cur '
            '${_n.format(units)} at ${m['rate']} = Rs '
            '${_n.format((m['actualPkr'] as num?) ?? 0)}.'
            '${diff == 0 ? '' : ' Exchange ${diff > 0 ? 'gain' : 'loss'} of '
                      'Rs ${_n.format(diff.abs())} is posted.'}'
            '${left > 0 ? ' $cur ${_n.format(left)} is still owed.' : ' The invoice is paid.'}',
      );
    } on FxFailure catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc;
    final cur = doc.currency;
    final units = parseMoneyInput(_amount.text).value ?? 0;
    final book = money2(units * doc.fxRateValue);
    final actual = money2(units * _today);
    final diff = actual - book;
    final done = _done;
    return AlertDialog(
      key: const ValueKey('fx-payment-dialog'),
      title: Text(done == null ? 'Receive payment in $cur' : 'Payment posted'),
      content: SingleChildScrollView(child: SizedBox(
        width: dialogWidth(context, 460),
        child: done != null
            ? Text(
                done,
                key: const ValueKey('fx-payment-done'),
                style: AppType.body(color: cc.textSecondary),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${doc.number}: $cur ${_n.format(doc.balanceFx)} is '
                    'owed, billed at 1 $cur = PKR ${doc.fxRate}.',
                    style: AppType.body(color: cc.textSecondary),
                  ),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    key: const ValueKey('fx-payment-amount'),
                    controller: _amount,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Amount received ($cur) *',
                    ),
                  ),
                  const SizedBox(height: AppSpace.smd),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: EntryDateButton(
                      key: const ValueKey('fx-payment-date'),
                      label: 'Date received',
                      value: _paidOn,
                      onPicked: (d) => setState(() => _paidOn = d),
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  DropdownButtonFormField<String>(
                    initialValue: _method,
                    decoration: const InputDecoration(labelText: 'Received by'),
                    items: const [
                      DropdownMenuItem(
                        value: 'Bank Transfer',
                        child: Text('Bank transfer'),
                      ),
                      DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                      DropdownMenuItem(value: 'Card', child: Text('Card')),
                    ],
                    onChanged: (v) => setState(() {
                      _method = v ?? 'Bank Transfer';
                      _accountId = _method == 'Cash' ? kCashId : kBankId;
                    }),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  CashAccountField(
                    value: _accountId,
                    label: 'Deposited in *',
                    onChanged: (id) => setState(() => _accountId = id),
                  ),
                  const SizedBox(height: AppSpace.smd),
                  Text(
                    _stamp == null
                        ? 'Getting today\'s rate…'
                        : _stamp!.missing
                        ? 'There is no $cur rate for today.'
                        : 'Today\'s rate: 1 $cur = PKR ${_stamp!.rate}',
                    key: const ValueKey('fx-payment-rate'),
                    style: AppType.bodySmall(
                      color: _stamp != null && _stamp!.missing
                          ? cc.error
                          : cc.textSecondary,
                    ),
                  ),
                  if (_stamp?.canOverride ?? false) ...[
                    const SizedBox(height: AppSpace.sm),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _rate,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Different rate (optional)',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: TextField(
                            controller: _reason,
                            decoration: const InputDecoration(
                              labelText: 'Reason for the rate',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (units > 0 && _today > 0) ...[
                    const SizedBox(height: AppSpace.smd),
                    Text(
                      'Worth Rs ${_n.format(actual)} today; billed at Rs '
                      '${_n.format(book)}. '
                      '${diff == 0 ? 'No exchange difference.' : 'Exchange ${diff > 0 ? 'gain' : 'loss'} of Rs ${_n.format(diff.abs())} will be posted.'}',
                      key: const ValueKey('fx-payment-preview'),
                      style: AppType.bodySmall().copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.sm),
                      child: Text(
                        _error!,
                        style: AppType.bodySmall(color: cc.error),
                      ),
                    ),
                ],
              ),
      )),
      actions: done != null
          ? [
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Done'),
              ),
            ]
          : [
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const ValueKey('fx-payment-post'),
                onPressed: _busy || _stamp == null ? null : _post,
                child: Text(_busy ? 'Posting…' : 'Post payment'),
              ),
            ],
    );
  }
}
