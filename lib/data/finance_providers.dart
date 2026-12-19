import '../core/utils/format.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase/firebase_bootstrap.dart';
import 'models/finance_models.dart';

/// Finance streams + pure accounting computations. All heavy math is
/// client-side over the full voucher list (small-office scale), so every
/// report is always live — no period-closing runs needed.

Stream<List<T>> _col<T>(
    String collection, T Function(String, Map<String, dynamic>) fromMap,
    {int Function(T, T)? sort}) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection(collection)
      .snapshots()
      .map((s) {
    final items = s.docs.map((d) => fromMap(d.id, d.data())).toList();
    if (sort != null) items.sort(sort);
    return List<T>.unmodifiable(items);
  });
}

final finAccountsProvider = StreamProvider<List<FinAccount>>((ref) =>
    _col('finAccounts', FinAccount.fromMap,
        sort: (a, b) => a.type.index != b.type.index
            ? a.type.index.compareTo(b.type.index)
            : a.order.compareTo(b.order)));

final partiesProvider = StreamProvider<List<Party>>((ref) => _col(
    'parties', Party.fromMap,
    sort: (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));

/// DELIBERATELY unbounded (audited Aug 2026): trial balance, P&L,
/// party balances and aging are all-time computations — windowing this
/// stream would make every report silently wrong. What made the stream
/// heavy was never the voucher COUNT but the inline base64 attachments;
/// those now live in finTxns/{id}/blob/main (fetched on view), so the
/// stream carries light rows only. Revisit with opening-balance
/// snapshots if voucher volume ever outgrows small-office scale.
final finTxnsProvider = StreamProvider<List<FinTxn>>((ref) => _col(
    'finTxns', FinTxn.fromMap,
    sort: (a, b) => b.date.compareTo(a.date)));

final bookingFilesProvider = StreamProvider<List<BookingFile>>((ref) =>
    _col('bookingFiles', BookingFile.fromMap,
        sort: (a, b) => (b.createdAt ?? DateTime(2000))
            .compareTo(a.createdAt ?? DateTime(2000))));

/// Backend costs per package/rate/category — Accounts Admin only.
final serviceCostsProvider = StreamProvider<List<ServiceCost>>((ref) =>
    _col('serviceCosts', ServiceCost.fromMap,
        sort: (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase())));

/// Finance sub-users and their permissions.
final financeUsersProvider = StreamProvider<List<FinanceUser>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('financeUsers')
      .snapshots()
      .map((s) => List<FinanceUser>.unmodifiable(
          s.docs.map((d) => FinanceUser.fromMap(d.id, d.data()))));
});

/// settings/docs — branding for generated documents (terms, footers,
/// signature label) controlled by the admin.
final docSettingsProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/docs')
      .snapshots()
      .map((d) => d.data());
});

// ---------------------------------------------------------------------------
// Accounting math
// ---------------------------------------------------------------------------

/// True when a voucher counts toward balances and reports.
///
/// PUBLIC deliberately. This is the single definition of "counts", and
/// the dashboard's Accounts Pulse had quietly grown a second one that
/// omitted it — so a cancelled invoice's voided sale voucher stayed in
/// "Sales today" while dropping out of the P&L, Sales by Department and
/// every balance on the same screen.
bool isLiveTxn(FinTxn t) => !t.voided && t.approved;

/// Raw ledger balance of an account: opening + Σdebits − Σcredits,
/// expressed debit-positive. Voided/unapproved vouchers never count.
num accountLedgerBalance(FinAccount a, List<FinTxn> txns) {
  final openingSigned = switch (a.type) {
    AccountType.asset || AccountType.expense => a.openingPkr,
    _ => -a.openingPkr, // liabilities/equity/income open on the credit side
  };
  var bal = openingSigned;
  for (final t in txns) {
    if (!isLiveTxn(t)) continue;
    if (t.debitAccountId == a.id) bal += t.amountPkr;
    if (t.creditAccountId == a.id) bal -= t.amountPkr;
  }
  return money2(bal);
}

/// Balance in the account's natural direction (what a bookkeeper expects
/// to read: positive cash, positive payables, positive sales).
num accountDisplayBalance(FinAccount a, List<FinTxn> txns) {
  final raw = accountLedgerBalance(a, txns);
  return switch (a.type) {
    AccountType.asset || AccountType.expense => raw,
    _ => -raw,
  };
}

