/// One invoice's transaction: status badges read from the records,
/// payments submitted by Sales and verified by Accounts, the vendor
/// postings and reconciliation. What each login sees is decided by the
/// server.
library;

import 'widgets/profit_gate.dart';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/export/csv_download_stub.dart'
    if (dart.library.js_interop) '../../core/utils/export/csv_download_web.dart';
import '../../core/utils/format.dart';
import '../../data/models/cms_models.dart';
import '../../data/payment_submissions.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';
import 'widgets/fx_convert.dart';

Future<void> showTransaction(BuildContext context, InvoiceDoc doc) =>
    showDialog<void>(
        context: context, builder: (_) => TransactionDialog(invoice: doc));

Future<void> showPaymentQueue(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const PaymentQueueDialog());

/// The colour of a badge, from what it says.
Color badgeColor(String label) => switch (label) {
      'Accounts posted' ||
      'Fully paid' ||
      'Cost posted' ||
      'Reconciled' ||
      'Verified' =>
        cc.success,
      'Verification pending' ||
      'Partially paid' ||
      'Pending' ||
      'Evidence requested' =>
        cc.warning,
      'Cancelled' || 'Exception found' || 'Rejected' => cc.error,
      'Invoice generated' => cc.info,
      _ => cc.textSecondary,
    };

/// The reference that ties a receipt voucher to its submission.
String submissionReference(PaymentSubmission p) =>
    '${p.id}${p.reference.isEmpty ? '' : ' ${p.reference}'}';

Future<({String name, String dataUri})?> pickReceipt() async {
  const group = XTypeGroup(
      label: 'PDF or picture', extensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp']);
  final file = await openFile(acceptedTypeGroups: [group]);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.length > 700 * 1024) {
    showRootSnack('The receipt is larger than 700 KB. Compress it and '
        'upload again.', error: true);
    return null;
  }
  final mime = switch (file.name.split('.').last.toLowerCase()) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };
  return (
    name: file.name,
    dataUri: 'data:$mime;base64,${base64.encode(bytes)}'
  );
}

/// What Accounts does with a submission; shared by the invoice's own
/// dialog and the queue.
mixin PaymentDeciding<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  PaymentApi get payApi => ref.read(paymentApiProvider);

  /// Says why something was not done where the person is looking: these
  /// screens are windows, so a bar at the bottom of the page lay behind
  /// them, unseen on a phone.
  Future<void> _refused(String words) =>
      showFailure(mounted ? context : null, words);

  Future<void> openReceipt(PaymentSubmission p) async {
    try {
      final got = await payApi.receipt(p.id);
      final bytes =
          base64.decode(got.dataUri.substring(got.dataUri.indexOf(',') + 1));
      await downloadBytesFile(got.name, bytes, got.mime);
    } on PaymentFailure catch (e) {
      await _refused(e.message);
    } catch (_) {
      await _refused('The receipt could not be opened.');
    }
  }

  /// Verifies [p]: asks the server, posts the receipt through the
  /// ledger path when it is not there yet, then asks again. A payment
  /// posted on an earlier attempt is found by its number, not posted
  /// twice.
  Future<bool> verify(PaymentSubmission p, InvoiceDoc? invoice) async {
    try {
      var r = await payApi.decide(p.id, 'verify');
      if (r.verified) return true;
      if (invoice == null) {
        await _refused('Open the invoice ${p.invoice} to verify this payment.');
        return false;
      }
      // The amount cannot be changed here, so a payment above what the
      // invoice still owes has one way: a new submission.
      if (p.amountPkr > invoice.balancePkr) {
        await _refused(verifyTooMuchText(p.amountPkr, invoice));
        return false;
      }
      await ref.read(adminRepoProvider).recordInvoicePayment(
            invoice,
            amountPkr: p.amountPkr,
            method: p.method,
            paidAt: DateTime.tryParse(p.paidOn) ?? DateTime.now(),
            reference: submissionReference(p),
          );
      r = await payApi.decide(p.id, 'verify');
      if (!r.verified) {
        await _refused('The receipt was posted but the payment is not marked '
            'verified yet. Press Verify again.');
      }
      return r.verified;
    } on PaymentFailure catch (e) {
      await _refused(e.message);
    } on StateError catch (e) {
      // A refusal says what to do next; the amount's way out is here.
      await _refused(e.message.contains('Reduce the payment')
          ? '${e.message} $rejectWay'
          : e.message);
    } catch (e) {
      await _refused('$e'.contains('permission-denied')
          ? 'Your account cannot post to the ledger.'
          : 'The payment was not verified. Try again.');
    }
    return false;
  }

  Future<bool> decideWithNote(PaymentSubmission p, String action,
      String title, String label) async {
    final note = await showDialog<String>(
        context: context,
        builder: (_) => _ReasonDialog(title: title, label: label));
    if (note == null || note.isEmpty) return false;
    try {
      await payApi.decide(p.id, action, note: note);
      return true;
    } on PaymentFailure catch (e) {
      await _refused(e.message);
      return false;
    }
  }
}

