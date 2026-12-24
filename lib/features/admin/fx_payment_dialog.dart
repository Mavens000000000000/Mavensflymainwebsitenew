/// A payment received on an invoice issued in SAR or USD: the amount
/// in that currency, today's rate, and what the difference from the
/// invoice's rate comes to before anything is posted.
library;

import 'dart:math' show Random;

import '../../core/utils/format.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/finance_providers.dart' show kBankId, kCashId;
import 'widgets/entry_shell.dart' show CashAccountField;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/fx_api.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart' show finPermsProvider;
import 'posted_card.dart' show PostedEntry, PostedPlace, postedPayment;
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/fx_convert.dart';
import 'widgets/unsaved_work.dart' show TypedWindow;

final _n = MoneyFormat();

/// Receives a payment on [doc]. What was posted is said on a card, which this
/// waits for; a window that has to close first takes it with [onPosted] and
/// shows it itself.
Future<void> showForeignPayment(BuildContext context, InvoiceDoc doc,
    {void Function(PostedEntry posted)? onPosted}) async {
  final place = PostedPlace.of(context);
  final posted = await showDialog<PostedEntry>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ForeignPayment(doc),
  );
  if (posted == null) return;
  onPosted == null ? await place.show(posted) : onPosted(posted);
}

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

  /// The rupee side, kept in step both ways with the foreign
  /// amount: PKR typed + rate typed fills the foreign amount
  /// automatic, foreign typed fills the rupees.
  final _pkr = TextEditingController();
  String _lastEdited = 'fx';
  bool _reasonDemanded = false;

  void _syncFromFx() {
    final pkr = fxToPkr(parseMoneyInput(_amount.text).value, _today);
    if (pkr != null) _pkr.text = '$pkr';
  }

  void _syncFromPkr() {
    final fx = fxFromPkr(parseAmount(_pkr.text), _today);
    if (fx != null) _amount.text = fxAmountText(fx);
  }

  void _syncFx() => _lastEdited == 'pkr' ? _syncFromPkr() : _syncFromFx();

  /// One press of Post payment, as the server knows it. The same payment
  /// pressed again after a lost answer sends the same key, and the server
  /// answers with the receipt it posted the first time instead of posting
  /// a second one. The window closes once it has posted, so another payment
  /// of the same amount is a new press.
  final _series = '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${Random().nextInt(1 << 30).toRadixString(36)}';
  String _pressKey(num units) => [
        _series,
        '$units',
        _method,
        _accountId,
        _rate.text.trim(),
        _day,
      ].join('|');
  String _method = 'Bank Transfer';
  String _accountId = kBankId;
  DateTime _paidOn = DateTime.now();
  FxStamp? _stamp;
  bool _busy = false;
  String? _error;

  /// The last press never got its answer: the money may be posted.
  bool _unanswered = false;

  /// Something is typed that closing would throw away. The rupees follow the
  /// amount, and the amount the rupees.
  bool get _typed =>
      _amount.text != '${widget.doc.balanceFx}' ||
      _rate.text.trim().isNotEmpty ||
      _reason.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadRate(first: true);
  }

  /// The day the money came in, as the server posts it.
  String get _day => _paidOn.toIso8601String().substring(0, 10);

  bool get _isToday => _day == DateTime.now().toIso8601String().substring(0, 10);

  /// "today", or "on 14 Dec 2026", after "Worth Rs ...".
  String get _dayWordsOn => _isToday ? 'today' : 'on $_dayWords';

  /// "today", or "14 Dec 2026" for money received on another day.
  String get _dayWords => _isToday ? 'today' : DateFormat('d MMM y').format(_paidOn);

  /// The rate of the day received: the server settles at it, so the
  /// preview of the exchange difference uses it too (audit INV-6).
  void _loadRate({bool first = false}) {
    final day = _day;
    _stamp = null;
    _error = null;
    if (!first) setState(() {});
    ref
        .read(fxApiProvider)
        .rate(widget.doc.currency, date: day)
        .then((s) {
          if (mounted && _day == day) {
            setState(() {
              _stamp = s;
              _syncFx();
            });
          }
        })
        .catchError((_) {
          if (mounted && _day == day) {
            setState(() => _error = 'Could not get the rate for $_dayWords. '
                'Try again.');
          }
        });
  }

  @override
  void dispose() {
    _amount.dispose();
    _rate.dispose();
    _reason.dispose();
    _pkr.dispose();
    super.dispose();
  }

  /// The rate the money is valued at: the one typed (0 while it cannot
  /// be read: "77,5" is refused, not read as 775), else the day's.
  double get _today {
    if (_rate.text.trim().isNotEmpty) return parseRateInput(_rate.text).value ?? 0;
    return _stamp == null || _stamp!.missing ? 0 : _stamp!.value;
  }

  Future<void> _post() async {
    final units = parseMoneyInput(_amount.text).value ?? 0;
    final cur = widget.doc.currency;
    if (units <= 0) {
      setState(() => _error = 'Write the $cur received.');
      return;
    }
    final typedProblem = parseRateInput(_rate.text).error;
    if (typedProblem != null) {
      setState(() => _error = typedProblem);
      return;
    }
    if (_today <= 0) {
      setState(
        () => _error =
            'There is no $cur rate for $_dayWords. Ask the accounts manager '
            'or the CEO to add it in Daily ROE Management.',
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
            date: _day,
            pressKey: _pressKey(units),
          );
      // Posted, or answered with the receipt of this very press.
      if (!mounted) return;
      Navigator.pop(context, _postedAs(m, units));
      return;
    } on FxFailure catch (e) {
      setState(() {
        _error = e.message;
        _unanswered = e.unanswered;
        if (e.message.contains('why the rate')) _reasonDemanded = true;
      });
    }
    if (mounted) setState(() => _busy = false);
  }

  /// What the server answered, for the card. The receipt is as it wrote it,
  /// until the list has it.
  PostedEntry _postedAs(Map<String, dynamic> m, num units) {
    final doc = widget.doc;
    final cur = doc.currency;
    final diff = (m['differencePkr'] as num?) ?? 0;
    final left = (m['remainingFx'] as num?) ?? 0;
    final book =
        (m['bookPkr'] as num?) ?? money2(units * doc.fxRateValue);
    final by = ref.read(finPermsProvider).email;
    final receipt = InvoiceDoc(
      number: '${m['receipt'] ?? ''}',
      kind: 'receipt',
      partyType: doc.partyType,
      agentId: doc.agentId,
      customerName: doc.customerName,
      agencyName: doc.agencyName,
      phone: doc.phone,
      email: doc.email,
      dept: doc.dept,
      serviceCategory: doc.serviceCategory,
      items: [
        InvoiceItem(
          title: 'Payment against ${doc.number}: $cur ${_n.format(units)}, '
              'cleared at the invoice rate of 1 $cur = PKR ${doc.fxRate}',
          unitPkr: book,
        ),
      ],
      paidPkr: book,
      status: 'paid',
      createdBy: by,
      createdAt: _paidOn,
      paidAt: _paidOn,
      paymentMethod: _method,
      relatedNumber: doc.number,
      currency: cur,
      fxRate: doc.fxRate,
      totalFx: units,
      rateSource: 'invoice',
    );
    return postedPayment(
      [receipt],
      number: receipt.number,
      by: by,
      // The server posts it as one that counts.
      approved: true,
      accountId: _accountId,
      from: (id: doc.agentId, name: doc.customerName),
      says: [
        'Receipt ${m['receipt']} is posted: $cur '
            '${_n.format(units)} at ${m['rate']} = Rs '
            '${_n.format((m['actualPkr'] as num?) ?? 0)}.'
            '${diff == 0 ? '' : ' Exchange ${diff > 0 ? 'gain' : 'loss'} of '
                  'Rs ${_n.format(diff.abs())} is posted.'}'
            '${left > 0 ? ' $cur ${_n.format(left)} is still owed.' : ' The invoice is paid.'}',
      ],
      saysKey: const ValueKey('fx-payment-done'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc;
    final cur = doc.currency;
    final units = parseMoneyInput(_amount.text).value ?? 0;
    final book = money2(units * doc.fxRateValue);
    final actual = money2(units * _today);
    final diff = actual - book;
    return TypedWindow(
      typed: () => _typed,
      busy: _busy,
      what: 'payment',
      unanswered: _unanswered,
      child: AlertDialog(
      key: const ValueKey('fx-payment-dialog'),
      title: Text('Receive payment in $cur'),
      content: SingleChildScrollView(child: SizedBox(
        width: dialogWidth(context, 460),
        child: Column(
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
                    onChanged: (_) => setState(() {
                      _lastEdited = 'fx';
                      _syncFromFx();
                    }),
                    decoration: InputDecoration(
                      labelText: 'Amount received ($cur) *',
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  TextField(
                    key: const ValueKey('fx-payment-amount-pkr'),
                    controller: _pkr,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {
                      _lastEdited = 'pkr';
                      _syncFromPkr();
                    }),
                    decoration: InputDecoration(
                      labelText: 'Amount (PKR)',
                      prefixText: 'Rs  ',
                      helperText: 'Type rupees and the rate — the '
                          '$cur amount fills in automatic.',
                    ),
                  ),
                  const SizedBox(height: AppSpace.smd),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: EntryDateButton(
                      key: const ValueKey('fx-payment-date'),
                      label: 'Date received',
                      value: _paidOn,
                      onPicked: (d) {
                        setState(() => _paidOn = d);
                        _loadRate();
                      },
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
                        ? 'Getting the rate for $_dayWords…'
                        : _stamp!.missing
                        ? 'There is no $cur rate for $_dayWords.'
                        : _isToday
                        ? 'Today\'s rate: 1 $cur = PKR ${_stamp!.rate}'
                        : 'Rate on $_dayWords: 1 $cur = PKR ${_stamp!.rate}',
                    key: const ValueKey('fx-payment-rate'),
                    style: AppType.bodySmall(
                      color: _stamp != null && _stamp!.missing
                          ? cc.error
                          : cc.textSecondary,
                    ),
                  ),
                  if ((_stamp?.canOverride ?? false) || _stamp == null) ...[
                    const SizedBox(height: AppSpace.sm),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _rate,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(_syncFx),
                            decoration: InputDecoration(
                              labelText: 'Different rate (optional)',
                              errorText: parseRateInput(_rate.text).error,
                              errorMaxLines: 3,
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: TextField(
                            controller: _reason,
                            decoration: InputDecoration(
                              labelText: _reasonDemanded
                                  ? 'Reason for the rate *'
                                  : 'Reason for the rate',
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
                      'Worth Rs ${_n.format(actual)} $_dayWordsOn; billed at Rs '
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
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.maybePop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('fx-payment-post'),
          onPressed: _busy || _stamp == null ? null : _post,
          child: Text(_busy ? 'Posting…' : 'Post payment'),
        ),
      ],
      ),
    );
  }
}