/// Party running balance: what the customer still owes us, or what we
/// still owe the vendor. Signed charges: sale/bill increase, receipt/
/// payment decrease; journals against the party follow debit/credit on
/// the AR/AP control accounts.
num partyBalance(Party p, List<FinTxn> txns) {
  var bal = p.openingPkr;
  for (final t in txns) {
    if (!isLiveTxn(t) || t.partyId != p.id) continue;
    bal += _partySigned(p, t);
  }
  return money2(bal);
}

/// Public wrapper for statement builders: the signed effect of one
/// voucher on a party's balance (+ = they owe more / we owe more).
num partySignedAmount(Party p, FinTxn t) => _partySigned(p, t);

/// What a statement line calls the voucher.
///
/// The voucher type's own label names the DIRECTION the type was built
/// for — `payment` is 'Vendor Payment' because that is what a payment
/// usually is. On a customer's statement the same type is the refund
/// they received, and a B2C customer handed a statement with a debit
/// line called "Vendor Payment" has been described as a supplier on
/// their own document. Named by who is reading it.
String statementVoucherLabel(Party p, FinTxn t) {
  if (p.isReceivable && t.voucher == VoucherType.payment) return 'Refund';
  if (!p.isReceivable && t.voucher == VoucherType.receipt) {
    return 'Refund received';
  }
  return t.voucher.label;
}

num _partySigned(Party p, FinTxn t) {
  if (p.isReceivable) {
    // Customers and B2B agents.
    return switch (t.voucher) {
      VoucherType.sale => t.amountPkr,
      VoucherType.receipt => -t.amountPkr,
      _ => isReceivableControl(t.debitAccountId)
          ? t.amountPkr
          : isReceivableControl(t.creditAccountId)
              ? -t.amountPkr
              : 0,
    };
  }
  return switch (t.voucher) {
    VoucherType.bill => t.amountPkr,
    VoucherType.payment => -t.amountPkr,
    _ => isPayableControl(t.creditAccountId)
        ? t.amountPkr
        : isPayableControl(t.debitAccountId)
            ? -t.amountPkr
            : 0,
  };
}

/// FIFO aging of a party's outstanding balance into standard buckets:
/// 0–30 / 31–60 / 61–90 / 90+ days. Payments settle the oldest charges
/// first; the remainder of each charge ages from its voucher date.
List<num> partyAging(Party p, List<FinTxn> txns, DateTime asOf) {
  final charges = <({DateTime date, num amount})>[];
  num payments = 0;
  if (p.openingPkr > 0) {
    charges.add((date: DateTime(2000), amount: p.openingPkr));
  } else {
    payments += -p.openingPkr;
  }
  // Vouchers dated AFTER the as-of date do not exist for this report:
  // without the cutoff a future-dated charge aged negative days and
  // landed in the 0–30 bucket, and a future payment settled charges
  // that were genuinely outstanding on the statement date.
  final mine = txns
      .where((t) =>
          isLiveTxn(t) && t.partyId == p.id && !t.date.isAfter(asOf))
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  for (final t in mine) {
    final signed = _partySigned(p, t);
    if (signed > 0) {
      charges.add((date: t.date, amount: signed));
    } else {
      payments += -signed;
    }
  }
  final buckets = <num>[0, 0, 0, 0];
  for (final c in charges) {
    var remaining = c.amount;
    if (payments > 0) {
      final settled = payments < remaining ? payments : remaining;
      remaining -= settled;
      payments -= settled;
    }
    if (remaining <= 0) continue;
    final age = asOf.difference(c.date).inDays;
    final idx = age <= 30
        ? 0
        : age <= 60
            ? 1
            : age <= 90
                ? 2
                : 3;
    buckets[idx] += remaining;
  }
  return buckets;
}

/// One trial-balance row.
class TrialRow {
  const TrialRow(this.account, this.debit, this.credit);
  final FinAccount account;
  final num debit;
  final num credit;
}

List<TrialRow> trialBalance(
    List<FinAccount> accounts, List<FinTxn> txns) {
  return [
    for (final a in accounts.where((a) => a.enabled))
      () {
        final raw = accountLedgerBalance(a, txns);
        return TrialRow(a, raw > 0 ? raw : 0, raw < 0 ? -raw : 0);
      }()
  ];
}

/// One printed line of the trial balance: an account, a sub-head
/// under its parent, or the total of a parent with its sub-heads.
class TrialLine {
  const TrialLine(this.label, this.debit, this.credit,
      {this.row, this.total = false});
  final String label;
  final num debit;
  final num credit;
  final TrialRow? row;
  final bool total;
}