/// The way out of a submitted payment that cannot be posted as it is: the
/// buttons here are Verify and post, Request evidence and Reject.
const rejectWay =
    'Reject it and ask for a new submission of the right amount.';

/// Why a submitted payment above what [invoice] still owes is not posted.
String verifyTooMuchText(num amountPkr, InvoiceDoc invoice) =>
    '${rs(amountPkr)} is more than the ${rs(invoice.balancePkr)} still owed '
    'on ${invoice.number}. Nothing was posted. $rejectWay';

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title, required this.label});
  final String title;
  final String label;
  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(child: SizedBox(
          width: 420,
          child: TextField(
              controller: _c,
              autofocus: true,
              maxLines: 3,
              maxLength: 300,
              decoration: InputDecoration(labelText: widget.label)),
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, _c.text.trim()),
              child: const Text('Confirm')),
        ],
      );
}

/// One submission with the actions the login may take on it.
class PaymentRow extends StatelessWidget {
  const PaymentRow({
    super.key,
    required this.payment,
    required this.canVerify,
    required this.busy,
    required this.onReceipt,
    this.onVerify,
    this.onReject,
    this.onEvidence,
    this.onAddEvidence,
    this.showInvoice = false,
  });

  final PaymentSubmission payment;
  final bool canVerify;
  final bool busy;
  final bool showInvoice;
  final VoidCallback onReceipt;
  final VoidCallback? onVerify;
  final VoidCallback? onReject;
  final VoidCallback? onEvidence;
  final VoidCallback? onAddEvidence;

  @override
  Widget build(BuildContext context) {
    final p = payment;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
          border: Border.all(color: cc.line),
          borderRadius: BorderRadius.circular(AppRadius.xs)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(
                  '${moneyPkr(p.amountPkr)}  ·  ${p.method}'
                  '${p.reference.isEmpty ? '' : '  ·  Ref ${p.reference}'}',
                  style:
                      AppType.body().copyWith(fontWeight: FontWeight.w700)),
            ),
            StatusPill(p.statusLabel, badgeColor(p.statusLabel),
                showDot: true),
          ]),
          Text(
              [
                if (showInvoice) '${p.invoice}, ${p.customer}',
                'Paid on ${p.paidOn}',
                if (p.account.isNotEmpty) 'Into ${p.account}',
                'Submitted by ${p.submittedByName}',
                p.id,
              ].join('  ·  '),
              style: AppType.bodySmall(color: cc.textSecondary)),
          if (p.remarks.isNotEmpty)
            Text(p.remarks, style: AppType.bodySmall()),
          if (p.decidedBy.isNotEmpty)
            Text(
                '${p.statusLabel} by ${p.decidedBy} on '
                '${p.decidedAt.length >= 10 ? p.decidedAt.substring(0, 10) : p.decidedAt}'
                '${p.note.isEmpty ? '' : ': ${p.note}'}'
                '${p.receiptNumber.isEmpty ? '' : '  ·  Receipt ${p.receiptNumber}'}',
                style: AppType.bodySmall(
                    color: p.status == 'rejected' ? cc.error : cc.textPrimary)),
          const SizedBox(height: AppSpace.xs),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.xs, children: [
            if (p.hasReceipt)
              TextButton.icon(
                  onPressed: onReceipt,
                  icon: const Icon(Icons.receipt_long_outlined, size: 16),
                  label: Text('Receipt: ${p.receiptName}')),
            if (canVerify && p.status == 'pending') ...[
              FilledButton.icon(
                  key: ValueKey('payment-verify-${p.id}'),
                  onPressed: busy ? null : onVerify,
                  icon: const Icon(Icons.verified_outlined, size: 16),
                  label: const Text('Verify and post')),
              OutlinedButton(
                  onPressed: busy ? null : onEvidence,
                  child: const Text('Request evidence')),
            ],
            if (canVerify && p.open)
              OutlinedButton(
                  onPressed: busy ? null : onReject,
                  child: const Text('Reject')),
            if (p.status == 'evidence' && onAddEvidence != null)
              FilledButton.tonalIcon(
                  onPressed: busy ? null : onAddEvidence,
                  icon: const Icon(Icons.upload_file_outlined, size: 16),
                  label: const Text('Add evidence')),
          ]),
        ],
      ),
    );
  }
}

