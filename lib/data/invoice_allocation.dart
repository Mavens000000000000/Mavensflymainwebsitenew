/// Excess (unallocated) money: a payment received into bank/cash
/// against an agent or customer account — Posting Center receipt or
/// journal — that was never linked to an invoice. The ledger and
/// statement already move; the invoice still says unpaid because
/// nothing allocated the money to it (owner, 20 Dec).
///
/// Allocation is a LINK, not a second posting: the source voucher
/// records which invoices its money settled
/// ([FinTxn.invoiceAllocations]) and each invoice's paid figure and
/// status catch up. No new ledger entry is made, so the statement
/// total never changes and the same rupee can never be allocated
/// twice — remaining excess is amount minus allocations.
///
/// The link holds until somebody takes the money off the invoice. While
/// it stands, that money is settled money: saving the invoice again
/// never reads it as an advance ([advanceStep]), and its voucher can be
/// neither voided nor changed in amount ([openAllocations]).
library;

import 'dart:math' show max, min;

import '../core/utils/format.dart' show money, money2;
import 'finance_providers.dart' show isLiveTxn, partySignedAmount;
import 'invoice_payment.dart' show instalmentRefPrefix, statusAfterPayment;
import 'models/cms_models.dart';
import 'models/finance_models.dart';

/// One receipt/voucher carrying money not yet allocated to invoices.
class ExcessSource {
  const ExcessSource(this.txn, this.amountPkr, this.allocatedPkr);
  final FinTxn txn;

  /// Money received on this voucher (positive).
  final num amountPkr;

  /// Already allocated to invoices from this voucher.
  final num allocatedPkr;

  num get remainingPkr => money2(amountPkr - allocatedPkr);

  /// Not money a customer paid in: a credit note, a journal or a
  /// transfer that put the account in credit.
  bool get credited => txn.voucher != VoucherType.receipt;

  /// How the window says it: `received Rs 150,000`, `credited Rs 20,000`.
  String get verb => credited ? 'credited' : 'received';
}

/// A credit note as the note dialog posts it today: a journal numbered
/// MF-CN-…, or one whose number was typed by hand and whose narration
/// still says so (finance_notes.dart).
bool isOldCreditNote(FinTxn t) {
  if (t.voucher != VoucherType.journal) return false;
  if (t.refNo.trim().toUpperCase().startsWith('MF-CN-')) return true;
  final said = t.description.startsWith('AUTO · ')
      ? t.description.substring('AUTO · '.length)
      : t.description;
  return said.startsWith('Credit note ');
}

/// What the Excess Amount window calls a voucher.
String excessLabel(FinTxn t) =>
    isOldCreditNote(t) ? 'Credit note' : t.voucher.label;

/// The account an invoice belongs to: the account its own sale entry
/// stands on when the ledger ([txns]) is given and holds one, else its
/// saved agent account, else a party of the matching kind with the same
/// name.
///
/// The sale entry comes first because two customers can share a name
/// (two "Bilal Ahmed"s with different phones): by the name alone the
/// window offered, and applied, the other one's money. The receivable is
/// where the sale was posted, so only that account's money can settle it.
/// A sale that stands on an account not in [parties] names nobody: no
/// money is offered rather than another's.
Party? partyForInvoice(InvoiceDoc invoice, List<Party> parties,
    {Iterable<FinTxn>? txns}) {
  if (txns != null) {
    final sale = saleEntryOf(invoice, txns);
    if (sale != null) {
      for (final p in parties) {
        if (p.id == sale.partyId) return p;
      }
      return null;
    }
  }
  if (invoice.agentId.isNotEmpty) {
    for (final p in parties) {
      if (p.id == invoice.agentId) return p;
    }
  }
  final names = {
    invoice.customerName.trim().toLowerCase(),
    invoice.agencyName.trim().toLowerCase(),
  }..remove('');
  final wantType = invoice.partyType == 'b2b' ? 'agent' : 'customer';
  for (final p in parties) {
    if (p.type == wantType && names.contains(p.name.trim().toLowerCase())) {
      return p;
    }
  }
  return null;
}

