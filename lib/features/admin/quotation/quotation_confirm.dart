/// Confirm quotation: the one step that turns a proposal into a sale.
/// The server (`functions/quotation-confirm.js`) writes one invoice,
/// posts it to the agent's or the customer's ledger and sets the
/// quotation to Confirmed. Pressing it again shows the invoice that
/// already stands. Payment is not recorded here.
library;

import '../../../core/utils/format.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/package_card.dart' show formatPkr;
import '../../../data/api_base.dart';
import '../widgets/admin_ui.dart';
import 'quotation_to_invoice.dart';

class QuotationConfirmResult {
  const QuotationConfirmResult({
    required this.invoiceNumber,
    required this.existing,
    this.bookingNo = '',
    this.ledgerPosted = true,
    this.note = '',
  });

  factory QuotationConfirmResult.fromMap(Map<String, dynamic> m) =>
      QuotationConfirmResult(
        invoiceNumber: '${m['invoiceNumber'] ?? ''}',
        existing: m['existing'] == true,
        bookingNo: '${m['bookingNo'] ?? ''}',
        ledgerPosted: m['existing'] == true || m['ledgerPosted'] == true,
        note: [
          '${m['ledgerError'] ?? ''}',
          '${m['statusError'] ?? ''}',
        ].where((s) => s.isNotEmpty).join(' '),
      );

  final String invoiceNumber;

  /// True when the quotation was confirmed before: nothing new was made.
  final bool existing;
  final String bookingNo;
  final bool ledgerPosted;
  final String note;
}

class QuotationConfirmFailure implements Exception {
  const QuotationConfirmFailure(this.message);
  final String message;
}

/// Sends the confirmation. Tests pass their own.
typedef QuotationConfirmCall = Future<QuotationConfirmResult> Function(
    String number, QuotationInvoicePrefill prefill);

/// What the server is sent: the lines as the saved quotation prices them.
Map<String, dynamic> quotationConfirmBody(
        String number, QuotationInvoicePrefill p) =>
    {
      'number': number,
      'invoice': {
        'customerName': p.customerName,
        'agencyName': p.agencyName,
        'agentId': p.agentId,
        'phone': p.phone,
        'email': p.email,
        'dept': p.dept,
        'serviceCategory': p.serviceCategory,
        'discountPkr': money2(p.discountPkr),
        'notes': p.notes,
        'items': [for (final i in p.items) i.toMap()],
      },
    };

Future<QuotationConfirmResult> confirmQuotationOnServer(
    String number, QuotationInvoicePrefill prefill) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw const QuotationConfirmFailure('Sign in again.');
  final token = await user.getIdToken() ?? '';
  http.Response r;
  try {
    r = await http
        .post(Uri.parse('$kApiBase/admin/quotation-confirm'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: json.encode(quotationConfirmBody(number, prefill)))
        .timeout(const Duration(seconds: 60));
  } catch (_) {
    throw const QuotationConfirmFailure('Could not reach the server. Nothing '
        'was confirmed. Check your connection and press Confirm again.');
  }
  Map<String, dynamic> map = const {};
  try {
    map = Map<String, dynamic>.from(json.decode(r.body) as Map);
  } catch (_) {}
  if (r.statusCode != 200) {
    throw QuotationConfirmFailure('${map['error'] ?? ''}'.isEmpty
        ? 'The quotation was not confirmed (error ${r.statusCode}).'
        : '${map['error']}');
  }
  return QuotationConfirmResult.fromMap(map);
}

/// The confirmation screen: who, what and how much, then one button.
/// Returns the result when the quotation is confirmed (now or before).
Future<QuotationConfirmResult?> showConfirmQuotation(
  BuildContext context, {
  required String number,
  required QuotationInvoicePrefill prefill,
  QuotationConfirmCall confirm = confirmQuotationOnServer,
}) =>
    showDialog<QuotationConfirmResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ConfirmQuotationDialog(
          number: number, prefill: prefill, confirm: confirm),
    );