/// [rows] with every sub-head under its parent account, and a total
/// line after each parent that has sub-heads on show.
List<TrialLine> trialBySubHead(List<TrialRow> rows, List<FinAccount> accounts) {
  final shown = {for (final r in rows) r.account.id};
  final names = {for (final a in accounts) a.id: a.name};
  String parentOf(TrialRow r) => r.account.parentId;
  final children = <String, List<TrialRow>>{};
  for (final r in rows) {
    if (parentOf(r).isNotEmpty) (children[parentOf(r)] ??= []).add(r);
  }
  final out = <TrialLine>[];
  void family(String parentId, TrialRow? parent) {
    final kids = children[parentId] ?? const <TrialRow>[];
    if (parent != null) {
      out.add(TrialLine(parent.account.name, parent.debit, parent.credit,
          row: parent));
    }
    for (final k in kids) {
      out.add(TrialLine('    ${k.account.name}', k.debit, k.credit, row: k));
    }
    if (kids.isEmpty) return;
    final net = (parent == null ? 0 : parent.debit - parent.credit) +
        kids.fold<num>(0, (s, k) => s + k.debit - k.credit);
    out.add(TrialLine('Total ${names[parentId] ?? 'sub-heads'}',
        net > 0 ? net : 0, net < 0 ? -net : 0,
        total: true));
  }

  final done = <String>{};
  for (final r in rows) {
    final p = parentOf(r);
    if (p.isEmpty) {
      family(r.account.id, r);
    } else if (!shown.contains(p) && done.add(p)) {
      family(p, null);
    }
  }
  return out;
}

/// Do two money figures agree? Compared at the paisa: the books hold
/// rupees to two decimals, and a sum of doubles such as 63,624.73 can
/// come out as 63,624.729999999996 on one side only.
bool sameMoney(num a, num b) => money2(a) == money2(b);

/// The last moment of [day]: a period "to 31 Dec" runs to the end of
/// 31 Dec, not to 23:59:00, so nothing stamped in its last minute falls
/// into no period. Stored dates carry milliseconds at most.
DateTime endOfDay(DateTime day) => DateTime(day.year, day.month, day.day + 1)
    .subtract(const Duration(milliseconds: 1));

/// Profit & Loss for a period: per-account movement of income and
/// expense accounts (openings excluded — P&L is movement, not balance).
class PnlResult {
  const PnlResult(this.income, this.expenses);
  final Map<FinAccount, num> income;
  final Map<FinAccount, num> expenses;

  // Added up first, rounded once.
  num get totalIncome => money2(income.values.fold<num>(0, (a, b) => a + b));
  num get totalExpenses =>
      money2(expenses.values.fold<num>(0, (a, b) => a + b));
  num get netProfit => money2(totalIncome - totalExpenses);
}

/// The income group that is not part of trading: exchange gain,
/// commission and the like. Listed below Gross Profit.
const kOtherIncomeGroup = 'Other Income';

/// The expense group that is the cost of what was sold.
const kCostOfSalesGroup = 'Cost of Sales';

/// The P&L in the order it is read: operating income less cost of sales
/// is Gross Profit; Other Income comes below it, then the operating
/// expenses, then Net Profit (the same net as [PnlResult.netProfit]).
class PnlLayout {
  PnlLayout(PnlResult pnl)
      : operating = [
          for (final e in pnl.income.entries)
            if (e.key.group != kOtherIncomeGroup) e,
        ],
        other = [
          for (final e in pnl.income.entries)
            if (e.key.group == kOtherIncomeGroup) e,
        ],
        costOfSales = [
          for (final e in pnl.expenses.entries)
            if (e.key.group == kCostOfSalesGroup) e,
        ],
        expenses = [
          for (final e in pnl.expenses.entries)
            if (e.key.group != kCostOfSalesGroup) e,
        ],
        netProfit = pnl.netProfit;

  final List<MapEntry<FinAccount, num>> operating, other, costOfSales,
      expenses;
  final num netProfit;

  static num _sum(List<MapEntry<FinAccount, num>> l) =>
      money2(l.fold<num>(0, (s, e) => s + e.value));
  num get operatingIncome => _sum(operating);
  num get otherIncome => _sum(other);
  num get costOfSalesTotal => _sum(costOfSales);
  num get expensesTotal => _sum(expenses);
  num get grossProfit => money2(operatingIncome - costOfSalesTotal);
}

