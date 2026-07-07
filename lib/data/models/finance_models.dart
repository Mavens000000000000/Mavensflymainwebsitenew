/// Travel-agency accounting core: chart of accounts, customer/vendor
/// parties, double-entry vouchers and booking files (file costing).
library;

enum AccountType {
  asset('Asset'),
  liability('Liability'),
  equity('Equity'),
  income('Income'),
  expense('Expense');

  const AccountType(this.label);
  final String label;

  static AccountType byName(String? n) => AccountType.values
      .firstWhere((t) => t.name == n, orElse: () => AccountType.asset);
}

/// A ledger account in the chart of accounts.
class FinAccount {
  const FinAccount({
    this.id = '',
    required this.name,
    required this.type,
    this.group = '',
    this.openingPkr = 0,
    this.isCash = false,
    this.order = 0,
    this.enabled = true,
  });

  final String id;
  final String name;
  final AccountType type;

  /// Grouping for reports, e.g. "Cash & Bank", "Sales", "Cost of Sales".
  final String group;

  /// Opening balance in the account's natural direction
  /// (debit for assets/expenses, credit for the rest).
  final int openingPkr;

  /// Cash/bank accounts appear in receipts, payments and the cash book.
  final bool isCash;
  final int order;
  final bool enabled;

  Map<String, dynamic> toMap() => {
        'name': name,
        'type': type.name,
        'group': group,
        'openingPkr': openingPkr,
        'isCash': isCash,
        'order': order,
        'enabled': enabled,
      };

