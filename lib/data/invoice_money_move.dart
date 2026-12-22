/// Money already received on an invoice, when the invoice goes to another
/// account (audit 29, invoices-E1).
///
/// An invoice raised on the wrong agent is corrected by choosing the right
/// one and saving. The sale followed, the money received on it did not: the
/// first agent kept a credit for money he never sent, and the right one was
/// asked for the whole amount again. So the editor asks before it saves,
/// and there are two answers:
///
///  * MOVE: the receipts go with the invoice. The usual case.
///  * LEAVE: the money is the first account's own. It comes off the invoice
///    and stays there as money on account, which Excess Amount can put on
///    another invoice of that account.
///
/// Here are the arithmetic and the words, so that every shape the money
/// takes can be checked without a database. AdminRepo reads the facts
/// (`moneyOnMovedInvoice`) and writes the answer in one commit
/// (`saveInvoiceWithMoney`).
library;

import '../core/utils/format.dart' show money, money2;
import 'invoice_payment.dart' show statusAfterPayment;
import 'models/cms_models.dart' show InvoiceDoc, InvoiceItem;
import 'models/finance_models.dart' show Party;

/// A figure as it is spoken on the screen and in the log: "Rs 1,30,000"
/// style separators as the rest of the console writes them.
String _rs(num v) => 'Rs ${money(v)}';

/// Where the money received on an invoice goes when the invoice changes
/// hands.
enum InvoiceMoneyAnswer { move, leave }

/// Whether saving [after] over [before] may take the invoice to another
/// account: another agent, or another name or phone where no saved agent is
/// linked. Which account that is has to be looked up: a typed name is found
/// by its phone first and by its spelling second, so a corrected name often
/// stays where it was.
bool invoiceChangesAccount(InvoiceDoc before, InvoiceDoc after) {
  if (before.agentId.isNotEmpty && after.agentId.isNotEmpty) {
    return before.agentId != after.agentId;
  }
  return before.agentId != after.agentId ||
      Party.normaliseName(before.customerName) !=
          Party.normaliseName(after.customerName) ||
      Party.normalisePhone(before.phone) != Party.normalisePhone(after.phone);
}

/// Whether saving [after] over [before] has to look for money at all. Also
/// an invoice whose sale the server would not part from the money on it:
/// saved for its new account, still on the first one in the ledger.
bool moneyMayStay(InvoiceDoc before, InvoiceDoc after) =>
    before.kind == 'invoice' &&
    before.status != 'cancelled' &&
    (before.ledgerPending || invoiceChangesAccount(before, after));

/// The same as [invoiceChangesAccount] for a login that cannot look an
/// account up (the accounts are closed to the selling desks): true only
/// when it is another account whatever is saved. In doubt the server looks,
/// and does not part the sale from the money.
bool surelyAnotherAccount(InvoiceDoc before, InvoiceDoc after) {
  if (before.agentId.isNotEmpty && after.agentId.isNotEmpty) {
    return before.agentId != after.agentId;
  }
  final phone = Party.normalisePhone(after.phone);
  if (phone.isNotEmpty && phone == Party.normalisePhone(before.phone)) {
    return false;
  }
  return Party.normaliseName(before.customerName) !=
      Party.normaliseName(after.customerName);
}

/// One amount received on the invoice, standing on its first account.
class InvoiceReceived {
  const InvoiceReceived({
    required this.entryId,
    required this.number,
    required this.amountPkr,
    this.date,
    this.method = '',
    this.waiting = false,
    this.advance = false,
    this.group = '',
    this.paperId = '',
  });

  /// Its document in the ledger, and its number there: the receipt's own
  /// (`…RCP…-P20000`), or `<invoice>-ADV` for an advance.
  final String entryId;
  final String number;
  final num amountPkr;
  final DateTime? date;
  final String method;

  /// It waits for approval: on the invoice already, in no balance yet.
  final bool waiting;

  /// Taken when the invoice was raised: it has no receipt of its own.
  final bool advance;

  /// The combined receipt it is one share of, or ''.
  final String group;

  /// The receipt document, or ''.
  final String paperId;
}