PnlResult profitAndLoss(List<FinAccount> accounts, List<FinTxn> txns,
    DateTime from, DateTime to) {
  final income = <FinAccount, num>{};
  final expenses = <FinAccount, num>{};
  for (final a in accounts.where((a) => a.enabled)) {
    if (a.type != AccountType.income && a.type != AccountType.expense) {
      continue;
    }
    num movement = 0;
    for (final t in txns) {
      if (!isLiveTxn(t) || t.date.isBefore(from) || t.date.isAfter(to)) {
        continue;
      }
      if (t.debitAccountId == a.id) movement += t.amountPkr;
      if (t.creditAccountId == a.id) movement -= t.amountPkr;
    }
    if (movement == 0) continue;
    if (a.type == AccountType.income) {
      income[a] = -movement; // income lives on the credit side
    } else {
      expenses[a] = movement;
    }
  }
  return PnlResult(income, expenses);
}

/// Cash book: every voucher touching cash/bank accounts in a period,
/// with the signed cash effect.
List<({FinTxn txn, FinAccount account, num signed})> cashBook(
    List<FinAccount> accounts,
    List<FinTxn> txns,
    DateTime from,
    DateTime to) {
  final cashAccounts = {
    for (final a in accounts.where((a) => a.isCash && a.enabled)) a.id: a
  };
  final rows = <({FinTxn txn, FinAccount account, num signed})>[];
  for (final t in txns) {
    if (!isLiveTxn(t) || t.date.isBefore(from) || t.date.isAfter(to)) continue;
    final dr = cashAccounts[t.debitAccountId];
    final cr = cashAccounts[t.creditAccountId];
    if (dr != null) rows.add((txn: t, account: dr, signed: t.amountPkr));
    if (cr != null) rows.add((txn: t, account: cr, signed: -t.amountPkr));
  }
  rows.sort((a, b) => a.txn.date.compareTo(b.txn.date));
  return rows;
}

/// Balance sheet as of a date: assets vs liabilities + equity, with
/// retained profit balancing the two sides.
class BalanceSheetResult {
  const BalanceSheetResult(this.assets, this.liabilities, this.equity,
      this.retainedProfit);
  final Map<FinAccount, num> assets;
  final Map<FinAccount, num> liabilities;
  final Map<FinAccount, num> equity;
  final num retainedProfit;

  // Added up first, rounded once.
  num get totalAssets => money2(assets.values.fold<num>(0, (a, b) => a + b));
  num get totalLiabilities =>
      money2(liabilities.values.fold<num>(0, (a, b) => a + b));
  num get totalEquity => money2(
      equity.values.fold<num>(0, (a, b) => a + b) + retainedProfit);

  /// Assets equal liabilities plus equity, to the paisa.
  bool get balanced =>
      sameMoney(totalAssets, totalLiabilities + totalEquity);
}

BalanceSheetResult balanceSheet(
    List<FinAccount> accounts, List<FinTxn> txns) {
  final assets = <FinAccount, num>{};
  final liabilities = <FinAccount, num>{};
  final equity = <FinAccount, num>{};
  num profit = 0;
  for (final a in accounts.where((a) => a.enabled)) {
    final bal = accountDisplayBalance(a, txns);
    switch (a.type) {
      case AccountType.asset:
        if (bal != 0) assets[a] = bal;
      case AccountType.liability:
        if (bal != 0) liabilities[a] = bal;
      case AccountType.equity:
        if (bal != 0) equity[a] = bal;
      case AccountType.income:
        profit += bal;
      case AccountType.expense:
        profit -= bal;
    }
  }
  return BalanceSheetResult(assets, liabilities, equity, money2(profit));
}

/// Sales vouchers grouped per day (or per month when [byMonth]).
List<({String period, num amount, int count})> salesByPeriod(
    List<FinTxn> txns, DateTime from, DateTime to,
    {bool byMonth = false, String? dept}) {
  final buckets = <String, ({num amount, int count})>{};
  for (final t in txns) {
    if (!isLiveTxn(t) ||
        t.voucher != VoucherType.sale ||
        t.date.isBefore(from) ||
        t.date.isAfter(to)) {
      continue;
    }
    if (dept != null && t.dept != dept) continue;
    final key = byMonth
        ? '${t.date.year}-${t.date.month.toString().padLeft(2, '0')}'
        : '${t.date.year}-${t.date.month.toString().padLeft(2, '0')}-'
            '${t.date.day.toString().padLeft(2, '0')}';
    final prev = buckets[key] ?? (amount: 0, count: 0);
    buckets[key] =
        (amount: prev.amount + t.amountPkr, count: prev.count + 1);
  }
  final keys = buckets.keys.toList()..sort();
  return [
    for (final k in keys)
      (period: k, amount: buckets[k]!.amount, count: buckets[k]!.count)
  ];
}

