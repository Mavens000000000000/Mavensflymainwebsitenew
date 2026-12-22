/// One payment received for several invoices of the same agent or
/// customer: choose the account, tick its outstanding invoices, write
/// the one amount, and it is shared oldest invoice first (each share
/// can be changed). One receipt number covers the whole payment.
///
/// The shares are posted one after another. When that stops half-way, the
/// window keeps the payment exactly as it was asked and Post payment sends
/// it again: the repository knows the shares it has already. Shared out
/// afresh over the invoices that still owe, its money would be posted twice.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/invoice_pdf.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_payment.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/safeguards_api.dart' show monthKey, monthName;
import 'admin_finance.dart' show showVoucherDialog;
import 'admin_providers.dart';
import 'excess_allocation_dialog.dart' show booksFetchProvider;
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart' show confirmDialog, deniedWords, failureText, rs;
import 'widgets/entry_shell.dart';
import 'widgets/fx_convert.dart';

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
List<num> shareOldestFirst(num amountPkr, List<num> dues) {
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
num _pkr(String v) => parseAmount(v) ?? 0;

/// `a`, `a and b`, `a, b and c`.
String _list(List<String> parts) => parts.length < 2
    ? parts.join()
    : '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';

String _capital(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// The reason a posting gives, without the steps it adds for a payment on
/// one invoice ("close this window … record the payment once more"): this
/// window says its own, and those would have the money posted twice.
///
/// A posting that stopped half-way says "… is not posted yet: <why>. Press
/// Post payment again …"; the why is taken out of it. Anything else is the
/// refusal as it came, without its closing "Nothing was posted."
String combinedReasonText(Object e) {
  var words = failureText(e);
  if (e is CombinedPaymentStopped) {
    final why = RegExp(r'not posted yet: (.*?)\. Press Post payment again')
        .firstMatch(words);
    return why?.group(1) ?? words;
  }
  for (final tail in [
    ' Close this window, open the invoice again and record the payment '
        'once more.',
    ' Nothing was posted.',
  ]) {
    if (words.endsWith(tail)) {
      words = words.substring(0, words.length - tail.length);
    }
  }
  return words.endsWith('.') ? words.substring(0, words.length - 1) : words;
}

/// The words of a refusal that posted nothing, for the foot of the window:
/// the repository's own sentence, with the way out of this window (Share
/// again, then Post payment) in place of the one that closed it, and
/// "Nothing was posted" said once.
String combinedRefusalWords(Object e) {
  var words = failureText(e);
  const oldWay = ' Close this window, open it again and post only what '
      'is not posted yet.';
  if (words.endsWith(oldWay)) {
    words = '${words.substring(0, words.length - oldWay.length)} Press '
        'Share again, then Post payment.';
  }
  return words.toLowerCase().contains('nothing was posted')
      ? words
      : 'Nothing was posted. $words';
}

/// What the window says when some shares are in the ledger and one stopped:
/// `Rs 50,000 is posted on MF-INV-…0001. Rs 60,000 is not posted: <reason>.
/// Press Post payment again to post only what is not posted yet.`
String stoppedHalfWayText(
    {required List<InvoiceDoc> posted,
    required List<({InvoiceDoc invoice, num amountPkr})> shares,
    required String reason}) {
  final done = posted.fold<num>(0, (s, r) => s + r.paidPkr);
  final total = shares.fold<num>(0, (s, x) => s + x.amountPkr);
  return '${rs(done)} is posted on '
      '${[for (final r in posted) r.relatedNumber ?? ''].join(', ')}. '
      '${rs(money2(total - done))} is not posted: $reason. Press Post '
      'payment again to post only what is not posted yet.';
}

/// What the window says when the second press could not post the rest
/// either: `Nothing was posted this time. Rs 50,000 stays posted on
/// MF-INV-…0001. Rs 60,000 for MF-INV-…0002 was not posted: <reason>.
/// Record only that Rs 60,000 later.`
String nothingThisTimeText(
    {required List<InvoiceDoc> posted,
    required List<({InvoiceDoc invoice, num amountPkr})> shares,
    required String reason}) {
  final done = posted.fold<num>(0, (s, r) => s + r.paidPkr);
  final numbers = {for (final r in posted) r.relatedNumber};
  final left = [
    for (final s in shares)
      if (!numbers.contains(s.invoice.number)) s,
  ];
  final leftPkr = money2(left.fold<num>(0, (a, s) => a + s.amountPkr));
  return 'Nothing was posted this time. ${rs(done)} stays posted on '
      '${[for (final r in posted) r.relatedNumber ?? ''].join(', ')}. '
      '${_list([for (final s in left) '${rs(s.amountPkr)} for ${s.invoice.number}'])} '
      '${left.length == 1 ? 'was' : 'were'} not posted: $reason. Record only '
      'that ${rs(leftPkr)} later.';
}

/// One payment as it was asked for.
typedef _Payment = ({
  String group,
  num amountPkr,
  List<({InvoiceDoc invoice, num amountPkr})> shares,
  FinAccount account,
  String method,
  DateTime paidAt,
  String reference,
  String payer,
  String remarks,
  String currency,
  double fxRate,
});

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

  /// One for each invoice's share: the field keeps the cursor when the
  /// window crosses the phone width and it moves from beside its line to
  /// under it.
  final _shareKeys = <String, GlobalKey>{};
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

  /// A payment that stopped half-way, and the receipts of the shares that
  /// are in the ledger. The window then holds this payment and nothing else
  /// until all of it is posted. A payment with nothing in the ledger is
  /// not held: its form stays, so the date or the amount can be changed.
  _Payment? _halfPosted;
  List<InvoiceDoc> _posted = const [];

  /// The rest was refused on a later press: its shares are not posted, and
  /// not "yet".
  bool _refused = false;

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
  /// Paid in another currency: what was handed over and its rate.
  FxPrice? _fx;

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
    final allocated = shares.fold<num>(0, (a, s) => a + s.amountPkr);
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
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final _Payment payment = (
      group: 'MF-CRV-${two(now.year % 100)}${two(now.month)}${two(now.day)}'
          '-${two(now.hour)}${two(now.minute)}${two(now.second)}',
      amountPkr: amount,
      shares: [
        for (final s in shares)
          if (s.amountPkr > 0) s,
      ],
      account: account!,
      method: _method,
      paidAt: _paidAt,
      reference: _reference.text.trim(),
      payer: _payer.text.trim(),
      remarks: _remarks.text.trim(),
      currency: _fx?.currency ?? 'PKR',
      fxRate: double.tryParse(_fx?.rate ?? '') ?? 0,
    );
    final like = _receiptsLike(payment);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Post this payment?'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _paymentInWords(payment),
                  if (like.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                        alreadyPostedText(like,
                            reference: payment.reference,
                            method: payment.method),
                        key: const ValueKey('combined-already-posted'),
                        style: AppType.bodySmall(color: cc.warning)
                            .copyWith(fontWeight: FontWeight.w600)),
                  ],
                ]),
          ),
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
    await _send(payment);
  }

  Future<void> _send(_Payment p) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final receipts = await ref.read(adminRepoProvider).recordCombinedPayment(
            p.shares,
            group: p.group,
            method: p.method,
            paidAt: p.paidAt,
            reference: p.reference,
            accountId: p.account.id,
            payerName: p.payer,
            remarks: p.remarks,
            currency: p.currency,
            fxRate: p.fxRate,
            receivedPkr: p.amountPkr,
          );
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 10),
        content: Text('${moneyPkr(p.amountPkr)} received into '
            '${p.account.name} and shared over ${_invoices(receipts.length)}. '
            'Receipt ${p.group}.'),
        action: SnackBarAction(
            label: 'Print receipt',
            onPressed: () =>
                printInvoicePdf(combinedReceiptDoc(p.group, receipts))),
      ));
    } catch (e) {
      final words = await _notPostedWords(p, e);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = words;
        if (e is CombinedPaymentStopped && e.posted.isNotEmpty) {
          _halfPosted = p;
          _posted = e.posted;
        } else if (_halfPosted != null) {
          _refused = true;
        }
      });
    }
  }

  /// Why the payment, or the rest of it, is not in the ledger: with what is
  /// posted and what is not when it stopped half-way, else the reason
  /// alone, since the form keeps everything typed.
  Future<String> _notPostedWords(_Payment p, Object e) async {
    final reason = combinedReasonText(e);
    if (e is CombinedPaymentStopped && e.posted.isNotEmpty) {
      return stoppedHalfWayText(
          posted: e.posted, shares: p.shares, reason: reason);
    }
    if (_halfPosted != null) {
      return nothingThisTimeText(
          posted: _posted, shares: p.shares, reason: reason);
    }
    return _refusedWords(p, reason, e);
  }

  /// Nothing was posted and the form is kept: the reason in plain words. A
  /// refusal that came in words keeps them; the way it names for a window
  /// that closed becomes the way for this one, which stayed open. A denial
  /// by the database on a day of a closed month is the closed month, not a
  /// missing permission.
  Future<String> _refusedWords(_Payment p, String reason, Object e) async {
    if (e is! CombinedPaymentStopped) return combinedRefusalWords(e);
    if (reason.startsWith('the database refused it')) {
      try {
        final books = await ref.read(booksFetchProvider)();
        if (books.isClosed(p.paidAt)) {
          return 'Nothing was posted. ${monthName(monthKey(p.paidAt))} is '
              'closed. Ask the CEO to reopen the month.';
        }
      } catch (_) {
        // The lock could not be read: the denial is said as a denial.
      }
      return 'Nothing was posted. $deniedWords';
    }
    if (reason.startsWith('the connection failed')) {
      return 'Nothing was posted. The connection failed. Check the '
          'connection and press Post payment again.';
    }
    return 'Nothing was posted. ${_capital(reason)}.';
  }

  static String _invoices(int n) => '$n invoice${n == 1 ? '' : 's'}';

  /// The receipts of the same account that look like [p], from what the
  /// console has loaded. A voided one holds no money.
  List<InvoiceDoc> _receiptsLike(_Payment p) {
    final container = ProviderScope.containerOf(context);
    final voided = {
      if (container.exists(finTxnsProvider))
        for (final t
            in container.read(finTxnsProvider).value ?? const <FinTxn>[])
          if (t.voided && t.voucher == VoucherType.receipt) t.refNo,
    };
    final accounts = {for (final s in p.shares) receiptAccountKey(s.invoice)};
    return receiptsLike([
      for (final d in ref.read(invoicesProvider).value ?? const <InvoiceDoc>[])
        if (d.kind == 'receipt' &&
            !voided.contains(d.number) &&
            accounts.contains(receiptAccountKey(d)))
          d,
    ], reference: p.reference, method: p.method, paidAt: p.paidAt);
  }

  /// What is posted, or about to be: the payment in a sentence and a line
  /// for each share. Half posted, each line says whether it is in the
  /// ledger.
  Widget _paymentInWords(_Payment p) {
    final posted = {for (final r in _posted) r.relatedNumber};
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              '${moneyPkr(p.amountPkr)} from '
              '${p.shares.first.invoice.customerName} by ${p.method} into '
              '${p.account.name} on ${_day(p.paidAt)}. One receipt, shared '
              'over ${_invoices(p.shares.length)}:',
              style: AppType.bodySmall(color: cc.textSecondary)),
          const SizedBox(height: 10),
          for (final (:invoice, :amountPkr) in p.shares)
            Padding(
              key: ValueKey('combined-share-of-${invoice.id}'),
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                if (_halfPosted != null) ...[
                  Icon(
                      posted.contains(invoice.number)
                          ? Icons.check_circle_outline
                          : Icons.schedule,
                      size: 17,
                      color: posted.contains(invoice.number)
                          ? cc.success
                          : cc.warning),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(invoice.number, style: AppType.bodySmall()),
                        if (_halfPosted != null)
                          Text(
                              posted.contains(invoice.number)
                                  ? 'Posted'
                                  : _refused
                                      ? 'Not posted'
                                      : 'Not posted yet',
                              style: AppType.bodySmall(
                                  color: posted.contains(invoice.number)
                                      ? cc.success
                                      : cc.warning)),
                      ]),
                ),
                Text(moneyPkr(amountPkr),
                    style: AppType.bodySmall().copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
        ]);
  }

  /// Closing the window of a half-posted payment: the rest of it is then
  /// for somebody to record by hand, so it says how much that is.
  Future<void> _leave(_Payment p) async {
    // Asked by the Cancel button: its first button cannot say Cancel too.
    final sure = await confirmDialog(context,
        title: 'Close before all of it is posted?',
        message: leaveHalfPostedText(
            group: p.group, posted: _posted, receivedPkr: p.amountPkr),
        cancelLabel: 'Stay here',
        confirmLabel: 'Close window',
        maxWidth: 420);
    if (sure && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final half = _halfPosted;
    return PopScope(
      canPop: !_busy && half == null,
      onPopInvokedWithResult: (closed, _) {
        if (!closed && !_busy && half != null) _leave(half);
      },
      child: half == null
          ? _form(context)
          : EntryDialogShell(
              icon: Icons.payments_outlined,
              title: 'Receive payment',
              subtitle: '${half.shares.first.invoice.customerName}  ·  '
                  '${_posted.length} of ${_invoices(half.shares.length)} '
                  'posted',
              maxWidth: 760,
              error: _error,
              canClose: !_busy,
              actions: [
                TextButton(
                    onPressed: _busy ? null : () => _leave(half),
                    child: const Text('Cancel')),
                FilledButton.icon(
                  key: const ValueKey('combined-post'),
                  onPressed: _busy ? null : () => _send(half),
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(_busy ? 'Posting…' : 'Post payment'),
                ),
              ],
              body: SingleChildScrollView(
                child: EntrySection('THIS PAYMENT', Icons.payments_outlined,
                    _paymentInWords(half)),
              ),
            ),
    );
  }

  Widget _form(BuildContext context) {
    final unpaid = [
      for (final d
          in ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[])
        if (d.kind == 'invoice' && d.status != 'cancelled' && d.balancePkr > 0)
          d,
    ];
    // A SAR or USD invoice is paid in its own currency, with Receive
    // payment (SAR) on the invoice: the receivable is cleared at the
    // invoice's rate and the exchange gain or loss is posted. Rupees
    // shared out here could never clear it (audit INV-2).
    final open = [
      for (final d in unpaid)
        if (!d.isForeign) d,
    ]..sort((a, b) => (a.createdAt ?? DateTime(2000))
        .compareTo(b.createdAt ?? DateTime(2000)));
    final foreignLeft = [
      for (final d in unpaid)
        if (d.isForeign && d.partyType == _type) d,
    ];
    final byAccount = <String, List<InvoiceDoc>>{};
    for (final d in open) {
      if (d.partyType == _type) {
        (byAccount[receiptAccountKey(d)] ??= []).add(d);
      }
    }
    // Every account of the chosen kind from the Agent or Customer
    // Master, with its unpaid invoices; then any invoice whose account
    // is not in the master. An agent is never listed under B2C.
    final masters = [
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        if (p.enabled && p.type == (_type == 'b2b' ? 'agent' : 'customer')) p,
    ];
    final rows = <({
      String key,
      String name,
      String code,
      String phone,
      String partyId,
      List<String> keys,
      List<InvoiceDoc> invoices
    })>[];
    final used = <String>{};
    for (final p in masters) {
      final keys = <String>[];
      if (_type == 'b2b') {
        keys.add('a:${p.id}');
      }
      keys.addAll([
        for (final k in byAccount.keys)
          if (k.startsWith('c:$_type:${p.name.trim().toLowerCase()}:')) k,
      ]);
      final found = [
        for (final k in keys)
          if (byAccount.containsKey(k) && used.add(k)) k,
      ];
      rows.add((
        key: found.isEmpty ? 'p:${p.id}' : found.first,
        name: p.name,
        code: p.code,
        phone: p.phone,
        partyId: p.id,
        keys: found,
        invoices: [for (final k in found) ...byAccount[k]!]
          ..sort((x, y) => (x.createdAt ?? DateTime(2000))
              .compareTo(y.createdAt ?? DateTime(2000))),
      ));
    }
    for (final e in byAccount.entries) {
      if (used.contains(e.key)) continue;
      rows.add((
        key: e.key,
        name: e.value.first.customerName,
        code: '',
        phone: e.value.first.phone,
        partyId: '',
        keys: [e.key],
        invoices: e.value,
      ));
    }

    final mine = rows
            .where((r) => r.keys.contains(_account))
            .firstOrNull
            ?.invoices ??
        const <InvoiceDoc>[];
    // The SAR invoices left out: all of this kind while choosing the
    // account, the chosen account's own once it is chosen.
    final accountKeys =
        rows.where((r) => r.keys.contains(_account)).firstOrNull?.keys ??
            [_account];
    final fxLeft = _account.isEmpty
        ? foreignLeft
        : [
            for (final d in foreignLeft)
              if (accountKeys.contains(receiptAccountKey(d))) d,
          ];
    Widget fxNote() {
      final curs = {for (final d in fxLeft) d.currency}.toList()..sort();
      final n = fxLeft.length;
      return Container(
        key: const ValueKey('combined-fx-note'),
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: cc.warning.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: cc.warning.withValues(alpha: .35)),
        ),
        child: Text(
            '$n ${curs.join(' and ')} invoice${n == 1 ? ' is' : 's are'} not '
            'listed here. '
            '${[for (final c in curs) '$c invoices are paid with Receive payment ($c) on the invoice'].join('. ')}.',
            style: AppType.bodySmall(color: cc.textPrimary)),
      );
    }
    final ticked = [
      for (final d in mine)
        if (_picked.contains(d.id)) d,
    ];
    final amount = _pkr(_amount.text);
    final allocated =
        ticked.fold<num>(0, (a, d) => a + _pkr(_ctl(d.id).text));
    final due = ticked.fold<num>(0, (a, d) => a + d.balancePkr);
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))];
    final tab = AppType.bodySmall().copyWith(
        fontFeatures: const [FontFeature.tabularFigures()]);

    Widget accountList() {
      final q = _q.trim().toLowerCase();
      final shown = [
        for (final r in rows)
          if (q.isEmpty ||
              [
                r.name,
                r.code,
                r.phone,
                for (final d in r.invoices) ...[d.number, d.agencyName],
              ].join(' ').toLowerCase().contains(q))
            r,
      ]..sort((a, b) {
          if (a.invoices.isEmpty != b.invoices.isEmpty) {
            return a.invoices.isEmpty ? 1 : -1;
          }
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      return Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          key: const ValueKey('combined-search'),
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
              isDense: true,
              hintText: _type == 'b2b'
                  ? 'Search agent name, agent code, phone or invoice number'
                  : 'Search customer name, code, phone or invoice number',
              prefixIcon: const Icon(Icons.search, size: 18)),
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
                rows.isEmpty
                    ? _type == 'b2b'
                        ? 'No travel agent is saved yet. Add one under '
                            'Travel Agents.'
                        : 'No customer is saved yet. Add one under Customers.'
                    : 'Nothing matches "$_q".',
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
        for (final r in shown.take(60))
          ListTile(
            key: ValueKey('combined-account-${r.key}'),
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: Icon(
                _type == 'b2b'
                    ? Icons.business_outlined
                    : Icons.person_outline,
                size: 20,
                color: cc.textSecondary),
            title: Text(
                r.code.isEmpty ? r.name : '${r.name}  ·  ${r.code}',
                style: AppType.body().copyWith(fontWeight: FontWeight.w600)),
            subtitle: Text(
                [
                  r.invoices.isEmpty
                      ? 'No unpaid invoice · receive as an advance on account'
                      : '${r.invoices.length} unpaid invoice'
                          '${r.invoices.length == 1 ? '' : 's'}',
                  if (r.phone.isNotEmpty) r.phone,
                ].join(' · '),
                style: AppType.bodySmall(color: cc.textTertiary)),
            trailing: Text(
                r.invoices.isEmpty
                    ? 'Advance'
                    : moneyPkr(
                        r.invoices.fold<num>(0, (a, d) => a + d.balancePkr)),
                style: tab.copyWith(
                    fontWeight: FontWeight.w700,
                    color: r.invoices.isEmpty ? cc.textTertiary : cc.warning)),
            onTap: () {
              if (r.invoices.isEmpty) {
                final root =
                    Navigator.of(context, rootNavigator: true).context;
                Navigator.pop(context);
                showVoucherDialog(root, VoucherType.receipt,
                    partyType: _type == 'b2b' ? 'agent' : 'customer',
                    partyId: r.partyId);
                return;
              }
              setState(() {
                _account = r.key;
                _picked
                  ..clear()
                  ..addAll(r.invoices.map((d) => d.id));
                _error = '';
              });
            },
          ),
      ]);
    }

    // On a phone the share field drops under the invoice line: beside
    // it the number broke mid-word ("MF-INV-20261219-000 / 2").
    final narrow = context.isNarrow;
    Widget shareField(InvoiceDoc d) => SizedBox(
          key: _shareKeys.putIfAbsent(d.id, GlobalKey.new),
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
            decoration:
                const InputDecoration(isDense: true, labelText: 'This payment'),
          ),
        );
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
                        if (narrow)
                          Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: shareField(d)),
                      ]),
                ),
                if (!narrow) ...[
                  const SizedBox(width: 8),
                  shareField(d),
                ],
              ]),
            ),
        ]);

    return EntryDialogShell(
      icon: Icons.payments_outlined,
      title: 'Receive payment',
      subtitle: _account.isEmpty || mine.isEmpty
          ? 'Choose B2B or B2C, then the account that paid.'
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
            label: Text(_busy ? 'Posting…' : 'Post payment'),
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
                        label: Text('B2B · Agent payment')),
                    ButtonSegment(
                        value: 'b2c',
                        icon: Icon(Icons.person_outline, size: 18),
                        label: Text('B2C · Customer payment')),
                  ],
                  selected: {_type},
                  onSelectionChanged: (v) => setState(() => _type = v.first),
                ),
                const SizedBox(height: 12),
                if (fxLeft.isNotEmpty) fxNote(),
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
                      SizedBox(
                        width: inner,
                        child: FxConvert(
                          what: 'Payment',
                          pkr: _amount,
                          onChanged: (p) => setState(() {
                            _fx = p;
                            _error = '';
                            _spread(ticked);
                          }),
                        ),
                      ),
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
                      if (fxLeft.isNotEmpty) fxNote(),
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