  factory FinAccount.fromMap(String id, Map<String, dynamic> m) =>
      FinAccount(
        id: id,
        name: m['name'] as String? ?? '',
        type: AccountType.byName(m['type'] as String?),
        group: m['group'] as String? ?? '',
        openingPkr: (m['openingPkr'] as num?)?.toInt() ?? 0,
        isCash: m['isCash'] as bool? ?? false,
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

/// A customer (receivable) or vendor (payable) — airlines, hotel
/// suppliers, ground operators, consolidators, corporate clients.
class Party {
  const Party({
    this.id = '',
    required this.name,
    this.type = 'customer', // customer | vendor
    this.phone = '',
    this.note = '',
    this.openingPkr = 0,
    this.order = 0,
    this.enabled = true,
  });

  final String id;
  final String name;
  final String type;
  final String phone;
  final String note;

  /// Opening balance: what the customer owes us / what we owe the vendor.
  final int openingPkr;
  final int order;
  final bool enabled;

  bool get isCustomer => type == 'customer';

  Map<String, dynamic> toMap() => {
        'name': name,
        'type': type,
        'phone': phone,
        'note': note,
        'openingPkr': openingPkr,
        'order': order,
        'enabled': enabled,
      };

  factory Party.fromMap(String id, Map<String, dynamic> m) => Party(
        id: id,
        name: m['name'] as String? ?? '',
        type: m['type'] as String? ?? 'customer',
        phone: m['phone'] as String? ?? '',
        note: m['note'] as String? ?? '',
        openingPkr: (m['openingPkr'] as num?)?.toInt() ?? 0,
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

/// Voucher types — each writes exactly one debit/credit pair.
enum VoucherType {
  sale('Sale Invoice', 'Customer billed — receivable up, sales up'),
  receipt('Customer Receipt', 'Money received from a customer'),
  bill('Vendor Bill', 'Cost booked from a supplier — payable up'),
  payment('Vendor Payment', 'Money paid to a supplier'),
  expense('Expense', 'Office or operating expense paid'),
  transfer('Transfer', 'Cash/bank to cash/bank movement'),
  journal('Journal', 'Manual double entry');

  const VoucherType(this.label, this.hint);
  final String label;
  final String hint;

  static VoucherType byName(String? n) => VoucherType.values
      .firstWhere((t) => t.name == n, orElse: () => VoucherType.journal);
}

/// One double-entry transaction (voucher).
class FinTxn {
  const FinTxn({
    this.id = '',
    required this.voucher,
    required this.date,
    required this.debitAccountId,
    required this.creditAccountId,
    required this.amountPkr,
    this.partyId,
    this.dept,
    this.description = '',
    this.refNo = '',
    this.createdBy = '',
    this.createdAt,
    this.voided = false,
  });

  final String id;
  final VoucherType voucher;
  final DateTime date;
  final String debitAccountId;
  final String creditAccountId;
  final int amountPkr;
  final String? partyId;
  final String? dept;
  final String description;
  final String refNo;
  final String createdBy;
  final DateTime? createdAt;

  /// Vouchers are never deleted — they are voided (audit trail).
  final bool voided;

  Map<String, dynamic> toMap() => {
        'voucher': voucher.name,
        'date': date.toUtc().toIso8601String(),
        'debitAccountId': debitAccountId,
        'creditAccountId': creditAccountId,
        'amountPkr': amountPkr,
        'partyId': partyId,
        'dept': dept,
        'description': description,
        'refNo': refNo,
        'createdBy': createdBy,
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
        'voided': voided,
      };

  factory FinTxn.fromMap(String id, Map<String, dynamic> m) => FinTxn(
        id: id,
        voucher: VoucherType.byName(m['voucher'] as String?),
        date: DateTime.tryParse(m['date'] as String? ?? '')?.toLocal() ??
            DateTime(2000),
        debitAccountId: m['debitAccountId'] as String? ?? '',
        creditAccountId: m['creditAccountId'] as String? ?? '',
        amountPkr: (m['amountPkr'] as num?)?.toInt() ?? 0,
        partyId: m['partyId'] as String?,
        dept: m['dept'] as String?,
        description: m['description'] as String? ?? '',
        refNo: m['refNo'] as String? ?? '',
        createdBy: m['createdBy'] as String? ?? '',
        createdAt:
            DateTime.tryParse(m['createdAt'] as String? ?? '')?.toLocal(),
        voided: m['voided'] as bool? ?? false,
      );
}

/// A cost line inside a booking file (vendor cost for one service).
class CostLine {
  const CostLine(
      {this.description = '', this.vendor = '', this.amountPkr = 0});

  final String description;
  final String vendor;
  final int amountPkr;

  Map<String, dynamic> toMap() => {
        'description': description,
        'vendor': vendor,
        'amountPkr': amountPkr,
      };

  factory CostLine.fromMap(Map<String, dynamic> m) => CostLine(
        description: m['description'] as String? ?? '',
        vendor: m['vendor'] as String? ?? '',
        amountPkr: (m['amountPkr'] as num?)?.toInt() ?? 0,
      );
}

/// File costing — the heart of travel accounting: one file per booking
/// with the sell price and every vendor cost, so each file shows its
/// true margin.
class BookingFile {
  const BookingFile({
    this.id = '',
    required this.fileNo,
    required this.customerName,
    this.phone = '',
    this.dept = 'umrah',
    this.packageTitle = '',
    this.sellPkr = 0,
    this.costs = const [],
    this.status = 'open', // open | closed
    this.notes = '',
    this.createdAt,
  });

  final String id;
  final String fileNo;
  final String customerName;
  final String phone;
  final String dept;
  final String packageTitle;
  final int sellPkr;
  final List<CostLine> costs;
  final String status;
  final String notes;
  final DateTime? createdAt;

  int get totalCost =>
      costs.fold(0, (sum, c) => sum + c.amountPkr);
  int get profit => sellPkr - totalCost;

  Map<String, dynamic> toMap() => {
        'fileNo': fileNo,
        'customerName': customerName,
        'phone': phone,
        'dept': dept,
        'packageTitle': packageTitle,
        'sellPkr': sellPkr,
        'costs': [for (final c in costs) c.toMap()],
        'status': status,
        'notes': notes,
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
      };

  factory BookingFile.fromMap(String id, Map<String, dynamic> m) =>
      BookingFile(
        id: id,
        fileNo: m['fileNo'] as String? ?? '',
        customerName: m['customerName'] as String? ?? '',
        phone: m['phone'] as String? ?? '',
        dept: m['dept'] as String? ?? 'umrah',
        packageTitle: m['packageTitle'] as String? ?? '',
        sellPkr: (m['sellPkr'] as num?)?.toInt() ?? 0,
        costs: [
          for (final c in (m['costs'] as List? ?? const []))
            CostLine.fromMap(Map<String, dynamic>.from(c as Map))
        ],
        status: m['status'] as String? ?? 'open',
        notes: m['notes'] as String? ?? '',
        createdAt:
            DateTime.tryParse(m['createdAt'] as String? ?? '')?.toLocal(),
      );
}