/// Money of a voucher of the first account that Excess Amount put on the
/// invoice. The voucher belongs to that account and may pay other invoices
/// too, so it never changes hands with one of them.
class InvoiceAllocated {
  const InvoiceAllocated(
      {required this.entryId, required this.number, required this.amountPkr});
  final String entryId;
  final String number;
  final num amountPkr;
}

/// What is received on an invoice that goes from one account to another.
class InvoiceMoney {
  const InvoiceMoney({
    required this.before,
    required this.from,
    required this.to,
    this.receipts = const [],
    this.allocated = const [],
    this.elsewherePkr = 0,
    this.voidedPkr = 0,
    this.saleEntries = const [],
    this.fxSettled = const [],
    this.accountNumbers = const {},
  });

  /// The invoice as it stood when this was read.
  final InvoiceDoc before;
  String get number => before.number;

  /// The account the sale and the money stand on, and the one the invoice
  /// goes to. A name nobody saved yet has no id: its account is opened in
  /// the same commit.
  final Party from;
  final Party to;

  /// The living receipts of this invoice on [from], oldest first.
  final List<InvoiceReceived> receipts;
  final List<InvoiceAllocated> allocated;

  /// Living receipts of this invoice that stand on some other account
  /// already. Nothing is done with them.
  final num elsewherePkr;

  /// Voided receipts that the invoice's Paid still counts.
  final num voidedPkr;

  /// The invoice's own sale and tax entries on [from].
  final List<String> saleEntries;

  /// The numbers of receipts cleared at the invoice's own rate with an
  /// exchange difference posted beside them.
  final List<String> fxSettled;

  /// Numbers of advances left behind earlier ([onAccountNumber]).
  final Set<String> accountNumbers;

  num get receivedPkr =>
      money2(receipts.fold<num>(0, (a, r) => a + r.amountPkr));
  num get allocatedPkr =>
      money2(allocated.fold<num>(0, (a, r) => a + r.amountPkr));
  num get totalPkr => money2(receivedPkr + allocatedPkr);

  /// Only money that was received on this invoice can go with it.
  bool get mayMove => receipts.isNotEmpty;

  /// Why nothing of it can go with the invoice, or ''.
  String get cannotMove => mayMove ? '' : _vouchersStay;

  /// Why the money cannot stay behind, or ''.
  String get cannotLeave => fxSettled.isEmpty
      ? ''
      : '${fxSettled.join(', ')} was cleared at the rate of this invoice, '
          'with an exchange difference posted beside it. It cannot stay '
          'behind as money on account.';

  /// One voucher over the invoices of two accounts is a thing the books
  /// cannot hold, so its share comes off instead of being split.
  String get _vouchersStay =>
      '${_rs(allocatedPkr)} was put on this invoice with Excess Amount '
      'from ${allocated.map((a) => a.number).join(', ')}. One voucher cannot '
      'stand on two accounts: this part comes off the invoice and stays with '
      '${from.name}.';

  /// What the invoice shows as paid after [answer], when the editor's Paid
  /// box says [typedPkr]: never less than what stands on it in the ledger.
  num paidAfter(num typedPkr, InvoiceMoneyAnswer answer) {
    final leaves = answer == InvoiceMoneyAnswer.leave;
    final paid = money2(typedPkr -
        allocatedPkr -
        voidedPkr -
        (leaves ? receivedPkr : 0));
    final stays = staysPkr(answer);
    return paid < stays ? stays : paid;
  }

  /// What stays counted on the invoice after [answer] whatever Paid says:
  /// the receipts that go with it, and those on other accounts.
  /// [paidAfter] never gives less, so an invoice saved after the answer
  /// that shows less paid than this was answered on other money than the
  /// account holds now.
  num staysPkr(InvoiceMoneyAnswer answer) => money2(
      elsewherePkr + (answer == InvoiceMoneyAnswer.leave ? 0 : receivedPkr));

