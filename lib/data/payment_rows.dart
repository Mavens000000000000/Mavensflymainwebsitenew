/// One payment is one line.
///
/// What a customer or an agent hands over once is posted as one ledger entry
/// for each invoice it pays (`recordCombinedPayment`), and what we pay a
/// vendor once as one for each bill. The books of every invoice need that. A
/// person who reconciles needs the opposite: the bank shows one deposit of
/// Rs 200,000 and so does the agent's own paper, never 15,250 and 110,880 and
/// 73,870 (owner, 23 Dec 2026). So every list a person reads shows the payment
/// once, with all of its money, and says inside it which invoices it went on.
///
/// This is for reading only. No entry is changed, none is left out, and the
/// rows come to exactly what the entries come to. Pure functions on [FinTxn],
/// so each case is a test without a database.
library;

import '../core/utils/format.dart' show money, money2;
import 'models/cms_models.dart' show InvoiceDoc;
import 'models/finance_models.dart';

final _receiptMark = RegExp(r'· Receipt (MF-CRV-[0-9-]+)');

/// The number of the payment [t] is a part of: `MF-CRV-…` for money received
/// (every part says it in its words), `MF-VPV-…` for money paid to a vendor.
/// '' for an entry that is no part of a payment made in one of the two
/// windows, which then stands for itself. The exchange line of a vendor
/// payment is no money paid: it stands for itself too.
///
/// [onPaper] ([paymentNumbersOnPaper]) has the number of a part whose words
/// lost it.
String paymentNumberOf(FinTxn t, {Map<String, String> onPaper = const {}}) =>
    switch (t.voucher) {
      VoucherType.receipt =>
        _receiptMark.firstMatch(t.description)?[1] ?? onPaper[t.refNo] ?? '',
      VoucherType.payment => t.payGroup,
      _ => '',
    };

/// The payment each receipt of [papers] is of, by the receipt's own number.
/// Until 23 December 2026 "Edit receipt" wrote the words of a part afresh,
/// without the number of its payment; the paper of the part kept it
/// (`receiptGroup`). The screens hold the newest papers only: a part whose
/// paper is not among them stands for itself, as before.
Map<String, String> paymentNumbersOnPaper(Iterable<InvoiceDoc> papers) => {
  for (final d in papers)
    if (d.kind == 'receipt' && d.receiptGroup.isNotEmpty)
      d.number: d.receiptGroup,
};

/// The cash or bank account the money of [t] went into or came out of.
String moneyAccountOf(FinTxn t) =>
    t.voucher == VoucherType.receipt ? t.debitAccountId : t.creditAccountId;

/// Two entries with the same key are parts of one payment; '' stands alone.
///
/// More than the number has to agree. A part whose day or bank account was
/// corrected is another deposit on the bank's paper; a part that was voided,
/// or still waits for approval, does not count like the others; and two desks
/// that drew one number in the same second (before 23 Dec 2026) are two
/// payments. An invoice that went to another account took its part of the
/// money along: each account's statement shows its own part ([byParty]), the
/// bank still the one deposit.
String _keyOf(
  FinTxn t,
  String number, {
  required bool byParty,
  required String side,
}) {
  if (number.isEmpty) return '';
  // The day this computer shows, by which every list here cuts its period too.
  // By Lahore's day, which the server has, a computer on another clock put a
  // payment into the opening that has a part in the period.
  final d = t.date.toLocal();
  return [
    number,
    t.voucher.name,
    '${d.year}-${d.month}-${d.day}',
    moneyAccountOf(t),
    t.currency,
    t.createdBy,
    t.voided,
    t.approved,
    if (byParty) t.partyId ?? '',
    side,
  ].join('|');
}

/// One line of a list: an entry, or every part of one payment.
class LedgerRow {
  LedgerRow(this.txns, {this.payment = ''}) : assert(txns.isNotEmpty);

  /// The parts in the order they were posted; one for a plain entry.
  final List<FinTxn> txns;

  /// The number of the payment these are parts of, as [ledgerRows] found it.
  final String payment;

  FinTxn get first => txns.first;

  /// Whether several entries stand behind this one line.
  bool get isShared => txns.length > 1;

