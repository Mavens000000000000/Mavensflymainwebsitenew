/// One payment received from an agent or a customer: choose the account, or
/// open one, tick the invoices it is for, write the one amount, and it is
/// shared oldest invoice first (each share can be changed). What is not
/// shared stays on the account, an advance: all of it when the account has
/// no unpaid invoice or the money is not for them. One receipt number covers
/// the whole payment.
///
/// The unpaid invoices of the account are asked for when it is chosen: the
/// screens hold the newest papers only, and an older invoice is owed as much.
///
/// The parts are posted one after another. When that stops half-way, the
/// window keeps the payment exactly as it was asked and Post payment sends
/// it again: the repository knows the parts it has already. Shared out
/// afresh over the invoices that still owe, its money would be posted twice.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/invoice_pdf.dart';
import '../../core/utils/format.dart';
import '../../data/dept_scope.dart' show viewScopeOf;
import '../../data/finance_providers.dart';
import '../../data/fx_api.dart' show fxAmountText, fxRateText;
import '../../data/invoice_payment.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/safeguards_api.dart' show monthKey, monthName;
import 'admin_finance.dart' show showPartyDialog;
import 'admin_providers.dart';
import 'excess_allocation_dialog.dart' show booksFetchProvider;
import 'invoice_posting_queue.dart' show canPostLedger;
import 'receive_payment_dialog.dart' show InvoicePayment;
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart' show confirmDialog, deniedWords, failureText, rs;
import 'widgets/entry_shell.dart';
import 'widgets/fx_convert.dart';

/// Opens the window, on [startWith]'s account with that invoice ticked and
/// [typed] filled in when they are given. Answers the receipts it posted: none
/// when it was closed without posting, and those of a payment that was left
/// half posted.
///
/// [number] is the payment's number when whoever opens it may open it again
/// for the same money ([newPaymentNumber]).
Future<List<InvoiceDoc>> showCombinedReceipt(BuildContext context,
        {InvoiceDoc? startWith,
        InvoicePayment? typed,
        String number = ''}) async =>
    await showDialog<List<InvoiceDoc>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CombinedReceiptDialog(
            startWith: startWith, typed: typed, number: number)) ??
    const [];

/// The number of a payment that is made now, from the time of day down to the
/// hundredth of a second. Two desks press Post payment in one second now and
/// then, and the number is looked for before either of them has posted: with
/// the second alone both payments got one number.
String newPaymentNumber([DateTime? at]) {
  final now = at ?? DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return 'MF-CRV-${two(now.year % 100)}${two(now.month)}${two(now.day)}'
      '-${two(now.hour)}${two(now.minute)}${two(now.second)}'
      '${two(now.millisecond ~/ 10)}';
}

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

/// The whole payment as one printable document: a line per invoice, and one
/// for what stays on the account. A payment that is all on account is its own
/// receipt already.
///
/// It carries the payment's number [group], or that of its part on account
/// when another desk's payment of the same second holds the first. A line says
/// the riyals or dollars its money came in, as the receipt of that part does.
/// When every part was voided the paper says so.
InvoiceDoc combinedReceiptDoc(String group, List<InvoiceDoc> parts) {
  if (parts.length == 1 && parts.single.onAccount) return parts.single;
  final first = parts.first;
  final numbers = [
    for (final r in parts)
      if (!r.moneyOnAccount) r.relatedNumber ?? '',
  ];
  return InvoiceDoc(
    number: parts.where((r) => r.onAccount).firstOrNull?.number ?? group,
    kind: 'receipt',
    partyType: first.partyType,
    customerName: first.customerName,
    agencyName: first.agencyName,
    phone: first.phone,
    email: first.email,
    dept: first.dept,
    serviceCategory: first.serviceCategory,
    items: [
      for (final r in parts)
        InvoiceItem(title: _lineOf(r), unitPkr: r.paidPkr),
    ],
    paidPkr: parts.fold(0, (a, r) => a + r.paidPkr),
    status: parts.every((r) => r.status == 'cancelled') ? 'cancelled' : 'paid',
    notes: first.notes.replaceFirst('Combined receipt $group · ', ''),
    createdBy: first.createdBy,
    createdAt: first.createdAt,
    paidAt: first.paidAt,
    paymentMethod: first.paymentMethod,
    relatedNumber: numbers.isEmpty ? null : numbers.join(', '),
    payerName: first.payerName,
  );
}

/// The line of one part on the paper of its payment, in the words its own
/// receipt has: `Payment against MF-INV-…: SAR 500 at 76`.
String _lineOf(InvoiceDoc r) {
  final what = r.onAccount
      ? kOnAccountLine
      : r.moneyOnAccount
          ? 'Payment on account'
          : 'Payment against ${r.relatedNumber ?? ''}';
  return r.isForeign && r.totalFx > 0
      ? '$what: ${r.currency} ${r.totalFx} at ${r.fxRate}'
      : what;
}

/// What is printed and sent for [receipt] from a list: the paper of the whole
/// payment, whichever part of it was opened, as it was given when the payment
/// was posted, with a line for each invoice and one for what stays on the
/// account. One payment has one paper under one number. A receipt that was
/// taken on one invoice alone is its own paper.
///
/// A payment that was voided is voided as a whole, and its paper says VOID for
/// all of it. Where one part was voided by itself (before 23 Dec 2026) the
/// paper of what still counts leaves it out, and its own paper says VOID.
///
/// [all] is what the list has, [voided] the numbers whose entry was voided, and
/// [ledger] the entries, for who can read them ([otherPartsOf]).
InvoiceDoc receiptPaper(InvoiceDoc receipt, Iterable<InvoiceDoc> all,
    {Set<String> voided = const {}, Iterable<FinTxn> ledger = const []}) {
  if (receipt.kind != 'receipt') return receipt;
  final gone = receipt.status == 'cancelled' ||
      voided.contains(receipt.number) ||
      ledger.any((t) =>
          t.voided &&
          t.voucher == VoucherType.receipt &&
          t.refNo == receipt.number);
  InvoiceDoc stands(InvoiceDoc d) => gone && d.status != 'cancelled'
      ? InvoiceDoc.fromMap(d.id, {...d.toMap(), 'status': 'cancelled'})
      : d;
  if (receipt.receiptGroup.isEmpty) return stands(receipt);
  final parts = [
    receipt,
    ...otherPartsOf(receipt, all, voided: voided, ledger: ledger, gone: gone),
  ]..sort(_asPosted);
  return combinedReceiptDoc(
      receipt.receiptGroup, [for (final d in parts) stands(d)]);
}

/// The parts of a payment in the order they were posted: over the invoices,
/// oldest first, and what stays on the account last.
int _asPosted(InvoiceDoc a, InvoiceDoc b) {
  if (a.onAccount != b.onAccount) return a.onAccount ? 1 : -1;
  final at = (a.createdAt ?? DateTime(2000))
      .compareTo(b.createdAt ?? DateTime(2000));
  return at != 0 ? at : a.number.compareTo(b.number);
}

/// The numbers of the receipts whose entry was voided. A login that cannot
/// read the ledger does not know them.
Set<String> voidedReceipts(WidgetRef ref) => {
      for (final t in ledgerInHand(ref))
        if (t.voided && t.voucher == VoucherType.receipt) t.refNo,
    };