  /// [doc] as it is saved after [answer].
  InvoiceDoc invoiceAfter(InvoiceDoc doc, InvoiceMoneyAnswer answer) {
    final paid = paidAfter(doc.paidPkr, answer);
    if (paid == money2(doc.paidPkr)) return doc;
    return InvoiceDoc.fromMap(doc.id, {
      ...doc.toMap(),
      'paidPkr': paid,
      'status': statusAfterPayment(
          totalPkr: doc.totalPkr, paidAfterPkr: paid, status: doc.status),
      if (paid <= 0) 'paidAt': null,
      if (paid <= 0) 'paymentMethod': null,
    });
  }

  // ── The question, in words ────────────────────────────────────────────

  String get title => '${_rs(totalPkr)} is already received';

  String get lead => '$number goes from ${from.name} to ${to.name}.';

  /// Over the list of what was received.
  String get heading => 'Now on the account of ${from.name}';

  String get moveLabel =>
      'Move ${_rs(mayMove ? receivedPkr : totalPkr)} to ${to.name}';
  String get leaveLabel => 'Leave it with ${from.name}';

  String moveWords(InvoiceDoc doc) {
    if (!mayMove) return cannotMove;
    final due = money2(doc.totalPkr - paidAfter(doc.paidPkr, InvoiceMoneyAnswer.move));
    final groups = {
      for (final r in receipts)
        if (r.group.isNotEmpty) r.group,
    };
    return [
      'The invoice was on the wrong account. The '
          '${receipts.length == 1 ? 'receipt goes' : 'receipts go'} with it, '
          'and ${to.name} owes ${_rs(due)} on it.',
      if (groups.isNotEmpty)
        'Of ${groups.join(', ')} only its own share goes: the other '
            'invoices of that payment stay with ${from.name}.',
    ].join(' ');
  }

  String leaveWords(InvoiceDoc doc) {
    if (cannotLeave.isNotEmpty) return cannotLeave;
    final due = money2(doc.totalPkr - paidAfter(doc.paidPkr, InvoiceMoneyAnswer.leave));
    return 'It is the money of ${from.name} and stays there as money on '
        'account. ${to.name} owes ${_rs(due)} on the invoice.';
  }

  /// What else has to be known before answering.
  List<String> get notes => [
        if (allocated.isNotEmpty && mayMove) _vouchersStay,
        if (voidedPkr > 0)
          '${_rs(voidedPkr)} of a voided receipt was still counted as '
              'paid. It comes off.',
        if (elsewherePkr > 0)
          '${_rs(elsewherePkr)} received on it stands on another account '
              'already and is not touched.',
      ];

  /// What was decided, for the last question before saving.
  String decided(InvoiceMoneyAnswer answer) => [
        if (answer == InvoiceMoneyAnswer.move)
          '${_rs(receivedPkr)} received on it goes to ${to.name}.',
        if (answer == InvoiceMoneyAnswer.leave)
          '${_rs(totalPkr)} received on it stays with ${from.name} as '
              'money on account.',
        if (answer == InvoiceMoneyAnswer.move && allocated.isNotEmpty)
          '${_rs(allocatedPkr)} stays with ${from.name}.',
      ].join(' ');

  /// What was done, for the record and for the message after saving.
  String done(InvoiceMoneyAnswer answer) {
    final numbers = [for (final r in receipts) r.number].join(', ');
    return [
      if (answer == InvoiceMoneyAnswer.move)
        '${_rs(receivedPkr)} received on $number moved with it from '
            '${from.name} to ${to.name} ($numbers).',
      if (answer == InvoiceMoneyAnswer.leave && receipts.isNotEmpty)
        '${_rs(receivedPkr)} received on $number stays with '
            '${from.name} as money on account ($numbers).',
      if (allocated.isNotEmpty)
        '${_rs(allocatedPkr)} of '
            '${allocated.map((a) => a.number).join(', ')} came off the '
            'invoice and stays with ${from.name}.',
    ].join(' ');
  }

  /// Why a save without an answer stops: another way of saving than the
  /// editor's cannot ask.
  String get unanswered => '${_rs(totalPkr)} received on $number stands '
      'on the account of ${from.name}, and the invoice goes to ${to.name}. '
      'Nothing was saved. Open the invoice and save it there: you are asked '
      'whether the money goes with it.';
}

