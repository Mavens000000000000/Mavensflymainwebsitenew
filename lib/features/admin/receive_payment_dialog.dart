/// Receive a payment against one invoice: how much, into which cash
/// or bank account, how it came, its reference number and its date.
/// The caller posts it, through [PostInvoicePayment], while the form is
/// still open: a posting that is refused or fails keeps the form, with
/// everything typed, and says why in the form's own message line.
///
/// It posts no more than the invoice owes. When more came in, it offers the
/// window for a whole payment ([showCombinedReceipt]), filled in: the rest
/// stays on the account there.
library;

import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/fx_api.dart';
import '../../data/invoice_payment.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart' show FinAccount, VoucherType;
import '../../data/document_vault.dart';
import 'admin_invoices.dart' show attachReceiptFiles;
import 'admin_providers.dart' show invoicesProvider;
import 'combined_receipt_dialog.dart'
    show newPaymentNumber, showCombinedReceipt;
import 'documents/document_widgets.dart';
import 'posted_card.dart' show PostedEntry, PostedPlace;
import 'widgets/admin_ui.dart' show connectionFailed, failureText, rs;
import 'widgets/entry_shell.dart';
import 'widgets/unsaved_work.dart' show TypedWindow;

typedef InvoicePayment = ({
  num amountPkr,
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

  /// The currency the money came in, the amount in it and the rate.
  /// PKR, 0 and 0 for a rupee payment.
  String currency,
  num amountFx,
  double fxRate,
});

/// Posts one payment while the form that took it is still open, against
/// [invoice] as the form knows it: as opened, or, after a refusal, as the
/// list has it by then. What it throws keeps the form, with everything
/// typed: a refusal in words (a [StateError]) is said as it is, anything
/// else as "Payment not recorded." with the plain words for it
/// ([failureText]). The form used to close before the posting, and a
/// refusal left the clerk with a bare window and nothing of what was
/// typed.
typedef PostInvoicePayment = Future<void> Function(
    InvoicePayment payment, InvoiceDoc invoice);

/// Asks for a payment on [doc]. With [post], the form posts it before it
/// closes and answers the payment only once it is posted; without, it
/// answers what was typed and the caller posts.
///
/// A payment that came back although [post] never ran was posted by the
/// window for a whole payment, with its files. Its card is shown here, or by
/// whoever asked with [onWholePayment], who has windows to close first.
Future<InvoicePayment?> askInvoicePayment(BuildContext context, InvoiceDoc doc,
    {PostInvoicePayment? post,
    void Function(PostedEntry posted)? onWholePayment}) async {
  final place = PostedPlace.of(context);
  PostedEntry? whole;
  final payment = await showDialog<InvoicePayment>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ReceivePaymentForm(
          invoice: doc, post: post, onWholePayment: (posted) => whole = posted));
  if (whole case final posted?) {
    onWholePayment == null
        ? unawaited(place.show(posted))
        : onWholePayment(posted);
  }
  return payment;
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

class ReceivePaymentForm extends ConsumerStatefulWidget {
  const ReceivePaymentForm(
      {super.key, required this.invoice, this.post, this.onWholePayment});
  final InvoiceDoc invoice;

  /// Posts the payment before the form closes; see [PostInvoicePayment].
  final PostInvoicePayment? post;

  /// Told what the window for a whole payment posted, before the form closes.
  final void Function(PostedEntry posted)? onWholePayment;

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

  /// The invoice as the form knows it: as opened, and after a refused
  /// posting as it stands by then (see [_invoiceNow]).
  late InvoiceDoc _doc = widget.invoice;

  /// True from Record payment until the posting answers: the buttons are
  /// off, so a second press cannot post twice.
  bool _posting = false;

  /// True from Post the rest on account until its window has closed.
  bool _handing = false;

  /// A press of this form ended without an answer: what is typed may be on the
  /// invoice already, and is sent again as it was.
  bool _unanswered = false;

  /// The receipt that was named as this very payment ([_there]), so that it is
  /// asked about once.
  String _named = '';

  /// The number the payment has in that window, the same each time it is
  /// opened: a posting whose answer was lost is found by it, not repeated.
  String _handedNumber = '';