class TransactionDialog extends ConsumerStatefulWidget {
  const TransactionDialog({super.key, required this.invoice});
  final InvoiceDoc invoice;

  @override
  ConsumerState<TransactionDialog> createState() => _TransactionState();
}

class _TransactionState extends ConsumerState<TransactionDialog>
    with PaymentDeciding {
  TransactionStatus? _status;
  List<PaymentSubmission> _payments = const [];
  bool _canVerify = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _busy = true);
    try {
      final r = await payApi.status(widget.invoice.id);
      _status = r.status;
      _payments = r.payments;
      _canVerify = r.canVerify;
      _error = null;
    } on PaymentFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The status could not be loaded. Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _after(Future<bool> Function() work, String done) async {
    setState(() => _busy = true);
    final ok = await work();
    if (ok) showRootSnack(done);
    if (mounted) await _load();
  }

  /// The invoice as it stands now, for the ledger posting.
  InvoiceDoc get _fresh {
    final all = ref.read(invoicesProvider).value ?? const <InvoiceDoc>[];
    return all.firstWhere((d) => d.id == widget.invoice.id,
        orElse: () => widget.invoice);
  }

  Future<void> _submit() async {
    final s = _status!;
    final open = s.outstandingPkr - s.pendingPkr;
    final sent = await showDialog<bool>(
        context: context,
        builder: (_) => SubmitPaymentDialog(
            invoice: widget.invoice.id, openPkr: open, api: payApi));
    if (sent == true) {
      showRootSnack('Payment submitted. Accounts will verify it.');
      await _load();
    }
  }

  Future<void> _reconcile(String action) async {
    var note = '';
    if (action == 'exception') {
      final typed = await showDialog<String>(
          context: context,
          builder: (_) => const _ReasonDialog(
              title: 'Record an exception', label: 'What does not match'));
      if (typed == null || typed.isEmpty) return;
      note = typed;
    }
    await _after(() async {
      try {
        await payApi.reconcile(widget.invoice.id, action, note: note);
        return true;
      } on PaymentFailure catch (e) {
        showRootSnack(e.message, error: true);
        return false;
      }
    }, action == 'reconcile' ? 'Marked reconciled.' : 'Recorded.');
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    Widget head(String t) => Padding(
          padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.xs),
          child: Text(t, style: AppType.eyebrow(color: cc.textTertiary)),
        );
    Widget fact(String label, String value, {Color? colour}) => SizedBox(
          width: 170,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppType.bodySmall(color: cc.textSecondary)),
              Text(value,
                  style: AppType.body(color: colour ?? cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
        );
    Widget badge(String kind, String key) => s!.badges[key] == null
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(kind, style: AppType.bodySmall(color: cc.textSecondary)),
              const SizedBox(height: AppSpace.xxs),
              StatusPill(s.badges[key]!, badgeColor(s.badges[key]!),
                  showDot: true),
            ],
          );
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860, maxHeight: 880),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                  child: Text('Payments and status, ${widget.invoice.number}',
                      style: AppType.h2Page()),
                ),
                IconButton(
                    tooltip: 'Refresh',
                    onPressed: _busy ? null : _load,
                    icon: const Icon(Icons.refresh)),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close)),
              ]),
              if (_busy) const LinearProgressIndicator(minHeight: 2),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(_error!, style: AppType.body(color: cc.error)),
                ),
              if (s != null)
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            [
                              widget.invoice.customerName,
                              if (s.quotation.isNotEmpty)
                                'Quotation ${s.quotation}',
                              if (s.booking.isNotEmpty) 'Booking ${s.booking}',
                            ].join('  ·  '),
                            style: AppType.bodySmall(color: cc.textSecondary)),
                        const SizedBox(height: AppSpace.smd),
                        Wrap(
                            spacing: AppSpace.lg,
                            runSpacing: AppSpace.sm,
                            children: [
                              badge('Invoice', 'invoice'),
                              badge('Payment', 'payment'),
                              badge('Vendor cost', 'vendor'),
                              badge('Reconciliation', 'reconciliation'),
                            ]),
                        const SizedBox(height: AppSpace.md),
                        Wrap(
                            spacing: AppSpace.md,
                            runSpacing: AppSpace.sm,
                            children: [
                              fact('Invoiced', moneyPkr(s.totalPkr)),
                              fact('Received (verified)', moneyPkr(s.paidPkr),
                                  colour: cc.success),
                              fact('Waiting for verification',
                                  moneyPkr(s.pendingPkr),
                                  colour: s.pendingPkr > 0
                                      ? cc.warning
                                      : null),
                              fact('Outstanding', moneyPkr(s.outstandingPkr),
                                  colour:
                                      s.outstandingPkr > 0 ? cc.error : null),
                              if (s.costPkr != null)
                                fact('Vendor cost posted',
                                    moneyPkr(s.costPkr)),
                              if (s.profitPkr != null)
                                ProfitOnly(
                                  child: fact('Sale less posted cost',
                                      moneyPkr(s.profitPkr)),
                                ),
                            ]),
                        if (s.problems != null && s.problems!.isNotEmpty) ...[
                          head('TO PUT RIGHT'),
                          for (final p in s.problems!)
                            Row(children: [
                              Icon(Icons.error_outline,
                                  size: 16, color: cc.warning),
                              const SizedBox(width: AppSpace.xs2),
                              Expanded(
                                  child: Text(p, style: AppType.body())),
                            ]),
                        ],
                        head('PAYMENTS SUBMITTED'),
                        if (_payments.isEmpty)
                          Text('No payment has been submitted.',
                              style: AppType.bodySmall()),
                        for (final p in _payments)
                          PaymentRow(
                            payment: p,
                            canVerify: _canVerify,
                            busy: _busy,
                            onReceipt: () => openReceipt(p),
                            onVerify: () => _after(() => verify(p, _fresh),
                                'Payment verified and posted.'),
                            onReject: () => _after(
                                () => decideWithNote(p, 'reject',
                                    'Reject this payment', 'Reason'),
                                'Payment rejected.'),
                            onEvidence: () => _after(
                                () => decideWithNote(p, 'evidence',
                                    'Request evidence', 'What is needed'),
                                'Evidence requested.'),
                            onAddEvidence: () async {
                              final f = await pickReceipt();
                              if (f == null) return;
                              await _after(() async {
                                try {
                                  await payApi.evidence(p.id,
                                      receiptName: f.name,
                                      receiptDataUri: f.dataUri);
                                  return true;
                                } on PaymentFailure catch (e) {
                                  showRootSnack(e.message, error: true);
                                  return false;
                                }
                              }, 'Evidence added.');
                            },
                          ),
                        if (s.saleRef != null) ...[
                          head('LEDGER'),
                          Text(
                              s.saleRef!.isEmpty
                                  ? 'Sale: not posted'
                                  : 'Sale voucher ${s.saleRef}',
                              style: AppType.bodySmall()),
                          for (final r in s.receipts)
                            Text(
                                'Receipt ${r.ref}  ·  ${r.date}  ·  '
                                '${moneyPkr(r.amountPkr)}',
                                style: AppType.bodySmall()),
                        ],
                        if (s.vendors != null) ...[
                          head('VENDOR POSTINGS'),
                          if (s.vendors!.isEmpty)
                            Text(
                                'No vendor cost is posted. Use Costs and '
                                'vendors on the invoice.',
                                style: AppType.bodySmall()),
                          for (final v in s.vendors!)
                            Text(
                                '${v.vendor.isEmpty ? 'Vendor' : v.vendor}  ·  '
                                '${v.description}  ·  ${moneyPkr(v.amountPkr)}'
                                '  ·  Posted ${v.date}  ·  ${v.ref}',
                                style: AppType.bodySmall()),
                        ],
                        if (s.reconBy.isNotEmpty) ...[
                          head('RECONCILIATION'),
                          Text(
                              '${s.badges['reconciliation']} by ${s.reconBy} '
                              'on ${s.reconAt.length >= 10 ? s.reconAt.substring(0, 10) : s.reconAt}'
                              '${s.reconNote.isEmpty ? '' : ': ${s.reconNote}'}',
                              style: AppType.bodySmall()),
                        ],
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: AppSpace.md),
              if (s != null)
                Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
                  if (widget.invoice.status != 'cancelled' &&
                      s.outstandingPkr - s.pendingPkr > 0)
                    FilledButton.icon(
                        key: const ValueKey('payment-submit'),
                        onPressed: _busy ? null : _submit,
                        icon: const Icon(Icons.payments_outlined, size: 18),
                        label: const Text('Submit payment received')),
                  if (_canVerify &&
                      s.badges['reconciliation'] != 'Reconciled') ...[
                    OutlinedButton.icon(
                        key: const ValueKey('transaction-reconcile'),
                        onPressed:
                            _busy ? null : () => _reconcile('reconcile'),
                        icon: const Icon(Icons.fact_check_outlined, size: 18),
                        label: const Text('Mark reconciled')),
                    OutlinedButton(
                        onPressed:
                            _busy ? null : () => _reconcile('exception'),
                        child: const Text('Record exception')),
                  ],
                  if (_canVerify && s.badges['reconciliation'] == 'Reconciled')
                    OutlinedButton(
                        onPressed: _busy ? null : () => _reconcile('reopen'),
                        child: const Text('Reopen reconciliation')),
                ]),
            ],
          ),
        ),
      ),
    );
  }
}