  /// What the line is known by: the payment's number when it has several
  /// parts, else the entry's own.
  String get number => !isShared
      ? first.refNo
      : payment.isNotEmpty
      ? payment
      : paymentNumberOf(first);

  /// All the money of the payment, as it came.
  num get amountPkr => money2(txns.fold<num>(0, (sum, t) => sum + t.amountPkr));

  /// The same in the currency it came in; 0 for rupees.
  num get amountFx =>
      (txns.fold<num>(0, (sum, t) => sum + t.amountFx) * 10000).round() / 10000;

  /// The rate of [amountFx]: the one all parts have, or what the whole comes
  /// to where a part was corrected to another.
  double get fxRate {
    final rates = {for (final t in txns) t.fxRate};
    if (rates.length == 1) return rates.single;
    return amountFx == 0 ? 0 : (amountPkr / amountFx * 10000).round() / 10000;
  }

  /// Ticked against the bank's statement: every part of it is.
  bool get reconciled => txns.every((t) => t.reconciled);
}

/// [txns] as the lines a person reads: the parts of one payment together, at
/// the place of its first part, everything else as it is. [byParty] for the
/// list of one account of ours with a customer, an agent or a vendor; without
/// it for the list of a bank or cash account.
///
/// [side] is what the list says of a line beside its money: the accounts it
/// names, or whether the money came in or went out. Parts that are not on one
/// side (one was filed under another account since) are lines of their own.
///
/// [onPaper] is [paymentNumbersOnPaper] of the papers the screen holds: with it
/// a part whose words lost the number of its payment is found.
List<LedgerRow> ledgerRows(
  Iterable<FinTxn> txns, {
  bool byParty = true,
  String Function(FinTxn)? side,
  Map<String, String> onPaper = const {},
}) {
  final rows = <LedgerRow>[];
  final byKey = <String, LedgerRow>{};
  for (final t in txns) {
    final number = paymentNumberOf(t, onPaper: onPaper);
    final key = _keyOf(t, number, byParty: byParty, side: side?.call(t) ?? '');
    final there = key.isEmpty ? null : byKey[key];
    if (there != null) {
      there.txns.add(t);
      continue;
    }
    final row = LedgerRow([t], payment: number);
    rows.add(row);
    if (key.isNotEmpty) byKey[key] = row;
  }
  // The database gives them by their ids; a payment is read in the order it
  // was shared, oldest invoice first.
  for (final row in byKey.values) {
    if (row.isShared) row.txns.sort(_asPosted);
  }
  return rows;
}

int _asPosted(FinTxn a, FinTxn b) {
  final at = (a.createdAt ?? a.date).compareTo(b.createdAt ?? b.date);
  if (at != 0) return at;
  // The parts of a vendor payment are made in one moment and numbered 1 to n.
  final long = a.id.length.compareTo(b.id.length);
  return long != 0 ? long : a.id.compareTo(b.id);
}

/// The payments of a ledger, each whole, by what its parts have in common for
/// good: the number and who entered it. Every part that counts is in it,
/// whatever account, day or bank account it stands on by now. The bank and the
/// agent have one deposit of all of it, also where an invoice went to another
/// account with its money or the day of one part was corrected, and a line
/// holds only what is left there: see [wholeOf].
Map<String, LedgerRow> wholePayments(
  Iterable<FinTxn> ledger, {
  Map<String, String> onPaper = const {},
}) {
  final whole = <String, LedgerRow>{};
  for (final t in ledger) {
    if (t.voided || !t.approved) continue;
    final number = paymentNumberOf(t, onPaper: onPaper);
    if (number.isEmpty) continue;
    final key = _payment(t, number);
    final there = whole[key];
    if (there == null) {
      whole[key] = LedgerRow([t], payment: number);
    } else {
      there.txns.add(t);
    }
  }
  return whole;
}

String _payment(FinTxn t, String number) =>
    '$number|${t.voucher.name}|${t.createdBy}';

/// All of the payment that [row] is only a part of, among [whole]
/// ([wholePayments]); null where the line is all of it, or does not count.
LedgerRow? wholeOf(LedgerRow row, Map<String, LedgerRow> whole) {
  final t = row.first;
  if (t.voided || !t.approved) return null;
  final all = whole[_payment(t, row.payment)];
  return all != null && all.txns.length > row.txns.length ? all : null;
}

