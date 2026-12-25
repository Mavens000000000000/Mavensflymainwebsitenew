/// Travel-agency accounting core: chart of accounts, customer/vendor
/// parties, double-entry vouchers and booking files (file costing).
library;

import '../../core/utils/format.dart';

/// Firestore dates arrive in three shapes (Timestamp, ISO string,
/// millis int): the web console and `FieldValue.serverTimestamp()`
/// both write real Timestamps, while `toMap()` writes ISO strings.
/// Never cast a date field to String first — a Timestamp cast throws
/// `type 'Timestamp' is not a subtype of type 'String?'` and kills
/// the whole list that maps through `fromMap` (same class as the
/// staff-list crash, web admin, 2026-11-16). Same shape as the `_dt`
/// helper in the staff app (`lib/models/staff_member.dart`, REG-015,
/// 2026-11-11) and in `cms_models.dart` / `booking.dart`. Uses dynamic
/// dispatch on `millisecondsSinceEpoch` so this file needs no
/// `cloud_firestore` import.
DateTime? _dt(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v.toLocal();
  try {
    final ms = (v as dynamic).millisecondsSinceEpoch as int;
    return DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  } catch (_) {}
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v).toLocal();
  return null;
}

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
    this.parentId = '',
    this.currency = 'PKR',
    this.notes = '',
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

  /// The head this account is a sub-head of; empty for a head.
  final String parentId;
  final String currency;
  final String notes;

  /// Opening balance in the account's natural direction
  /// (debit for assets/expenses, credit for the rest).
  final num openingPkr;

  /// Cash/bank accounts appear in receipts, payments and the cash book.
  final bool isCash;
  final int order;
  final bool enabled;

  Map<String, dynamic> toMap() => {
        'name': name,
        'type': type.name,
        'group': group,
        'parentId': parentId,
        'currency': currency,
        'notes': notes,
        'openingPkr': money2(openingPkr),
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
        parentId: m['parentId'] as String? ?? '',
        currency: m['currency'] as String? ?? 'PKR',
        notes: m['notes'] as String? ?? '',
        openingPkr: (m['openingPkr'] as num?) ?? 0,
        isCash: m['isCash'] as bool? ?? false,
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

/// The chart in ledger order with every sub-head directly under its
/// head. [kids] is how many sub-heads a head has.
List<({FinAccount account, int depth, int kids})> accountTree(
    Iterable<FinAccount> accounts) {
  final ids = {for (final a in accounts) a.id};
  bool isKid(FinAccount a) =>
      a.parentId.isNotEmpty && a.parentId != a.id && ids.contains(a.parentId);
  final out = <({FinAccount account, int depth, int kids})>[];
  for (final type in AccountType.values) {
    for (final a in accounts) {
      if (a.type != type || isKid(a)) continue;
      final kids = [
        for (final k in accounts)
          if (isKid(k) && k.parentId == a.id) k,
      ];
      out.add((account: a, depth: 0, kids: kids.length));
      for (final k in kids) {
        out.add((account: k, depth: 1, kids: 0));
      }
    }
  }
  return out;
}

/// Every head a new sub-head can sit under, A to Z: all top-level
/// accounts (Asset, Liability, Equity, Income, Expense), not only the
/// customer/vendor control accounts. Owner, 25 Dec: a salary account
/// for each person must sit under Salaries & Staff, so the expense
/// heads have to be offered too. Sub-heads themselves are not offered
/// (the chart is two levels deep; a third level would vanish from
/// [accountTree]), nor disabled accounts, nor [excludeId] itself.
List<FinAccount> headAccounts(Iterable<FinAccount> accounts,
    {String excludeId = ''}) {
  final ids = {for (final a in accounts) a.id};
  bool isKid(FinAccount a) =>
      a.parentId.isNotEmpty && a.parentId != a.id && ids.contains(a.parentId);
  final heads = [
    for (final a in accounts)
      if (a.enabled && a.id != excludeId && !isKid(a)) a,
  ]..sort((a, b) {
      if (a.type != b.type) return a.type.index.compareTo(b.type.index);
      final g = a.group.toLowerCase().compareTo(b.group.toLowerCase());
      if (g != 0) return g;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return heads;
}

int _headOrder(FinAccount a, FinAccount b) {
  if (a.type != b.type) return a.type.index.compareTo(b.type.index);
  final g = a.group.toLowerCase().compareTo(b.group.toLowerCase());
  if (g != 0) return g;
  return a.name.toLowerCase().compareTo(b.name.toLowerCase());
}

/// The standard travel-agency heads, offered in the picker even
/// before they exist in the chart and created only when first used,
/// so tomorrow's new account always has its proper head and today's
/// chart is not cluttered with zero-balance accounts nobody asked
/// for. Owner, 25 Dec: full proper structure A to Z.
const kStandardAccountHeads = <FinAccount>[
  FinAccount(
      id: 'prepaid_expenses',
      name: 'Prepaid Expenses & Deposits',
      type: AccountType.asset,
      group: 'Prepaid & Deposits',
      order: 20),
  FinAccount(
      id: 'furniture_equipment',
      name: 'Furniture & Equipment',
      type: AccountType.asset,
      group: 'Fixed Assets',
      order: 21),
  FinAccount(
      id: 'salaries_payable',
      name: 'Salaries Payable',
      type: AccountType.liability,
      group: 'Payables',
      order: 20),
  FinAccount(
      id: 'accrued_expenses',
      name: 'Accrued Expenses',
      type: AccountType.liability,
      group: 'Payables',
      order: 21),
  FinAccount(
      id: 'loans_payable',
      name: 'Loans Payable',
      type: AccountType.liability,
      group: 'Loans',
      order: 22),
  FinAccount(
      id: 'depreciation',
      name: 'Depreciation',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 20),
  FinAccount(
      id: 'insurance',
      name: 'Insurance',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 21),
  FinAccount(
      id: 'office_supplies',
      name: 'Office Supplies & Printing',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 22),
  FinAccount(
      id: 'professional_fees',
      name: 'Professional & Legal Fees',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 23),
  FinAccount(
      id: 'repairs_maintenance',
      name: 'Repairs & Maintenance',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 24),
  FinAccount(
      id: 'software_subscriptions',
      name: 'Software & Subscriptions',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 25),
  FinAccount(
      id: 'staff_welfare',
      name: 'Staff Welfare & Training',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 26),
  FinAccount(
      id: 'travel_conveyance',
      name: 'Travel & Conveyance',
      type: AccountType.expense,
      group: 'Operating Expenses',
      order: 27),
];

/// Heads to offer: the chart's own heads plus any standard head not
/// in the chart yet, A to Z.
List<FinAccount> offeredHeadAccounts(Iterable<FinAccount> accounts,
    {String excludeId = ''}) {
  final heads = headAccounts(accounts, excludeId: excludeId);
  final have = {for (final a in accounts) a.id};
  return [
    ...heads,
    for (final h in kStandardAccountHeads)
      if (!have.contains(h.id) && h.id != excludeId) h,
  ]..sort(_headOrder);
}

/// Extra words the head search matches: typing "salary" must find
/// Salaries & Staff, "vendor" Accounts Payable, and so on.
String headSearchWords(FinAccount h) => [
      h.group,
      h.type.label,
      h.id.replaceAll('_', ' '),
      if (h.name.toLowerCase().contains('salaries')) 'salary wages staff',
      if (h.id == 'ar') 'customer agent receivable',
      if (h.id == 'ap') 'vendor payable supplier',
      if (h.id == 'cash' || h.id == 'bank') 'cash bank money',
    ].join(' ');

/// The proper report groups for a top-level account of each type,
/// so a new head is filed the same way every time instead of
/// free-typed variants of the same group.
List<String> standardGroupsFor(AccountType type) => switch (type) {
      AccountType.asset => const [
          'Cash & Bank',
          'Receivables',
          'Prepaid & Deposits',
          'Fixed Assets',
          'Other Assets',
        ],
      AccountType.liability => const [
          'Payables',
          'Loans',
          'Other Liabilities',
        ],
      AccountType.equity => const ['Equity'],
      AccountType.income => const ['Sales', 'Other Income'],
      AccountType.expense => const [
          'Cost of Sales',
          'Operating Expenses',
          'Other Expenses',
        ],
    };

/// A readable code for a new account: the head's code plus the
/// account's own name, e.g. `salaries_test_person_salary_account`.
/// The head prefix keeps the receivable/payable filing rules working.
String accountIdFor(String name, String parentId, Set<String> taken) {
  var slug = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (slug.isEmpty) slug = 'account';
  if (slug.length > 48) slug = slug.substring(0, 48);
  final base = parentId.isEmpty ? slug : '${parentId}_$slug';
  var id = base;
  var n = 2;
  while (taken.contains(id)) {
    id = '${base}_${n++}';
  }
  return id;
}

/// A sub-head under [parent]: it takes the head's type and group, so
/// a salary account under Salaries & Staff is an Operating Expense
/// in every report without anyone typing that in.
FinAccount subHeadAccount({
  required String name,
  required FinAccount parent,
  num openingPkr = 0,
  bool isCash = false,
  int order = 99,
}) =>
    FinAccount(
      name: name,
      type: parent.type,
      group: parent.group,
      parentId: parent.id,
      openingPkr: openingPkr,
      isCash: isCash,
      order: order,
    );

/// A head that has sub-heads drops its bracketed qualifier, so
/// "Accounts Receivable (Customers)" does not read as a second
/// "Receivable - Customers".
String accountHeadName(FinAccount a, int kids) => kids > 0
    ? a.name.replaceFirst(RegExp(r'\s*\([^)]*\)\s*$'), '')
    : a.name;

/// A customer or B2B agent (receivable) or vendor (payable) — airlines,
/// hotel suppliers, ground operators, consolidators, corporate clients.
class Party {
  const Party({
    this.id = '',
    required this.name,
    this.type = 'customer', // customer | agent | vendor
    this.phone = '',
    this.email = '',
    this.address = '',
    this.cnic = '',
    this.note = '',
    this.openingPkr = 0,
    this.order = 0,
    this.enabled = true,
    this.services = const [],
    this.accountId = '',
    this.salesAgent = '',
    this.code = '',
  });

  /// The account's own code (AG-0001, VN-0001, CU-0001), given by the
  /// server once and never changed; '' until it has been given.
  final String code;

  /// The sub-head of the chart this account is filed under; '' for
  /// its type's own sub-head.
  final String accountId;

  /// The salesperson (staff email) who deals with this account.
  final String salesAgent;

  /// What a vendor supplies, as cost service ids (hotels, visas,
  /// transport, ticketing, umrah, tours). Empty = not said yet.
  final List<String> services;

  final String id;
  final String name;
  final String type;
  final String phone;
  final String email;
  final String address;

  /// CNIC / passport number for KYC where needed.
  final String cnic;
  final String note;

  /// Opening balance: what they owe us / what we owe the vendor.
  final num openingPkr;
  final int order;
  final bool enabled;

  /// What a picker shows: the code, then the name.
  String get label => code.isEmpty ? name : '$code · $name';

  bool get isCustomer => type == 'customer';
  bool get isAgent => type == 'agent';

  /// The keys a party is MATCHED on, so the same person is found again
  /// rather than created again.
  ///
  /// `partyIdFor` used to match `phone` and `name` by exact string
  /// equality, so "0300-1234567" and "03001234567" were two customers,
  /// and so were "Ahmed Khan" and "ahmed khan". Every invoice save,
  /// every mark-paid, every booking import and every CSV row fed that
  /// — which is why the posting screen's customer list filled with
  /// machine-made near-duplicates nobody typed.
  String get phoneKey => normalisePhone(phone);
  String get nameKey => normaliseName(name);

  /// Digits only, last 10 — the stable part of a Pakistani number
  /// however it was written: +92 300 1234567, 0300-1234567, 03001234567
  /// all reduce to the same key. Shorter values are kept whole rather
  /// than padded, so a genuinely short number still matches itself.
  static String normalisePhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length > 10
        ? digits.substring(digits.length - 10)
        : digits;
  }

  /// Case-folded, whitespace-collapsed, punctuation-free.
  static String normaliseName(String raw) => raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Customers and agents sit on the receivable side; vendors on payable.
  bool get isReceivable => type != 'vendor';

  static String labelFor(String type) => switch (type) {
        'agent' => 'Agent',
        'vendor' => 'Vendor',
        _ => 'Customer',
      };

  Map<String, dynamic> toMap() => {
        if (accountId.isNotEmpty) 'accountId': accountId,
        if (salesAgent.isNotEmpty) 'salesAgent': salesAgent,
        if (code.isNotEmpty) 'code': code,
        'name': name,
        'type': type,
        'phone': phone,
        'email': email,
        // Written on every save so the matcher can query them. Existing
        // parties are backfilled by runPartyKeySweep on boot.
        'phoneKey': phoneKey,
        'nameKey': nameKey,
        'address': address,
        'cnic': cnic,
        'note': note,
        'openingPkr': money2(openingPkr),
        'order': order,
        'enabled': enabled,
        'services': services,
      };

  factory Party.fromMap(String id, Map<String, dynamic> m) => Party(
        id: id,
        accountId: m['accountId'] as String? ?? '',
        salesAgent: m['salesAgent'] as String? ?? '',
        code: m['code'] as String? ?? '',
        name: m['name'] as String? ?? '',
        type: m['type'] as String? ?? 'customer',
        phone: m['phone'] as String? ?? '',
        email: m['email'] as String? ?? '',
        address: m['address'] as String? ?? '',
        cnic: m['cnic'] as String? ?? '',
        note: m['note'] as String? ?? '',
        openingPkr: (m['openingPkr'] as num?) ?? 0,
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
        services: [
          for (final s in (m['services'] as List?) ?? const [])
            if (s is String) s,
        ],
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
  journal('Journal', 'General entry — any account: client, agent, vendor, bank, cash, expense');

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
    this.invoiceId,
    this.description = '',
    this.refNo = '',
    this.replacesRef = '',
    this.storedWithoutReplacesRef = false,
    this.currency = 'PKR',
    this.fxRate = 1,
    this.amountFx = 0,
    this.createdBy = '',
    this.createdAt,
    this.voided = false,
    this.approved = true,
    this.reconciled = false,
    this.attachmentData,
    this.attachmentName = '',
    this.service = '',
    this.serviceLabel = '',
    this.details = const [],
    this.billId = '',
    this.payGroup = '',
    this.invoiceAllocations = const [],
    this.offInvoice = '',
    this.onAccount = false,
  });

  final String id;

  /// On a vendor payment: the bill (its ledger id) this share settles,
  /// and the payment number the shares of one payment carry.
  final String billId;
  final String payGroup;

  /// Excess money on this receipt/voucher already allocated to
  /// invoices: [{invoiceNumber, amountPkr}]. The money itself posted
  /// when the voucher was made; allocation only links it to invoices
  /// so their paid status reconciles with the statement (owner,
  /// 20 Dec). Remaining excess = amount - these, never below zero.
  final List<({String invoiceNumber, num amountPkr})> invoiceAllocations;

  num get allocatedToInvoicesPkr => invoiceAllocations.fold<num>(
      0, (s, a) => s + a.amountPkr);

  /// The invoice this money was received on, when the invoice went to
  /// another account and the money stayed on this one as money on
  /// account; '' on every other entry. Its number still has the shape
  /// of that invoice's receipts, so whatever reads an invoice out of a
  /// number asks this first.
  final String offInvoice;

  /// Money received on the account and on no invoice: an advance, or what a
  /// payment came to more than its invoices ([AdminRepo.recordCombinedPayment]
  /// writes it). False on every entry written before 23 Dec 2026.
  final bool onAccount;

  /// Whether this money is on the account and on no invoice, in either way:
  /// received so, or left there by an invoice that went to another account.
  /// Excess Amount offers it. The number of the invoice it was once on is
  /// [offInvoice].
  bool get moneyOnAccount => onAccount || offInvoice.isNotEmpty;

  /// [description] for a person to read: without the mark by which the
  /// console tells the entries it posts by itself. A statement goes to the
  /// agent, to whom that mark says nothing.
  String get narration => description.startsWith(_autoMark)
      ? description.substring(_autoMark.length)
      : description;
  static const _autoMark = 'AUTO · ';

  final VoucherType voucher;
  final DateTime date;
  final String debitAccountId;
  final String creditAccountId;
  final num amountPkr;
  final String? partyId;
  final String? dept;

  /// The invoice document this voucher was auto-posted FOR, when there
  /// is one.
  ///
  /// `refNo` carries the invoice NUMBER (MF-INV-…), which is what a
  /// human quotes — but a Firestore rule cannot look a document up by a
  /// field, only by path, and invoices are keyed by an auto-generated
  /// id. So the number alone left the server unable to check anything
  /// about the invoice a voucher claims to belong to. With the id here,
  /// firestore.rules refuses a voucher whose `dept` disagrees with its
  /// invoice's — the drift Wave 9 fixed in the client, now closed on the
  /// server too.
  ///
  /// Null on hand-posted vouchers and on every entry written before this
  /// existed; the rule only checks when it is present.
  final String? invoiceId;
  final String description;
  /// A service entry (Posting Center › Add entry): the service type's
  /// id and name, and its details as label and value. Empty on every
  /// other voucher, and on vouchers saved before 12 Dec 2026.
  final String service;
  final String serviceLabel;
  final List<({String l, String v})> details;

  final String refNo;

  /// On a vendor cost that corrects another one: the reference of the bill
  /// whose place it took. '' on every other entry, and on corrections made
  /// before 22 Dec 2026.
  final String replacesRef;

  /// True when the stored entry has no replacesRef key at all. A vendor
  /// bill written since release 23 always carries one ('' when the bill
  /// takes no other bill's place); one without it was written before that,
  /// or by the server. Only such a bill may be taken for a correction by the
  /// moment it was written (cost_steps.dart). Not stored: read from the
  /// document.
  final bool storedWithoutReplacesRef;

  /// The currency the DOCUMENT behind this voucher was actually issued
  /// in. 'PKR' on everything the agency raises itself.
  ///
  /// A Makkah hotel bills in SAR and an airline consolidator sometimes
  /// in USD. Until now the only number on a voucher was [amountPkr], so
  /// whoever posted the bill converted in their head and the rate they
  /// used was recorded NOWHERE. Months later nobody can reconcile the
  /// supplier's SAR statement against the PKR ledger, and nobody can
  /// say whether a difference is a rate move or a missing payment.
  ///
  /// [amountPkr] stays the single authoritative number: every report,
  /// balance, statement and P&L reads it and only it. These three
  /// fields RECORD what was converted from, they do not replace it.
  final String currency;

  /// Units of [currency] per PKR 1 — no. Per ONE unit of [currency],
  /// how many rupees. SAR 1 = PKR 75 is `fxRate: 75`. Always 1 for PKR.
  final double fxRate;

  /// The amount in [currency], before conversion. Zero on a PKR
  /// voucher, where [amountPkr] already says everything.
  final num amountFx;

  /// True when this voucher records a conversion worth reading.
  bool get isForeign => currency != 'PKR' && amountFx > 0;

  /// What [amountFx] at [fxRate] SHOULD come to, in whole rupees.
  ///
  /// A voucher whose [amountPkr] does not match this within a rupee of
  /// rounding is describing two different transactions, and the
  /// firestore rule refuses to store one.
  num get impliedPkr => money2(amountFx * fxRate);

  /// Whether the database takes a change to this voucher from the console:
  /// a foreign one whose rupees are more than a rupee away from its amount
  /// at its rate is refused (firestore.rules, fxAgrees). The sale of a
  /// foreign invoice with tax is one: only the server writes it.
  bool get agreesWithItsRate =>
      currency == 'PKR' ||
      (amountFx > 0 &&
          fxRate > 0 &&
          (amountPkr - amountFx * fxRate).abs() <= 1);

  final String createdBy;
  final DateTime? createdAt;

  /// Vouchers are never deleted — they are voided (audit trail).
  final bool voided;

  /// Entries posted by users with "posting only" permission arrive
  /// unapproved; an approver confirms before they count in reports.
  final bool approved;

  /// Bank reconciliation: ticked once matched against the bank
  /// statement in the Reconciliation screen.
  final bool reconciled;

  /// Supporting document (receipt scan etc.) — base64 data URI ≤600 KB.
  final String? attachmentData;
  final String attachmentName;

  Map<String, dynamic> toMap() => {
        'voucher': voucher.name,
        'date': date.toUtc().toIso8601String(),
        'debitAccountId': debitAccountId,
        'creditAccountId': creditAccountId,
        'amountPkr': money2(amountPkr),
        'partyId': partyId,
        'dept': dept,
        if (invoiceId != null && invoiceId!.isNotEmpty)
          'invoiceId': invoiceId,
        'description': description,
        'refNo': refNo,
        if (replacesRef.isNotEmpty) 'replacesRef': replacesRef,
        // Written only when there is something to say. A PKR voucher
        // keeps the shape it has always had, so nothing that reads
        // finTxns has to learn three new keys to stay correct.
        if (currency != 'PKR') 'currency': currency,
        if (currency != 'PKR') 'fxRate': fxRate,
        // Four decimals, as amountInCurrency gives them: the database holds
        // the riyals or dollars against the rupees to a rupee, and two
        // decimals of a dollar at 281.35 were 1.11 rupees off.
        if (currency != 'PKR') 'amountFx': (amountFx * 10000).round() / 10000,
        'createdBy': createdBy,
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
        'voided': voided,
        'approved': approved,
        'reconciled': reconciled,
        'attachmentData': attachmentData,
        'attachmentName': attachmentName,
        if (invoiceAllocations.isNotEmpty)
          'invoiceAllocations': [
            for (final a in invoiceAllocations)
              {'invoiceNumber': a.invoiceNumber, 'amountPkr': money2(a.amountPkr)},
          ],
        if (offInvoice.isNotEmpty) 'offInvoice': offInvoice,
        if (onAccount) 'onAccount': true,
        if (billId.isNotEmpty) 'billId': billId,
        if (payGroup.isNotEmpty) 'payGroup': payGroup,
        if (service.isNotEmpty) 'service': service,
        if (service.isNotEmpty) 'serviceLabel': serviceLabel,
        if (service.isNotEmpty)
          'details': [
            for (final d in details) {'l': d.l, 'v': d.v},
          ],
      };

  factory FinTxn.fromMap(String id, Map<String, dynamic> m) => FinTxn(
        id: id,
        voucher: VoucherType.byName(m['voucher'] as String?),
        date: _dt(m['date']) ?? DateTime(2000),
        debitAccountId: m['debitAccountId'] as String? ?? '',
        creditAccountId: m['creditAccountId'] as String? ?? '',
        amountPkr: (m['amountPkr'] as num?) ?? 0,
        partyId: m['partyId'] as String?,
        dept: m['dept'] as String?,
        invoiceId: m['invoiceId'] as String?,
        description: m['description'] as String? ?? '',
        refNo: m['refNo'] as String? ?? '',
        replacesRef: m['replacesRef'] as String? ?? '',
        storedWithoutReplacesRef: !m.containsKey('replacesRef'),
        currency: m['currency'] as String? ?? 'PKR',
        fxRate: (m['fxRate'] as num?)?.toDouble() ?? 1,
        amountFx: (m['amountFx'] as num?) ?? 0,
        createdBy: m['createdBy'] as String? ?? '',
        createdAt: _dt(m['createdAt']),
        voided: m['voided'] as bool? ?? false,
        approved: m['approved'] as bool? ?? true,
        reconciled: m['reconciled'] as bool? ?? false,
        attachmentData: m['attachmentData'] as String?,
        attachmentName: m['attachmentName'] as String? ?? '',
        service: m['service'] as String? ?? '',
        serviceLabel: m['serviceLabel'] as String? ?? '',
        invoiceAllocations: [
          for (final a in (m['invoiceAllocations'] as List? ?? const []))
            if (a is Map)
              (
                invoiceNumber: '${a['invoiceNumber'] ?? ''}',
                amountPkr: (a['amountPkr'] as num?) ?? 0,
              ),
        ],
        offInvoice: m['offInvoice'] as String? ?? '',
        onAccount: m['onAccount'] == true,
        billId: m['billId'] as String? ?? '',
        payGroup: m['payGroup'] as String? ?? '',
        details: [
          for (final d in (m['details'] as List? ?? const []))
            if (d is Map) (l: '${d['l'] ?? ''}', v: '${d['v'] ?? ''}'),
        ],
      );
}

/// Backend cost for a sellable item — visible ONLY to Finance Manager /
/// Accounts Admin / Super Admin. Department users see selling prices,
/// never costs. Supports a full cost breakdown (visa, hotel, transport,
/// ticket, supplier, other) with an attachment.
class ServiceCost {
  const ServiceCost({
    this.id = '',
    required this.linkedType, // package | rate | category | custom
    required this.linkedId,
    required this.label,
    this.costPkr = 0,
    this.items = const [],
    this.note = '',
    this.attachmentData,
    this.attachmentName = '',
  });

  final String id;
  final String linkedType;
  final String linkedId;

  /// Denormalized display label ("15-Day Economy Umrah") for reports.
  final String label;

  /// Legacy single figure — used when [items] is empty.
  final num costPkr;

  /// Cost breakdown lines: visa / hotel / transport / ticket / supplier…
  final List<CostLine> items;
  final String note;
  final String? attachmentData;
  final String attachmentName;

  /// Effective total backend cost.
  num get totalCost => items.isEmpty
      ? costPkr
      : items.fold(0, (s, c) => s + c.amountPkr);

  Map<String, dynamic> toMap() => {
        'linkedType': linkedType,
        'linkedId': linkedId,
        'label': label,
        'costPkr': totalCost, // keep legacy readers correct
        'items': [for (final c in items) c.toMap()],
        'note': note,
        'attachmentData': attachmentData,
        'attachmentName': attachmentName,
      };

  factory ServiceCost.fromMap(String id, Map<String, dynamic> m) =>
      ServiceCost(
        id: id,
        linkedType: m['linkedType'] as String? ?? 'custom',
        linkedId: m['linkedId'] as String? ?? '',
        label: m['label'] as String? ?? '',
        costPkr: (m['costPkr'] as num?) ?? 0,
        items: [
          for (final c in (m['items'] as List? ?? const []))
            CostLine.fromMap(Map<String, dynamic>.from(c as Map))
        ],
        note: m['note'] as String? ?? '',
        attachmentData: m['attachmentData'] as String?,
        attachmentName: m['attachmentName'] as String? ?? '',
      );
}

/// Finance sub-user: an Accounts & Finance staff member with a role and
/// granular permissions, managed by the Finance Manager (or Super Admin).
/// Authority is scoped to Accounts & Finance only — a Finance Manager
/// has full control HERE, never over the rest of the system.
class FinanceUser {
  const FinanceUser({
    required this.email,
    this.admin = false,
    this.role = 'custom',
    this.perms = const {},
    this.enabled = true,
  });

  final String email;

  /// Finance Manager / Accounts Admin: full control of Accounts &
  /// Finance incl. sub-users and costing (still nothing outside it).
  final bool admin;

  /// financeManager | accountsAdmin | accountant | posting | viewOnly |
  /// custom — presets that fill [perms]; custom keeps manual choices.
  final String role;
  final Map<String, bool> perms;
  final bool enabled;

  static const allPerms = [
    ('view', 'View dashboard, ledgers & vouchers'),
    ('post', 'Create vouchers & entries'),
    ('journal', 'Create journal entries'),
    ('approve', 'Approve postings'),
    ('invoice', 'Create invoices & receipts'),
    ('reports', 'View reports'),
    ('export', 'Export & print documents'),
    ('coa', 'Manage chart of accounts'),
    ('parties', 'Manage customers / agents / vendors (B2B & B2C)'),
    ('costingView', 'View backend costing'),
    ('costing', 'Manage costing (edit backend costs)'),
    ('edit', 'Edit entries'),
    ('void', 'Void entries'),
    ('users', 'Manage finance sub-users'),
  ];

  /// Role presets — Finance Manager & Accounts Admin map to [admin].
  static const rolePresets = <String, (String, List<String>)>{
    'financeManager': ('Finance Manager', ['*']),
    'accountsAdmin': ('Accounts Admin', ['*']),
    'accountant': ('Accountant', [
      'view', 'post', 'journal', 'invoice', 'reports', 'export',
      'parties', 'edit' //
    ]),
    'posting': ('Posting User', ['view', 'post', 'invoice']),
    'viewOnly': ('View Only', ['view', 'reports']),
    'custom': ('Custom', []),
  };

  bool can(String perm) => admin || (perms[perm] ?? false);

  Map<String, dynamic> toMap() => {
        'admin': admin,
        'role': role,
        'perms': perms,
        'enabled': enabled,
      };

  factory FinanceUser.fromMap(String email, Map<String, dynamic> m) =>
      FinanceUser(
        email: email,
        admin: m['admin'] as bool? ?? false,
        role: m['role'] as String? ?? 'custom',
        perms: Map<String, bool>.from(m['perms'] as Map? ?? const {}),
        enabled: m['enabled'] as bool? ?? true,
      );
}

/// Who may change an entry from a statement (owner, 20 Dec): the CEO
/// and the Accounts & Finance Manager. Everybody else who can read a
/// statement may open an entry and download it, never edit or delete.
///
/// The manager is recognised by every name the system already gives
/// that seat: a department/system admin working Accounts, or a finance
/// record whose role is Finance Manager / Accounts Admin. The
/// fail-open bridge in finPermsProvider (an accounts login with no
/// finance record reads as admin) deliberately does NOT count here —
/// that bridge stops a new hire being locked out of the desk, it does
/// not make every accounts login the manager.
bool canEditStatementEntries({
  required bool isCeo,
  required bool worksAccounts,
  required String staffRole,
  required FinanceUser finance,
}) =>
    isCeo ||
    (worksAccounts &&
        (staffRole == 'deptAdmin' ||
            staffRole == 'systemAdmin' ||
            finance.role == 'financeManager' ||
            finance.role == 'accountsAdmin'));

/// A cost line inside a booking file (vendor cost for one service).
class CostLine {
  const CostLine(
      {this.description = '', this.vendor = '', this.amountPkr = 0});

  final String description;
  final String vendor;
  final num amountPkr;

  Map<String, dynamic> toMap() => {
        'description': description,
        'vendor': vendor,
        'amountPkr': money2(amountPkr),
      };

  factory CostLine.fromMap(Map<String, dynamic> m) => CostLine(
        description: m['description'] as String? ?? '',
        vendor: m['vendor'] as String? ?? '',
        amountPkr: (m['amountPkr'] as num?) ?? 0,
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
  final num sellPkr;
  final List<CostLine> costs;
  final String status;
  final String notes;
  final DateTime? createdAt;

  num get totalCost =>
      costs.fold(0, (sum, c) => sum + c.amountPkr);
  num get profit => sellPkr - totalCost;

  Map<String, dynamic> toMap() => {
        'fileNo': fileNo,
        'customerName': customerName,
        'phone': phone,
        'dept': dept,
        'packageTitle': packageTitle,
        'sellPkr': money2(sellPkr),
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
        sellPkr: (m['sellPkr'] as num?) ?? 0,
        costs: [
          for (final c in (m['costs'] as List? ?? const []))
            CostLine.fromMap(Map<String, dynamic>.from(c as Map))
        ],
        status: m['status'] as String? ?? 'open',
        notes: m['notes'] as String? ?? '',
        createdAt: _dt(m['createdAt']),
      );
}

/// Whether a PKR figure agrees with its foreign amount at its rate —
/// the SAME test firestore.rules applies (`fxAgrees`): the product,
/// unrounded, within one rupee either way.
///
/// The client used to round the product first. For fx 1 at 75.499,
/// PKR 74 rounded to 75, passed the client, and was refused by the rule
/// — which the finance screen then reported as "needs finance posting
/// rights", to an accountant who had them. A boundary the two sides
/// draw differently is a boundary the client cannot warn about.
bool fxAgreesPkr({required num fx, required num rate, required num pkr}) {
  if (fx <= 0 || rate <= 0) return false;
  return (fx * rate - pkr).abs() <= 1;
}