  // Paid in SAR, USD or another currency: the amount is typed in it
  // and posted in rupees at the daily rate of the payment date.
  String _currency = 'PKR';
  FxStamp? _stamp;
  final _rate = TextEditingController();
  final _rateReason = TextEditingController();

  /// The rupee side of a foreign payment, kept in step both ways:
  /// PKR typed + rate typed fills the foreign amount automatic,
  /// foreign typed fills the rupees. [_lastEdited] is the side the
  /// operator typed in last; a rate change moves the other side.
  final _pkr = TextEditingController();
  String _lastEdited = 'fx';
  bool _reasonDemanded = false;

  void _syncFromFx() {
    final pkr = fxToPkr(_units, _rateNow);
    if (pkr != null) _pkr.text = '$pkr';
  }

  void _syncFromPkr() {
    final fx = fxFromPkr(parseAmount(_pkr.text), _rateNow);
    if (fx != null) _amount.text = fxAmountText(fx);
  }

  void _syncFx() => _lastEdited == 'pkr' ? _syncFromPkr() : _syncFromFx();

  bool get _needsReason =>
      _reasonDemanded ||
      fxRateNeedsReason(
        rate: double.tryParse(_rate.text.trim()),
        stampLoaded: _stamp != null,
        stampMissing: _stamp?.missing ?? false,
        stampValue: _stamp?.value ?? 0,
      );
  bool get _foreign => _currency != 'PKR';
  num get _units =>
      parseAmount(_amount.text) ?? 0;
  double get _rateNow {
    final typed = double.tryParse(_rate.text.trim());
    if (typed != null && typed > 0) return typed;
    return _stamp?.value ?? 0;
  }

  /// The rupees were typed, or taken with Full: they are what came in.
  bool get _rupeesLead => _foreign && _lastEdited == 'pkr';

  /// What is posted, in rupees. Rupees typed are posted as typed, never
  /// worked out again from the rounded riyals beside them.
  num get _typed => !_foreign
      ? _units
      : _rupeesLead
          ? money2(parseAmount(_pkr.text) ?? 0)
          : money2(_units * _rateNow);

  /// The foreign amount kept beside them. The books take the two only
  /// when they agree within a rupee: at a high rate two decimals are
  /// worth more than that, so more of them are kept.
  num get _unitsKept {
    if (!_foreign) return 0;
    if (!_rupeesLead || (_units * _rateNow - _typed).abs() < 0.9) {
      return _units;
    }
    return (_typed / _rateNow * 10000).round() / 10000;
  }
  String get _day => _paidAt.toIso8601String().substring(0, 10);