class SubmitPaymentDialog extends StatefulWidget {
  const SubmitPaymentDialog(
      {super.key,
      required this.invoice,
      required this.openPkr,
      required this.api});
  final String invoice;
  final num openPkr;
  final PaymentApi api;

  @override
  State<SubmitPaymentDialog> createState() => _SubmitState();
}

class _SubmitState extends State<SubmitPaymentDialog> {
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _account = TextEditingController();
  final _remarks = TextEditingController();
  String _method = 'Bank Transfer';
  DateTime _paidOn = DateTime.now();
  ({String name, String dataUri})? _receipt;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_amount, _reference, _account, _remarks]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _date =>
      '${_paidOn.year}-${_paidOn.month.toString().padLeft(2, '0')}-${_paidOn.day.toString().padLeft(2, '0')}';

  FxPrice? _fx;

  Future<void> _send() async {
    final amount = parseAmount(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter the amount.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.submit(
          invoice: widget.invoice,
          amountPkr: amount,
          paidOn: _date,
          method: _method,
          reference: _reference.text.trim(),
          account: _account.text.trim(),
          remarks: [
            if (_fx != null)
              'Paid in ${_fx!.currency} ${_fx!.amount} at ${_fx!.rate}',
            if (_remarks.text.trim().isNotEmpty) _remarks.text.trim(),
          ].join(' · '),
          receiptName: _receipt?.name ?? '',
          receiptDataUri: _receipt?.dataUri ?? '');
      if (mounted) Navigator.pop(context, true);
    } on PaymentFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Submit payment received'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  '${moneyPkr(widget.openPkr)} is still open on '
                  '${widget.invoice}. Accounts verifies the payment before '
                  'it counts as received.',
                  style: AppType.bodySmall(color: cc.textSecondary)),
              const SizedBox(height: AppSpace.smd),
              FxConvert(
                  what: 'Payment',
                  pkr: _amount,
                  onChanged: (p) => setState(() => _fx = p)),
              TextField(
                  key: const ValueKey('payment-amount'),
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Amount (PKR)')),
              const SizedBox(height: AppSpace.sm),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _method,
                    decoration:
                        const InputDecoration(labelText: 'Paid by'),
                    items: [
                      for (final m in kPaymentMethods)
                        DropdownMenuItem(value: m, child: Text(m)),
                    ],
                    onChanged: (v) =>
                        setState(() => _method = v ?? 'Bank Transfer'),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final d = await showDatePicker(
                          context: context,
                          initialDate: _paidOn,
                          firstDate: DateTime(_paidOn.year - 1),
                          lastDate: DateTime.now());
                      if (d != null) setState(() => _paidOn = d);
                    },
                    child: InputDecorator(
                        decoration: const InputDecoration(
                            labelText: 'Payment date'),
                        child: Text(_date)),
                  ),
                ),
              ]),
              const SizedBox(height: AppSpace.sm),
              TextField(
                  key: const ValueKey('payment-reference'),
                  controller: _reference,
                  decoration: InputDecoration(
                      labelText: _method == 'Cash'
                          ? 'Reference (optional)'
                          : 'Bank or card reference')),
              const SizedBox(height: AppSpace.sm),
              TextField(
                  controller: _account,
                  decoration: const InputDecoration(
                      labelText: 'Bank or cash account it was paid into')),
              const SizedBox(height: AppSpace.sm),
              TextField(
                  controller: _remarks,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Remarks')),
              const SizedBox(height: AppSpace.sm),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                    onPressed: () async {
                      final f = await pickReceipt();
                      if (f != null) setState(() => _receipt = f);
                    },
                    icon: const Icon(Icons.attach_file, size: 16),
                    label: Text(_receipt == null
                        ? 'Attach receipt (PDF or picture)'
                        : _receipt!.name)),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(_error!, style: AppType.body(color: cc.error)),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              key: const ValueKey('payment-send'),
              onPressed: _busy ? null : _send,
              child: Text(_busy ? 'Submitting…' : 'Submit for verification')),
        ],
      );
}

