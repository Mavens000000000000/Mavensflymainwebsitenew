/// Gill Travel's ledger behind the real AdminRepo, on the in-memory
/// Firestore: the audit's books of 21 December 2026, and the figures the
/// owner looks at (the bank, the statement, the trial balance).
///
/// `main` installs the store and the signed-in member:
///
///     setUpAll(installLedger);
///     setUp(() => store.clear());
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'mem_firestore.dart';
import 'signed_in.dart';

late MemStore store;

/// The made-up member of [installSignedIn], in Accounts.
const accountsMember = StaffMember(
    email: 'accounts@example.test',
    name: 'Accounts',
    department: Department.accounts);
final repo = AdminRepo(accountsMember);

Future<void> installLedger() async {
  store = await installMemFirestore();
  await installSignedIn();
}

const gill = Party(
    id: 'AG1',
    name: 'Gill Travel',
    type: 'agent',
    code: 'AG-0001',
    phone: '0300-7777777');

const _chart = <Map<String, dynamic>>[
  {'id': 'cash', 'name': 'Cash in Hand', 'type': 'asset', 'isCash': true},
  {'id': 'bank', 'name': 'Bank Account', 'type': 'asset', 'isCash': true},
  {'id': 'ar', 'name': 'Accounts Receivable', 'type': 'asset'},
  {'id': 'ar_agents', 'name': 'Receivable - Travel Agents', 'type': 'asset', 'parentId': 'ar'},
  {'id': 'taxes_payable', 'name': 'Taxes Payable', 'type': 'liability'},
  {'id': 'sales_umrah', 'name': 'Sales - Umrah', 'type': 'income'},
];

const kInv = 'MF-INV-261219-0001';
const kAdv = '$kInv-ADV';
const kOnAccount = 'MF-VCH-261220-000077';

List<FinAccount> _accounts() => [
      for (final a in _chart) FinAccount.fromMap(a['id'] as String, a),
    ];

List<FinTxn> txns() => [
      for (final e in store.col('finTxns'))
        FinTxn.fromMap(e.key.split('/').last, e.value),
    ];

/// The live vouchers carrying [ref].
List<FinTxn> live(String ref) => [
      for (final t in txns())
        if (t.refNo == ref && !t.voided) t,
    ];

InvoiceDoc inv(String id) => InvoiceDoc.fromMap(
    id, Map<String, dynamic>.from(store.docs['invoices/$id']!));

num bank() => accountDisplayBalance(
    _accounts().firstWhere((a) => a.id == 'bank'), txns());

num statement() => partyBalance(gill, txns());

({num debit, num credit}) trial() {
  final rows = trialBalance(_accounts(), txns());
  return (
    debit: rows.fold<num>(0, (s, r) => s + r.debit),
    credit: rows.fold<num>(0, (s, r) => s + r.credit),
  );
}

void seed() {
  store.clear();
  for (final a in _chart) {
    store.docs['finAccounts/${a['id']}'] = {
      ...a,
      'group': '',
      'openingPkr': 0,
      'order': 1,
      'enabled': true,
    };
  }
  store.docs['parties/AG1'] = {...gill.toMap()};
}

/// Rs 150,000 received on Gill's account, for no invoice in particular:
/// a Receipt voucher, as Vouchers › Receipt writes it.
FinTxn onAccount({num amountPkr = 150000}) => FinTxn(
      voucher: VoucherType.receipt,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'bank',
      creditAccountId: 'ar_agents',
      amountPkr: amountPkr,
      partyId: 'AG1',
      description: 'Gill Travel deposit · via Bank Transfer · Ref: MZN-77',
      refNo: kOnAccount,
      createdBy: 'accounts@example.test',
    );

FinTxn txn(String id) => txns().firstWhere((t) => t.id == id);

/// Steps 1 to 4 of the audit's sequence. The invoice's id.
Future<String> stepsOneToFour() async {
  seed();
  // 1. Accounts raises a B2B invoice for Gill Travel: Rs 300,000.
  final saved = await repo.saveInvoice(InvoiceDoc(
    number: kInv,
    partyType: 'b2b',
    agentId: 'AG1',
    customerName: 'Gill Travel',
    agencyName: 'Gill Travel',
    phone: '0300-7777777',
    dept: 'umrah',
    items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 300000)],
    paymentMethod: 'Bank Transfer',
    createdAt: DateTime.utc(2026, 12, 19, 5),
  ));
  // 2. Receive payment on the invoice: Rs 100,000 by bank.
  await repo.recordInvoicePayment(inv(saved.id),
      amountPkr: 100000,
      method: 'Bank Transfer',
      paidAt: DateTime(2026, 12, 19),
      reference: 'HBL-1');
  // 3. Rs 150,000 on account.
  store.docs['finTxns/onacc1'] = onAccount().toMap();
  // 4. Excess Amount: the Rs 150,000 is applied to the invoice.
  await repo.allocateExcessAmount(
      txn: txn('onacc1'), invoice: inv(saved.id), amountPkr: 150000);
  return saved.id;
}

