/// Confirm quotation: the one step that turns a proposal into a sale.
/// The server (`functions/quotation-confirm.js`) writes one invoice,
/// posts it to the agent's or the customer's ledger and sets the
/// quotation to Confirmed. Pressing it again shows the invoice that
/// already stands. Payment is not recorded here.
///
/// The sale agent (owner, 19 Dec 2026): a login that is not a sale agent
/// (Accounts, the CEO) names the sale agent the sale counts for, or
/// "No sale agent (office sale)". The box starts on the quotation's maker
/// when they are a sale agent, else on the sale agent the CEO linked to
/// the travel agent (the server works this out and writes nothing:
/// [suggestQuotationSaleAgent]); with neither, nothing is chosen and
/// Confirm asks. Never the Accounts login that confirms. A sale agent
/// sees no box: the server credits the maker, else them.
library;

import '../../../core/utils/format.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/package_card.dart' show formatPkr;
import '../../../data/api_base.dart';
import '../../../data/models/cms_models.dart' show StaffMember;
import '../../../data/sale_agent.dart';
import '../admin_providers.dart' show staffListProvider, staffSelfProvider;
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

/// Sends the confirmation. Tests pass their own. [saleAgent]: a sale
/// agent's address, or '' for "No sale agent (office sale)"; null sends
/// nothing and the server credits the quotation's maker if a sale agent.
typedef QuotationConfirmCall = Future<QuotationConfirmResult> Function(
    String number, QuotationInvoicePrefill prefill,
    {String? saleAgent});

/// Whom a confirmation would count for, before anything is written:
/// [saleAgent] null when nobody applies (the box then asks); [from] is
/// 'maker', 'link' or 'confirmer'.
typedef QuotationSaleAgentHint = ({String? saleAgent, String from});

/// Asks whom the confirmation would count for. Tests pass their own.
typedef QuotationSaleAgentSuggest = Future<QuotationSaleAgentHint?> Function(
    String number, QuotationInvoicePrefill prefill);

/// The server's answer to "whom would this count for", from the same
/// rule it confirms with (functions/quotation-confirm.js, `preview`).
/// Nothing is written. Null when it cannot be asked; the box then starts
/// empty and Confirm asks.
Future<QuotationSaleAgentHint?> suggestQuotationSaleAgent(
    String number, QuotationInvoicePrefill prefill) async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    final token = await user.getIdToken() ?? '';
    final r = await http
        .post(Uri.parse('$kApiBase/admin/quotation-confirm'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: json.encode(
                {...quotationConfirmBody(number, prefill), 'preview': true}))
        .timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) return null;
    final m = Map<String, dynamic>.from(json.decode(r.body) as Map);
    if (m['preview'] != true) return null;
    final sa = m['saleAgent'];
    return (
      saleAgent: sa is String && sa.trim().isNotEmpty ? saleAgentKey(sa) : null,
      from: '${m['from'] ?? ''}',
    );
  } catch (_) {
    return null;
  }
}

/// What the server is sent: the lines as the saved quotation prices them,
/// and the sale agent when one was chosen.
Map<String, dynamic> quotationConfirmBody(
        String number, QuotationInvoicePrefill p, {String? saleAgent}) =>
    {
      'number': number,
      if (saleAgent != null) 'saleAgent': saleAgentKey(saleAgent),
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
    String number, QuotationInvoicePrefill prefill,
    {String? saleAgent}) async {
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
            body: json.encode(
                quotationConfirmBody(number, prefill, saleAgent: saleAgent)))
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
  QuotationSaleAgentSuggest suggest = suggestQuotationSaleAgent,
}) =>
    showDialog<QuotationConfirmResult>(
      context: context,
      barrierDismissible: false,
      // Who is confirming and the staff list decide the Sale agent box.
      builder: (_) => Consumer(
        builder: (context, ref, _) => ConfirmQuotationDialog(
            number: number,
            prefill: prefill,
            confirm: confirm,
            suggest: suggest,
            me: ref.watch(staffSelfProvider).value,
            staff: ref.watch(staffListProvider).value ?? const []),
      ),
    );

class ConfirmQuotationDialog extends StatefulWidget {
  const ConfirmQuotationDialog(
      {super.key,
      required this.number,
      required this.prefill,
      required this.confirm,
      this.suggest = suggestQuotationSaleAgent,
      this.me,
      this.staff = const []});
  final String number;
  final QuotationInvoicePrefill prefill;
  final QuotationConfirmCall confirm;