/// Every payment still to decide: Accounts verifies here; a selling
/// desk follows its own submissions.
class PaymentQueueDialog extends ConsumerStatefulWidget {
  const PaymentQueueDialog({super.key});
  @override
  ConsumerState<PaymentQueueDialog> createState() => _QueueState();
}

class _QueueState extends ConsumerState<PaymentQueueDialog>
    with PaymentDeciding {
  List<PaymentSubmission>? _payments;
  bool _canVerify = false;
  bool _busy = false;
  bool _openOnly = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _busy = true);
    try {
      final r = await payApi.list(open: _openOnly);
      _payments = r.payments;
      _canVerify = r.canVerify;
      _error = null;
    } on PaymentFailure catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _after(Future<bool> Function() work, String done) async {
    setState(() => _busy = true);
    if (await work()) showRootSnack(done);
    if (mounted) await _load();
  }

  InvoiceDoc? _invoice(String id) {
    for (final d in ref.read(invoicesProvider).value ?? const <InvoiceDoc>[]) {
      if (d.id == id) return d;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final list = _payments;
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 860),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                  child: Text(
                      _canVerify ? 'Payments to verify' : 'Payments submitted',
                      style: AppType.h2Page()),
                ),
                FilterChip(
                    label: const Text('Waiting only'),
                    selected: _openOnly,
                    onSelected: (v) {
                      _openOnly = v;
                      _load();
                    }),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close)),
              ]),
              Text(
                  'A submitted payment is not money received until Accounts '
                  'verifies it. Verifying posts the receipt to the ledger '
                  'once.',
                  style: AppType.bodySmall(color: cc.textSecondary)),
              if (_busy) const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: AppSpace.sm),
              if (_error != null)
                Text(_error!, style: AppType.body(color: cc.error)),
              if (list != null && list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(AppSpace.md),
                  child: EmptyState(
                      icon: Icons.verified_outlined,
                      title: 'Nothing is waiting',
                      message: 'Payments submitted on an invoice appear '
                          'here.'),
                ),
              if (list != null && list.isNotEmpty)
                Flexible(
                  child: ListView(shrinkWrap: true, children: [
                    for (final p in list)
                      PaymentRow(
                        payment: p,
                        showInvoice: true,
                        canVerify: _canVerify,
                        busy: _busy,
                        onReceipt: () => openReceipt(p),
                        onVerify: () => _after(
                            () => verify(p, _invoice(p.invoice)),
                            'Payment verified and posted.'),
                        onReject: () => _after(
                            () => decideWithNote(
                                p, 'reject', 'Reject this payment', 'Reason'),
                            'Payment rejected.'),
                        onEvidence: () => _after(
                            () => decideWithNote(p, 'evidence',
                                'Request evidence', 'What is needed'),
                            'Evidence requested.'),
                      ),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