/// The live sale entry of [invoice] among [txns], or null: the one the
/// console or the server posted for it, by its id or its number.
FinTxn? saleEntryOf(InvoiceDoc invoice, Iterable<FinTxn> txns) {
  for (final t in txns) {
    if (t.voucher != VoucherType.sale || t.voided) continue;
    if ((t.partyId ?? '').isEmpty) continue;
    if ((invoice.id.isNotEmpty && t.invoiceId == invoice.id) ||
        (invoice.number.isNotEmpty && t.refNo == invoice.number)) {
      return t;
    }
  }
  return null;
}

/// True when this voucher already IS an invoice payment (a numbered
/// receipt, an advance, a combined share) — its money is allocated by
/// construction and must never appear as excess.
bool _alreadyInvoicePayment(FinTxn t) {
  if ((t.invoiceId ?? '').isNotEmpty) return true;
  // Received on the account, or its invoice went to another account and it
  // stayed: whatever its number looks like, it is on no invoice.
  if (t.moneyOnAccount) return false;
  final ref = t.refNo.trim().toUpperCase();
  if (ref.startsWith('RCP-') || ref.startsWith('MF-CRV-')) return true;
  if (ref.endsWith('-ADV')) return true;
  final desc = t.description.toLowerCase();
  return desc.contains('payment against mf-inv') ||
      desc.contains('advance against mf-inv');
}

/// Every receipt/voucher of [party] whose money is not fully
/// allocated to invoices, oldest first. Fully allocated vouchers do
/// not appear (owner: allocated wali show na hon).
List<ExcessSource> excessSources(Party party, List<FinTxn> txns) {
  final out = <ExcessSource>[];
  for (final t in txns) {
    if (!isLiveTxn(t) || t.partyId != party.id) continue;
    final signed = partySignedAmount(party, t);
    if (signed >= 0) continue; // charges, not money in
    if (_alreadyInvoicePayment(t)) continue;
    final amount = money2(-signed);
    final allocated = money2(t.allocatedToInvoicesPkr);
    if (amount - allocated <= 0) continue;
    out.add(ExcessSource(t, amount, allocated));
  }
  out.sort((a, b) => a.txn.date.compareTo(b.txn.date));
  return out;
}

num excessTotalPkr(Party party, List<FinTxn> txns) =>
    money2(excessSources(party, txns).fold<num>(0, (s, e) => s + e.remainingPkr));