/// How many things of [ledger] wait for approval. A voucher waits once,
/// however many rows it has, and so does a payment, however many invoices it
/// went on: the Vouchers list has one line of it.
int waitingForApproval(
  Iterable<FinTxn> ledger, {
  Map<String, String> onPaper = const {},
}) => {
  for (final t in ledger)
    if (!t.voided && !t.approved)
      [
        paymentNumberOf(t, onPaper: onPaper),
        t.refNo,
        t.id,
      ].firstWhere((n) => n.isNotEmpty),
}.length;

/// How much of each payment of [ledger] still waits for approval. The bank has
/// the whole deposit already: see [waitingWith].
Map<String, num> paymentsWaiting(
  Iterable<FinTxn> ledger, {
  Map<String, String> onPaper = const {},
}) {
  final waiting = <String, num>{};
  for (final t in ledger) {
    if (t.voided || t.approved) continue;
    final number = paymentNumberOf(t, onPaper: onPaper);
    if (number.isEmpty) continue;
    final key = _payment(t, number);
    waiting[key] = money2((waiting[key] ?? 0) + t.amountPkr);
  }
  return waiting;
}

/// What waits for approval of the payment that [row] is a part of; 0 for a
/// line that does not count itself.
num waitingWith(LedgerRow row, Map<String, num> waiting) {
  final t = row.first;
  return t.voided || !t.approved ? 0 : waiting[_payment(t, row.payment)] ?? 0;
}

/// What a line says that is not all of its payment: `Part of a payment of Rs
/// 200,000`, and how much of it waits for approval; '' where it is all of it.
/// Whoever has the bank's paper before him looks for the whole amount. [say]
/// writes an amount as the list does.
String partOfWhole(
  LedgerRow row,
  Map<String, LedgerRow> whole, {
  Map<String, num> waiting = const {},
  required String Function(num) say,
}) {
  final waits = waitingWith(row, waiting);
  final all = money2((wholeOf(row, whole) ?? row).amountPkr + waits);
  if (all == row.amountPkr) return '';
  return 'Part of a payment of ${say(all)}'
      '${waits == 0 ? '' : ': ${say(waits)} waits for approval'}';
}

/// Where a part of a payment went: the invoice (for a vendor the bill), and
/// how much of the payment it took. [number] is '' for the money that stays on
/// the account.
typedef PaymentTag = ({String number, num amountPkr});

/// A tag in words, the same on the screen, the paper and in Excel.
String paymentTagText(PaymentTag t) =>
    '${t.number.isEmpty ? 'On account' : t.number} · ${money(t.amountPkr)}';

/// What [row] was used for, in the order it was shared, an invoice once.
///
/// [invoiceOf] names the invoice of a part (`statementInvoiceNo`). Money on
/// account that was put on invoices since with Excess Amount counts under
/// those invoices, and only what is left of it under "On account".
List<PaymentTag> paymentTags(
  LedgerRow row, {
  required String Function(FinTxn) invoiceOf,
}) => [
  for (final s in _shares(row, invoiceOf)) (number: s.number, amountPkr: s.pkr),
];

/// How much of each of the [paymentTags] of [row], in the same order, came in
/// the currency of the payment: for a paper that shows the riyals as they were
/// recorded. All 0 for rupees.
List<num> paymentTagsFx(
  LedgerRow row, {
  required String Function(FinTxn) invoiceOf,
}) => [for (final s in _shares(row, invoiceOf)) money2(s.fx)];

typedef _Share = ({String number, num pkr, num fx});