  /// Whom the box starts on; asked once, for a login that names one.
  final QuotationSaleAgentSuggest suggest;

  /// The login confirming; null while unknown (no Sale agent box then,
  /// and the server's rule applies).
  final StaffMember? me;

  /// Every staff member; the Sale agent box lists the sale agents.
  final List<StaffMember> staff;

  @override
  State<ConfirmQuotationDialog> createState() => _ConfirmState();
}

class _ConfirmState extends State<ConfirmQuotationDialog> {
  bool _busy = false;
  String? _error;
  QuotationConfirmResult? _done;

  /// The Sale agent box: null while nobody is chosen (Confirm then
  /// asks), a sale agent's address, or '' for the office's own sale.
  String? _saleAgent;

  /// Where the box's starting choice came from: 'maker', 'link' or ''.
  String _from = '';
  bool _touched = false;
  bool _suggesting = false;
  bool _asked = false;
  bool _tried = false;

  /// Only a login that is not a sale agent names one (owner, 19 Dec
  /// 2026); a sale agent's own confirmation follows the server's rule.
  bool get _asksSaleAgent => widget.me != null && !isSaleAgent(widget.me);

  @override
  void initState() {
    super.initState();
    _suggest();
  }

  @override
  void didUpdateWidget(covariant ConfirmQuotationDialog old) {
    super.didUpdateWidget(old);
    // The login may arrive after the dialog opens.
    _suggest();
  }

  /// Starts the box on the maker or the linked sale agent (D3), once.
  void _suggest() {
    if (_asked || !_asksSaleAgent) return;
    _asked = true;
    _suggesting = true;
    widget.suggest(widget.number, widget.prefill).then((hint) {
      if (!mounted) return;
      setState(() {
        _suggesting = false;
        final sa = hint?.saleAgent;
        if (_touched || sa == null) return;
        // Shown, and sent, only while the box lists that sale agent.
        _saleAgent = sa;
        _from = hint!.from;
      });
    }, onError: (_) {
      if (mounted) setState(() => _suggesting = false);
    });
  }

  /// The choice as the box shows it: a sale agent it lists, the office
  /// sale, or null.
  String? get _chosen {
    final v = _saleAgent;
    if (v == null) return null;
    if (v.isEmpty) return '';
    return saleAgentsOf(widget.staff).any((a) => saleAgentKey(a.email) == v)
        ? v
        : null;
  }

  bool get _needSaleAgent => _asksSaleAgent && _chosen == null;

  Future<void> _go() async {
    if (_busy) return;
    if (_needSaleAgent) {
      setState(() => _tried = true);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.confirm(widget.number, widget.prefill,
          saleAgent: _asksSaleAgent ? _chosen : null);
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
            if (_asksSaleAgent) ...[
              const SizedBox(height: AppSpace.sm),
              KeyedSubtree(
                key: const ValueKey('quotation-confirm-sale-agent'),
                child: _saleAgentBox(),
              ),
            ],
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

  /// The Sale agent box: the sale agents and the office sale only.
  Widget _saleAgentBox() {
    final agents = saleAgentsOf(widget.staff);
    final value = _chosen;
    final started = switch (value == null ? '' : _from) {
      'maker' when !_touched => 'Started on whoever made the quotation. ',
      'link' when !_touched =>
        'Started on the sale agent the CEO linked to this '
            '${widget.prefill.partyType == 'b2b' ? 'travel agent' : 'customer'}. ',
      _ => '',
    };
    return DropdownButtonFormField<String>(
      // A new key when the starting choice arrives, so the box shows it.
      key: ValueKey('quotation-confirm-sale-agent-$value-${agents.length}'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
          labelText: 'Sale agent *',
          hintText: _suggesting ? 'Finding the sale agent…' : 'Choose',
          helperText: "${started}Counts in this sale agent's Sales "
              'performance.',
          helperMaxLines: 2,
          errorText: _tried && _needSaleAgent
              ? 'Choose the sale agent, or "$kOfficeSaleLabel"'
              : null),
      items: [
        for (final a in agents)
          DropdownMenuItem(
              value: saleAgentKey(a.email),
              child: Text(a.name.isEmpty ? a.email : a.name,
                  overflow: TextOverflow.ellipsis)),
        const DropdownMenuItem(value: '', child: Text(kOfficeSaleLabel)),
      ],
      onChanged: _busy
          ? null
          : (v) => setState(() {
                _saleAgent = v;
                _touched = true;
              }),
    );
  }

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