// ---------------------------------------------------------------------------
// Default chart of accounts (travel agency)
// ---------------------------------------------------------------------------

/// Control accounts referenced by the smart vouchers — fixed ids so the
/// voucher forms always find them.
const kAccountsReceivableId = 'ar';
const kAccountsPayableId = 'ap';

/// Sub-heads of the two control accounts: every agent, customer and
/// vendor is filed under one, and its vouchers post there
/// (functions/party-accounts.js files them). A sub-head's id starts
/// with its control account's id.
const kAgentsSubHeadId = 'ar_agents';
const kCustomersSubHeadId = 'ar_customers';
const kVendorsSubHeadId = 'ap_vendors';

bool isReceivableControl(String id) =>
    id == kAccountsReceivableId || id.startsWith('${kAccountsReceivableId}_');
bool isPayableControl(String id) =>
    id == kAccountsPayableId || id.startsWith('${kAccountsPayableId}_');

/// The sub-head a party is filed under: its own, else its type's.
String subHeadIdOf(Party p) {
  final side = p.type == 'vendor' ? kAccountsPayableId : kAccountsReceivableId;
  if (p.accountId.startsWith('${side}_')) return p.accountId;
  return switch (p.type) {
    'vendor' => kVendorsSubHeadId,
    'agent' => kAgentsSubHeadId,
    _ => kCustomersSubHeadId,
  };
}
const kCashId = 'cash';
const kBankId = 'bank';

/// Where an invoice's tax goes. Seeded from the first day of the
/// finance module and, until Wave 12, posted to by nothing at all —
/// every rupee of tax an invoice charged was credited to `sales_<dept>`
/// along with the revenue.
const kTaxesPayableId = 'taxes_payable';

