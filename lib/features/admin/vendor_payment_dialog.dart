/// Posting Center › Pay a vendor: choose the vendor, tick its unpaid
/// bills, write the one amount, and it is shared oldest bill first
/// (each share can be changed). One payment number covers the whole
/// payment; every share names the bill it settles.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/doc_numbers.dart';
import '../../data/finance_providers.dart';
import '../../data/fx_api.dart' show fxAmountText, fxFromPkr, fxToPkr;
import '../../data/invoice_costs.dart' show costReversalRef;
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/vendor_payables.dart';
import 'admin_providers.dart';
import 'service_entry_dialog.dart'
    show entryIcon, showVendorBillDialog, showVendorInvoiceDialog;
import 'widgets/entry_shell.dart';

Future<void> showVendorPayment(BuildContext context, {String vendorId = ''}) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => VendorPaymentDialog(vendorId: vendorId),
    );

/// The one Vendor bill door everywhere (owner, 26 Dec): Posting
/// Center and Vouchers both open this. Advance payment keeps its
/// layout; the service cards on top open the service popup.
Future<void> showVendorBill(BuildContext context, {String vendorId = ''}) =>
    showVendorPayment(context, vendorId: vendorId);

class VendorPaymentRefused implements Exception {
  const VendorPaymentRefused(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract interface class VendorPaymentWriter {
  /// Posts every voucher of one payment, or none. Refused when the
  /// payment is already in the ledger or a bill no longer has the
  /// amount outstanding.
  Future<void> post(
    String vendorId,
    List<FinTxn> vouchers, {
    required String logAs,
  });
}

class FirestoreVendorPaymentWriter implements VendorPaymentWriter {
  FirestoreVendorPaymentWriter(this._db, this._me);
  final FirebaseFirestore _db;
  final StaffMember? _me;

  @override
  Future<void> post(
    String vendorId,
    List<FinTxn> vouchers, {
    required String logAs,
  }) async {
    await seedDefaultAccounts();
    // The ledger as it is now, not as the screen last saw it: another
    // desk may have paid one of these bills a moment ago.
    final snap = await _db
        .collection('finTxns')
        .where('partyId', isEqualTo: vendorId)
        .get(const GetOptions(source: Source.server));
    final now = vendorPayables([
      for (final d in snap.docs) FinTxn.fromMap(d.id, d.data()),
    ], vendorId);
    for (final v in vouchers.where((v) => v.voucher == VoucherType.payment)) {
      final bill = now.where((b) => b.bill.id == v.billId).firstOrNull;
      final paying = bill != null && bill.foreign ? v.amountFx : v.amountPkr;
      if (bill == null || paying > bill.outstanding + 0.005) {
        throw VendorPaymentRefused(
          bill == null
              ? 'A bill on this payment is no longer payable. Nothing was '
                    'posted.'
              : '${bill.bill.refNo} now has only ${bill.currency} '
                    '${bill.outstanding} outstanding. Nothing was posted.',
        );
      }
    }
    final col = _db.collection('finTxns');
    final refused = await _db.runTransaction<String?>((tx) async {
      for (final v in vouchers) {
        if ((await tx.get(col.doc(v.id))).exists) {
          return '${v.payGroup} is already in the ledger. Nothing was '
              'posted again.';
        }
      }
      for (final v in vouchers) {
        tx.set(col.doc(v.id), {
          ...v.toMap()..['attachmentData'] = null,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
      }
      tx.set(
        _db.collection('activity').doc(),
        ActivityEntry(
          byEmail: _me?.email ?? '',
          dept: _me?.department.id ?? '',
          action: 'finance',
          summary: logAs,
        ).toMap(),
      );
      return null;
    });
    if (refused != null) throw VendorPaymentRefused(refused);
  }
}

final vendorPaymentWriterProvider = Provider<VendorPaymentWriter>(
  (ref) => FirestoreVendorPaymentWriter(
    FirebaseFirestore.instance,
    ref.watch(staffSelfProvider).value,
  ),
);

String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Rupees the statement has already taken off for bills that are not
/// listed because they await approval: a payment approved on such a
/// bill, earlier money counted on it, its reversal approved while it
/// waits. The bills listed then come to more than the statement, and
/// nothing is wrong.
num _offStatementForWaiting(
  List<VendorPayable> all,
  List<FinTxn> txns,
  String vendorId,
) {
  num sum = 0;
  for (final b in all) {
    if (b.bill.approved) continue;
    for (final p in b.shares) {
      if (p.approved) sum += p.amountPkr;
    }
    sum += b.foreign ? b.earlier * b.bill.fxRate : b.earlier;
  }
  final reversalsOfWaiting = {
    for (final t in txns)
      if (t.voucher == VoucherType.bill &&
          !t.voided &&
          !t.approved &&
          t.partyId == vendorId)
        costReversalRef(t.refNo),
  };
  for (final t in txns) {
    if (t.voucher == VoucherType.journal &&
        isLiveTxn(t) &&
        t.partyId == vendorId &&
        reversalsOfWaiting.contains(t.refNo)) {
      sum += t.amountPkr;
    }
  }
  return money2(sum);
}

num _num(String v) => parseAmount(v) ?? 0;
String _amt(num v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

class VendorPaymentDialog extends ConsumerStatefulWidget {
  const VendorPaymentDialog({super.key, this.vendorId = ''});
  final String vendorId;

  @override
  ConsumerState<VendorPaymentDialog> createState() => _State();
}

class _State extends ConsumerState<VendorPaymentDialog> {
  late String _vendor = widget.vendorId;
  String _q = '';
  final _picked = <String>{};
  final _share = <String, TextEditingController>{};
  bool _manual = false;
  final _amount = TextEditingController();

  /// The rupee side of a foreign payment, kept in step both ways
  /// (owner rule, 25 Dec): PKR typed + ROE fills the foreign amount
  /// automatic, foreign typed fills the rupees. [_lastEdited] is the
  /// side typed last; a rate change moves the other side.
  final _pkr = TextEditingController();
  String _lastEdited = 'fx';
  final _rate = TextEditingController();
  final _reference = TextEditingController();
  final _remarks = TextEditingController();
  String _method = 'Bank Transfer';
  String _accountId = kBankId;
  DateTime _paidAt = DateTime.now();
  String _error = '';
  bool _busy = false;
  String _history = '';

  /// Minted once: a retry posts the same payment, never a second one.
  String? _group;

  @override
  void dispose() {
    for (final c in [
      ..._share.values,
      _amount,
      _pkr,
      _rate,
      _reference,
      _remarks,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctl(String id) =>
      _share.putIfAbsent(id, TextEditingController.new);

  /// Shares the amount over the ticked bills, oldest first.
  void _spread(List<VendorPayable> ticked) {
    final shares = allocateInOrder(_num(_amount.text), [
      for (final b in ticked) b.outstanding,
    ]);
    for (var i = 0; i < ticked.length; i++) {
      _ctl(ticked[i].bill.id).text = shares[i] > 0 ? _amt(shares[i]) : '';
    }
  }

  double get _rateNow =>
      double.tryParse(_rate.text.replaceAll(',', '').trim()) ?? 0;

  void _syncFromFx() {
    final pkr = fxToPkr(_num(_amount.text), _rateNow);
    if (pkr != null) _pkr.text = _amt(pkr);
  }

  void _syncFromPkr(List<VendorPayable> ticked) {
    final fx = fxFromPkr(_num(_pkr.text), _rateNow);
    if (fx != null) {
      _amount.text = fxAmountText(fx);
      _manual = true;
      _spread(ticked);
    }
  }

  void _syncFx(List<VendorPayable> ticked) =>
      _lastEdited == 'pkr' ? _syncFromPkr(ticked) : _syncFromFx();

  Future<void> _post(Party vendor, List<VendorPayable> ticked) async {
    final shares = [
      for (final b in ticked) (bill: b, amount: _num(_ctl(b.bill.id).text)),
    ];
    final amount = _num(_amount.text);
    final allocated = money2(shares.fold<num>(0, (a, s) => a + s.amount));
    final foreign = ticked.isNotEmpty && ticked.first.foreign;
    final rate = double.tryParse(_rate.text.replaceAll(',', '').trim()) ?? 0;
    final account = (ref.read(finAccountsProvider).value ?? const [])
        .where((a) => a.id == _accountId && a.isCash && a.enabled)
        .firstOrNull;
    final problem = ticked.isEmpty
        ? 'Tick the bills being paid.'
        : allocationProblem(shares) ??
              (allocated != money2(amount)
                  ? 'The shares come to ${_amt(allocated)} but the payment is '
                        '${_amt(amount)}. Share the whole payment, or change the '
                        'amount.'
                  : foreign && rate <= 0
                  ? 'Enter the ROE this payment was made at.'
                  : account == null
                  ? 'Choose the cash or bank account paid from.'
                  : null);
    if (problem != null) return setState(() => _error = problem);
    final cur = ticked.first.currency;
    final live = shares.where((s) => s.amount > 0).toList();
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('vpay-confirm-dialog'),
        title: const Text('Post this payment?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$cur ${_amt(amount)} to ${vendor.name} from '
                '${account!.name}'
                '${foreign ? ' at ROE ${_rate.text.trim()} = ${moneyPkr(money2(amount * rate))}' : ''}.',
              ),
              const SizedBox(height: 8),
              for (final s in live)
                Text(
                  '${s.bill.bill.refNo}: $cur ${_amt(s.amount)}'
                  '${money2(s.bill.outstanding - s.amount) <= 0 ? '  (settled)' : '  ($cur ${_amt(money2(s.bill.outstanding - s.amount))} left)'}',
                  style: AppType.bodySmall(),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back'),
          ),
          FilledButton(
            key: const ValueKey('vpay-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Post payment'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final group = _group ??= docNumber('MF-VPV');
    final perms = ref.read(finPermsProvider);
    final vouchers = buildVendorPayment(
      group: group,
      vendorId: vendor.id,
      vendorName: vendor.name,
      shares: live,
      cashAccountId: account!.id,
      date: _paidAt,
      method: _method,
      by: perms.email,
      approved: perms.can('approve'),
      payRate: foreign ? rate : 0,
      reference: _reference.text,
      remarks: _remarks.text,
    );
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(vendorPaymentWriterProvider)
          .post(
            vendor.id,
            vouchers,
            logAs:
                'Vendor payment $group: $cur ${_amt(amount)} to '
                '${vendor.name} ($_method) over ${live.length} bill'
                '${live.length == 1 ? '' : 's'}: '
                '${[for (final s in live) '${s.bill.bill.refNo} ${_amt(s.amount)}'].join(', ')}',
          );
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(
            '$cur ${_amt(amount)} paid to ${vendor.name} from '
            '${account.name}, shared over ${live.length} bill'
            '${live.length == 1 ? '' : 's'}. Payment $group.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is VendorPaymentRefused
            ? e.message
            : 'The payment was not posted. Check the connection and try '
                  'again.';
      });
    }
  }

  Widget _chooseVendor(List<Party> vendors, List<FinTxn> txns) {
    final q = _q.trim().toLowerCase();
    final shown = [
      for (final v in vendors)
        if (q.isEmpty ||
            v.name.toLowerCase().contains(q) ||
            v.code.toLowerCase().contains(q) ||
            v.phone.contains(q) ||
            v.email.toLowerCase().contains(q))
          v,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('vpay-search'),
          autofocus: true,
          onChanged: (v) => setState(() => _q = v),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search, size: 20),
            labelText: 'Search vendor name, code, phone or email',
          ),
        ),
        const SizedBox(height: 10),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              vendors.isEmpty
                  ? 'There are no vendors yet. Add one in Vendors.'
                  : 'No vendor matches "$_q".',
              style: AppType.bodySmall(color: cc.textSecondary),
            ),
          ),
        for (final v in shown)
          Builder(
            builder: (context) {
              final open = [
                for (final b in vendorPayables(txns, v.id))
                  if (!b.settled) b,
              ];
              final owed = open.fold<num>(0, (s, b) => s + b.outstandingPkr);
              // The statement stands beside the bills when they differ:
              // money of a gone bill, a bill or payment awaiting approval.
              final owe = partyBalance(v, txns);
              return Material(
                color: Colors.transparent,
                child: ListTile(
                  key: ValueKey('vpay-vendor-${v.id}'),
                  dense: true,
                  leading: const Icon(Icons.storefront_outlined, size: 20),
                  title: Text(
                    '${v.code.isEmpty ? '' : '${v.code} · '}${v.name}'
                    '${v.enabled ? '' : ' (disabled)'}',
                  ),
                  subtitle: Text(
                    (open.isEmpty
                            ? 'Nothing outstanding'
                            : '${open.length} unpaid bill${open.length == 1 ? '' : 's'}'
                                  ' · ${moneyPkr(owed)} outstanding') +
                        ((owed - owe).abs() <= 1
                            ? ''
                            : owe < 0
                            ? ' · ${moneyPkr(-owe)} '
                                  '${partyBalanceWords(false, owe)}'
                            : ' · statement ${moneyPkr(owe)}'),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => setState(() {
                    _vendor = v.id;
                    _picked.clear();
                    _error = '';
                  }),
                ),
              );
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final txns = ref.watch(finTxnsProvider).value ?? const <FinTxn>[];
    // One that was switched off is still paid while a bill of his is open.
    final vendors = [
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        if (p.type == 'vendor' &&
            (p.enabled ||
                p.id == _vendor ||
                vendorPayables(txns, p.id).any((b) => !b.settled)))
          p,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final vendor = vendors.where((v) => v.id == _vendor).firstOrNull;
    final all = vendor == null
        ? const <VendorPayable>[]
        : vendorPayables(txns, vendor.id);
    final open = [
      for (final b in all)
        if (!b.settled) b,
    ];
    final ticked = [
      for (final b in open)
        if (_picked.contains(b.bill.id)) b,
    ];
    // Money paid for a bill that was voided or replaced later stands on
    // the vendor's account and on no bill, so the bills can come to more
    // than we owe. Say so before it is paid a second time.
    final owe = vendor == null ? 0 : partyBalance(vendor, txns);
    final listed = money2(
      open
          .where((b) => b.bill.approved)
          .fold<num>(0, (s, b) => s + b.outstandingPkr),
    );
    final offStatement = vendor == null
        ? 0
        : _offStatementForWaiting(all, txns, vendor.id);
    final overList = vendor == null || listed <= owe + offStatement + 1
        ? ''
        : open.isEmpty
        ? '${vendor.name} is paid ahead by ${moneyPkr(-owe)} although no '
              'bill is open. Look at its statement before paying.'
        : owe > 0
        ? 'We owe ${vendor.name} ${moneyPkr(owe)} in all. The bills '
              'below come to more. Look at its statement before paying.'
        : owe < 0
        ? '${vendor.name} is paid ahead by ${moneyPkr(-owe)}, '
              'although bills are listed below. Look at its '
              'statement before paying.'
        : 'We owe ${vendor.name} nothing, although bills are '
              'listed below. Look at its statement before paying.';
    final overLine = overList.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                overList,
                key: const ValueKey('vpay-owe-less'),
                style: AppType.body(
                  color: cc.warning,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          );
    // One payment is in one currency: the first ticked bill sets it.
    final cur = ticked.isEmpty ? '' : ticked.first.currency;
    final foreign = ticked.isNotEmpty && ticked.first.foreign;
    final selTotal = ticked.fold<num>(0, (s, b) => s + b.total);
    final selPaid = ticked.fold<num>(0, (s, b) => s + b.paid);
    final selDue = money2(ticked.fold<num>(0, (s, b) => s + b.outstanding));
    final amount = _num(_amount.text);
    final allocated = money2(
      ticked.fold<num>(0, (s, b) => s + _num(_ctl(b.bill.id).text)),
    );
    final tab = AppType.bodySmall().copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget cell(String t, {double? w, bool right = false, bool bold = false}) {
      final text = Text(
        t,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: right ? TextAlign.right : TextAlign.left,
        style: tab.copyWith(fontWeight: bold ? FontWeight.w700 : null),
      );
      return w == null
          ? Expanded(child: text)
          : SizedBox(width: w, child: text);
    }

    Widget fact(String label, String value, {Color? color, Key? key}) =>
        SizedBox(
          width: 150,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: AppType.eyebrow(color: cc.textTertiary),
              ),
              Text(
                value,
                key: key,
                style: AppType.body(color: color ?? cc.textPrimary).copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        );

    // The parts of one bill, laid out as a row on a laptop and as a card
    // on a phone, where the row ran past the edge.
    Widget tick(VendorPayable b) => SizedBox(
      width: 40,
      child: Checkbox(
        key: ValueKey('vpay-tick-${b.bill.id}'),
        value: _picked.contains(b.bill.id),
        // Bills in another currency are paid separately.
        onChanged:
            cur.isNotEmpty && b.currency != cur && !_picked.contains(b.bill.id)
            ? null
            : (v) => setState(() {
                _error = '';
                v == true ? _picked.add(b.bill.id) : _picked.remove(b.bill.id);
                if (v != true) _ctl(b.bill.id).clear();
                final now = [
                  for (final x in open)
                    if (_picked.contains(x.bill.id)) x,
                ];
                // Nothing typed yet: pay what is ticked in full.
                if (!_manual) {
                  _amount.text = _amt(
                    money2(now.fold<num>(0, (s, x) => s + x.outstanding)),
                  );
                  if (now.isNotEmpty &&
                      now.first.foreign &&
                      _rate.text.trim().isEmpty) {
                    _rate.text = '${now.first.bill.fxRate}';
                  }
                }
                _spread(now);
                if (now.isNotEmpty && now.first.foreign) {
                  _lastEdited = 'fx';
                  _syncFromFx();
                }
              }),
      ),
    );
    Widget words(VendorPayable b) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            b.invoiceNumber.isEmpty
                ? b.bill.refNo
                : '${b.invoiceNumber}  (${b.bill.refNo.substring(b.invoiceNumber.length + 1)})',
            style: tab.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            [
              b.service,
              _day(b.bill.date),
              b.bill.description,
            ].where((x) => x.isNotEmpty).join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySmall(
              color: cc.textTertiary,
            ).copyWith(fontSize: 11.5),
          ),
          if (b.foreign)
            Text(
              'Booked at ROE ${b.bill.fxRate} = '
              '${moneyPkr(b.bill.amountPkr)}',
              style: AppType.bodySmall(
                color: cc.textTertiary,
              ).copyWith(fontSize: 11.5),
            ),
        ],
      ),
    );
    Widget share(VendorPayable b) => SizedBox(
      width: 118,
      child: TextField(
        key: ValueKey('vpay-share-${b.bill.id}'),
        controller: _ctl(b.bill.id),
        enabled: _picked.contains(b.bill.id),
        textAlign: TextAlign.right,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: tab.copyWith(fontWeight: FontWeight.w700),
        onChanged: (_) => setState(() => _error = ''),
        decoration: const InputDecoration(isDense: true),
      ),
    );
    Widget history(VendorPayable b) => SizedBox(
      width: 36,
      child: IconButton(
        key: ValueKey('vpay-history-${b.bill.id}'),
        tooltip: 'Payments on this bill',
        visualDensity: VisualDensity.compact,
        icon: Icon(
          _history == b.bill.id ? Icons.expand_less : Icons.history,
          size: 18,
        ),
        onPressed: () =>
            setState(() => _history = _history == b.bill.id ? '' : b.bill.id),
      ),
    );
    final phone = MediaQuery.sizeOf(context).width < 600;

    final bills = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?overLine,
        if (!phone)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: DefaultTextStyle.merge(
              style: AppType.eyebrow(color: cc.textTertiary),
              child: Row(
                children: [
                  const SizedBox(width: 40),
                  cell('Invoice / bill · service · date'),
                  cell('Total', w: 96, right: true),
                  cell('Paid', w: 96, right: true),
                  cell('Outstanding', w: 104, right: true),
                  const SizedBox(width: 8),
                  const SizedBox(width: 118, child: Text('This payment')),
                  const SizedBox(width: 36),
                ],
              ),
            ),
          ),
        for (final b in open) ...[
          Container(
            key: ValueKey('vpay-bill-${b.bill.id}'),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: cc.line)),
            ),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: phone
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [tick(b), words(b)],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(40, 4, 0, 4),
                        child: Text(
                          'Total ${b.currency} ${_amt(b.total)} · paid '
                          '${_amt(b.paid)} · outstanding ${b.currency} '
                          '${_amt(b.outstanding)}',
                          style: tab.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Row(
                        children: [
                          const SizedBox(width: 40),
                          const Expanded(child: Text('This payment')),
                          const SizedBox(width: 8),
                          share(b),
                          history(b),
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      tick(b),
                      words(b),
                      cell(
                        '${b.currency} ${_amt(b.total)}',
                        w: 96,
                        right: true,
                      ),
                      cell(_amt(b.paid), w: 96, right: true),
                      cell(
                        '${b.currency} ${_amt(b.outstanding)}',
                        w: 104,
                        right: true,
                        bold: true,
                      ),
                      const SizedBox(width: 8),
                      share(b),
                      history(b),
                    ],
                  ),
          ),
          if (_history == b.bill.id)
            Padding(
              padding: const EdgeInsets.fromLTRB(40, 0, 0, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (b.shares.isEmpty && b.earlier <= 0)
                    Text(
                      'No payment yet.',
                      style: AppType.bodySmall(color: cc.textTertiary),
                    ),
                  for (final p in b.shares)
                    // Only what is known: an older payment may have no
                    // number and no name, and "· · by" said nothing.
                    Text(
                      [
                        _day(p.date),
                        p.payGroup,
                        '${b.foreign ? '${p.currency} ${_amt(p.amountFx)} at ROE ${p.fxRate} = ' : ''}'
                            '${moneyPkr(p.amountPkr)}',
                        if (p.createdBy.isNotEmpty) 'by ${p.createdBy}',
                        if (!p.approved) 'awaiting approval',
                      ].where((x) => x.isNotEmpty).join(' · '),
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                  if (b.earlier > 0)
                    Text(
                      '${b.currency} ${_amt(b.earlier)} counted from '
                      'earlier payments that named no bill.',
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                ],
              ),
            ),
        ],
      ],
    );

    return EntryDialogShell(
      icon: Icons.account_balance_wallet_outlined,
      title: 'Vendor bill',
      subtitle: vendor == null
          ? 'Choose the vendor. Its unpaid bills are listed next.'
          : '${vendor.code.isEmpty ? '' : '${vendor.code} · '}${vendor.name}'
                '  ·  ${open.length} unpaid bill${open.length == 1 ? '' : 's'}',
      maxWidth: 940,
      error: _error,
      canClose: !_busy,
      info: vendor == null || ticked.isEmpty
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Shared $cur ${_amt(allocated)} of $cur ${_amt(amount)}',
                  key: const ValueKey('vpay-allocated'),
                  style: AppType.body().copyWith(
                    fontWeight: FontWeight.w700,
                    color: allocated == money2(amount) && amount > 0
                        ? cc.success
                        : cc.warning,
                  ),
                ),
                Text(
                  'Outstanding after this: $cur '
                  '${_amt(money2(selDue - allocated))}',
                  key: const ValueKey('vpay-after'),
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
              ],
            ),
      actions: [
        if (vendor != null) ...[
          TextButton(
            key: const ValueKey('vpay-change'),
            onPressed: _busy
                ? null
                : () => setState(() {
                    _vendor = '';
                    _picked.clear();
                    _manual = false;
                    _amount.clear();
                    _pkr.clear();
                    _error = '';
                  }),
            child: const Text('Change vendor'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('vpay-new-invoice'),
            onPressed: _busy
                ? null
                : () => showVendorInvoiceDialog(context, vendor.id),
            icon: const Icon(Icons.post_add_outlined, size: 18),
            label: const Text('New bill'),
          ),
        ],
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (vendor != null && open.isNotEmpty)
          FilledButton.icon(
            key: const ValueKey('vpay-post'),
            onPressed: _busy ? null : () => _post(vendor, ticked),
            icon: const Icon(Icons.check, size: 18),
            label: Text(_busy ? 'Posting…' : 'Post payment'),
          ),
      ],
      body: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Service cards (owner, 26 Dec): advance payment keeps
            // this layout as it is; a service card opens that
            // service's popup with every invoice field, where the
            // agent/customer and margin are optional.
            Wrap(
              key: const ValueKey('vpay-service-cards'),
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (id, label) in const [
                  ('advance', 'Advance payment'),
                  ('ticket', 'Air ticket'),
                  ('visa', 'Visa'),
                  ('hotel', 'Hotel'),
                  ('transport', 'Transport'),
                  ('umrah', 'Umrah package'),
                  ('hajj', 'Hajj package'),
                  ('tour', 'International tour'),
                ])
                  ChoiceChip(
                    key: ValueKey('vpay-service-$id'),
                    avatar: Icon(
                      id == 'advance'
                          ? Icons.account_balance_wallet_outlined
                          : entryIcon(id),
                      size: 16,
                    ),
                    label: Text(label),
                    selected: id == 'advance',
                    onSelected: _busy
                        ? null
                        : (_) {
                            if (id == 'advance') return;
                            showVendorBillDialog(
                              context,
                              vendorId: vendor?.id ?? '',
                              service: id,
                            );
                          },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (vendor == null)
              _chooseVendor(vendors, txns)
            else
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EntrySection(
                    'UNPAID BILLS',
                    Icons.receipt_long_outlined,
                    open.isEmpty
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ?overLine,
                              Text(
                                all.isEmpty
                                    ? '${vendor.name} has no bill yet.'
                                    : 'Every bill of ${vendor.name} is '
                                          'settled.',
                                key: const ValueKey('vpay-none'),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Choose a service above to record what '
                                'this vendor has billed.',
                                style: AppType.bodySmall(
                                  color: cc.textSecondary,
                                ),
                              ),
                            ],
                          )
                        : bills,
                  ),
                  if (ticked.isNotEmpty) ...[
                    EntrySection(
                      'SELECTED',
                      Icons.functions,
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          fact(
                            'Bills total',
                            '$cur ${_amt(selTotal)}',
                            key: const ValueKey('vpay-sel-total'),
                          ),
                          fact(
                            'Already paid',
                            '$cur ${_amt(selPaid)}',
                            key: const ValueKey('vpay-sel-paid'),
                          ),
                          fact(
                            'Outstanding',
                            '$cur ${_amt(selDue)}',
                            color: cc.warning,
                            key: const ValueKey('vpay-sel-due'),
                          ),
                          fact(
                            'This payment',
                            '$cur ${_amt(amount)}',
                            key: const ValueKey('vpay-sel-pay'),
                          ),
                          fact(
                            'Left after',
                            '$cur ${_amt(money2(selDue - allocated))}',
                            color: selDue - allocated <= 0
                                ? cc.success
                                : cc.textPrimary,
                            key: const ValueKey('vpay-sel-left'),
                          ),
                        ],
                      ),
                    ),
                    EntrySection(
                      'PAYMENT',
                      Icons.payments_outlined,
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          SizedBox(
                            width: 170,
                            child: TextField(
                              key: const ValueKey('vpay-amount'),
                              controller: _amount,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) => setState(() {
                                _manual = true;
                                _error = '';
                                _lastEdited = 'fx';
                                _spread(ticked);
                                if (foreign) _syncFromFx();
                              }),
                              decoration: InputDecoration(
                                labelText: 'Amount paid ($cur) *',
                              ),
                            ),
                          ),
                          if (foreign)
                            SizedBox(
                              width: 130,
                              child: TextField(
                                key: const ValueKey('vpay-rate'),
                                controller: _rate,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => setState(() {
                                  _error = '';
                                  _syncFx(ticked);
                                }),
                                decoration: const InputDecoration(
                                  labelText: 'ROE paid at *',
                                ),
                              ),
                            ),
                          if (foreign)
                            SizedBox(
                              width: 190,
                              child: TextField(
                                key: const ValueKey('vpay-pkr'),
                                controller: _pkr,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => setState(() {
                                  _error = '';
                                  _lastEdited = 'pkr';
                                  _syncFromPkr(ticked);
                                }),
                                decoration: InputDecoration(
                                  labelText: 'Amount paid (PKR)',
                                  helperText:
                                      'Type rupees and the ROE — '
                                      'the $cur amount fills in automatic.',
                                ),
                              ),
                            ),
                          SizedBox(
                            width: 180,
                            child: DropdownButtonFormField<String>(
                              key: const ValueKey('vpay-method'),
                              initialValue: _method,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Method',
                              ),
                              items: [
                                for (final m in kPaymentMethods)
                                  DropdownMenuItem(value: m, child: Text(m)),
                              ],
                              onChanged: (v) =>
                                  setState(() => _method = v ?? _method),
                            ),
                          ),
                          SizedBox(
                            width: 240,
                            child: CashAccountField(
                              value: _accountId,
                              label: 'Paid from *',
                              onChanged: (v) => setState(() => _accountId = v),
                            ),
                          ),
                          SizedBox(
                            width: 170,
                            child: InkWell(
                              key: const ValueKey('vpay-date'),
                              onTap: () async {
                                final d = await showDatePicker(
                                  context: context,
                                  initialDate: _paidAt,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime.now(),
                                );
                                if (d != null) setState(() => _paidAt = d);
                              },
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Paid on',
                                  suffixIcon: Icon(
                                    Icons.event_outlined,
                                    size: 18,
                                  ),
                                ),
                                child: Text(_day(_paidAt)),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 220,
                            child: TextField(
                              key: const ValueKey('vpay-reference'),
                              controller: _reference,
                              decoration: const InputDecoration(
                                labelText: 'Bank or cheque reference',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 300,
                            child: TextField(
                              key: const ValueKey('vpay-remarks'),
                              controller: _remarks,
                              decoration: const InputDecoration(
                                labelText: 'Remarks',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}