class ConfirmQuotationDialog extends StatefulWidget {
  const ConfirmQuotationDialog(
      {super.key,
      required this.number,
      required this.prefill,
      required this.confirm});
  final String number;
  final QuotationInvoicePrefill prefill;
  final QuotationConfirmCall confirm;

  @override
  State<ConfirmQuotationDialog> createState() => _ConfirmState();
}

class _ConfirmState extends State<ConfirmQuotationDialog> {
  bool _busy = false;
  String? _error;
  QuotationConfirmResult? _done;

  Future<void> _go() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.confirm(widget.number, widget.prefill);
      if (mounted) setState(() => _done = r);
    } on QuotationConfirmFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The quotation was not confirmed. Try again.');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _fact(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 96,
              child: Text(label,
                  style: AppType.bodySmall(color: cc.textTertiary))),
          Expanded(
              child: Text(value,
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w600))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.prefill;
    final b2b = p.partyType == 'b2b';
    final done = _done;
    return AlertDialog(
      clipBehavior: Clip.antiAlias,
      titlePadding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                colors: [Color(0xFF102748), Color(0xFF004577)])),
        child: Row(children: [
          Icon(done == null ? Icons.verified_outlined : Icons.check_circle,
              color: Colors.white),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                      done == null
                          ? 'Confirm quotation'
                          : done.existing
                              ? 'Already confirmed'
                              : 'Quotation confirmed',
                      style: AppType.h2Page()
                          .copyWith(color: Colors.white, fontSize: 18)),
                  Text(widget.number,
                      style: AppType.bodySmall(
                          color: Colors.white.withValues(alpha: .8))),
                ]),
          ),
        ]),
      ),
      content: SizedBox(
        width: dialogWidth(context, 560),
        child: SingleChildScrollView(
          child: done != null ? _result(done) : _summary(p, b2b),
        ),
      ),
      actions: done != null
          ? [
              FilledButton(
                  key: const ValueKey('quotation-confirm-close'),
                  onPressed: () => Navigator.pop(context, done),
                  child: const Text('Done')),
            ]
          : [
              TextButton(
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  child: const Text('Not yet')),
              FilledButton.icon(
                key: const ValueKey('quotation-confirm-go'),
                onPressed: _busy ? null : _go,
                icon: _busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.verified_outlined, size: 16),
                label: Text(
                    _busy ? 'Confirming…' : 'Confirm and raise invoice'),
              ),
            ],
    );
  }

  Widget _summary(QuotationInvoicePrefill p, bool b2b) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
                'Check the sale. Confirming raises one invoice and posts it '
                'to the ${b2b ? 'agent' : 'customer'} account. Payment is '
                'recorded later, in Invoices & Receipts.',
                style: AppType.bodySmall(color: cc.textSecondary)),
            const SizedBox(height: AppSpace.md),
            _fact(b2b ? 'Travel agent' : 'Customer',
                '${p.customerName}${b2b ? '  ·  B2B' : '  ·  B2C'}'),
            if (b2b && p.agencyName.isNotEmpty) _fact('Agency', p.agencyName),
            if (p.phone.isNotEmpty) _fact('Phone', p.phone),
            if (p.serviceCategory.isNotEmpty) _fact('Service', p.serviceCategory),
            const SizedBox(height: AppSpace.sm),
            Container(
              decoration: BoxDecoration(
                  color: cc.mist,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: cc.line)),
              padding: const EdgeInsets.all(AppSpace.sm),
              child: Column(children: [
                for (final i in p.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                              child: Text(i.title,
                                  style: AppType.bodySmall(
                                      color: cc.textPrimary))),
                          const SizedBox(width: 12),
                          Text(formatPkr(i.qty * i.unitPkr),
                              style: AppType.bodySmall(color: cc.textPrimary)
                                  .copyWith(fontWeight: FontWeight.w600)),
                        ]),
                  ),
                if (p.discountPkr > 0)
                  Row(children: [
                    Expanded(
                        child: Text('Discount',
                            style: AppType.bodySmall(
                                color: cc.textSecondary))),
                    Text('- ${formatPkr(p.discountPkr)}',
                        style: AppType.bodySmall(color: cc.textSecondary)),
                  ]),
                const Divider(height: 14),
                Row(children: [
                  Expanded(
                      child: Text('Total to invoice',
                          style: AppType.h3().copyWith(fontSize: 14))),
                  Text(formatPkr(p.totalPkr),
                      key: const ValueKey('quotation-confirm-total'),
                      style: AppType.h3().copyWith(fontSize: 15)),
                ]),
                // QA-01/QA-02: the currency the invoice is issued in.
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                      p.currency == 'SAR'
                          ? 'Invoiced in SAR: SAR '
                              '${MoneyFormat().format(p.totalSar)} at the '
                              'quotation\'s ROE, 1 SAR = PKR '
                              '${p.roe == p.roe.roundToDouble() ? p.roe.toStringAsFixed(0) : '${p.roe}'}'
                          : 'Invoiced in rupees (a line is priced in '
                              'rupees)',
                      key: const ValueKey('quotation-confirm-currency'),
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ),
              ]),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(_error!,
                  key: const ValueKey('quotation-confirm-error'),
                  style: AppType.bodySmall(color: cc.error)
                      .copyWith(fontWeight: FontWeight.w700)),
            ],
          ]);

  Widget _result(QuotationConfirmResult r) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
                r.existing
                    ? 'This quotation was confirmed before. No second '
                        'invoice was made.'
                    : 'One invoice was raised from this quotation.',
                style: AppType.bodySmall(color: cc.textSecondary)),
            const SizedBox(height: AppSpace.md),
            _fact('Invoice', r.invoiceNumber),
            if (r.bookingNo.isNotEmpty) _fact('Booking', r.bookingNo),
            _fact(
                'Ledger',
                r.ledgerPosted
                    ? 'Posted to the account'
                    : 'Not posted yet: open the invoice and save it'),
            _fact('Payment', 'Not received yet. You can record it next.'),
            _fact('Next', 'Vendor and cost are entered per service under '
                'Confirmed quotations, or on the invoice.'),
            if (r.note.isNotEmpty)
              Text(r.note, style: AppType.bodySmall(color: cc.warning)),
          ]);
}