/// The entries of the ledger, as the screens have them; none for a login that
/// cannot read it.
List<FinTxn> ledgerInHand(WidgetRef ref) =>
    canPostLedger(ref.read(staffSelfProvider).value)
        ? ref.read(finTxnsProvider).value ?? const []
        : const [];

/// Whether this login reads the papers of every department. A selling desk has
/// its own only: of a payment over several desks' invoices it sees its part,
/// and what the whole came to is not for it to say.
bool seesEveryPaper(WidgetRef ref) =>
    viewScopeOf(ref.read(staffSelfProvider).value)?.all ?? false;

/// The other parts of [receipt]'s payment, as the screens have them; with
/// [gone] those that were voided.
List<InvoiceDoc> otherParts(WidgetRef ref, InvoiceDoc receipt,
        {bool gone = false}) =>
    receipt.receiptGroup.isEmpty || !seesEveryPaper(ref)
        ? const []
        : otherPartsOf(
            receipt, ref.read(invoicesProvider).value ?? const [],
            voided: voidedReceipts(ref), ledger: ledgerInHand(ref), gone: gone);

/// Said before the receipt [receipt] is deleted, when it is one part of a
/// payment: the rest stays in the books. Null for any other receipt. (A void
/// takes the whole payment.)
String? removedPartNote(WidgetRef ref, InvoiceDoc receipt) {
  final others = otherParts(ref, receipt);
  return others.isEmpty
      ? null
      : partOfPaymentText(receipt, others,
          then: ' and stays there. If the whole payment did not come, delete '
              '${others.length == 1 ? 'that receipt' : 'those receipts'} too');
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
String _lower(String s) =>
    s.isEmpty ? s : '${s[0].toLowerCase()}${s.substring(1)}';

/// What the part of a payment that is on no invoice is called here.
const _onAccount = 'On account (advance)';

/// Said of an account with nothing to share a payment over. Its SAR or USD
/// invoices are unpaid all the same.
String _noInvoice(_Account a) =>
    a.foreign.isEmpty ? 'No unpaid invoice' : 'No unpaid invoice in rupees';

/// The same in the list, which knows the newest papers only: an account is
/// asked about when it is chosen.
String _noRecentInvoice(_Account a) =>
    'No unpaid ${a.foreign.isEmpty ? '' : 'rupee '}invoice in the recent list';

/// How many accounts of each heading are shown before "Show all".
const _shownFirst = 40;

/// Whether the unpaid invoices of the chosen account were read.
enum _Read { no, reading, done, failed }

/// The reason a posting gives, without the steps it adds for a payment that
/// is recorded alone ("close this window … record the payment once more"):
/// this window says its own, and those would have the money posted twice.
///
/// A posting that stopped half-way says "… is not posted yet: [why]. Press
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
    ' Close this window, open it again and record the payment once more.',
    ' Close this window, open it again and choose the account.',
    ' Nothing was posted.',
  ]) {
    if (words.endsWith(tail)) {
      words = words.substring(0, words.length - tail.length);
    }
  }
  return words.endsWith('.') ? words.substring(0, words.length - 1) : words;
}

/// The words of a refusal that posted nothing, for the foot of the window:
/// the repository's own sentence, and "Nothing was posted" said once. Where
/// Paid on an invoice has moved ([paidMovedText]), the way out of this window
/// (Share again, then Post payment) stands in place of the one that closed
/// it; money that is in the books already under this payment's number does
/// leave no other way than to close it.
String combinedRefusalWords(Object e) {
  var words = failureText(e);
  const oldWay = ' Close this window, open it again and post only what '
      'is not posted yet.';
  if (words.startsWith('Paid on ') && words.endsWith(oldWay)) {
    words = '${words.substring(0, words.length - oldWay.length)} Press '
        'Share again, then Post payment.';
  }
  return words.toLowerCase().contains('nothing was posted')
      ? words
      : 'Nothing was posted. $words';
}

/// Whether [reason] is a line that broke: the answer may be what was lost, and
/// not the money.
bool _noAnswer(String reason) =>
    reason.toLowerCase().startsWith('the connection failed');

/// Said then of [what]: neither that it is posted nor that it is not.
String _notKnownText(String what, {bool several = false}) =>
    'The connection failed, so it is not known whether $what '
    '${several ? 'were' : 'was'} posted. Press Post payment again; what is '
    'posted is not posted twice.';

/// What the window says when some shares are in the ledger and one part
/// stopped: `Rs 50,000 is posted on MF-INV-…0001. Rs 60,000 is not posted:
/// [reason]. Press Post payment again to post only what is not posted yet.`
/// [onAccountPkr] is the part on no invoice, which is posted last.
String stoppedHalfWayText(
    {required List<InvoiceDoc> posted,
    required List<({InvoiceDoc invoice, num amountPkr})> shares,
    num onAccountPkr = 0,
    required String reason}) {
  final done = posted.fold<num>(0, (s, r) => s + r.paidPkr);
  final total = shares.fold<num>(onAccountPkr, (s, x) => s + x.amountPkr);
  final left = partOnAccount(money2(total - done), onAccountPkr);
  return '${rs(done)} is posted on '
      '${[for (final r in posted) r.relatedNumber ?? ''].join(', ')}. '
      '${_noAnswer(reason) ? _notKnownText('the other $left') : '$left is not posted: '
          '$reason. Press Post payment again to post only what is not posted yet.'}';
}

/// What the window says when the second press could not post the rest
/// either: `Nothing was posted this time. Rs 50,000 stays posted on
/// MF-INV-…0001. Rs 60,000 for MF-INV-…0002 was not posted: [reason].
/// Record only that Rs 60,000 later.`
String nothingThisTimeText(
    {required List<InvoiceDoc> posted,
    required List<({InvoiceDoc invoice, num amountPkr})> shares,
    num onAccountPkr = 0,
    required String reason}) {
  final done = posted.fold<num>(0, (s, r) => s + r.paidPkr);
  final numbers = {for (final r in posted) r.relatedNumber};
  final shared = [
    for (final s in shares)
      if (!numbers.contains(s.invoice.number)) s,
  ];
  final left = [
    for (final s in shared) '${rs(s.amountPkr)} for ${s.invoice.number}',
    if (onAccountPkr > 0) '${rs(onAccountPkr)} on account',
  ];
  final leftPkr =
      money2(shared.fold<num>(onAccountPkr, (a, s) => a + s.amountPkr));
  if (_noAnswer(reason)) {
    return '${rs(done)} is posted on '
        '${[for (final r in posted) r.relatedNumber ?? ''].join(', ')}. '
        '${_notKnownText(_list(left), several: left.length > 1)}';
  }
  return 'Nothing was posted this time. ${rs(done)} stays posted on '
      '${[for (final r in posted) r.relatedNumber ?? ''].join(', ')}. '
      '${_list(left)} ${left.length == 1 ? 'was' : 'were'} not posted: '
      '$reason. Record only that ${rs(leftPkr)} later.';
}

