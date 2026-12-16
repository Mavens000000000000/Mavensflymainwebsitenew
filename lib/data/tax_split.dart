/// Planning the tax split for invoices that were posted before it
/// existed.
///
/// ── WHAT WAS WRONG ─────────────────────────────────────────────────────
///
/// An invoice charges `taxPkr` on top of its price. That money is a
/// government fee the agency collects and owes onward — it is not the
/// agency's income at any point. The posting credited the whole
/// `totalPkr` to `sales_<dept>`, so:
///
///   * revenue was overstated by every rupee of tax ever charged, and
///     so were dept-wise profit, the P&L and Sales by Department;
///   * the balance sheet showed no liability for money owed to the
///     government;
///   * the seeded chart's `taxes_payable` account — present since the
///     finance module shipped — had never once been posted to.
///
/// Wave 12 posts the sale at `revenuePkr` and the tax on its own
/// journal voucher, `<number>-TAX`, debiting receivable and crediting
/// `taxes_payable`. Both vouchers together still debit AR by exactly
/// `totalPkr`, so no customer balance, statement or aging figure moves.
///
/// ── WHY A PLANNER, AND WHY IT IS PURE ──────────────────────────────────
///
/// Every invoice raised BEFORE that change still has one sale voucher
/// at the full total and no tax voucher, and it stays that way until
/// somebody happens to re-save it. That leaves the ledger in two shapes
/// at once, which is worse than either shape on its own.
///
/// So there is a migration — and a migration over money gets a dry run
/// that a person reads before anything is written. This file is the
/// arithmetic behind that dry run, deliberately free of Firestore and
/// of Flutter, so the numbers a person is asked to approve can be
/// tested directly instead of through a widget.
library;

import 'models/cms_models.dart';

/// What one invoice needs, and what it will look like afterwards.
class TaxSplitStep {
  const TaxSplitStep({
    required this.invoiceId,
    required this.number,
    required this.dept,
    required this.customerName,
    required this.totalPkr,
    required this.taxPkr,
    required this.postedSalePkr,
    required this.reason,
  });

  final String invoiceId;
  final String number;
  final String dept;
  final String customerName;

  /// What the customer owes — unchanged by the split.
  final num totalPkr;

  /// The tax that must move out of revenue.
  final num taxPkr;

  /// What the sale voucher currently carries, or −1 when there is no
  /// sale voucher at all (an invoice that never posted).
  final num postedSalePkr;

  final String reason;

  /// What the sale voucher must be corrected to.
  num get targetSalePkr => totalPkr - taxPkr;

  /// How much revenue this one invoice was overstating.
  num get revenueMovedPkr => postedSalePkr - targetSalePkr;
}

/// The dry run: what would be touched, and by how much.
class TaxSplitPlan {
  const TaxSplitPlan({
    required this.steps,
    required this.alreadyCorrect,
    required this.noTax,
    required this.skipped,
  });

  /// Invoices that will be re-posted.
  final List<TaxSplitStep> steps;

  /// Invoices already carrying the split — a re-run finds these and
  /// does nothing, which is what makes the migration safe to repeat.
  final int alreadyCorrect;

  /// Invoices with no tax on them at all. The overwhelming majority,
  /// and nothing about them changes.
  final int noTax;

  /// Invoices deliberately left alone, with the reason.
  final List<({String number, String why})> skipped;

  int get count => steps.length;

  /// Total revenue that will move out of the Sales accounts and into
  /// Taxes Payable. This is the number a person is really approving.
  num get revenueMovedPkr =>
      steps.fold<num>(0, (sum, s) => sum + s.revenueMovedPkr);

  /// The liability that will appear on the balance sheet.
  num get taxPostedPkr => steps.fold<num>(0, (sum, s) => sum + s.taxPkr);

  /// Per-department effect, because "revenue drops by 480,000" is a
  /// sentence somebody will want broken down before they agree to it.
  Map<String, num> get byDept {
    final out = <String, num>{};
    for (final s in steps) {
      out[s.dept] = (out[s.dept] ?? 0) + s.revenueMovedPkr;
    }
    return out;
  }

  bool get isEmpty => steps.isEmpty;
}

/// Works out which invoices still need splitting.
///
/// [postedSalePkr] maps an invoice NUMBER to the amount its live (not
/// voided) sale voucher carries; an absent key means no sale voucher
/// exists. [hasTaxVoucher] holds the numbers that already have a live
/// `<number>-TAX` voucher.
///
/// Nothing here writes, and nothing here deletes: an invoice already
/// split is counted and skipped, never re-posted.
TaxSplitPlan planTaxSplit(
  Iterable<InvoiceDoc> invoices, {
  required Map<String, num> postedSalePkr,
  required Set<String> hasTaxVoucher,
}) {
  final steps = <TaxSplitStep>[];
  final skipped = <({String number, String why})>[];
  var alreadyCorrect = 0;
  var noTax = 0;

  for (final inv in invoices) {
    // Receipts have no revenue of their own — they move cash against a
    // receivable the invoice already raised. Splitting one would post
    // the tax twice.
    if (inv.kind != 'invoice') continue;

    if (inv.taxPkr <= 0) {
      noTax++;
      continue;
    }
    // A cancelled invoice's vouchers are voided. Re-posting would
    // resurrect revenue that a person deliberately reversed.
    if (inv.status == 'cancelled') {
      skipped.add((number: inv.number, why: 'cancelled — its vouchers '
          'are voided and re-posting would undo that'));
      continue;
    }
    if (hasTaxVoucher.contains(inv.number)) {
      alreadyCorrect++;
      continue;
    }
    final posted = postedSalePkr[inv.number];
    if (posted == null) {
      // No sale voucher at all. That is a different defect — an invoice
      // that never reached the ledger — and this migration is not the
      // place to guess at it. Named rather than silently fixed.
      skipped.add((number: inv.number, why: 'has no sale voucher — it '
          'never posted, which is not what this migration repairs'));
      continue;
    }
    steps.add(TaxSplitStep(
      invoiceId: inv.id,
      number: inv.number,
      dept: inv.dept,
      customerName: inv.customerName,
      totalPkr: inv.totalPkr,
      taxPkr: inv.taxPkr,
      postedSalePkr: posted,
      reason: posted == inv.totalPkr
          ? 'sale voucher carries the full total, tax included'
          : 'sale voucher is PKR $posted, expected PKR '
              '${inv.totalPkr - inv.taxPkr}',
    ));
  }

  steps.sort((a, b) => b.revenueMovedPkr.compareTo(a.revenueMovedPkr));
  return TaxSplitPlan(
    steps: steps,
    alreadyCorrect: alreadyCorrect,
    noTax: noTax,
    skipped: skipped,
  );
}