/// [child] on these books, in the console's own theme: its lists follow the
/// database, and what it writes goes through [writer], the real repository.
Widget consoleOnLedger(Widget child, {AdminRepo? writer}) => ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(accountsMember)),
        invoicesProvider.overrideWith((ref) => store.live(() => [
              for (final e in store.col('invoices')) inv(e.key.split('/').last),
            ])),
        finTxnsProvider.overrideWith((ref) => store.live(txns)),
        finAccountsProvider.overrideWith((ref) => Stream.value(_accounts())),
        partiesProvider.overrideWith((ref) => Stream.value(const [gill])),
        adminRepoProvider.overrideWithValue(writer ?? repo),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: child),
      ),
    );

/// The same invoice as the editor would send it, with one field changed.
InvoiceDoc edited(InvoiceDoc d, Map<String, dynamic> change) =>
    InvoiceDoc.fromMap(d.id, {...d.toMap(), ...change});

/// A refusal in words containing [text].
Matcher refusal(String text) => throwsA(
    isA<StateError>().having((e) => e.message, 'message', contains(text)));

/// Saves the invoice again as it stands, with [change].
Future<InvoiceSaveResult> resave(String id,
        [Map<String, dynamic> change = const {'phone': '0300-7777778'}]) =>
    repo.saveInvoice(edited(inv(id), change), existingId: id);

Map<String, dynamic> voucher(String id) => store.docs['finTxns/$id']!;

/// A voucher put straight into the ledger, as an earlier version of the
/// console left it.
void put(String id, FinTxn t) => store.docs['finTxns/$id'] = t.toMap();

// ── What the server posts ─────────────────────────────────────────────────
//
// As functions/invoice-ledger.js and functions/fx-ledger.js write it: without
// the console's "AUTO ·".

const kRcp = 'MF-RCP-261219-0001';

/// An invoice of Rs 312,000 (Rs 12,000 of it tax) for Gill Travel that Sales
/// raised: the server posted its sale and its tax.
String raisedBySales({num taxPkr = 12000, num paidPkr = 0}) {
  seed();
  store.docs['invoices/inv1'] = InvoiceDoc(
    number: kInv,
    partyType: 'b2b',
    agentId: 'AG1',
    customerName: 'Gill Travel',
    agencyName: 'Gill Travel',
    phone: '0300-7777777',
    dept: 'umrah',
    items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 300000)],
    taxPkr: taxPkr,
    paidPkr: paidPkr,
    status: paidPkr > 0 ? 'partial' : 'unpaid',
    paymentMethod: 'Bank Transfer',
    createdAt: DateTime.utc(2026, 12, 19, 5),
  ).toMap();
  store.docs['finTxns/sale_inv1'] = byServer('sale', kInv, 300000,
      'sales_umrah', 'Invoice $kInv — Gill Travel');
  if (taxPkr > 0) {
    store.docs['finTxns/tax_inv1'] = byServer('journal', '$kInv-TAX', taxPkr,
        'taxes_payable', 'Tax on $kInv — Gill Travel');
  }
  return 'inv1';
}

Map<String, dynamic> byServer(String voucher, String refNo, num amountPkr,
        String credit, String description) =>
    {
      'voucher': voucher,
      'refNo': refNo,
      'date': '2026-12-19T05:00:00.000Z',
      'partyId': 'AG1',
      'dept': 'umrah',
      'invoiceId': 'inv1',
      'debitAccountId': 'ar_agents',
      'creditAccountId': credit,
      'amountPkr': amountPkr,
      'description': description,
      'createdBy': 'umrah@example.test',
      'createdAt': '2026-12-19T05:00:00.000Z',
      'voided': false,
      'approved': true,
      'reconciled': false,
    };

/// SAR [units] received on a riyal invoice billed at 75, on a day of 76.
void receivedInRiyals(int n, num units) {
  final rcp = '$kRcp-F$n';
  store.docs['finTxns/rcp_inv1_$n'] = {
    ...byServer('receipt', rcp, units * 75, 'ar_agents',
        'Payment $kInv — Gill Travel via Bank Transfer: SAR $units received '
        'at 76, cleared at the invoice rate 75'),
    'debitAccountId': 'bank',
    'currency': 'SAR',
    'fxRate': 75,
    'amountFx': units,
    'rateSource': 'invoice',
  };
  store.docs['finTxns/fxd_inv1_$n'] = {
    ...byServer('journal', 'FXD-$rcp', units, 'fx_gain',
        'Exchange gain on $kInv: SAR $units billed at 75, received at 76'),
    'debitAccountId': 'bank',
    'partyId': null,
  };
  store.docs['invoices/$rcp'] = {
    ...InvoiceDoc(
      number: rcp,
      kind: 'receipt',
      partyType: 'b2b',
      agentId: 'AG1',
      customerName: 'Gill Travel',
      phone: '0300-7777777',
      dept: 'umrah',
      items: [
        InvoiceItem(
            title: 'Payment against $kInv: SAR $units', unitPkr: units * 75),
      ],
      paidPkr: units * 75,
      status: 'paid',
      paymentMethod: 'Bank Transfer',
      relatedNumber: kInv,
    ).toMap(),
    'currency': 'SAR',
  };
  final paid = (store.docs['invoices/inv1']!['paidPkr'] as num) + units * 75;
  store.docs['invoices/inv1']!.addAll({'paidPkr': paid, 'status': 'partial'});
}