/// What the bar at the foot of the page says of a payment that is posted. Its
/// words take the whole bar and the receipt's number stands in one piece. The
/// button is beside them where there is room, else under them: a bar's own
/// button leaves two fifths of it empty on a phone.
class _PostedWords extends StatelessWidget {
  const _PostedWords(
      {required this.went,
      required this.number,
      required this.waits,
      required this.onPrint});
  final String went, number, waits;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, bar) {
        final beside = bar.maxWidth >= 560;
        final words = Padding(
          padding: EdgeInsets.fromLTRB(0, 14, 8, beside ? 14 : 0),
          child: Wrap(spacing: 4, children: [
            Text(went),
            FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Receipt $number.', softWrap: false)),
            if (waits.isNotEmpty) Text(waits),
          ]),
        );
        final button =
            SnackBarAction(label: 'Print receipt', onPressed: onPrint);
        return beside
            ? Row(children: [Expanded(child: words), button])
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                    words,
                    Align(alignment: Alignment.centerRight, child: button),
                  ]);
      });
}

/// One payment as it was asked for: who paid, its shares, and what of it is
/// on no invoice.
typedef _Payment = ({
  String group,
  Party from,
  num amountPkr,
  List<({InvoiceDoc invoice, num amountPkr})> shares,
  num onAccountPkr,
  FinAccount account,
  String method,
  DateTime paidAt,
  String reference,
  String payer,
  String remarks,
  String currency,
  double fxRate,
});

/// An account of the list: an agent or customer of the master, or the
/// account of an invoice that is in none (its [party] then has no id, or that
/// of an account that is switched off).
typedef _Account = ({
  /// The name of its row.
  String key,
  Party party,

  /// What its invoices go by ([receiptAccountKey]).
  Set<String> keys,

  /// Its unpaid rupee invoices, oldest first, and those in SAR or USD.
  List<InvoiceDoc> invoices,
  List<InvoiceDoc> foreign,

  /// The name of the account its invoices stand on, when that is another one
  /// than they say: the agent, say, whose phone the customer has. Else ''.
  String on,
});

/// The accounts of one kind, and which of them an invoice is on.
class _Masters {
  /// [standsOn] is the account the sale of an invoice is posted to, by the id
  /// or the number of the invoice, as far as it is known.
  _Masters(Iterable<Party> parties, this.type, {this.standsOn = const {}})
      : accounts = [
          for (final p in parties)
            if (p.enabled && p.type == kindOf(type)) p,
        ],
        off = [
          for (final p in parties)
            if (!p.enabled && p.type == kindOf(type)) p,
        ] {
    // The books look among all accounts, an agent's and a switched-off one
    // too, and take the first.
    for (final p in [...parties]..sort((a, b) => a.id.compareTo(b.id))) {
      _byId[p.id] = p;
      if (p.phoneKey.isNotEmpty) _byPhone.putIfAbsent(p.phoneKey, () => p);
      if (p.nameKey.isNotEmpty) _byName.putIfAbsent(p.nameKey, () => p);
    }
  }

  /// The kind of account a payment of [type] comes from.
  static String kindOf(String type) => type == 'b2b' ? 'agent' : 'customer';

  /// b2b or b2c.
  final String type;
  final List<Party> accounts;

  /// The ones that are switched off.
  final List<Party> off;
  final Map<String, String> standsOn;
  final _byId = <String, Party>{};
  final _byPhone = <String, Party>{};
  final _byName = <String, Party>{};

  /// The account a payment on [d] is posted to, as the books look for it: its
  /// saved agent; for a customer the one his sale stands on, else by phone,
  /// else by name. Two customers of one name are two accounts, and what stays
  /// on account must be on the one its shares are on.
  Party? of(InvoiceDoc d) => d.agentId.isNotEmpty
      ? _byId[d.agentId]
      : _byId[standsOn[d.id] ?? standsOn[d.number] ?? ''] ??
          _byPhone[Party.normalisePhone(d.phone)] ??
          _byName[Party.normaliseName(d.customerName)];

  /// Whether [p] is a line of the list by itself.
  bool lists(Party p) => p.enabled && p.type == kindOf(type);

  /// Every account, with its unpaid invoices among [all]; then the account of
  /// any invoice that is in no master, or on an account that is not listed
  /// here: an agent is never listed under B2C. Those go by the name and phone
  /// on the invoice, each customer by himself. Several of them may have the
  /// phone of one agent, and nobody's payment is offered to another's invoice.
  List<_Account> withInvoices(Iterable<InvoiceDoc> all) {
    final byAccount = <String, List<InvoiceDoc>>{};
    for (final d in all) {
      if (d.kind != 'invoice' ||
          d.status == 'cancelled' ||
          d.balancePkr <= 0 ||
          d.partyType != type) {
        continue;
      }
      final p = of(d);
      (byAccount[p != null && lists(p) ? 'p:${p.id}' : receiptAccountKey(d)] ??=
              [])
          .add(d);
    }
    _Account row(Party party, List<InvoiceDoc> its, {bool listed = true}) {
      its.sort((a, b) => (a.createdAt ?? DateTime(2000))
          .compareTo(b.createdAt ?? DateTime(2000)));
      // A SAR or USD invoice is paid in its own currency, with Receive
      // payment (SAR) on the invoice: the receivable is cleared at the
      // invoice's rate and the exchange gain or loss is posted. Rupees
      // shared out here could never clear it (audit INV-2).
      final open = [
        for (final d in its)
          if (!d.isForeign) d,
      ];
      final names = [for (final d in open) receiptAccountKey(d)];
      return (
        key: names.where((k) => k.startsWith('a:')).firstOrNull ??
            names.firstOrNull ??
            (party.id.isEmpty ? receiptAccountKey(its.first) : 'p:${party.id}'),
        party: party,
        keys: {for (final d in its) receiptAccountKey(d)},
        invoices: open,
        foreign: [
          for (final d in its)
            if (d.isForeign) d,
        ],
        on: listed ||
                Party.normaliseName(party.name) ==
                    Party.normaliseName(its.first.customerName)
            ? ''
            : party.name.trim(),
      );
    }

    return [
      for (final p in accounts) row(p, byAccount.remove('p:${p.id}') ?? []),
      for (final its in byAccount.values)
        row(of(its.first) ?? partyOfInvoice(its.first), its, listed: false),
    ];
  }
}

/// The account the sale of each invoice in [ledger] is posted to, by the
/// invoice's id, or by its number for an entry that names no id.
Map<String, String> _salesStandOn(Iterable<FinTxn> ledger) => {
      for (final t in ledger)
        if (t.voucher == VoucherType.sale &&
            !t.voided &&
            (t.partyId ?? '').isNotEmpty)
          (t.invoiceId ?? '').isEmpty ? t.refNo : t.invoiceId!: t.partyId!,
    };

/// The account among [parties] that a payment on [d] is posted to, or null
/// when it has none yet.
Party? receiptAccountOf(InvoiceDoc d, Iterable<Party> parties) =>
    _Masters(parties, d.partyType).of(d);

/// Who an invoice says it is for, as an account.
Party partyOfInvoice(InvoiceDoc d) => Party(
    id: d.agentId,
    name: d.customerName,
    type: d.isB2b ? 'agent' : 'customer',
    phone: d.phone,
    email: d.email);

