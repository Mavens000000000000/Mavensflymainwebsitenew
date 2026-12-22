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
library;

import '../core/utils/format.dart' show money2;
import 'finance_providers.dart' show isLiveTxn, partySignedAmount;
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
}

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

/// The account a sale to [name] with [phone] is posted to while it names
/// no agent account: the first with that telephone, else the first with
/// that name, whatever its kind and also when it is disabled. The save
/// (AdminRepo.partyIdFor) and the server look for it the same way. Null
/// when there is none yet and a new one will be opened.
Party? partyOfSale(List<Party> parties,
    {required String name, String phone = ''}) {
  final phoneKey = Party.normalisePhone(phone);
  final nameKey = Party.normaliseName(name);
  Party? byPhone, byName;
  for (final p in parties) {
    if (phoneKey.isNotEmpty &&
        p.phoneKey == phoneKey &&
        (byPhone == null || p.id.compareTo(byPhone.id) < 0)) {
      byPhone = p;
    }
    if (nameKey.isNotEmpty &&
        p.nameKey == nameKey &&
        (byName == null || p.id.compareTo(byName.id) < 0)) {
      byName = p;
    }
  }
  return byPhone ?? byName;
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