/// Why the sale stays on its account when it was about to leave without an
/// answer (the ledger side of [InvoiceMoney.unanswered]).
String moneyKeepsTheSale(String number, num amountPkr) =>
    '${_rs(amountPkr)} received on $number stands on the account it was '
    'on, so its ledger entries stay there too. Open the invoice and save it '
    'once more: you are asked whether the money goes to the new account.';

/// Why a login that cannot write the ledger may not take a paid invoice to
/// another account.
String moneyNeedsAccounts(InvoiceDoc invoice) =>
    '${_rs(invoice.paidPkr)} is already received on ${invoice.number} '
    'and stands on the account of ${invoice.customerName.trim()}. Your login '
    'cannot move money in the ledger, so nothing was saved. Ask Accounts to '
    'change the account: they are asked whether the money goes with it.';

/// Why an invoice of a closed month, or one with money of a closed month,
/// stays on its account.
String moneyMonthClosed(String month, String number, num amountPkr) =>
    '$month is closed, so $number and the ${_rs(amountPkr)} received on '
    'it cannot go to another account. Nothing was saved. Ask the CEO to '
    'reopen the month.';

/// Why a save stops when the invoice changed hands in the meantime.
String invoiceMovedMeanwhile(InvoiceDoc now) =>
    '${now.number} ${now.status == 'cancelled' ? 'is cancelled' : 'is on ${now.customerName.trim()} now'}: '
    'it was changed after you opened it. Nothing was saved. Close this '
    'window and open the invoice again.';

/// Why an invoice does not go back to [account] with [paidPkr] on it while
/// money that was left there still waits as money on account.
String moneyWaitsThere(
        String number, String account, num leftPkr, num paidPkr, num nowPkr) =>
    '${_rs(leftPkr)} received on $number earlier stands on the account '
    'of $account as money on account. With ${_rs(paidPkr)} in Paid it '
    'would be counted twice, so nothing was saved. Set Paid to '
    '${_rs(nowPkr)}, save, and put the money on the invoice with Excess '
    'Amount. If you did not change the account yourself, close this window '
    'and open the invoice again.';

String paidChangedMeanwhile(String number, num opened, num now) =>
    'Paid on $number changed after you opened it (${_rs(opened)} then, '
    '${_rs(now)} now). Nothing was saved. Close this window and open '
    'the invoice again.';

String moneyChangedMeanwhile(String number) =>
    'The money received on $number changed while you were answering. Nothing '
    'was saved. Press Save again: you are asked again, with the amounts as '
    'they are now.';

/// Why a payment stops when the invoice went to another account after the
/// payment window was opened.
String paymentAccountMoved(InvoiceDoc now) =>
    '${now.number} is on ${now.customerName.trim()} now: it was changed '
    'after this window was opened. Nothing was posted. Close this window, '
    'open the invoice again and record the payment once more.';

// ── The words and the papers ──────────────────────────────────────────────

/// [description] with the account's name in it changed. Only the name: the
/// bank reference and the id of a verified payment stand in the same words,
/// and the payment is found again by them. [whole] for an entry whose words
/// end with the name (the sale, its tax, an advance).
String withAccountName(
  String description, {
  required String invoiceNumber,
  required String oldName,
  required String newName,
  bool whole = false,
}) {
  final mark = '$invoiceNumber — ';
  final at = description.indexOf(mark);
  if (at < 0) return description;
  final head = description.substring(0, at + mark.length);
  final rest = description.substring(at + mark.length);
  if (whole) return '$head$newName';
  final old = oldName.trim();
  if (old.isNotEmpty && rest.startsWith(old)) {
    final after = rest.substring(old.length);
    if (after.isEmpty || after.startsWith(' ')) return '$head$newName$after';
  }
  // Written under an earlier name of the invoice: it ends at " via ".
  final via = rest.indexOf(' via ');
  return via < 0 ? description : '$head$newName${rest.substring(via)}';
}