class CombinedReceiptDialog extends ConsumerStatefulWidget {
  const CombinedReceiptDialog(
      {super.key, this.startWith, this.typed, this.number = ''});

  /// Opens on this invoice's account with the invoice ticked.
  final InvoiceDoc? startWith;

  /// What was typed in the form of that invoice, to be posted here.
  final InvoicePayment? typed;

  /// The payment's number, or '' for a new one.
  final String number;

  @override
  ConsumerState<CombinedReceiptDialog> createState() => _State();
}

class _State extends ConsumerState<CombinedReceiptDialog> {
  String _type = 'b2b';

  /// The account that was chosen, as its row last said it; null while the
  /// list is open. It stays chosen when the last of its open invoices is paid
  /// by somebody else meanwhile, and its row changes or is gone.
  _Account? _chosen;
  String _q = '';

  /// The headings of the list that show all of their accounts.
  final _showAll = <String>{};

  /// The unpaid invoices of the chosen account as the database answered when
  /// they were asked for ([_ask]). What the screens hold is newer, and goes
  /// before it.
  List<InvoiceDoc> _asked = const [];

  /// The ones among them that were found by the account itself: their sale is
  /// posted to it, whatever name and phone they carry. By the invoice's id.
  Map<String, String> _askedOn = const {};
  _Read _read = _Read.no;

  /// The last question asked: an answer to an earlier one is not used.
  int _question = 0;

  /// An account that was opened here, until it is in the list.
  String _opened = '';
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

  /// The rest was refused on a later press: its parts are not posted, and
  /// not "yet".
  bool _refused = false;

  /// A press ended without an answer: what was sent then may be posted.
  bool _unanswered = false;

  /// The number of the payment of this window, made at the first press of
  /// Post payment and kept until the window closes. A press whose answer was
  /// lost may be in the books: sent again under the same number, whatever was
  /// changed in the form, it is found there and not posted a second time.
  late String _group = widget.number;