/// What the server did with a changed, confirmed quotation's invoice.
class QuotationAmendResult {
  const QuotationAmendResult(
      {required this.unchanged,
      required this.invoiceNumber,
      required this.beforePkr,
      required this.afterPkr,
      this.note = ''});
  final bool unchanged;

  /// What the server says about an invoice it left as it stands, when
  /// it has more to say than "already matches" (QR-2: an old SAR
  /// invoice of a quotation with a line priced in rupees).
  final String note;
  final String invoiceNumber;
  final num beforePkr;
  final num afterPkr;
}

typedef QuotationAmendCall = Future<QuotationAmendResult> Function(
    String number, QuotationInvoicePrefill prefill, String reason);

Future<QuotationAmendResult> amendQuotationOnServer(
    String number, QuotationInvoicePrefill prefill, String reason) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw const QuotationConfirmFailure('Sign in again.');
  final token = await user.getIdToken() ?? '';
  http.Response r;
  try {
    r = await http
        .post(Uri.parse('$kApiBase/admin/quotation-amend'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: json.encode(
                {...quotationConfirmBody(number, prefill), 'reason': reason}))
        .timeout(const Duration(seconds: 60));
  } catch (_) {
    throw const QuotationConfirmFailure('Could not reach the server. The '
        'invoice was not changed. Check your connection and try again.');
  }
  Map<String, dynamic> map = const {};
  try {
    map = Map<String, dynamic>.from(json.decode(r.body) as Map);
  } catch (_) {}
  if (r.statusCode != 200) {
    throw QuotationConfirmFailure('${map['error'] ?? ''}'.isEmpty
        ? 'The invoice was not changed (error ${r.statusCode}).'
        : '${map['error']}');
  }
  return QuotationAmendResult(
      unchanged: map['unchanged'] == true,
      invoiceNumber: '${map['invoiceNumber'] ?? ''}',
      beforePkr: (map['beforePkr'] as num?) ?? 0,
      afterPkr: (map['afterPkr'] as num?) ?? 0,
      note: '${map['note'] ?? ''}');
}