/// The words of an entry whose money stays behind. The invoice is named for
/// whoever reads the statement; where it went is not, because the statement
/// goes to the first account.
String onAccountWords(String description, String invoiceNumber) {
  final words = description
      .replaceFirst('Payment $invoiceNumber — ', 'Payment on account — ')
      .replaceFirst('Advance on $invoiceNumber — ', 'Payment on account — ');
  return words.contains(invoiceNumber)
      ? words
      : '$words · was on $invoiceNumber';
}

/// The number of an advance that stays behind. It had none of its own, only
/// the invoice's, and the next advance on the invoice needs that one.
String onAccountNumber(String invoiceNumber, Set<String> taken) {
  final base = '${invoiceNumber.replaceFirst('INV', 'RCP')}-ACC';
  if (!taken.contains(base)) return base;
  var n = 2;
  while (taken.contains('$base-$n')) {
    n++;
  }
  return '$base-$n';
}

/// What a receipt says after it went with its invoice.
Map<String, Object?> paperOfAccount(InvoiceDoc invoice) => {
      'partyType': invoice.partyType,
      'agentId': invoice.agentId,
      'customerName': invoice.customerName,
      'agencyName': invoice.agencyName,
      'phone': invoice.phone,
      'email': invoice.email,
    };

/// What a receipt says when its money stays behind: one payment on account
/// of [amountPkr], against no invoice.
Map<String, Object?> paperOnAccount(
    InvoiceDoc paper, String invoiceNumber, num amountPkr) {
  // A payment in riyals keeps its amount and rate on the line.
  final line = paper.items.length == 1 ? paper.items.first.title : '';
  final said = 'ayment against $invoiceNumber';
  final at = line.indexOf(said);
  final extra = at < 0 ? '' : line.substring(at + said.length);
  return {
    'relatedNumber': null,
    'offInvoice': invoiceNumber,
    'items': [
      InvoiceItem(title: 'Payment on account$extra', unitPkr: amountPkr)
          .toMap(),
    ],
    'discountPkr': 0,
    'discountPct': 0,
    'marginPkr': 0,
    'taxPkr': 0,
    'paidPkr': money2(amountPkr),
  };
}

// ── An older copy, and the moments between two desks ──────────────────────

/// Why an invoice does not go to another account while its advance entry
/// may count the money applied with Excess Amount a second time (the live
/// version posted such an entry at the save after Apply). Gone along, that
/// entry would be the agent's own money on the new account; left behind,
/// money on account that was never received.
String advanceMayCountTwice(String number, num advancePkr, num appliedPkr) =>
    '$number cannot go to another account yet: its advance entry '
    '$number-ADV (Rs ${money(advancePkr)}) may count the Rs ${money(appliedPkr)} '
    'applied with Excess Amount a second time. Nothing was saved. Take that '
    'money off first, then save the invoice again.';

/// Said with the result of a save whose typed Paid another desk had put on
/// the invoice meanwhile, to the rupee: the same save pressed again after a
/// lost answer looks just like it, so it is not refused, but said.
String paidCountedOnceText(String number, num stoodPkr, num openedPkr) =>
    'Paid on $number stood at Rs ${money(stoodPkr)} already when this was '
    'saved (Rs ${money(openedPkr)} when it was opened), so it is counted '
    'once. If you received it beside the money another desk put on this '
    'invoice, record it with Receive payment.';

/// Why a copy opened on another price is not written over the invoice: it
/// would put the old price back, on the invoice and on the account.
String priceChangedMeanwhile(String number, num openedPkr, num nowPkr) =>
    'The price of $number changed after you opened it '
    '(Rs ${money(openedPkr)} then, Rs ${money(nowPkr)} now). Nothing was '
    'saved. Close this window and open the invoice again.';

/// Whether the record [a] holds exactly the data [b], field by field and
/// down into lists and maps, numbers compared as numbers. A transaction
/// whose answer was lost is run again by the library and finds the invoice
/// as its own first turn wrote it: that is done, not somebody else's change.
bool sameRecord(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !sameRecord(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!sameRecord(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is num && b is num) return a == b;
  return a == b;
}
