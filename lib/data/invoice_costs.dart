/// The actual cost of an invoice: which vendor, how much, in which
/// currency. Each line is a Vendor Bill in the ledger (Dr cost of sales,
/// Cr payable, on the vendor's account) under the reference
/// `<invoice>-COST-<n>`. A line is never edited: a correction posts a
/// reversal (`…-REV`) and a new line.
library;

import 'finance_providers.dart';
import 'models/cms_models.dart';
import 'models/finance_models.dart';

/// The services a cost can belong to, and their cost-of-sales account.
const kCostServices = <String, String>{
  'ticketing': 'Air ticket',
  'hotels': 'Hotel',
  'transport': 'Transport',
  'visas': 'Visa',
  'umrah': 'Umrah / Hajj package',
  'tours': 'Tour',
};

String costRef(String invoiceNumber, int n) => '$invoiceNumber-COST-$n';
String costReversalRef(String billRef) => '$billRef-REV';

/// The ledger document id for a reference: one document per reference,
/// so the same line can never be posted twice.
String costDocId(String ref) => ref.replaceAll('/', '_');

class InvoiceCostLine {
  const InvoiceCostLine(this.bill, this.reversal);
  final FinTxn bill;
  final FinTxn? reversal;

  bool get reversed => reversal != null || bill.voided;

  /// Posted but waiting for a finance approver: not yet a cost.
  bool get awaitingApproval => !reversed && !bill.approved;
  bool get counts => !reversed && bill.approved;
}

/// The cost lines of [invoiceNumber], in the order they were posted.
List<InvoiceCostLine> invoiceCostLines(
    String invoiceNumber, List<FinTxn> txns) {
  final prefix = '$invoiceNumber-COST-';
  final reversals = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.startsWith(prefix) &&
          t.refNo.endsWith('-REV'))
        t.refNo: t,
  };
  int n(FinTxn t) => int.tryParse(t.refNo.substring(prefix.length)) ?? 0;
  return [
    for (final t in txns)
      if (t.voucher == VoucherType.bill &&
          t.refNo.startsWith(prefix) &&
          n(t) > 0)
        InvoiceCostLine(t, reversals[costReversalRef(t.refNo)]),
  ]..sort((a, b) => n(a.bill).compareTo(n(b.bill)));
}

int nextCostNumber(String invoiceNumber, List<FinTxn> txns) {
  final prefix = '$invoiceNumber-COST-';
  var max = 0;
  for (final t in txns) {
    if (t.voucher != VoucherType.bill || !t.refNo.startsWith(prefix)) continue;
    final n = int.tryParse(t.refNo.substring(prefix.length)) ?? 0;
    if (n > max) max = n;
  }
  return max + 1;
}

class InvoiceCostTotals {
  InvoiceCostTotals(InvoiceDoc invoice, List<InvoiceCostLine> lines)
      : salePkr = invoice.revenuePkr,
        costPkr =
            lines.where((l) => l.counts).fold(0, (s, l) => s + l.bill.amountPkr),
        awaitingPkr = lines
            .where((l) => l.awaitingApproval)
            .fold(0, (s, l) => s + l.bill.amountPkr),
        hasCost = lines.any((l) => l.counts);

  final int salePkr;
  final int costPkr;
  final int awaitingPkr;

  /// False until at least one approved, unreversed cost exists: until
  /// then there is no profit figure, not a profit equal to the sale.
  final bool hasCost;
  int get profitPkr => salePkr - costPkr;
}

/// Confirmed cost per invoice number, for every invoice that has one.
Map<String, int> ledgerCostByInvoice(List<FinTxn> txns) {
  final reversed = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.endsWith('-REV'))
        t.refNo,
  };
  final out = <String, int>{};
  for (final t in txns) {
    if (t.voucher != VoucherType.bill || !isLiveTxn(t)) continue;
    final at = t.refNo.lastIndexOf('-COST-');
    if (at <= 0 || reversed.contains(costReversalRef(t.refNo))) continue;
    final number = t.refNo.substring(0, at);
    out[number] = (out[number] ?? 0) + t.amountPkr;
  }
  return out;
}

/// Where an invoice stands with its cost.
enum InvoiceCostState {
  waiting('WAITING', 'No cost posted yet'),
  awaitingApproval('TO APPROVE', 'A cost is waiting for a finance approver'),
  posted('POSTED', 'Cost posted to the vendor ledger');