/// Money received on [party]'s account that waits for approval, oldest
/// first: it is not in the balances yet, so it is not offered as Excess
/// Amount, and the window says that it waits instead of claiming that
/// everything is applied.
List<FinTxn> waitingApprovalOf(Party party, List<FinTxn> txns) {
  final out = <FinTxn>[];
  for (final t in txns) {
    if (t.voided || t.approved || t.partyId != party.id) continue;
    if (partySignedAmount(party, t) >= 0) continue;
    if (_alreadyInvoicePayment(t)) continue;
    out.add(t);
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

/// `Rs 50,000 (MF-VCH-261221-000004) waits for approval and can be
/// applied after that.` [waiting] is not empty.
String waitingApprovalText(Party party, List<FinTxn> waiting) {
  final parts = _list([
    for (final t in waiting)
      '${_rs(money2(-partySignedAmount(party, t)))} (${voucherName(t)})',
  ]);
  return '$parts ${waiting.length == 1 ? 'waits' : 'wait'} for approval and '
      'can be applied after that.';
}

/// Why [amountPkr] of [source] may not be allocated to [invoice], or
/// null. No double allocation, never more than the invoice owes.
String? allocationError({
  required ExcessSource source,
  required InvoiceDoc invoice,
  required num amountPkr,
}) {
  if (amountPkr <= 0) return 'Write the amount to allocate.';
  if (invoice.kind != 'invoice' || invoice.status == 'cancelled') {
    return '${invoice.number} cannot take a payment.';
  }
  if (amountPkr > source.remainingPkr) {
    return 'Only ${_rs(source.remainingPkr)} is left unallocated on '
        '${voucherName(source.txn)}.';
  }
  if (amountPkr > invoice.balancePkr) {
    return '${invoice.number} only owes ${_rs(invoice.balancePkr)}.';
  }
  return null;
}

/// The invoice status after allocating [amountPkr] more to it.
String statusAfterAllocation(InvoiceDoc invoice, num amountPkr) {
  final paid = money2(invoice.paidPkr + amountPkr);
  if (paid >= invoice.totalPkr) return 'paid';
  return paid > 0 ? 'partial' : 'unpaid';
}

// ── What an invoice save posts as its advance ───────────────────────

/// The advance an invoice stands at, and whether its live advance entry
/// must be left alone.
///
/// Paid on an invoice is the money its own receipts brought, plus the
/// money applied to it with Excess Amount, plus the advance taken when
/// it was raised. Only the last is posted by the save (`<number>-ADV`):
/// the other two are in the ledger already, and posting them again puts
/// the same money into the bank twice.
///
/// `keep` is true when money is applied, the advance entry in the ledger
/// is larger than the advance now worked out, and the entry was not what
/// Paid stood at before this save either ([paidBeforePkr]). That is what
/// an invoice saved again before this release looks like: the entry may
/// count the applied money a second time. It is never lowered or voided
/// by a save; the CEO decides the correction. An entry that did agree
/// with Paid counts nothing twice and follows Paid down as ever.
///
/// On an invoice whose Paid was typed down by hand before there was Take
/// off ([_typedDown]) the applied money is not in Paid at all, and is not
/// taken out of it here.
({num advancePkr, bool keep}) advanceStep({
  required num paidPkr,
  required num receiptsPkr,
  required num appliedPkr,
  required num liveAdvancePkr,
  num? paidBeforePkr,
}) {
  final before = money2(paidBeforePkr ?? paidPkr);
  final beside = money2(receiptsPkr + appliedPkr);
  final byHand = _typedDown(before,
      own: (receiptsPkr: receiptsPkr, advancePkr: liveAdvancePkr),
      appliedPkr: appliedPkr);
  final advance =
      max<num>(0, money2(paidPkr - (byHand ? receiptsPkr : beside)));
  final agreed =
      byHand || liveAdvancePkr == max<num>(0, money2(before - beside));
  return (
    advancePkr: advance,
    keep: appliedPkr > 0 && liveAdvancePkr > advance && !agreed,
  );
}

/// What an invoice's own entries hold in the ledger: its live receipts,
/// and its live advance entry.
typedef OwnMoney = ({num receiptsPkr, num advancePkr});

/// The [OwnMoney] of [invoiceNumber] among [txns]: its receipts go by its
/// RCP number, the instalments by that number and `-P…`, those in riyals or
/// dollars by `-F…`.
OwnMoney ownMoneyOf(String invoiceNumber, Iterable<FinTxn> txns) {
  final receipt = invoiceNumber.replaceFirst('INV', 'RCP');
  final instalment = instalmentRefPrefix(invoiceNumber);
  num receipts = 0, advance = 0;
  for (final t in txns) {
    if (t.voided || t.voucher != VoucherType.receipt) continue;
    // Money that stayed with another account when the invoice went from
    // there keeps its number, but is not the invoice's any more.
    if (t.moneyOnAccount) continue;
    if (t.refNo == receipt ||
        t.refNo.startsWith(instalment) ||
        t.refNo.startsWith('$receipt-F')) {
      receipts += t.amountPkr;
    } else if (t.refNo == '$invoiceNumber-ADV') {
      advance += t.amountPkr;
    }
  }
  return (receiptsPkr: money2(receipts), advancePkr: money2(advance));
}

/// Whether Paid counts none of the money applied to the invoice.
///
/// Before there was Take off, a wrong allocation or a bounced cheque was
/// put right by typing Paid down. That left the books right, and the
/// voucher still naming the invoice. Such an invoice shows less paid than
/// its receipts and the applied money come to, and exactly what its own
/// entries hold.
bool _typedDown(num paidPkr,
        {required OwnMoney own, required num appliedPkr}) =>
    paidPkr < money2(own.receiptsPkr + appliedPkr) &&
    paidPkr == money2(own.receiptsPkr + own.advancePkr);

// ── Money applied to an invoice ─────────────────────────────────────

/// One voucher's money applied to one invoice. `credited`: the voucher
/// is not a receipt.
typedef AppliedMoney = ({FinTxn txn, num amountPkr, bool credited});

/// Every voucher whose money is applied to [invoiceNumber], newest
/// first, one line per voucher. A voided voucher is still listed: the
/// invoice counts its money as paid until it is taken off.
List<AppliedMoney> appliedToInvoice(
    String invoiceNumber, Iterable<FinTxn> txns) {
  if (invoiceNumber.isEmpty) return const [];
  final out = <AppliedMoney>[];
  for (final t in txns) {
    final amount = money2(t.invoiceAllocations
        .where((a) => a.invoiceNumber == invoiceNumber)
        .fold<num>(0, (s, a) => s + a.amountPkr));
    if (amount == 0) continue;
    out.add((
      txn: t,
      amountPkr: amount,
      credited: t.voucher != VoucherType.receipt,
    ));
  }
  return out..sort((a, b) => b.txn.date.compareTo(a.txn.date));
}

num appliedTotalPkr(List<AppliedMoney> applied) =>
    money2(applied.fold<num>(0, (s, a) => s + a.amountPkr));

/// What of each invoice's Paid was received on a receipt of its own among
/// [docs], kept on the account and applied with Excess Amount: by invoice
/// number. A total that counts the receipts leaves it out of Paid.
Map<String, num> appliedFromReceipts(
    Iterable<InvoiceDoc> docs, Iterable<FinTxn> txns) {
  final receipts = {
    for (final d in docs)
      if (d.kind == 'receipt' && d.status != 'cancelled') d.number,
  };
  final out = <String, num>{};
  for (final t in txns) {
    if (!receipts.contains(t.refNo)) continue;
    for (final a in t.invoiceAllocations) {
      out[a.invoiceNumber] = money2((out[a.invoiceNumber] ?? 0) + a.amountPkr);
    }
  }
  return out;
}

/// [docs], a receipt on account whose entry in [txns] was voided standing as
/// `cancelled`: its money was not received after all. Voiding marks the entry
/// alone, and no invoice's Paid says it of money that is on none.
List<InvoiceDoc> withVoidedOnAccount(
    List<InvoiceDoc> docs, Iterable<FinTxn> txns) {
  final live = <String>{}, gone = <String>{};
  for (final t in txns) {
    if (t.voucher != VoucherType.receipt || !t.moneyOnAccount) continue;
    (t.voided ? gone : live).add(t.refNo);
  }
  gone.removeAll(live);
  if (gone.isEmpty) return docs;
  return [
    for (final d in docs)
      d.kind == 'receipt' && d.moneyOnAccount && gone.contains(d.number)
          ? InvoiceDoc.fromMap(d.id, {...d.toMap(), 'status': 'cancelled'})
          : d,
  ];
}

/// One invoice a voucher's money is applied to.
typedef OpenAllocation = ({String invoiceNumber, num amountPkr});

/// The invoices among [invoices] that still claim money of [t] as paid:
/// they exist and are not cancelled. While there is one, the voucher
/// cannot be voided and its amount cannot change. Empty for a voided
/// voucher, and for one whose invoices were cancelled or deleted: no
/// invoice shows that money any more.
List<OpenAllocation> openAllocations(FinTxn t, Iterable<InvoiceDoc> invoices) =>
    openAllocationsOf([t], invoices);

/// The same for every line of one ledger entry, taken together.
List<OpenAllocation> openAllocationsOf(
    Iterable<FinTxn> lines, Iterable<InvoiceDoc> invoices) {
  final standing = {
    for (final i in invoices)
      if (i.kind == 'invoice' && i.status != 'cancelled') i.number,
  };
  final byInvoice = <String, num>{};
  for (final t in lines) {
    if (t.voided) continue;
    for (final a in t.invoiceAllocations) {
      if (!standing.contains(a.invoiceNumber)) continue;
      byInvoice[a.invoiceNumber] =
          (byInvoice[a.invoiceNumber] ?? 0) + a.amountPkr;
    }
  }
  return [
    for (final e in byInvoice.entries)
      if (money2(e.value) != 0)
        (invoiceNumber: e.key, amountPkr: money2(e.value)),
  ];
}

// ── Paid going down ─────────────────────────────────────────────────

/// What [inv] stands at once [amountPkr] is taken out of its Paid: the new
/// Paid and the status that goes with it. Null when that would leave Paid
/// below [appliedPkr], the money still applied to the invoice with Excess
/// Amount: no invoice may show less paid than that.
///
/// The one rule for lowering Paid. Take off uses it, and whatever else
/// takes received money out of an invoice must use it too.
({num paidPkr, String status})? paidAfterLowering(
    InvoiceDoc inv, num amountPkr,
    {required num appliedPkr}) {
  final paid = max<num>(0, money2(inv.paidPkr - amountPkr));
  if (paid < money2(appliedPkr)) return null;
  return _stands(inv, paid);
}

/// What taking [offPkr] off [inv] leaves, when [stillAppliedPkr] of other
/// vouchers stays on it and its own entries hold [own].
///
/// Paid goes down by the amount, but not on an invoice that was put right
/// by hand before there was Take off: its Paid was typed down then and does
/// not count this money any more ([_typedDown], or all but the other
/// vouchers' money). Lowered once more, it would ask the customer for money
/// that was received. Nor does Paid ever go below what the invoice's own
/// live receipts and the money still applied to it come to.
({num paidPkr, String status}) paidAfterTakeOff(InvoiceDoc inv, num offPkr,
    {required num stillAppliedPkr, required OwnMoney own}) {
  final paid = money2(inv.paidPkr);
  final rest = money2(own.receiptsPkr + stillAppliedPkr);
  final uncounted = paid < money2(rest + offPkr) &&
      (paid == money2(rest + own.advancePkr) ||
          _typedDown(paid, own: own, appliedPkr: stillAppliedPkr + offPkr));
  if (uncounted) return _stands(inv, paid);
  final floor = min<num>(paid, rest);
  return paidAfterLowering(inv, offPkr, appliedPkr: floor) ??
      _stands(inv, floor);
}

({num paidPkr, String status}) _stands(InvoiceDoc inv, num paidPkr) => (
      paidPkr: paidPkr,
      status: statusAfterPayment(
          totalPkr: inv.totalPkr, paidAfterPkr: paidPkr, status: inv.status),
    );

// ── The words, the same on every screen and in the repository ───────

String _rs(num v) => 'Rs ${money(v)}';

/// How a voucher is named in a sentence.
String voucherName(FinTxn t) => t.refNo.isEmpty ? 'this voucher' : t.refNo;

String _capital(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// `a`, `a and b`, `a, b and c`.
String _list(List<String> parts) => parts.length < 2
    ? parts.join()
    : '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';

/// `Rs 100,000 is applied to MF-INV-A and Rs 50,000 to MF-INV-B`.
String _shares(List<OpenAllocation> open) => _list([
      for (final (i, o) in open.indexed)
        '${_rs(o.amountPkr)} ${i == 0 ? 'is applied to' : 'to'} '
            '${o.invoiceNumber}',
    ]);

/// Why [t] cannot be voided yet, or its receipt deleted. [open] is not
/// empty. The way there is left out [beside] a button that opens it.
String voidLockText(FinTxn t, List<OpenAllocation> open,
    {bool delete = false, bool beside = false}) {
  final one = open.length == 1;
  final what = one
      ? '${_rs(open.single.amountPkr)} of it is applied to invoice '
          '${open.single.invoiceNumber}'
      : _shares(open);
  final way = beside
      ? ''
      : ' To take it off: '
          '${_wayToTakeOff([t], invoiceNumber: one ? open.single.invoiceNumber : null)}.';
  return '${_capital(voucherName(t))} cannot be '
      '${delete ? 'deleted' : 'voided'} yet: $what with '
      'Excess Amount. Take it off ${one ? 'that invoice' : 'those invoices'} '
      'first, then ${delete ? 'delete' : 'void'} it. Otherwise the '
      'invoice${one ? '' : 's'} would keep showing money that was never '
      'received.$way';
}

/// Why [t] cannot be changed when the invoices it names could not be
/// read. It claims nothing about them.
String allocationsUnreadText(FinTxn t) =>
    'Not changed: ${voucherName(t)} carries money applied with Excess '
    'Amount, and the invoices it names could not be checked just now. Try '
    'again in a minute.';

/// The way to Take off from an invoice, from the start: in Invoices the
/// ROW of the invoice (not its Open button) opens the side panel, which
/// has a line for the money of every voucher applied to it, and the line
/// opens the window. The window behind Open has neither the line nor Take
/// off, and the Excess Amount button is there only while money is
/// waiting, so the way names the row. [invoiceNumber] when it is one
/// invoice.
String _wayToTakeOff(Iterable<FinTxn> applied, {String? invoiceNumber}) {
  final lines = {
    for (final t in applied)
      "'${t.voucher == VoucherType.receipt ? 'Applied' : 'Credited'} with "
          "Excess Amount'",
  };
  final row = invoiceNumber == null
      ? "the invoice's row"
      : 'the row of $invoiceNumber';
  return 'open Invoices, press $row (not Open), then the line '
      '${lines.join(' or ')}, then Take off';
}

/// Why the amount of [t] cannot change yet. [open] is not empty. The way
/// there is left out [beside] a button that opens it.
String amountLockText(FinTxn t, List<OpenAllocation> open,
    {bool beside = false}) {
  final one = open.length == 1;
  final what = one
      ? '${_rs(open.single.amountPkr)} of ${voucherName(t)} is applied to '
          'invoice ${open.single.invoiceNumber}'
      : 'of ${voucherName(t)}, ${_shares(open)}';
  final way = beside
      ? ''
      : ': ${_wayToTakeOff([t], invoiceNumber: one ? open.single.invoiceNumber : null)}';
  return 'The amount cannot change yet: $what with Excess Amount. Take it '
      'off ${one ? 'that invoice' : 'those invoices'} first$way. The date '
      'and narration can still be changed.';
}

/// Why Paid cannot be saved below the money applied to an invoice.
/// [applied] is not empty.
String paidFloorText(List<AppliedMoney> applied) =>
    'Paid cannot be less than ${_rs(appliedTotalPkr(applied))}: that money '
    'was applied to this invoice with Excess Amount '
    '(${_list([for (final a in applied) voucherName(a.txn)])}). To take it '
    'off, ${_wayToTakeOff([for (final a in applied) a.txn])}.';

/// Why Paid cannot be typed up on [invoiceNumber] while it does not count
/// the money applied to it. [applied] is not empty.
String paidUncountedText(String invoiceNumber, List<AppliedMoney> applied) =>
    'Paid on $invoiceNumber cannot be raised yet: it does not count the '
    'money applied with Excess Amount (${_from(applied)}), so what is typed '
    'here would not reach the ledger. Take that money off first: '
    '${_wayToTakeOff([for (final a in applied) a.txn], invoiceNumber: invoiceNumber)}. '
    'Then record what was received with Receive payment.';

/// Why Paid of [inv], the invoice as it stands, cannot be typed as
/// [paidPkr], or null. It never goes below the money applied to the
/// invoice with Excess Amount.
///
/// Nor is it typed up on an invoice whose Paid does not count that money
/// (it was put right by hand before there was Take off, [_typedDown]).
/// Whether what is typed is new money or the applied money counted again,
/// no save can tell, and [advanceStep] would post nothing for it. [own] is
/// what the invoice's own entries hold.
String? typedPaidError(InvoiceDoc inv, num paidPkr,
    {required List<AppliedMoney> applied, required OwnMoney own}) {
  final total = appliedTotalPkr(applied);
  final stands = money2(inv.paidPkr);
  final next = money2(paidPkr);
  if (total <= 0 || next == stands) return null;
  if (next < stands) return next < total ? paidFloorText(applied) : null;
  return _typedDown(stands, own: own, appliedPkr: total)
      ? paidUncountedText(inv.number, applied)
      : null;
}

/// Why nothing can be taken off a cancelled invoice.
String takeOffCancelledText(String invoiceNumber) =>
    '$invoiceNumber is cancelled and its money was refunded when it was '
    'cancelled, so nothing can be taken off it.';

/// `Rs 150,000 from MF-VCH-A and Rs 20,000 from CN-1`.
String _from(List<AppliedMoney> applied) => _list([
      for (final a in applied)
        '${_rs(a.amountPkr)} from ${voucherName(a.txn)}',
    ]);

/// Why an invoice cannot be deleted yet. [applied] is not empty.
String deleteLockText(String invoiceNumber, List<AppliedMoney> applied) =>
    '$invoiceNumber cannot be deleted yet: ${_from(applied)} '
    '${applied.length == 1 ? 'is' : 'are'} applied to it with Excess Amount. '
    'Take it off first: '
    '${_wayToTakeOff([for (final a in applied) a.txn], invoiceNumber: invoiceNumber)}. '
    'Then delete.';

/// Why an invoice cannot move to another account yet: the money of
/// [applied] would stay on the one it leaves. [applied] is not empty.
String accountLockText(String invoiceNumber, List<AppliedMoney> applied) =>
    '$invoiceNumber cannot move to another account yet: ${_from(applied)} '
    '${applied.length == 1 ? 'is' : 'are'} applied to it with Excess Amount, '
    'and stays on the account it has now. Nothing was saved. Take it off '
    'first: '
    '${_wayToTakeOff([for (final a in applied) a.txn], invoiceNumber: invoiceNumber)}. '
    'Then change the account.';

/// Why a copy of an invoice cannot be saved: the invoice was cancelled
/// after the copy was read. There is nothing to do in it any more.
String cancelledMeanwhileText(String invoiceNumber) =>
    '$invoiceNumber was cancelled while this copy was open. Nothing was '
    'saved. Close this window.';

/// Why a cancellation, with the refund that goes with it, stops: Paid is
/// not what it was asked for on.
String cancelPaidMovedText(String invoiceNumber, num asked, num now) =>
    'Paid on $invoiceNumber is ${_rs(now)} now, not ${_rs(asked)}. Nothing '
    'was refunded and the invoice was not cancelled. Open the invoice and '
    'cancel it again: the refund is then the right one.';

/// Why an approved discount is not given any more.
String discountPaidMovedText(String invoiceNumber, num asked, num now) =>
    'The discount was not given: Paid on $invoiceNumber was ${_rs(asked)} '
    'when it was asked for and is ${_rs(now)} now. Open the invoice, enter '
    'the discount again and send it for approval.';

/// Why a copy of an invoice cannot be saved: its Paid was read before
/// Paid changed. The way that keeps what was typed comes first: Paid typed
/// as it stands now saves the rest of the form and posts nothing twice.
String paidChangedText(String invoiceNumber, num opened, num now) =>
    'Paid on $invoiceNumber changed while this invoice was open '
    '(${_rs(opened)} when it was opened, ${_rs(now)} now), for example by '
    'Excess Amount, Take off or a payment. Nothing was saved. If you did '
    'not change Paid, set it to ${_rs(now)} and save; otherwise close the '
    'invoice and open it again.';