  @override
  void initState() {
    super.initState();
    final s = widget.startWith;
    if (s != null) {
      _type = s.partyType;
      _chosen = (
        key: receiptAccountKey(s),
        party: partyOfInvoice(s),
        keys: {receiptAccountKey(s)},
        invoices: const [],
        foreign: const [],
        on: '',
      );
      _picked.add(s.id);
      _read = _Read.reading;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _spread(_ticked);
        _ask();
      });
    }
    final t = widget.typed;
    if (t == null) return;
    _amount.text = money(t.amountPkr);
    _reference.text = t.reference;
    _payer.text = t.payerName;
    _remarks.text = t.remarks;
    _method = t.method;
    _accountId = t.accountId;
    _accountPicked = true;
    _paidAt = t.paidAt;
    if (t.currency != 'PKR') {
      _fx = (
        currency: t.currency,
        amount: fxAmountText(t.amountFx),
        rate: fxRateText(t.fxRate),
      );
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

  /// Paid in another currency: what was handed over and its rate.
  FxPrice? _fx;

  /// The accounts of the kind on show, and the rows of the list; worked out
  /// again when the books or the kind change, not at every key pressed.
  _Masters _masters = _Masters(const [], '');
  List<_Account> _rows = const [];
  Object? _rowsOf;

  void _readRows(List<InvoiceDoc> invoices, List<Party> parties) {
    // The sales tell whose account an invoice stands on, where a screen has
    // the ledger loaded. It is not read for this: the books put what stays on
    // the account of the invoices in any case.
    final container = ProviderScope.containerOf(context, listen: false);
    final ledger = container.exists(finTxnsProvider)
        ? container.read(finTxnsProvider).value ?? const <FinTxn>[]
        : const <FinTxn>[];
    final of = (invoices, parties, _type, _asked, ledger);
    if (_rowsOf == of) return;
    _rowsOf = of;
    _masters = _Masters(parties, _type,
        standsOn: {..._askedOn, ..._salesStandOn(ledger)});
    final held = {for (final d in invoices) d.id};
    _rows = _masters.withInvoices([
      ...invoices,
      for (final d in [..._asked, ?widget.startWith])
        if (held.add(d.id)) d,
    ]);
    final chosen = _chosen;
    if (chosen == null) return;
    // An account of the list by its id; a customer on an account of another
    // kind is one of several there, and goes by his name and phone.
    bool same(_Account r) => _masters.lists(chosen.party) &&
            r.party.id.isNotEmpty &&
            chosen.party.id.isNotEmpty
        ? r.party.id == chosen.party.id
        : r.keys.intersection(chosen.keys).isNotEmpty;
    // The invoice the window was opened on is on the account it stands on.
    final start = widget.startWith?.id;
    _chosen = _rows
            .where((r) => [...r.invoices, ...r.foreign].any((d) => d.id == start))
            .firstOrNull ??
        _rows.where(same).firstOrNull ??
        (
          key: chosen.key,
          party: chosen.party,
          keys: chosen.keys,
          invoices: const [],
          foreign: const [],
          on: chosen.on,
        );
  }

  /// The unpaid invoices that carry the name and phone of [account] and stand
  /// on another one: it is not said that he has none.
  List<InvoiceDoc> _elsewhere(_Account account) => [
        for (final d in _asked)
          if (d.partyType == _type &&
              d.balancePkr > 0 &&
              Party.normalisePhone(d.phone) == account.party.phoneKey &&
              account.party.phoneKey.isNotEmpty)
            if (_masters.of(d) case final other?
                when other.id != account.party.id)
              d,
      ];

  /// The ticked ones among the open invoices of the chosen account.
  List<InvoiceDoc> get _ticked => [
        for (final d in _chosen?.invoices ?? const <InvoiceDoc>[])
          if (_picked.contains(d.id)) d,
      ];

  /// Opens the form of [account] with all its invoices ticked, or the list.
  void _choose(_Account? account) {
    setState(() {
      _chosen = account;
      _asked = const [];
      _askedOn = const {};
      _read = _Read.no;
      _question++;
      _picked
        ..clear()
        ..addAll([
          for (final d in account?.invoices ?? const <InvoiceDoc>[]) d.id,
        ]);
      _error = '';
      // An amount typed before the account was changed is shared here too.
      _spread(_ticked);
    });
    if (account != null) _ask();
  }

  /// Asks the database for the unpaid invoices of the chosen account. The
  /// ones that are found are ticked and shared like the ones on show, unless
  /// some of those are not ticked: then the money is for what is.
  ///
  /// [again]: after a refusal, to have the figures as they are now; what is
  /// on show stays meanwhile.
  Future<void> _ask({bool again = false}) async {
    final account = _chosen;
    if (account == null) return;
    final question = ++_question;
    if (!again) setState(() => _read = _Read.reading);
    final known = [...account.invoices, ...account.foreign, ?widget.startWith];
    List<InvoiceDoc>? found;
    var byAccount = const <InvoiceDoc>[];
    try {
      final repo = ref.read(adminRepoProvider);
      final agent = account.party.isAgent;
      final [named, standing] = await Future.wait([
        repo.unpaidInvoicesOf(agentId: agent ? account.party.id : '', names: {
          account.party.name,
          for (final d in known) d.customerName,
        }, phones: {
          account.party.phone,
          for (final d in known) d.phone,
        }),
        // A customer's invoice goes by the words that were typed on it, and
        // they may be spelled another way than his account.
        if (agent || account.party.id.isEmpty)
          Future.value(const <InvoiceDoc>[])
        else
          repo.unpaidInvoicesStandingOn(account.party.id),
      ]).timeout(const Duration(seconds: 12));
      byAccount = standing;
      final ids = {for (final d in named) d.id};
      found = [
        ...named,
        for (final d in standing)
          if (ids.add(d.id)) d,
      ];
    } catch (_) {
      // Said in the form, with a button to ask once more.
    }
    if (!mounted || question != _question) return;
    final all = widget.startWith == null &&
        _ticked.length == (_chosen?.invoices.length ?? 0);
    setState(() {
      if (found != null) {
        _asked = found;
        _askedOn = {for (final d in byAccount) d.id: account.party.id};
        _read = _Read.done;
      } else if (!again) {
        _read = _Read.failed;
      }
      _readRows(ref.read(invoicesProvider).value ?? const <InvoiceDoc>[],
          ref.read(partiesProvider).value ?? const <Party>[]);
      if (all) {
        _picked.addAll([
          for (final d in _chosen?.invoices ?? const <InvoiceDoc>[]) d.id,
        ]);
      }
      if (!_manual) _spread(_ticked);
    });
  }

  /// Adds an account of the kind on show, with the name that was looked for,
  /// and opens the form on it.
  Future<void> _addAccount() async {
    final id = await showPartyDialog(context, ref, null,
        forceType: _Masters.kindOf(_type), prefillName: _q.trim());
    if (id == null || id.isEmpty || !mounted) return;
    setState(() => _opened = id);
  }

  /// Shares the amount over the ticked invoices, oldest first.
  void _spread(List<InvoiceDoc> ticked) {
    final parts =
        shareOldestFirst(_pkr(_amount.text), [for (final d in ticked) d.balancePkr]);
    for (var i = 0; i < ticked.length; i++) {
      _ctl(ticked[i].id).text = parts[i] > 0 ? money(parts[i]) : '';
    }
    _manual = false;
  }

  /// Why this login cannot post here, or cannot pay an invoice
  /// ([onInvoices]); null when it can.
  String? _noRight({bool onInvoices = false}) {
    final me = ref.read(staffSelfProvider).value;
    return me == null ? null : noReceiptRightText(me, onInvoices: onInvoices);
  }

  Future<void> _post(_Account from) async {
    final amount = _pkr(_amount.text);
    final shares = [
      for (final d in _ticked) (invoice: d, amountPkr: _pkr(_ctl(d.id).text)),
    ];
    final allocated =
        money2(shares.fold<num>(0, (a, s) => a + s.amountPkr));
    final accounts = ref.read(finAccountsProvider).value ?? const [];
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final over = shares
        .where((s) => s.amountPkr > s.invoice.balancePkr)
        .map((s) => s.invoice.number)
        .firstOrNull;
    final problem = _noRight(onInvoices: allocated > 0) ??
        (amount <= 0
            ? 'Write the amount received.'
            : over != null
                ? '$over: the share is more than the invoice still owes.'
                : allocated > amount
                    ? 'The shares add up to ${rs(allocated)} but only '
                        '${rs(amount)} was received. Change the shares or '
                        'press Share again.'
                    : account == null
                        ? 'Choose the cash or bank account the money went '
                            'into.'
                        : _method != 'Cash' && _reference.text.trim().isEmpty
                            ? 'Write the reference number: the bank '
                                'reference, transaction ID or cheque number.'
                            : null);
    if (problem != null) return setState(() => _error = problem);
    if (_group.isEmpty) _group = newPaymentNumber();
    final _Payment payment = (
      group: _group,
      from: from.party,
      amountPkr: amount,
      shares: [
        for (final s in shares)
          if (s.amountPkr > 0) s,
      ],
      onAccountPkr: money2(amount - allocated),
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
    final waits = !ref.read(adminRepoProvider).canApprovePostings;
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
                  if (waits) ...[
                    const SizedBox(height: 10),
                    Text(_waitsText,
                        key: const ValueKey('combined-waits'),
                        style: AppType.bodySmall(color: cc.warning)
                            .copyWith(fontWeight: FontWeight.w600)),
                  ],
                  if (_read == _Read.failed) ...[
                    const SizedBox(height: 10),
                    Text(_unreadText(_name(payment)),
                        style: AppType.bodySmall(color: cc.warning)
                            .copyWith(fontWeight: FontWeight.w600)),
                  ],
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
            onAccount: p.onAccountPkr > 0
                ? (account: p.from, amountPkr: p.onAccountPkr)
                : null,
          );
      final waits = !ref.read(adminRepoProvider).canApprovePostings;
      if (!mounted) return;
      Navigator.pop(context, receipts);
      final paper = combinedReceiptDoc(_numberOf(receipts, p), receipts);
      messenger
        // In place of the last payment's, whose button prints that one: at
        // once, not after it has faded out and what waits behind it was shown.
        ..clearSnackBars()
        ..removeCurrentSnackBar()
        ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 10),
          padding: const EdgeInsets.only(left: 16, right: 8),
          content: _PostedWords(
              went: '${rs(p.amountPkr)}${_cameIn(p)} received into '
                  '${p.account.name}${_wentWhere(p)}.',
              number: paper.number,
              waits: waits ? _waitsText : '',
              onPrint: () => printInvoicePdf(paper)),
        ));
    } catch (e) {
      final words = await _notPostedWords(p, e);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = words;
        final noAnswer = _noAnswer(combinedReasonText(e));
        if (noAnswer && e is CombinedPaymentStopped) _unanswered = true;
        if (e is CombinedPaymentStopped && e.posted.isNotEmpty) {
          _halfPosted = p;
          _posted = e.posted;
        } else if (_halfPosted != null && !noAnswer) {
          _refused = true;
        }
      });
      // An invoice the screens do not hold keeps the figures it was read
      // with: they are read again, or the refusal would never end.
      if (_halfPosted == null && _asked.isNotEmpty) unawaited(_ask(again: true));
    }
  }

  /// The number a payment went under: its own, or the next one when another
  /// desk's payment of the same second has it.
  static String _numberOf(List<InvoiceDoc> receipts, _Payment p) {
    final group = receipts.firstOrNull?.receiptGroup ?? '';
    return group.isEmpty ? p.group : group;
  }

  static const _waitsText = 'It waits for approval. It counts in the balance '
      'once it is approved.';

  static String _unreadText(String name) => 'The older invoices of $name could '
      'not be read. One of them may still be unpaid.';

  /// Why the payment, or the rest of it, is not in the ledger: with what is
  /// posted and what is not when it stopped half-way, else the reason
  /// alone, since the form keeps everything typed.
  Future<String> _notPostedWords(_Payment p, Object e) async {
    final reason = combinedReasonText(e);
    if (e is CombinedPaymentStopped && e.posted.isNotEmpty) {
      return stoppedHalfWayText(
          posted: e.posted,
          shares: p.shares,
          onAccountPkr: p.onAccountPkr,
          reason: reason);
    }
    if (_halfPosted != null) {
      return nothingThisTimeText(
          posted: _posted,
          shares: p.shares,
          onAccountPkr: p.onAccountPkr,
          reason: reason);
    }
    return _refusedWords(p, reason, e);
  }

  /// Nothing was posted and the form is kept: the reason in plain words. A
  /// refusal that came in words keeps them; the way it names for a window
  /// that closed becomes the way for this one, which stayed open. A denial
  /// by the database on a day of a closed month is the closed month, not a
  /// missing permission.
  Future<String> _refusedWords(_Payment p, String reason, Object e) async {
    // The line is still down: what an earlier press left open stays open.
    if (_unanswered && _noAnswer(reason)) return _notKnownText(rs(p.amountPkr));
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
    if (_noAnswer(reason)) return _notKnownText(rs(p.amountPkr));
    return 'Nothing was posted. ${_capital(reason)}.';
  }

  static String _invoices(int n) => '$n invoice${n == 1 ? '' : 's'}';

  /// The name an account goes by here: the one on its invoices, else its own.
  static String _title(_Account a) =>
      (a.invoices.firstOrNull ?? a.foreign.firstOrNull)?.customerName ??
      a.party.name;

  /// Who paid, as the invoices say it.
  static String _name(_Payment p) =>
      p.shares.firstOrNull?.invoice.customerName ?? p.from.name;

  /// Whether the invoices of [p] go by another name than the account they
  /// stand on, and what stays goes there.
  static bool _otherAccount(_Payment p) =>
      p.shares.isNotEmpty &&
      Party.normaliseName(p.from.name) != Party.normaliseName(_name(p));

  /// ` (SAR 500 at 76)` of a payment in another currency: a slip in the riyals
  /// or in the rate is seen here, at the one moment that asks.
  static String _cameIn(_Payment p) => p.currency == 'PKR' || p.fxRate <= 0
      ? ''
      : ' (${p.currency} ${fxAmountText(amountInCurrency(p.amountPkr, p.fxRate))} '
          'at ${fxRateText(p.fxRate)})';

  /// Where a payment went, after "… received into Bank Account".
  static String _wentWhere(_Payment p) => p.onAccountPkr <= 0
      ? ' and shared over ${_invoices(p.shares.length)}'
      : p.shares.isEmpty
          ? ' and kept on account of ${_name(p)}'
          : ': ${rs(money2(p.amountPkr - p.onAccountPkr))} on '
              '${_invoices(p.shares.length)} and '
              '${rs(p.onAccountPkr)} on account';

  /// The receipts of the same account that look like [p], from what the
  /// console has loaded, and the vouchers of money received that have no
  /// receipt. A voided one holds no money.
  List<InvoiceDoc> _receiptsLike(_Payment p) {
    final container = ProviderScope.containerOf(context);
    final entries = [
      if (container.exists(finTxnsProvider))
        for (final t
            in container.read(finTxnsProvider).value ?? const <FinTxn>[])
          if (t.voucher == VoucherType.receipt) t,
    ];
    final voided = {
      for (final t in entries)
        if (t.voided) t.refNo,
    };
    final accounts = {
      ...?_chosen?.keys,
      for (final s in p.shares) receiptAccountKey(s.invoice),
    };
    bool his(InvoiceDoc d) =>
        accounts.contains(receiptAccountKey(d)) ||
        d.partyType == _type &&
            p.from.id.isNotEmpty &&
            (_masters.of(d)?.id ?? d.agentId) == p.from.id;
    final papers = [
      for (final d in ref.read(invoicesProvider).value ?? const <InvoiceDoc>[])
        if (d.kind == 'receipt') d,
    ];
    return receiptsLike([
      for (final d in papers)
        if (!voided.contains(d.number) && his(d)) d,
      ...receiptsWithoutPaper(
          [
            for (final t in entries)
              if (p.from.id.isNotEmpty && t.partyId == p.from.id) t,
          ],
          {for (final d in papers) d.number},
          customerName: _name(p)),
    ], reference: p.reference, method: p.method, paidAt: p.paidAt);
  }

  /// What is posted, or about to be: the payment in a sentence and a line
  /// for each part of it. Half posted, each line says whether it is in the
  /// ledger.
  Widget _paymentInWords(_Payment p) {
    final posted = {for (final r in _posted) r.relatedNumber};
    final parts = [
      for (final (:invoice, :amountPkr) in p.shares)
        (
          key: ValueKey('combined-share-of-${invoice.id}'),
          what: invoice.number,
          amountPkr: amountPkr,
          posted: posted.contains(invoice.number),
        ),
      // The last one to be posted: while the window holds the payment, it is
      // not in the ledger.
      if (p.onAccountPkr > 0)
        (
          key: const ValueKey('combined-share-on-account'),
          what: _otherAccount(p) ? '$_onAccount of ${p.from.name}' : _onAccount,
          amountPkr: p.onAccountPkr,
          posted: false,
        ),
    ];
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              '${rs(p.amountPkr)}${_cameIn(p)} from ${_name(p)} by '
              '${p.method} into '
              '${p.account.name} on ${_day(p.paidAt)}. One receipt, '
              '${p.shares.isEmpty ? 'all of it on account' : 'shared over ${_invoices(p.shares.length)}'
                  '${p.onAccountPkr > 0 ? ', the rest on account' : ''}'}:',
              style: AppType.bodySmall(color: cc.textSecondary)),
          const SizedBox(height: 10),
          for (final part in parts)
            Padding(
              key: part.key,
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                if (_halfPosted != null) ...[
                  Icon(
                      part.posted
                          ? Icons.check_circle_outline
                          : Icons.schedule,
                      size: 17,
                      color: part.posted ? cc.success : cc.warning),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(part.what, style: AppType.bodySmall()),
                        if (_halfPosted != null)
                          Text(
                              part.posted
                                  ? 'Posted'
                                  : _refused
                                      ? 'Not posted'
                                      : _unanswered
                                          ? 'No answer yet'
                                          : 'Not posted yet',
                              style: AppType.bodySmall(
                                  color:
                                      part.posted ? cc.success : cc.warning)),
                      ]),
                ),
                Text(rs(part.amountPkr),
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
            group: _numberOf(_posted, p),
            posted: _posted,
            receivedPkr: p.amountPkr,
            onAccountPkr: p.onAccountPkr,
            unanswered: _unanswered && !_refused),
        cancelLabel: 'Stay here',
        confirmLabel: 'Close window',
        maxWidth: 420);
    // Part of it is posted: whoever opened the window is told so.
    if (sure && mounted) Navigator.pop(context, _posted);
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
              subtitle: '${_name(half)}  ·  ${_posted.length} of '
                  '${half.onAccountPkr > 0 ? '${half.shares.length + 1} parts' : _invoices(half.shares.length)} '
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
    _readRows(ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[],
        ref.watch(partiesProvider).value ?? const <Party>[]);
    // The account that was opened here is in the list now.
    final opened = _opened.isEmpty
        ? null
        : _rows.where((r) => r.party.id == _opened).firstOrNull;
    if (opened != null) {
      _opened = '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _choose(opened);
      });
    }
    ref.watch(staffSelfProvider);
    final noRight = _noRight();
    // An invoice of this account was paid, or raised, by somebody else: the
    // shares follow, as when the amount is typed, unless they were changed by
    // hand. The money of an invoice that is paid now does not slip on account
    // while another ticked one still owes.
    ref.listen(invoicesProvider, (_, _) {
      if (_chosen == null || _manual) return;
      setState(() {
        _readRows(ref.read(invoicesProvider).value ?? const <InvoiceDoc>[],
            ref.read(partiesProvider).value ?? const <Party>[]);
        _spread(_ticked);
      });
    });
    final account = _chosen;
    final mine = account?.invoices ?? const <InvoiceDoc>[];
    // The SAR invoices left out: all of this kind while choosing the
    // account, the chosen account's own once it is chosen.
    final fxLeft = account?.foreign ??
        [
          for (final r in _rows) ...r.foreign,
        ];
    Widget note(String words, {Key? key, Key? wordsKey, Widget? action}) =>
        Container(
          key: key,
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: cc.warning.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: cc.warning.withValues(alpha: .35)),
          ),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(words,
                    key: wordsKey,
                    style: AppType.bodySmall(color: cc.textPrimary)),
                ?action,
              ]),
        );
    Widget fxNote() {
      final curs = {for (final d in fxLeft) d.currency}.toList()..sort();
      final n = fxLeft.length;
      return note(
          '$n ${curs.join(' and ')} invoice${n == 1 ? ' is' : 's are'} not '
          'listed here. '
          '${[for (final c in curs) '$c invoices are paid with Receive payment ($c) on the invoice'].join('. ')}.',
          key: const ValueKey('combined-fx-note'));
    }

    final ticked = _ticked;
    final amount = _pkr(_amount.text);
    final allocated =
        money2(ticked.fold<num>(0, (a, d) => a + _pkr(_ctl(d.id).text)));
    final due = ticked.fold<num>(0, (a, d) => a + d.balancePkr);
    // What is not shared over the invoices. Never typed.
    final onAccount = allocated > amount ? 0 : money2(amount - allocated);
    final name = mine.firstOrNull?.customerName ?? account?.party.name ?? '';
    final reading = _read == _Read.reading;
    // His name and phone, and another account: two of them share a phone.
    final elsewhere =
        account == null ? const <InvoiceDoc>[] : _elsewhere(account);
    // What there is to say of the invoices while they are being read, and
    // when they could not be.
    final toldOfInvoices = [
      if (elsewhere.isNotEmpty)
        note(
            '${_list([for (final d in elsewhere) d.number])} with this phone '
            '${elsewhere.length == 1 ? 'is' : 'are'} on the account of '
            '${{for (final d in elsewhere) _masters.of(d)!.name.trim()}.join(' and ')}. '
            'To pay ${elsewhere.length == 1 ? 'it' : 'them'}, press Change '
            'account and choose the line with the unpaid invoice.',
            wordsKey: const ValueKey('combined-elsewhere')),
      if (reading)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text('Reading the unpaid invoices of $name…',
              key: const ValueKey('combined-reading'),
              style: AppType.bodySmall(color: cc.textSecondary)),
        ),
      if (_read == _Read.failed)
        note(_unreadText(name),
            wordsKey: const ValueKey('combined-unread'),
            action: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: _ask,
                child: const Text('Try again'))),
    ];
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))];
    final tab = AppType.bodySmall().copyWith(
        fontFeatures: const [FontFeature.tabularFigures()]);

    Widget accountList() {
      final q = _q.trim().toLowerCase();
      bool found(Party p, [List<InvoiceDoc> its = const []]) =>
          q.isEmpty ||
          [
            p.name,
            p.code,
            p.phone,
            for (final d in its) ...[d.number, d.customerName, d.agencyName],
          ].join(' ').toLowerCase().contains(q);
      String titleOf(Party p) =>
          p.code.isEmpty ? p.name : '${p.name}  ·  ${p.code}';
      final agents = _type == 'b2b';
      final icon = agents ? Icons.business_outlined : Icons.person_outline;
      final shown = [
        for (final r in _rows)
          if (found(r.party, r.invoices)) r,
      ]..sort((a, b) =>
          a.party.name.toLowerCase().compareTo(b.party.name.toLowerCase()));
      final listed = {for (final r in _rows) r.party.id};
      final off = [
        if (q.isNotEmpty)
          for (final p in _masters.off)
            if (!listed.contains(p.id) && found(p)) p,
      ];

      Widget row(_Account r) => ListTile(
            key: ValueKey('combined-account-${r.key}'),
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: Icon(icon, size: 20, color: cc.textSecondary),
            title: Text(r.on.isEmpty ? titleOf(r.party) : _title(r),
                style: AppType.body().copyWith(fontWeight: FontWeight.w600)),
            subtitle: Text(
                [
                  r.invoices.isEmpty
                      ? '${_noRecentInvoice(r)} · the payment stays on the '
                          'account'
                      : '${r.invoices.length} unpaid invoice'
                          '${r.invoices.length == 1 ? '' : 's'}',
                  if (r.on.isNotEmpty) 'on the account of ${r.on}',
                  if (r.party.phone.isNotEmpty) r.party.phone,
                ].join(' · '),
                style: AppType.bodySmall(color: cc.textTertiary)),
            trailing: Text(
                r.invoices.isEmpty
                    ? 'Advance'
                    : rs(
                        r.invoices.fold<num>(0, (a, d) => a + d.balancePkr)),
                style: tab.copyWith(
                    fontWeight: FontWeight.w700,
                    color: r.invoices.isEmpty ? cc.textTertiary : cc.warning)),
            onTap: () => _choose(r),
          );
      // Nobody is pushed out: each heading says how many it has, and shows
      // the rest of them when asked.
      List<Widget> part(String id, String heading, List<_Account> its) => [
            if (its.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 2),
                  child: Text('$heading (${its.length})',
                      key: ValueKey('combined-heading-$id'),
                      style: AppType.bodySmall(color: cc.textSecondary)
                          .copyWith(fontWeight: FontWeight.w700)),
                ),
              ),
            for (final r in _showAll.contains(id) ? its : its.take(_shownFirst))
              row(r),
            if (its.length > _shownFirst && !_showAll.contains(id))
              TextButton(
                  key: ValueKey('combined-all-$id'),
                  onPressed: () => setState(() => _showAll.add(id)),
                  child: Text('Show all ${its.length}')),
          ];

      return Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          key: const ValueKey('combined-search'),
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
              isDense: true,
              hintText: agents
                  ? 'Search agent name, agent code, phone or invoice number'
                  : 'Search customer name, code, phone or invoice number',
              prefixIcon: const Icon(Icons.search, size: 18)),
        ),
        if (shown.isEmpty && off.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
            child: Text(
                q.isNotEmpty
                    ? 'Nothing matches "${_q.trim()}".'
                    // The button to add one stands right below.
                    : agents
                        ? 'No travel agent is saved yet.'
                        : 'No customer is saved yet.',
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
        ...part('with', 'With unpaid invoices', [
          for (final r in shown)
            if (r.invoices.isNotEmpty) r,
        ]),
        ...part('without', 'Without an unpaid invoice', [
          for (final r in shown)
            if (r.invoices.isEmpty) r,
        ]),
        for (final p in off)
          ListTile(
            key: ValueKey('combined-off-${p.id}'),
            enabled: false,
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: Icon(icon, size: 20, color: cc.textTertiary),
            title: Text(titleOf(p),
                style: AppType.body(color: cc.textTertiary)),
            subtitle: Text(
                'Switched off. Switch it on under '
                '${agents ? 'Travel Agents' : 'Customers'}.',
                style: AppType.bodySmall(color: cc.textTertiary)),
          ),
        const SizedBox(height: 4),
        TextButton.icon(
          key: const ValueKey('combined-add-account'),
          onPressed: _addAccount,
          icon: const Icon(Icons.person_add_alt_outlined, size: 18),
          label: Text(agents ? 'Add travel agent' : 'Add customer'),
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
                    if (!_manual) _spread(_ticked);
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
                              'owes ${rs(d.balancePkr)} of '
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

    /// Keeps the whole payment on the account, or shares it over the invoices
    /// again. It stands beside the heading of the invoices, which may be
    /// many, and in the box under them.
    Widget keepButton(String k) => TextButton(
          key: ValueKey(k),
          style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4)),
          onPressed: () => setState(() {
            _error = '';
            if (ticked.isEmpty) {
              _picked.addAll([for (final d in mine) d.id]);
            } else {
              _picked.clear();
              for (final d in mine) {
                _ctl(d.id).clear();
              }
            }
            _spread(_ticked);
          }),
          child: Text(ticked.isEmpty
              ? 'Share over the invoices'
              : 'Keep all on account'),
        );

    // What stays on the account: under the invoices, or alone when there is
    // none to pay.
    Widget onAccountBox() => Container(
          key: const ValueKey('combined-on-account'),
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: cc.mist,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cc.line),
          ),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.account_balance_wallet_outlined,
                      size: 18, color: cc.accentStrong),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_onAccount,
                        style: AppType.body()
                            .copyWith(fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  Text(rs(onAccount),
                      key: const ValueKey('combined-on-account-amount'),
                      style: AppType.body().copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
                const SizedBox(height: 4),
                Text(
                    mine.isEmpty
                        // Only what was read is said to be none.
                        ? '${_read == _Read.done && elsewhere.isEmpty ? '$name has ${_lower(_noInvoice(account!))}. ' : ''}'
                            'The whole payment stays on the account and can '
                            'be applied to an invoice later with Excess '
                            'Amount.'
                        : 'What is not shared over the invoices stays on the '
                            'account${account!.on.isEmpty ? '' : ' of ${account.on}'}. '
                            'It can be applied to an invoice later with '
                            'Excess Amount.',
                    style: AppType.bodySmall(color: cc.textSecondary)),
                if (mine.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  keepButton('combined-keep-on-account'),
                ],
              ]),
        );

    return EntryDialogShell(
      icon: Icons.payments_outlined,
      title: 'Receive payment',
      subtitle: account == null
          ? 'Choose B2B or B2C, then the account that paid.'
          : mine.isEmpty
              ? _read == _Read.done && elsewhere.isEmpty
                  ? '$name  ·  ${_lower(_noInvoice(account))}'
                  : name
              : '$name  ·  ${mine.length} unpaid '
                  'invoice${mine.length == 1 ? '' : 's'}',
      maxWidth: 760,
      error: _error,
      canClose: !_busy,
      info: account == null
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'On invoices ${rs(allocated)} · On account '
                    '${rs(onAccount)}',
                    key: const ValueKey('combined-allocated'),
                    // One line on a phone too, up to the usual amounts.
                    style: (narrow ? AppType.bodySmall() : AppType.body())
                        .copyWith(
                        fontWeight: FontWeight.w700,
                        color: amount > 0 && allocated <= amount
                            ? cc.success
                            : cc.warning,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                if (mine.isNotEmpty)
                  Text(
                      'Still owed after this: '
                      '${rs(money2(mine.fold<num>(0, (a, d) => a + d.balancePkr) - allocated))}',
                      style: AppType.bodySmall(color: cc.textSecondary)),
              ],
            ),
      actions: [
        if (account != null && widget.startWith == null)
          TextButton(
              onPressed: _busy ? null : () => _choose(null),
              child: const Text('Change account')),
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        if (account != null)
          FilledButton.icon(
            key: const ValueKey('combined-post'),
            onPressed: _busy || reading ? null : () => _post(account),
            icon: const Icon(Icons.check, size: 18),
            label: Text(_busy ? 'Posting…' : 'Post payment'),
          ),
      ],
      body: SingleChildScrollView(
        child: account == null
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
                if (noRight != null)
                  note(noRight, wordsKey: const ValueKey('combined-no-right')),
                if (fxLeft.isNotEmpty) fxNote(),
                accountList(),
              ])
            : LayoutBuilder(builder: (context, box) {
                const gap = 14.0;
                final inner = box.maxWidth - 34;
                final w = inner >= 440 ? (inner - gap) / 2 : inner;
                Widget cell(Widget child) => SizedBox(width: w, child: child);
                return Column(children: [
                  if (noRight != null)
                    note(noRight,
                        wordsKey: const ValueKey('combined-no-right')),
                  EntrySection(
                    'PAYMENT',
                    Icons.payments_outlined,
                    Wrap(spacing: gap, runSpacing: gap, children: [
                      SizedBox(
                        width: inner,
                        child: FxConvert(
                          what: 'Payment',
                          pkr: _amount,
                          initial: _fx,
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
                          prefixText: 'Rs  ',
                          // What the ticked invoices owe: nothing to fill in
                          // when the payment is for none of them.
                          suffixIcon: ticked.isEmpty
                              ? null
                              : TextButton(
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
                  if (mine.isEmpty) ...[
                    if (fxLeft.isNotEmpty) fxNote(),
                    ...toldOfInvoices,
                    if (!reading)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: onAccountBox()),
                  ] else
                    EntrySection(
                      'INVOICES THIS PAYMENT IS FOR',
                      Icons.receipt_long_outlined,
                      Column(mainAxisSize: MainAxisSize.min, children: [
                        if (fxLeft.isNotEmpty) fxNote(),
                        ...toldOfInvoices,
                        // With many invoices the box under them is far below:
                        // that the money can stay on the account is said
                        // first as well.
                        if (mine.length > 3)
                          Align(
                              alignment: Alignment.centerRight,
                              child: keepButton('combined-keep-on-account-top')),
                        invoiceRows(),
                        const SizedBox(height: 8),
                        // Nothing is shared while all of it stays.
                        if (ticked.isNotEmpty)
                          Row(children: [
                            Expanded(
                              child: Text(
                                  _manual
                                      ? 'Shares changed by hand.'
                                      : 'Shared oldest invoice first. Each '
                                          'share can be changed.',
                                  style: AppType.bodySmall(
                                      color: cc.textTertiary)),
                            ),
                            TextButton.icon(
                              key: const ValueKey('combined-respread'),
                              onPressed: () => setState(() => _spread(ticked)),
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Share again'),
                            ),
                          ]),
                        const SizedBox(height: 8),
                        onAccountBox(),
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
                            labelText: 'Paid by (optional)', hintText: name),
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