/// A confirmed quotation was changed: bring its invoice to match, with
/// the reason. One step; the same invoice, no second one.
Future<QuotationAmendResult?> showAmendQuotation(
  BuildContext context, {
  required String number,
  required String invoiceNumber,
  required QuotationInvoicePrefill prefill,
  QuotationAmendCall amend = amendQuotationOnServer,
}) =>
    showDialog<QuotationAmendResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AmendDialog(
          number: number,
          invoiceNumber: invoiceNumber,
          prefill: prefill,
          amend: amend),
    );

class _AmendDialog extends StatefulWidget {
  const _AmendDialog(
      {required this.number,
      required this.invoiceNumber,
      required this.prefill,
      required this.amend});
  final String number;
  final String invoiceNumber;
  final QuotationInvoicePrefill prefill;
  final QuotationAmendCall amend;

  @override
  State<_AmendDialog> createState() => _AmendState();
}

class _AmendState extends State<_AmendDialog> {
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;
  QuotationAmendResult? _done;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    if (_reason.text.trim().length < 5) {
      setState(() => _error = 'Write the reason for the change.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.amend(
          widget.number, widget.prefill, _reason.text.trim());
      if (mounted) setState(() => _done = r);
    } on QuotationConfirmFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The invoice was not changed. Try again.');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final done = _done;
    final inv = widget.invoiceNumber.isEmpty
        ? 'the invoice'
        : 'invoice ${widget.invoiceNumber}';
    return AlertDialog(
      key: const ValueKey('quotation-amend-dialog'),
      title: Text(done == null ? 'Update the invoice' : 'Invoice updated'),
      content: SingleChildScrollView(child: SizedBox(
        width: dialogWidth(context, 480),
        child: done != null
            ? Text(
                done.unchanged && done.note.isNotEmpty
                    ? done.note
                    : done.unchanged
                    ? 'Invoice ${done.invoiceNumber} already matches the '
                        'quotation. Nothing was changed.'
                    : 'Invoice ${done.invoiceNumber} changed from '
                        '${formatPkr(done.beforePkr)} to '
                        '${formatPkr(done.afterPkr)}. The customer\'s account '
                        'shows the new amount, and the reason is kept.',
                style: AppType.body(color: cc.textSecondary))
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      '${widget.number} is confirmed. This brings $inv to '
                      'the quotation as it is saved now: '
                      '${formatPkr(widget.prefill.totalPkr)}. No second '
                      'invoice is made.',
                      style: AppType.body(color: cc.textSecondary)),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    key: const ValueKey('quotation-amend-reason'),
                    controller: _reason,
                    autofocus: true,
                    maxLines: 2,
                    maxLength: 300,
                    decoration: const InputDecoration(
                        labelText: 'Reason for the change *',
                        hintText: 'Customer added one night in Madinah'),
                  ),
                  if (_error != null)
                    Text(_error!,
                        style: AppType.bodySmall(color: cc.error)),
                ],
              ),
      )),
      actions: done != null
          ? [
              FilledButton(
                  onPressed: () => Navigator.pop(context, done),
                  child: const Text('Done')),
            ]
          : [
              TextButton(
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  child: const Text('Not now')),
              FilledButton(
                  key: const ValueKey('quotation-amend-go'),
                  onPressed: _busy ? null : _go,
                  child: Text(_busy ? 'Updating…' : 'Update invoice')),
            ],
    );
  }
}
