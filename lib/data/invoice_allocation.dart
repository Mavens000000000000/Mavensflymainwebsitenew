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

import 'dart:math' show max;

import '../core/utils/format.dart' show money, money2;
import 'finance_providers.dart' show isLiveTxn, partySignedAmount;
import 'invoice_payment.dart' show statusAfterPayment;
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

/// The account an invoice belongs to: its saved agent account, else a
/// party of the matching kind with the same name.
Party? partyForInvoice(InvoiceDoc invoice, List<Party> parties) {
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

/// True when this voucher already IS an invoice payment (a numbered
/// receipt, an advance, a combined share) — its money is allocated by
/// construction and must never appear as excess.
bool _alreadyInvoicePayment(FinTxn t) {
  if ((t.invoiceId ?? '').isNotEmpty) return true;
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
    return 'Only ${source.remainingPkr} is left unallocated on '
        '${source.txn.refNo.isEmpty ? 'this voucher' : source.txn.refNo}.';
  }
  if (amountPkr > invoice.balancePkr) {
    return '${invoice.number} only owes ${invoice.balancePkr}.';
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
/// `keep` is true when money is applied and the advance entry in the
/// ledger is larger than the advance now worked out. That is what an
/// invoice saved again before this release looks like: the entry may
/// count the applied money a second time. It is never lowered or voided
/// by a save; the CEO decides the correction.
({num advancePkr, bool keep}) advanceStep({
  required num paidPkr,
  required num receiptsPkr,
  required num appliedPkr,
  required num liveAdvancePkr,
}) {
  final advance = max<num>(0, money2(paidPkr - receiptsPkr - appliedPkr));
  return (
    advancePkr: advance,
    keep: appliedPkr > 0 && liveAdvancePkr > advance,
  );
}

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
/// vouchers stays on it.
///
/// Paid was sometimes typed below the applied money before that was
/// refused. Taking money off such an invoice must still be possible, so
/// there Paid comes to the money that stays applied.
({num paidPkr, String status}) paidAfterTakeOff(InvoiceDoc inv, num offPkr,
        {required num stillAppliedPkr}) =>
    paidAfterLowering(inv, offPkr, appliedPkr: stillAppliedPkr) ??
    _stands(inv, money2(stillAppliedPkr));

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

/// Why [t] cannot be voided yet. [open] is not empty.
String voidLockText(FinTxn t, List<OpenAllocation> open) {
  final one = open.length == 1;
  final what = one
      ? '${_rs(open.single.amountPkr)} of it is applied to invoice '
          '${open.single.invoiceNumber}'
      : _shares(open);
  return '${_capital(voucherName(t))} cannot be voided yet: $what with '
      'Excess Amount. Take it off ${one ? 'that invoice' : 'those invoices'} '
      'first, then void it. Otherwise the invoice${one ? '' : 's'} would '
      'keep showing money that was never received.';
}

/// Why [t] cannot be changed when the invoices it names could not be
/// read. It claims nothing about them.
String allocationsUnreadText(FinTxn t) =>
    'Not changed: ${voucherName(t)} carries money applied with Excess '
    'Amount, and the invoices it names could not be checked just now. Try '
    'again in a minute.';

/// Why the amount of [t] cannot change yet. [open] is not empty.
String amountLockText(FinTxn t, List<OpenAllocation> open) {
  final one = open.length == 1;
  final what = one
      ? '${_rs(open.single.amountPkr)} of ${voucherName(t)} is applied to '
          'invoice ${open.single.invoiceNumber}'
      : 'of ${voucherName(t)}, ${_shares(open)}';
  return 'The amount cannot change yet: $what with Excess Amount. Take it '
      'off ${one ? 'that invoice' : 'those invoices'} first (Invoices › '
      '${one ? open.single.invoiceNumber : 'each invoice'} › Excess Amount › '
      'Take off). The date and narration can still be changed.';
}

/// Why Paid cannot be saved below the money applied to an invoice.
/// [applied] is not empty.
String paidFloorText(List<AppliedMoney> applied) =>
    'Paid cannot be less than ${_rs(appliedTotalPkr(applied))}: that money '
    'was applied to this invoice with Excess Amount '
    '(${_list([for (final a in applied) voucherName(a.txn)])}). To take it '
    'off, use Excess Amount › Take off.';

/// Why nothing can be taken off a cancelled invoice.
String takeOffCancelledText(String invoiceNumber) =>
    '$invoiceNumber is cancelled and its money was refunded when it was '
    'cancelled, so nothing can be taken off it.';

/// Why an invoice cannot be deleted yet. [applied] is not empty.
String deleteLockText(String invoiceNumber, List<AppliedMoney> applied) =>
    '$invoiceNumber cannot be deleted yet: '
    '${_list([for (final a in applied) '${_rs(a.amountPkr)} from ${voucherName(a.txn)}'])} '
    '${applied.length == 1 ? 'is' : 'are'} applied to it with Excess Amount. '
    'Take it off first (Excess Amount › Take off), then delete.';

/// Why a copy of an invoice cannot be saved: its Paid was read before
/// Paid changed.
String paidChangedText(String invoiceNumber, num opened, num now) =>
    'Paid on $invoiceNumber changed while this invoice was open '
    '(${_rs(opened)} when it was opened, ${_rs(now)} now), for example by '
    'Excess Amount, Take off or a payment. Nothing was saved. Close the '
    'invoice and open it again.';