  Future<void> _loadRate() async {
    final c = _currency;
    final day = _day;
    if (c == 'PKR') return setState(() => _stamp = null);
    FxStamp? got;
    try {
      got = await ref.read(fxApiProvider).rate(c, date: day);
    } catch (_) {}
    if (!mounted || c != _currency || day != _day) return;
    setState(() {
      _stamp = got;
      _syncFx();
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _payer.dispose();
    _remarks.dispose();
    _rate.dispose();
    _rateReason.dispose();
    _pkr.dispose();
    super.dispose();
  }

  FinAccount? get _account =>
      (ref.read(finAccountsProvider).value ?? const <FinAccount>[])
          .where((a) => a.id == _accountId)
          .firstOrNull;

  /// Why the invoice cannot take what is typed, or null.
  String? get _amountRefusal {
    final refusal = paymentAmountError(
      amountPkr: _typed,
      totalPkr: _doc.totalPkr,
      paidPkr: _doc.paidPkr,
      status: _doc.status,
    );
    if (refusal == null || widget.post == null) return refusal;
    if (_there case final there?) {
      return alreadyOnInvoiceText(there,
          way: 'If more came in, post it with Receive payment in Invoices & '
              'Receipts.');
    }
    return _restCanStay ? _restText : refusal;
  }

  /// More came in than the invoice owes. The invoice still takes none of it;
  /// what it does not take can stay on the account. A SAR or USD invoice is
  /// not paid with rupees shared out.
  bool get _restCanStay =>
      widget.post != null &&
      !_doc.isForeign &&
      _doc.status != 'cancelled' &&
      _typed > 0 &&
      _typed > _doc.balancePkr &&
      _there == null;

  /// Said with the way beside it, and never "reduce the payment": the rest of
  /// the money came in as well, and belongs in the books.
  String get _restText => _doc.balancePkr > 0
      ? '${rs(_typed)} is more than this invoice still owes '
          '(${rs(_doc.balancePkr)}). Nothing was posted. The rest can stay on '
          'the account.'
      : 'Nothing is outstanding on this invoice. Nothing was posted. '
          '${rs(_typed)} can stay on the account.';

  /// Whether the refusal on show is that one.
  bool get _moreThanOwed => _error.isNotEmpty && _restCanStay && _error == _restText;

  /// The receipt of what is typed, when one stands on this invoice already:
  /// the same amount and reference, or for cash the same amount and day. After
  /// an answer that never came it is this very payment, and nothing of it is
  /// left to post.
  InvoiceDoc? get _there {
    final container = ProviderScope.containerOf(context, listen: false);
    final voided = {
      if (container.exists(finTxnsProvider))
        for (final t in container.read(finTxnsProvider).value ?? const [])
          if (t.voided && t.voucher == VoucherType.receipt) t.refNo,
    };
    return receiptsLike([
      for (final r in _papers)
        if (r.kind == 'receipt' &&
            r.status != 'cancelled' &&
            !r.moneyOnAccount &&
            r.relatedNumber == _doc.number &&
            r.paidPkr == _typed &&
            !voided.contains(r.number))
          r,
    ], reference: _reference.text, method: _method, paidAt: _paidAt)
        .firstOrNull;
  }

  /// What is typed, as one payment.
  InvoicePayment get _payment => (
        amountPkr: _typed,
        method: _method,
        paidAt: _paidAt,
        reference: _reference.text.trim(),
        accountId: _accountId,
        accountName: _account?.name ?? '',
        payerName: _payer.text.trim(),
        remarks: _remarks.text.trim(),
        attachments: List.of(_attachments),
        currency: _currency,
        amountFx: _unitsKept,
        fxRate: _foreign ? _rateNow : 0,
      );

  /// A rate other than the day's is the server's to allow: it needs the right
  /// and a reason, and is kept on record. False when it said no, in the form.
  Future<bool> _rateAllowed() async {
    if (!_foreign || _rateNow == (_stamp?.value ?? 0)) return true;
    try {
      await ref.read(fxApiProvider).apply(_currency,
          date: _day,
          rate: _rate.text.trim(),
          reason: _rateReason.text.trim(),
          document: 'Payment on ${_doc.number}');
      return true;
    } on FxFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          if (e.message.contains('why the rate')) {
            _reasonDemanded = true;
          }
        });
      }
      return false;
    }
  }

  /// More came in than the invoice owes: the window for a whole payment, with
  /// this invoice ticked and everything typed. It posts, this does not.
  /// Closed without posting, the form is there as it was; with something
  /// posted, the form closes too, or its amount could be posted once more.
  Future<void> _postRestOnAccount() async {
    if (_handing) return;
    setState(() => _handing = true);
    final payment = _payment;
    final allowed = await _rateAllowed();
    if (!mounted) return;
    PostedEntry? posted;
    final receipts = !allowed
        ? const <InvoiceDoc>[]
        : await showCombinedReceipt(context,
            startWith: _doc,
            typed: payment,
            number: _handedNumber = _handedNumber.isEmpty
                ? newPaymentNumber()
                : _handedNumber,
            onPosted: (entry) => posted = entry);
    if (!mounted) return;
    if (receipts.isEmpty) return setState(() => _handing = false);
    // It is posted: whatever becomes of its files, the form closes.
    try {
      if (payment.attachments.isNotEmpty) {
        final receipt = receipts
                .where((r) => r.relatedNumber == _doc.number)
                .firstOrNull ??
            receipts.first;
        final said = await attachReceiptFiles(
            context,
            ref.read(documentVaultProvider),
            payment.attachments,
            receipt,
            _doc);
        posted = posted?.saying('Receipt ${receipt.number}: $said');
      }
    } finally {
      if (posted case final entry?) widget.onWholePayment?.call(entry);
      if (mounted) Navigator.pop<InvoicePayment>(context, payment);
    }
  }

  Future<void> _submit() async {
    final refusal = _units <= 0
        ? 'Write the amount received.'
        : _foreign && _rateNow <= 0
            ? 'There is no $_currency rate for $_day. Add it in Daily '
                'ROE Management first.'
            : _amountRefusal;
    final problem = refusal ??
        (_account == null
            ? 'Choose the cash or bank account the money went into.'
            : _method != 'Cash' && _reference.text.trim().isEmpty
                ? 'Write the reference number: the bank reference, '
                    'transaction ID or cheque number.'
                : null);
    if (problem != null) return setState(() => _error = problem);
    final post = widget.post;
    // The same money is on the invoice already: this form was opened again
    // after one that never got its answer. It is said once; pressed again, it
    // is more money, which only the clerk can know.
    final there = post == null || _unanswered ? null : _there;
    if (there != null && there.number != _named) {
      return setState(() {
        _named = there.number;
        _error = alreadyOnInvoiceText(there,
            way: 'If more came in, press Record payment once more.');
      });
    }
    if (!await _rateAllowed() || !mounted) return;
    final payment = _payment;
    if (post == null) return Navigator.pop<InvoicePayment>(context, payment);
    setState(() {
      _posting = true;
      _error = '';
    });
    try {
      await post(payment, _doc);
    } catch (e) {
      if (!mounted) return;
      // Refused or failed: the form stays, with everything typed, and the
      // reason stands in its message line. Refused, the figures follow the
      // invoice as it stands now, and what is typed is judged against them.
      //
      // Failed, they stay as they were: the money may have landed and only
      // the answer was lost. Sent again as it was, the books find their own
      // receipt; judged against the new figures it is another payment, and
      // was posted a second time.
      setState(() {
        _posting = false;
        _error = e is StateError
            ? e.message
            : connectionFailed(e)
                ? 'The connection failed, so it is not known whether '
                    '${rs(payment.amountPkr)} was recorded. Press Record '
                    'payment again: what is recorded is not recorded twice.'
                : 'Payment not recorded. ${failureText(e)}';
        _unanswered = connectionFailed(e);
        if (e is StateError) {
          _named = _there?.number ?? _named;
          _doc = _invoiceNow() ?? _doc;
        }
      });
      return;
    }
    if (!mounted) return;
    Navigator.pop<InvoicePayment>(context, payment);
  }

  /// The papers of the list; none when it is not loaded.
  List<InvoiceDoc> get _papers {
    try {
      return ref.read(invoicesProvider).value ?? const [];
    } catch (_) {
      return const [];
    }
  }

  /// Something is typed or picked that closing would throw away.
  bool get _somethingTyped =>
      _attachments.isNotEmpty ||
      [_amount, _reference, _payer, _remarks, _pkr, _rate, _rateReason]
          .any((c) => c.text.trim().isNotEmpty);

  /// The invoice as the list has it now, or null when the list cannot
  /// say (not loaded, or the invoice is gone).
  InvoiceDoc? _invoiceNow() =>
      _papers.where((i) => i.id == _doc.id).firstOrNull;

  Widget _figure(String label, num pkr, {Color? color}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 11.5)),
          const SizedBox(height: 2),
          Text(rs(pkr),
              style: AppType.body(color: color).copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final due = _doc.balancePkr;
    final after = due - _typed;
    return TypedWindow(
        typed: () => _somethingTyped,
        busy: _posting,
        what: 'payment',
        unanswered: _unanswered,
        child: EntryDialogShell(
      icon: Icons.payments_outlined,
      title: 'Receive payment',
      subtitle: '${_doc.customerName}  ·  ${_doc.number}',
      maxWidth: 600,
      canClose: !_posting,
      error: _error,
      errorAction: _moreThanOwed
          ? OutlinedButton.icon(
              key: const ValueKey('receive-rest-on-account'),
              onPressed: _handing ? null : _postRestOnAccount,
              icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
              label: const Text('Post the rest on account'),
            )
          : null,
      info: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Balance after this payment',
              style: AppType.bodySmall(color: cc.textSecondary)),
          Text(_typed > 0 && after >= 0 ? rs(after) : 'Rs —',
              key: const ValueKey('receive-balance-after'),
              style: AppType.body().copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
      actions: [
        TextButton(
            onPressed: _posting ? null : () => Navigator.maybePop(context),
            child: const Text('Cancel')),
        FilledButton.icon(
          key: const ValueKey('receive-save'),
          onPressed: _posting ? null : _submit,
          icon: const Icon(Icons.check, size: 18),
          label: Text(_posting ? 'Recording…' : 'Record payment'),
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
                      constraints: const BoxConstraints(minHeight: 48),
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
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
                    ],
                    onChanged: (_) => setState(() {
                      _error = '';
                      _lastEdited = 'fx';
                      if (_foreign) _syncFromFx();
                    }),
                    style: AppType.body().copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()]),
                    decoration: InputDecoration(
                      labelText: 'Amount received *',
                      prefixText: '${_foreign ? _currency : 'Rs'}  ',
                      helperText: _foreign && _units > 0 && _rateNow > 0
                          ? '= ${rs(_typed)} at 1 $_currency = '
                              'Rs $_rateNow'
                          : null,
                      suffixIcon: TextButton(
                        key: const ValueKey('receive-full'),
                        onPressed: () => setState(() {
                          if (_foreign) {
                            _pkr.text = money(due);
                            _lastEdited = 'pkr';
                            _syncFromPkr();
                          } else {
                            _amount.text = money(due);
                          }
                          _error = '';
                        }),
                        child: const Text('Full'),
                      ),
                    ),
                  )),
                  if (_foreign)
                    cell(TextField(
                      key: const ValueKey('receive-amount-pkr'),
                      controller: _pkr,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]')),
                      ],
                      onChanged: (_) => setState(() {
                        _error = '';
                        _lastEdited = 'pkr';
                        _syncFromPkr();
                      }),
                      decoration: InputDecoration(
                        labelText: 'Amount (PKR)',
                        prefixText: 'Rs  ',
                        helperText: 'Type rupees and the rate — the '
                            '$_currency amount fills in automatic.',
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
                      if (d != null) {
                        setState(() => _paidAt = d);
                        _loadRate();
                      }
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
                  cell(DropdownButtonFormField<String>(
                    key: const ValueKey('receive-currency'),
                    initialValue: _currency,
                    decoration:
                        const InputDecoration(labelText: 'Paid in'),
                    items: [
                      for (final c in {
                        'PKR',
                        'SAR',
                        'USD',
                        'AED',
                        for (final x
                            in ref.watch(fxCurrenciesProvider).value ??
                                const <FxCurrency>[])
                          if (x.active) x.code,
                      })
                        DropdownMenuItem(value: c, child: Text(c)),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _currency = v ?? 'PKR';
                        _stamp = null;
                        _rate.clear();
                        _amount.clear();
                        _pkr.clear();
                        _reasonDemanded = false;
                        _error = '';
                      });
                      _loadRate();
                    },
                  )),
                  if (_foreign)
                    SizedBox(
                      width: inner,
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                _stamp == null
                                    ? 'Getting the $_currency rate for $_day…'
                                    : _stamp!.missing
                                        ? 'There is no $_currency rate for '
                                            '$_day in Daily ROE Management.'
                                        : 'Daily rate for $_day: 1 $_currency '
                                            '= PKR ${_stamp!.rate}. The '
                                            'receipt keeps $_currency and this '
                                            'rate; the account is credited in '
                                            'rupees.',
                                key: const ValueKey('receive-fx-note'),
                                style: AppType.bodySmall(
                                    color: _stamp != null && _stamp!.missing
                                        ? cc.error
                                        : cc.textSecondary)),
                            if ((_stamp?.canOverride ?? false) ||
                                _stamp == null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Row(children: [
                                  Expanded(
                                    child: TextField(
                                        key: const ValueKey('receive-fx-rate'),
                                        controller: _rate,
                                        keyboardType: TextInputType.number,
                                        onChanged: (_) => setState(_syncFx),
                                        decoration: const InputDecoration(
                                            labelText:
                                                'Rate (PKR per 1 unit)',
                                            isDense: true)),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                        controller: _rateReason,
                                        decoration: InputDecoration(
                                            labelText: _needsReason
                                                ? 'Reason for the rate *'
                                                : 'Reason for the rate',
                                            isDense: true)),
                                  ),
                                ]),
                              ),
                          ]),
                    ),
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
    ));
  }
}