  const InvoiceCostState(this.label, this.meaning);
  final String label;
  final String meaning;
}

/// The cost state of every invoice that has a cost line still standing.
/// An invoice that is not in the map is waiting.
Map<String, InvoiceCostState> costStateByInvoice(List<FinTxn> txns) {
  final reversed = {
    for (final t in txns)
      if (t.voucher == VoucherType.journal &&
          !t.voided &&
          t.refNo.endsWith('-REV'))
        t.refNo,
  };
  final out = <String, InvoiceCostState>{};
  for (final t in txns) {
    if (t.voucher != VoucherType.bill || t.voided) continue;
    final at = t.refNo.lastIndexOf('-COST-');
    if (at <= 0 || reversed.contains(costReversalRef(t.refNo))) continue;
    final number = t.refNo.substring(0, at);
    if (t.approved) {
      out[number] = InvoiceCostState.posted;
    } else {
      out[number] ??= InvoiceCostState.awaitingApproval;
    }
  }
  return out;
}

/// The cost state of [d], or null for a receipt or a cancelled invoice,
/// which take no cost.
InvoiceCostState? invoiceCostState(
        InvoiceDoc d, Map<String, InvoiceCostState> states) =>
    d.kind != 'invoice' || d.status == 'cancelled'
        ? null
        : states[d.number] ?? InvoiceCostState.waiting;

/// Why a cost line cannot be posted, or null.
String? costLineProblem({
  required InvoiceDoc invoice,
  required String vendorId,
  required String service,
  required int amountPkr,
  required String currency,
  required int fxAmount,
  required double fxRate,
}) {
  if (invoice.kind != 'invoice' || invoice.status == 'cancelled') {
    return 'A cancelled invoice cannot take a cost.';
  }
  if (vendorId.isEmpty) return 'Choose the vendor.';
  if (!kCostServices.containsKey(service)) return 'Choose the service.';
  if (currency != 'PKR') {
    if (fxAmount <= 0) return 'Write the amount in $currency.';
    if (fxRate <= 0) {
      return 'Write the rate: how many rupees for 1 $currency.';
    }
  }
  if (amountPkr <= 0) return 'Write the cost.';
  return null;
}

/// The Vendor Bill for one cost line.
FinTxn buildCostBill({
  required InvoiceDoc invoice,
  required int n,
  required String vendorId,
  required String vendorName,
  required String service,
  required int amountPkr,
  required String by,
  required bool approved,
  required DateTime now,
  String note = '',
  String currency = 'PKR',
  int fxAmount = 0,
  double fxRate = 1,
}) =>
    FinTxn(
      voucher: VoucherType.bill,
      date: now,
      debitAccountId: cosAccountFor(service),
      creditAccountId: kAccountsPayableId,
      amountPkr: amountPkr,
      partyId: vendorId,
      // The rules require a voucher tied to an invoice to carry that
      // invoice's department.
      dept: invoice.dept,
      invoiceId: invoice.id,
      description: [
        'Cost of invoice ${invoice.number}',
        kCostServices[service]!,
        vendorName,
        if (note.trim().isNotEmpty) note.trim(),
      ].join(' — '),
      refNo: costRef(invoice.number, n),
      currency: currency,
      fxRate: currency == 'PKR' ? 1 : fxRate,
      amountFx: currency == 'PKR' ? 0 : fxAmount,
      createdBy: by,
      approved: approved,
    );

/// The entry that takes [bill] back out: Dr payable, Cr the same cost
/// account, same vendor, same amount and currency.
FinTxn buildCostReversal(FinTxn bill,
        {required String by,
        required bool approved,
        required DateTime now,
        String reason = ''}) =>
    FinTxn(
      voucher: VoucherType.journal,
      date: now,
      debitAccountId: kAccountsPayableId,
      creditAccountId: bill.debitAccountId,
      amountPkr: bill.amountPkr,
      partyId: bill.partyId,
      dept: bill.dept,
      invoiceId: bill.invoiceId,
      description: [
        'Reversal of ${bill.refNo}',
        if (reason.trim().isNotEmpty) reason.trim(),
      ].join(' — '),
      refNo: costReversalRef(bill.refNo),
      currency: bill.currency,
      fxRate: bill.fxRate,
      amountFx: bill.amountFx,
      createdBy: by,
      approved: approved,
    );

/// PKR for a foreign amount at a rate, to the whole rupee.
int pkrFor(int fxAmount, double fxRate) => (fxAmount * fxRate).round();