List<_Share> _shares(LedgerRow row, String Function(FinTxn) invoiceOf) {
  final taken = <String, ({num pkr, num fx})>{};
  num restPkr = 0, restFx = 0;
  for (final t in row.txns) {
    var left = money2(t.amountPkr);
    // The riyals of a part of this entry: all of them for all of it.
    num fxOf(num pkr) => t.amountFx <= 0 || t.amountPkr == 0
        ? 0
        : pkr == money2(t.amountPkr)
        ? t.amountFx
        : t.amountFx * pkr / t.amountPkr;
    void on(String invoice, num pkr) {
      final there = taken[invoice] ?? (pkr: 0, fx: 0);
      taken[invoice] = (pkr: money2(there.pkr + pkr), fx: there.fx + fxOf(pkr));
    }

    for (final a in t.invoiceAllocations) {
      final part = a.amountPkr < left ? money2(a.amountPkr) : left;
      if (part <= 0 || a.invoiceNumber.isEmpty) continue;
      on(a.invoiceNumber, part);
      left = money2(left - part);
    }
    if (left <= 0) continue;
    final invoice = t.moneyOnAccount ? '' : invoiceOf(t);
    if (invoice.isEmpty) {
      restPkr = money2(restPkr + left);
      restFx += fxOf(left);
    } else {
      on(invoice, left);
    }
  }
  return [
    for (final e in taken.entries)
      (number: e.key, pkr: e.value.pkr, fx: e.value.fx),
    if (restPkr > 0) (number: '', pkr: restPkr, fx: restFx),
  ];
}

/// What [tags] come to in a few words, where one number has its place: the
/// invoice when there is one, else how many ([what] they are: `invoice`, for a
/// vendor `bill`) and whether some of the money stays on the account.
String paymentTagsInShort(List<PaymentTag> tags, {String what = 'invoice'}) {
  final on = [
    for (final t in tags)
      if (t.number.isNotEmpty) t.number,
  ];
  final rest = on.length < tags.length;
  if (on.isEmpty) return rest ? 'On account' : '';
  if (on.length == 1 && !rest) return on.single;
  return '${on.length} $what${on.length == 1 ? '' : 's'}'
      '${rest ? ' + on account' : ''}';
}

/// What the words of a payment say of how it came: `Bank Transfer`, `554821`,
/// `Kamran`, `SAR 2,000 at 76`, and '' for what they do not say; `more` is what
/// somebody wrote besides. [words] are those of an entry or [paymentWords].
({
  String method,
  String reference,
  String payer,
  String inCurrency,
  String more,
})
paymentFacts(String words) {
  var method = '', reference = '', payer = '', inCurrency = '';
  final more = <String>[];
  final parts = words.split(RegExp(r' · |\n'));
  // Of a payment to a vendor all before how it was paid is whom it went to:
  // his name may have a `·` in it.
  final named = words.startsWith('Payment to ')
      ? parts.indexWhere((p) => p.startsWith('via '))
      : 0;
  for (final (i, p) in parts.indexed) {
    if (p.startsWith('Method: ')) {
      method = p.substring(8);
    } else if (method.isEmpty && p.startsWith('via ')) {
      method = p.substring(4);
    } else if (method.isEmpty && p.contains(' via ')) {
      // The server writes the riyals after it, and they count at the rate of
      // the invoice: `via Cash: SAR 400 received at 76, cleared at the invoice
      // rate 75`.
      final [how, ...after] = p
          .substring(p.lastIndexOf(' via ') + 5)
          .split(': ');
      method = how;
      final cleared = _cleared.firstMatch(after.join(': '));
      if (cleared != null) {
        inCurrency =
            '${cleared[1]}${cleared[2] == null ? '' : ' at ${cleared[2]}'}';
      } else if (after.isNotEmpty) {
        more.add(after.join(': '));
      }
    } else if (reference.isEmpty && p.startsWith('Ref: ')) {
      reference = p.substring(5);
    } else if (payer.isEmpty && p.startsWith('Paid by ')) {
      payer = p.substring(8);
    } else if (_riyals.hasMatch(p)) {
      inCurrency = p.replaceFirst(' at ROE ', ' at ');
    } else if (i > 0 &&
        i > named &&
        !_ofOneShare.hasMatch(p) &&
        !_ofOneBill.hasMatch(p) &&
        !p.startsWith('Against invoice ')) {
      more.add(p);
    }
  }
  return (
    method: method.trim(),
    reference: reference.trim(),
    payer: payer.trim(),
    inCurrency: inCurrency.trim(),
    more: more.join(' · ').trim(),
  );
}