const kDefaultAccounts = <String, FinAccount>{
  kCashId: FinAccount(
      name: 'Cash in Hand',
      type: AccountType.asset,
      group: 'Cash & Bank',
      isCash: true,
      order: 1),
  kBankId: FinAccount(
      name: 'Bank Account',
      type: AccountType.asset,
      group: 'Cash & Bank',
      isCash: true,
      order: 2),
  kAccountsReceivableId: FinAccount(
      name: 'Accounts Receivable (Customers)',
      type: AccountType.asset,
      group: 'Receivables',
      order: 3),
  'vendor_advances': FinAccount(
      name: 'Advances to Vendors',
      type: AccountType.asset,
      group: 'Receivables',
      order: 4),
  kAgentsSubHeadId: FinAccount(
      name: 'Receivable - Travel Agents',
      type: AccountType.asset,
      group: 'Receivables',
      parentId: kAccountsReceivableId,
      order: 5),
  kCustomersSubHeadId: FinAccount(
      name: 'Receivable - Customers',
      type: AccountType.asset,
      group: 'Receivables',
      parentId: kAccountsReceivableId,
      order: 6),
  kVendorsSubHeadId: FinAccount(
      name: 'Payable - Vendors',
      type: AccountType.liability,
      group: 'Payables',
      parentId: kAccountsPayableId,
      order: 2),
  kAccountsPayableId: FinAccount(
      name: 'Accounts Payable (Vendors)',
      type: AccountType.liability,
      group: 'Payables',
      order: 1),
  'customer_advances': FinAccount(
      name: 'Customer Advances (unearned)',
      type: AccountType.liability,
      group: 'Payables',
      order: 2),
  'taxes_payable': FinAccount(
      name: 'Taxes Payable',
      type: AccountType.liability,
      group: 'Payables',
      order: 3),
  'owner_capital': FinAccount(
      name: 'Owner Capital',
      type: AccountType.equity,
      group: 'Equity',
      order: 1),
  'owner_drawings': FinAccount(
      name: 'Owner Drawings',
      type: AccountType.equity,
      group: 'Equity',
      order: 2),
  'sales_umrah': FinAccount(
      name: 'Sales — Umrah',
      type: AccountType.income,
      group: 'Sales',
      order: 1),
  'sales_tours': FinAccount(
      name: 'Sales — Tours',
      type: AccountType.income,
      group: 'Sales',
      order: 2),
  'sales_visas': FinAccount(
      name: 'Sales — Visas',
      type: AccountType.income,
      group: 'Sales',
      order: 3),
  'sales_ticketing': FinAccount(
      name: 'Sales — Ticketing',
      type: AccountType.income,
      group: 'Sales',
      order: 4),
  'sales_hotels': FinAccount(
      name: 'Sales — Hotels',
      type: AccountType.income,
      group: 'Sales',
      order: 5),
  'sales_transport': FinAccount(
      name: 'Sales — Transport',
      type: AccountType.income,
      group: 'Sales',
      order: 6),
  'commission_income': FinAccount(
      name: 'Commission Income',
      type: AccountType.income,
      group: 'Other Income',
      order: 7),
  'other_income': FinAccount(
      name: 'Other Income',
      type: AccountType.income,
      group: 'Other Income',
      order: 8),
  'cos_umrah': FinAccount(
      name: 'Cost of Sales — Umrah',
      type: AccountType.expense,
      group: 'Cost of Sales',
      order: 1),
  'cos_tours': FinAccount(
      name: 'Cost of Sales — Tours',
      type: AccountType.expense,
      group: 'Cost of Sales',
      order: 2),
  'cos_visas': FinAccount(
      name: 'Cost of Sales — Visas',
      type: AccountType.expense,
      group: 'Cost of Sales',
      order: 3),
  'cos_ticketing': FinAccount(
      name: 'Cost of Sales — Ticketing',
      type: AccountType.expense,
      group: 'Cost of Sales',
      order: 4),
  'cos_hotels': FinAccount(
      name: 'Cost of Sales — Hotels',
      type: AccountType.expense,
      group: 'Cost of Sales',
      order: 5),
  'cos_transport': FinAccount(
      name: 'Cost of Sales — Transport',
      type: AccountType.expense,
      group: 'Cost of Sales',
      order: 6),
  'salaries': FinAccount(
      name: 'Salaries & Staff',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 7),
  'rent': FinAccount(
      name: 'Office Rent',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 8),
  'utilities': FinAccount(
      name: 'Utilities',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 9),
  'marketing': FinAccount(
      name: 'Marketing & Ads',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 10),
  'communication': FinAccount(
      name: 'Communication & Internet',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 11),
  kFxGainId: FinAccount(
      name: 'Exchange Gain',
      type: AccountType.income,
      group: 'Other Income',
      order: 9),
  kFxLossId: FinAccount(
      name: 'Exchange Loss',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 14),
  'bank_charges': FinAccount(
      name: 'Bank Charges',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 12),
  'misc_expense': FinAccount(
      name: 'Miscellaneous Expense',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 13),
};

/// Seeds the default travel-agency chart of accounts (only fills gaps —
/// never overwrites accounts the team already edited).
Future<void> seedDefaultAccounts() async {
  final db = FirebaseFirestore.instance;
  final existing = await db.collection('finAccounts').get();
  final have = {for (final d in existing.docs) d.id};
  final batch = db.batch();
  var added = 0;
  kDefaultAccounts.forEach((id, account) {
    if (have.contains(id)) return;
    batch.set(db.collection('finAccounts').doc(id), account.toMap());
    added++;
  });
  if (added > 0) await batch.commit();
}

/// Default sales/COS account ids per department for smart vouchers.
String salesAccountFor(String dept) => switch (dept) {
      'umrah' => 'sales_umrah',
      'tours' => 'sales_tours',
      'visas' => 'sales_visas',
      'ticketing' => 'sales_ticketing',
      'hotels' => 'sales_hotels',
      'transport' => 'sales_transport',
      _ => 'other_income',
    };

/// Where a vendor's exchange difference is posted.
const kFxGainId = 'fx_gain';
const kFxLossId = 'fx_loss';

/// The reference of an exchange-difference entry on a vendor account.
const kFxDiffPrefix = 'FXD-';

String cosAccountFor(String dept) => switch (dept) {
      'umrah' => 'cos_umrah',
      'tours' => 'cos_tours',
      'visas' => 'cos_visas',
      'ticketing' => 'cos_ticketing',
      'hotels' => 'cos_hotels',
      'transport' => 'cos_transport',
      _ => 'misc_expense',
    };