/// The words of a payment with several parts, for a person: how it came, its
/// reference and who paid. What its parts say of one invoice alone is left
/// out: the invoices stand in the tags, the whole amount in its own column.
///
/// `Payment received — Al Noor Travels via Bank Transfer · Ref: 554821 · Paid
/// by Kamran`; for a vendor `Payment to Makkah Rooms · via Bank Transfer · …`.
/// In riyals the whole amount at its rate: `SAR 2,000 at 76`.
String paymentWords(LedgerRow row) {
  final words = row.first.narration;
  final parts = words.split(' · ');
  if (parts.isEmpty) return '';
  if (row.first.voucher == VoucherType.payment) {
    final to = _toVendor.firstMatch(words);
    final rest = to == null
        ? parts.skip(1)
        : words.substring(to.end).split(' · ').skip(1);
    return _withReferences(row, [
      to?[1] ?? parts.first,
      if (row.first.isForeign) _inCurrency(row),
      ...rest.where((p) => !_ofOneBill.hasMatch(p)),
    ]).join(' · ');
  }
  final dash = parts.first.indexOf(' — ');
  final who = dash < 0 ? '' : parts.first.substring(dash);
  return _withReferences(row, [
    'Payment received$who',
    if (row.first.isForeign) _inCurrency(row),
    ...parts.skip(1).where((p) => !_ofOneShare.hasMatch(p)),
  ]).join(' · ');
}

/// [words] with every reference the parts of [row] have, and every way they
/// say it came, not the first part's alone. Where one part was corrected to
/// another they differ, and either may be the one on the bank's paper.
List<String> _withReferences(LedgerRow row, List<String> words) {
  if (!row.isShared) return words;
  final ways = {for (final t in row.txns) paymentFacts(t.narration).method};
  final first = paymentFacts(row.first.narration).method;
  if (first.isNotEmpty && ways.length > 1) {
    words = [
      for (final p in words)
        p.replaceFirst(
          RegExp('via ${RegExp.escape(first)}(?=:|\$)'),
          'via ${ways.where((w) => w.isNotEmpty).join(', ')}',
        ),
    ];
  }
  bool names(String p) => p.startsWith('Ref: ');
  final all = {
    for (final t in row.txns)
      ?t.narration.split(' · ').where(names).firstOrNull,
  };
  if (all.isEmpty) return words;
  final said = 'Ref: ${all.map((p) => p.substring(5)).join(', ')}';
  final at = words.indexWhere(names);
  return at < 0 ? [...words, said] : ([...words]..[at] = said);
}

/// The number of the bill that a payment to a vendor is for, as its own words
/// name it; '' when they name none.
String billPaidBy(FinTxn t) => _toVendor.firstMatch(t.narration)?[2] ?? '';

/// `Payment to Haram · Rooms against MF-INV-…-COST-1 · settled · via …`: whom,
/// and for which bill. The bill is looked for behind the whole name, which may
/// have a `·` in it.
final _toVendor = RegExp(r'^(.*?) against (\S*\d\S*)(?= · |$)');

String _inCurrency(LedgerRow row) =>
    '${row.first.currency} ${money(row.amountFx)} at ${rateText(row.fxRate)}';

/// Money in its own currency: `SAR 2,000 at 76`, `SAR 40 at ROE 76.5`, and
/// `SAR 2,000` on a paper that shows no rupees.
final _riyals = RegExp(r'^[A-Z]{3} [\d.,]+(?: at (?:ROE )?[\d.]+)?$');

/// What the server writes of a receipt in riyals (functions/fx-ledger.js).
final _cleared = RegExp(
  r'^([A-Z]{3} [\d.,]+) received(?: at [\d.]+)?, cleared at the invoice rate'
  r'(?: ([\d.]+))?$',
);

/// What only one share says: its part in riyals, the invoice its money was
/// left by, and the number of the whole payment, which the line carries in its
/// own column.
final _ofOneShare = RegExp(
  r'^(?:[A-Z]{3} [\d.,]+ at [\d.]+|Receipt MF-CRV-|was on MF-INV-)',
);

/// What only one bill's part says: its riyals, and what is left of that bill.
final _ofOneBill = RegExp(
  r'^(?:[A-Z]{3} [\d.,]+ at ROE [\d.]+|settled|.* still outstanding)$',
);

/// A rate as a person writes it: 76 and not 76.0; 26.5 stays.
String rateText(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
