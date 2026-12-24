// The pictures of Release 3 ("one entry means all its lines") for the
// owner, on a laptop (1366×650) and on a phone (390×664), by day and by
// night: the Register's Void on a sale with its tax line, the statement
// window's Void on an instalment receipt, the voucher window of a voided
// sale whose invoice was cancelled, Edit on a two-line journal, the
// correction of a one-line voucher and the Register afterwards, the
// General Ledger's door on a voided sale, Invoices & Receipts after a
// receipt was voided, and the ten-line confirm on a phone.
//
// It is a test like the others: the real AdminRepo and the real entry
// writer on the in-memory database, every window opened the way staff
// open it, nothing runs over its edge, and the words are really on the
// screen. The pictures are kept only when a folder is named
// (test/support/shots.dart: MF_SHOTS_DIR). Made-up books only: Sample
// Agency, Test Traveller One.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/data/safeguards_api.dart' show Books;
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart'
    show booksFetchProvider;
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';

import 'support/console_look.dart';
import 'support/mem_firestore.dart';
import 'support/shots.dart';
import 'support/signed_in.dart';

// ── The words Release 3 puts on the screen ───────────────────────────────

/// The button that voids a receipt from the statement window.
const kVoidReceiptButton = 'Void receipt';

// ── The two sizes, by day and by night ───────────────────────────────────

typedef Look = ({String tag, Size size, bool night});

const looks = <Look>[
  (tag: '1366-day', size: Size(1366, 650), night: false),
  (tag: '1366-night', size: Size(1366, 650), night: true),
  (tag: '390-day', size: Size(390, 664), night: false),
  (tag: '390-night', size: Size(390, 664), night: true),
];

bool phone(Look look) => look.size.width < 600;

// ── The books: Sample Agency's, in memory ────────────────────────────────

late MemStore store;

/// Accounts, with the right the void of a receipt needs (it lowers Paid
/// on the invoice, so `invoices.edit`).
const manager = StaffMember(
  email: 'accounts@example.test',
  name: 'Accounts Manager',
  department: Department.accounts,
  role: 'deptAdmin',
  enabled: true,
  perms: {
    'invoices.view': true,
    'invoices.create': true,
    'invoices.edit': true,
    'invoices.print': true,
  },
);
const managerPerms = FinanceUser(
  email: 'accounts@example.test',
  admin: true,
  role: 'financeManager',
);
final repo = AdminRepo(manager);

const agency = Party(
  id: 'AG9',
  name: 'Sample Agency',
  type: 'agent',
  code: 'AG-0009',
  phone: '0300-0000000',
);

const chart = <Map<String, dynamic>>[
  {'id': 'cash', 'name': 'Cash in Hand', 'type': 'asset', 'isCash': true},
  {'id': 'bank', 'name': 'Bank Account', 'type': 'asset', 'isCash': true},
  {
    'id': 'bank2',
    'name': 'Second Bank Account',
    'type': 'asset',
    'isCash': true,
  },
  {'id': 'ar', 'name': 'Accounts Receivable', 'type': 'asset'},
  {
    'id': 'ar_agents',
    'name': 'Receivable - Travel Agents',
    'type': 'asset',
    'parentId': 'ar',
  },
  {'id': 'jclear', 'name': 'Journal Clearing', 'type': 'asset'},
  {'id': 'ap', 'name': 'Accounts Payable', 'type': 'liability'},
  {'id': 'accruals', 'name': 'Accrued Expenses', 'type': 'liability'},
  {'id': 'taxes_payable', 'name': 'Taxes Payable', 'type': 'liability'},
  {'id': 'sales_umrah', 'name': 'Sales - Umrah', 'type': 'income'},
  {'id': 'rent', 'name': 'Office Rent', 'type': 'expense'},
  {'id': 'power', 'name': 'Electricity', 'type': 'expense'},
  {'id': 'internet', 'name': 'Internet', 'type': 'expense'},
  {'id': 'salaries', 'name': 'Staff Salaries', 'type': 'expense'},
  {'id': 'supplies', 'name': 'Office Supplies', 'type': 'expense'},
];

final accounts = [
  for (final a in chart) FinAccount.fromMap(a['id'] as String, a),
];

const kInvA = 'MF-INV-261219-0001'; // a sale with its tax line
const kInvB = 'MF-INV-261201-0007'; // paid in two instalments
const kInvC = 'MF-INV-261215-0003'; // cancelled; its sale voided
const kJv2 = 'JV-261222-100001'; // a journal of two lines
const kVch = 'MF-VCH-261220-000012'; // one expense line
const kJv10 = 'JV-261221-100010'; // a journal of ten lines

void seed() {
  store.clear();
  for (final a in chart) {
    store.docs['finAccounts/${a['id']}'] = {
      ...a,
      'group': '',
      'openingPkr': 0,
      'order': 1,
      'enabled': true,
    };
  }
  store.docs['parties/AG9'] = {...agency.toMap()};
}

List<FinTxn> txns() => [
  for (final e in store.col('finTxns'))
    FinTxn.fromMap(e.key.split('/').last, e.value),
];

InvoiceDoc inv(String id) => InvoiceDoc.fromMap(
  id,
  Map<String, dynamic>.from(store.docs['invoices/$id']!),
);

FinTxn receiptOf(num amountPkr) => txns().singleWhere(
  (t) => t.voucher == VoucherType.receipt && t.amountPkr == amountPkr,
);

/// A ledger line as the server (or an earlier console) wrote it.
Map<String, dynamic> line(
  String voucher,
  String refNo,
  num amountPkr, {
  required String dr,
  required String cr,
  String? party = 'AG9',
  String? invoiceId,
  String description = '',
  String date = '2026-12-19T05:00:00.000Z',
  String createdAt = '2026-12-19T05:00:00.000Z',
  bool voided = false,
  bool approved = true,
}) => {
  'voucher': voucher,
  'refNo': refNo,
  'date': date,
  'partyId': party,
  'dept': 'umrah',
  'invoiceId': ?invoiceId,
  'debitAccountId': dr,
  'creditAccountId': cr,
  'amountPkr': amountPkr,
  'description': description,
  'createdBy': 'umrah@example.test',
  'createdAt': createdAt,
  'voided': voided,
  'approved': approved,
  'reconciled': false,
};

Map<String, dynamic> invoiceDoc(
  String number, {
  num unitPkr = 300000,
  num taxPkr = 0,
  String status = 'unpaid',
}) => InvoiceDoc(
  number: number,
  partyType: 'b2b',
  agentId: 'AG9',
  customerName: 'Sample Agency',
  agencyName: 'Sample Agency',
  phone: '0300-0000000',
  dept: 'umrah',
  items: [
    InvoiceItem(title: 'Umrah package · Test Traveller One', unitPkr: unitPkr),
  ],
  taxPkr: taxPkr,
  status: status,
  paymentMethod: 'Bank Transfer',
  createdAt: DateTime.utc(2026, 12, 19, 5),
).toMap();

/// An invoice Sales raised, Rs 312,000 (Rs 12,000 of it tax): the server
/// posted its sale and its tax line, two lines of one entry.
void saleWithTax() {
  seed();
  store.docs['invoices/inv1'] = invoiceDoc(kInvA, taxPkr: 12000);
  store.docs['finTxns/sale_inv1'] = line(
    'sale',
    kInvA,
    300000,
    dr: 'ar_agents',
    cr: 'sales_umrah',
    invoiceId: 'inv1',
    description: 'Invoice $kInvA — Sample Agency',
  );
  store.docs['finTxns/tax_inv1'] = line(
    'journal',
    '$kInvA-TAX',
    12000,
    dr: 'ar_agents',
    cr: 'taxes_payable',
    invoiceId: 'inv1',
    description: 'Tax on $kInvA — Sample Agency',
  );
}

/// An invoice of Rs 300,000 paid in two instalments, Rs 60,000 by bank
/// and Rs 40,000 in cash, through the repository: Paid Rs 100,000.
Future<String> instalments() async {
  seed();
  final id = (await repo.saveInvoice(
    InvoiceDoc(
      number: kInvB,
      partyType: 'b2b',
      agentId: 'AG9',
      customerName: 'Sample Agency',
      agencyName: 'Sample Agency',
      phone: '0300-0000000',
      dept: 'umrah',
      items: const [
        InvoiceItem(
          title: 'Umrah package · Test Traveller One',
          unitPkr: 300000,
        ),
      ],
      paymentMethod: 'Bank Transfer',
      createdAt: DateTime.utc(2026, 12, 1, 5),
    ),
  )).id;
  await repo.recordInvoicePayment(
    inv(id),
    amountPkr: 60000,
    method: 'Bank Transfer',
    paidAt: DateTime(2026, 12, 2),
    reference: 'HBL-1',
  );
  await repo.recordInvoicePayment(
    inv(id),
    amountPkr: 40000,
    method: 'Cash',
    paidAt: DateTime(2026, 12, 5),
    reference: 'CASH-1',
  );
  return id;
}

/// An invoice that was cancelled: its sale line is void, by a person.
void cancelledInvoiceVoidedSale() {
  seed();
  store.docs['invoices/inv3'] = invoiceDoc(
    kInvC,
    unitPkr: 50000,
    status: 'cancelled',
  );
  store.docs['finTxns/sale_inv3'] = {
    ...line(
      'sale',
      kInvC,
      50000,
      dr: 'ar_agents',
      cr: 'sales_umrah',
      invoiceId: 'inv3',
      description: 'Invoice $kInvC — Sample Agency',
      date: '2026-12-15T05:00:00.000Z',
      createdAt: '2026-12-15T05:00:00.000Z',
      voided: true,
    ),
    'voidedBy': 'accounts@example.test',
    'voidedAt': '2026-12-21T06:00:00.000Z',
  };
}

/// A journal of two lines, as the Journal Voucher window writes it: the
/// agency's receivable against Journal Clearing, Journal Clearing against
/// the bank.
void journalOfTwo() {
  seed();
  store.docs['finTxns/jv2-1'] = line(
    'journal',
    kJv2,
    45000,
    dr: 'ar_agents',
    cr: 'jclear',
    description: 'Rate difference carried to the agency',
    date: '2026-12-22T05:00:00.000Z',
    createdAt: '2026-12-22T05:00:00.000Z',
  );
  store.docs['finTxns/jv2-2'] = line(
    'journal',
    kJv2,
    45000,
    dr: 'jclear',
    cr: 'bank',
    party: null,
    description: 'Rate difference carried to the agency',
    date: '2026-12-22T05:00:00.000Z',
    createdAt: '2026-12-22T05:00:00.000Z',
  );
}

/// One expense voucher: the office rent, paid by bank.
void rentVoucher() {
  seed();
  store.docs['finTxns/exp1'] = line(
    'expense',
    kVch,
    60000,
    dr: 'rent',
    cr: 'bank',
    party: null,
    description: 'Office rent December · Ref: CHQ-101',
    date: '2026-12-20T05:00:00.000Z',
    createdAt: '2026-12-20T05:00:00.000Z',
  );
}

/// A journal of ten lines under one number: five expenses against Journal
/// Clearing, Journal Clearing against five sources of the money.
void journalOfTen() {
  seed();
  const debits = [
    ('rent', 60000),
    ('salaries', 15000),
    ('power', 12000),
    ('internet', 8000),
    ('supplies', 5000),
  ];
  const credits = [
    ('bank', 50000),
    ('bank2', 20000),
    ('cash', 15000),
    ('ap', 10000),
    ('accruals', 5000),
  ];
  var n = 0;
  for (final (account, amount) in debits) {
    store.docs['finTxns/jv10-${++n}'] = line(
      'journal',
      kJv10,
      amount,
      dr: account,
      cr: 'jclear',
      party: null,
      description: 'December expenses, year-end adjustment',
      date: '2026-12-21T05:00:00.000Z',
      createdAt: '2026-12-21T05:00:00.000Z',
    );
  }
  for (final (account, amount) in credits) {
    store.docs['finTxns/jv10-${++n}'] = line(
      'journal',
      kJv10,
      amount,
      dr: 'jclear',
      cr: account,
      party: null,
      description: 'December expenses, year-end adjustment',
      date: '2026-12-21T05:00:00.000Z',
      createdAt: '2026-12-21T05:00:00.000Z',
    );
  }
}

// ── The console around a screen ──────────────────────────────────────────

class _NoEmails implements DocumentEmailApi {
  @override
  Future<Set<String>?> sentNumbers(DocEmailKind kind) async => const {};
  @override
  Future<List<DocEmailRecord>?> history(DocEmailKind k, String n) async =>
      const [];
  @override
  Future<MailboxStatus?> mailboxes() async => (company: true, gmail: true);
  @override
  Future<void> send(DocumentEmailRequest request) async {}
}

/// [child] on Sample Agency's books, in the console's own look: its lists
/// follow the database, and what it writes goes through the real
/// repository and the real entry writer.
Widget console(Widget child) => ProviderScope(
  overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(manager)),
    finPermsProvider.overrideWithValue(managerPerms),
    invoicesProvider.overrideWith(
      (ref) => store.live(
        () => [
          for (final e in store.col('invoices')) inv(e.key.split('/').last),
        ],
      ),
    ),
    finTxnsProvider.overrideWith((ref) => store.live(txns)),
    finAccountsProvider.overrideWith((ref) => Stream.value(accounts)),
    partiesProvider.overrideWith((ref) => Stream.value(const [agency])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    documentEmailApiProvider.overrideWithValue(_NoEmails()),
    docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    booksFetchProvider.overrideWithValue(() async => const Books()),
    adminRepoProvider.overrideWithValue(repo),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: rootMessengerKey,
    navigatorKey: rootNavigatorKey,
    theme: AppTheme.console,
    builder: consoleLookBuilder,
    home: Scaffold(body: child),
  ),
);

/// Shows [screen] in a window of the look's size, by day or by night.
Future<void> open(WidgetTester t, Look look, Widget screen) async {
  t.view.physicalSize = look.size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  consoleBrightness.value = look.night;
  addTearDown(() => consoleBrightness.value = false);
  await t.pumpWidget(
    RepaintBoundary(key: const ValueKey('shot-frame'), child: console(screen)),
  );
  await settle(t);
}

/// Lets the database and the screens answer each other.
Future<void> settle(WidgetTester t, [int turns = 14]) async {
  for (var i = 0; i < turns; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await t.pump(const Duration(milliseconds: 60));
  }
}

Future<void> press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await settle(t);
}

Finder key(String k) => find.byKey(ValueKey(k));

/// Every word under [of] (or on the screen), in order.
String wordsOf(WidgetTester t, [Finder? of]) => [
  for (final e
      in (of == null
              ? find.byType(Text)
              : find.descendant(of: of, matching: find.byType(Text)))
          .evaluate())
    (e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText() ?? '',
].join(' | ');

/// The figure under a headline label of the Invoices screen ("COLLECTED").
String stat(WidgetTester t, String label) {
  final column = find
      .ancestor(of: find.text(label), matching: find.byType(Column))
      .first;
  final texts = find.descendant(of: column, matching: find.byType(Text));
  return (texts.evaluate().elementAt(1).widget as Text).data!;
}

/// The server, as far as these screens ask it.
FakeServer server() => FakeServer({
  '/admin/books': {'approvalLimitPkr': 100000000, 'canApprove': true},
});

/// Invoices & Receipts filtered to the receipts.
Future<void> showReceipts(WidgetTester t) async {
  await press(t, key('invoice-type-filter'));
  final item = find.text('Type: Receipts');
  await press(
    t,
    (item.evaluate().isNotEmpty ? item : find.text('Receipts')).last,
  );
}

/// Sample Agency's statement, open on the entry [ref].
Future<void> openStatementEntry(WidgetTester t, Look look, String ref) async {
  await press(t, find.text('B2B Agents'));
  await press(t, key('statement-party-AG9'));
  final icon = key('statement-open-$ref');
  if (icon.evaluate().isNotEmpty) {
    await press(t, icon);
  } else {
    // On a phone every row is a card; the card itself opens the entry.
    await press(t, find.text(ref).first);
  }
  expect(key('statement-entry-dialog'), findsOneWidget);
}

// ── The pictures ─────────────────────────────────────────────────────────

void main() {
  setUpAll(() async {
    store = await installMemFirestore();
    await installSignedIn();
    await loadConsoleFonts();
  });
  tearDownAll(deleteOwnShots);

  for (final look in looks) {
    group(look.tag, () {
      testShots('01 the Register: Void on a sale with its tax line asks for '
          'the whole entry', (t) async {
        saleWithTax();
        await open(t, look, const VouchersScreen());
        await press(t, key('voucher-void-sale_inv1'));
        expect(
          find.textContaining('This voids the whole entry: all 2 lines.'),
          findsOneWidget,
        );
        expect(find.textContaining('Rs 12,000'), findsWidgets);
        expect(find.text('Void all 2 lines'), findsOneWidget);
        await shoot(t, '01-void-sale-tax-${look.tag}');
      });

      testShots('02 the statement window: Void on an instalment receipt '
          "says the invoice's Paid before and after", (t) async {
        late FinTxn receipt;
        await t.runAsync(() async {
          await instalments();
          receipt = receiptOf(40000);
        });
        await open(t, look, const PartyStatementsScreen());
        await openStatementEntry(t, look, receipt.refNo);
        await press(t, key('statement-entry-void'));
        expect(
          find.textContaining(
            '$kInvB goes back from Rs 100,000 to Rs 60,000 paid, with '
            'Rs 240,000 to pay',
          ),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(FilledButton, kVoidReceiptButton),
          findsOneWidget,
        );
        await shoot(t, '02-void-receipt-${look.tag}');
      });

      testShots('03 the voucher window of the voided sale of a cancelled '
          'invoice: the VOID box says why Un-void is not offered', (t) async {
        cancelledInvoiceVoidedSale();
        await open(t, look, const VouchersScreen());
        await press(t, key('voucher-info-sale_inv3'));
        expect(key('voucher-detail-dialog'), findsOneWidget);
        expect(find.textContaining('This entry is VOID'), findsOneWidget);
        expect(key('voucher-detail-unvoid'), findsNothing);
        expect(key('voucher-detail-unvoid-reason'), findsOneWidget);
        expect(
          find.textContaining('$kInvC, which was cancelled'),
          findsOneWidget,
        );
        // The whole VOID box in view: its heading first, the reason under it.
        await t.ensureVisible(find.textContaining('This entry is VOID'));
        await settle(t, 4);
        final screen = Offset.zero & look.size;
        expect(
          screen.contains(
            t.getRect(key('voucher-detail-unvoid-reason')).bottomLeft,
          ),
          isTrue,
          reason: 'the reason is on the screen with the heading',
        );
        await shoot(t, '03-unvoid-hidden-${look.tag}');
      });

      testShots('04 Edit on a journal of two lines: the narration of this '
          'line under the "Edit the whole voucher" box', (t) async {
        journalOfTwo();
        await open(t, look, const VouchersScreen());
        await press(t, key('voucher-info-jv2-1'));
        await press(t, key('voucher-detail-edit'));
        expect(find.text('Edit $kJv2'), findsOneWidget);
        expect(key('voucher-edit-whole'), findsOneWidget);
        expect(find.text('Edit the whole voucher'), findsOneWidget);
        expect(key('voucher-edit-narration'), findsOneWidget);
        expect(key('voucher-edit-amount'), findsNothing);
        expect(key('voucher-edit-date'), findsNothing);
        await shoot(t, '04-edit-journal-${look.tag}');
      });

      testShots('05 a new amount on a one-line voucher voids it and posts '
          'a corrected copy; the Register shows both', (t) async {
        rentVoucher();
        await open(t, look, const VouchersScreen());
        await press(t, key('voucher-info-exp1'));
        await press(t, key('voucher-detail-edit'));
        await t.enterText(key('voucher-edit-amount'), '65000');
        await settle(t, 4);
        expect(
          find.widgetWithText(FilledButton, 'Void and post correction'),
          findsOneWidget,
        );
        await shoot(t, '05-correct-dialog-${look.tag}');
        await press(t, key('voucher-edit-save'));
        // The window of the old line, now void, rebuilt behind the editor:
        // it must do so cleanly (checked once the Register is pictured).
        final rebuilt = t.takeException();
        // Whatever window is left open closes; the bar at the bottom goes.
        for (
          var i = 0;
          i < 2 && find.text('Close').evaluate().isNotEmpty;
          i++
        ) {
          await press(t, find.text('Close').last);
        }
        await t.pump(const Duration(seconds: 5));
        await settle(t, 4);
        expect(find.textContaining('$kVch-C1'), findsWidgets);
        final rows = txns();
        expect(rows.where((r) => r.refNo == kVch).single.voided, isTrue);
        expect(
          rows.where((r) => r.refNo == '$kVch-C1').single.amountPkr,
          65000,
        );
        await shoot(t, '05-correct-register-${look.tag}');
        expect(
          rebuilt,
          isNull,
          reason:
              'the voucher window of the corrected line rebuilds its VOID '
              'box without an error (one key per line)',
        );
      });

      testShots('06 the General Ledger: a voided sale opens the voucher '
          'window with its VOID box', (t) async {
        cancelledInvoiceVoidedSale();
        await open(t, look, const GeneralLedgerScreen());
        await press(t, key('gl-status-Voided'));
        if (phone(look)) {
          await t.scrollUntilVisible(
            key('gl-table'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          await settle(t, 4);
        }
        await press(t, find.textContaining(kInvC).first);
        // On a phone the ledger's rows are ListTiles under the test's bare
        // Scaffold, which raises Flutter's ink hint; what matters is that
        // nothing overflowed.
        final raised = t.takeException();
        expect('$raised', isNot(contains('overflowed')));
        expect(key('voucher-detail-dialog'), findsOneWidget);
        expect(key('statement-entry-dialog'), findsNothing);
        expect(find.textContaining('This entry is VOID'), findsOneWidget);
        await t.ensureVisible(find.textContaining('This entry is VOID'));
        await settle(t, 4);
        await shoot(t, '06-ledger-voided-${look.tag}');
      });

      testShots('07 Invoices & Receipts after a receipt was voided: the '
          'VOID pill, Collected without it', (t) async {
        late FinTxn receipt;
        await t.runAsync(() async {
          await instalments();
          receipt = receiptOf(40000);
        });
        await server().run(() async {
          // Voided from the statement window, as Accounts does.
          await open(t, look, const PartyStatementsScreen());
          await openStatementEntry(t, look, receipt.refNo);
          await press(t, key('statement-entry-void'));
          await press(t, find.widgetWithText(FilledButton, kVoidReceiptButton));
          expect(key('statement-entry-dialog'), findsNothing);
          await t.pumpWidget(const SizedBox());
          await open(t, look, const AdminInvoicesSection());
          expect(stat(t, 'COLLECTED'), 'PKR 60,000');
          expect(stat(t, 'OUTSTANDING'), 'PKR 240,000');
          if (!phone(look)) {
            expect(wordsOf(t, key('invoice-receipts-$kInvB')), '1 RECEIPT');
          }
          // The receipts themselves, each with its pill.
          await showReceipts(t);
          if (!phone(look)) {
            expect(find.text('VOID'), findsOneWidget);
            expect(find.text('RECEIPT'), findsOneWidget);
          }
          await shoot(t, '07-receipt-void-${look.tag}');
        });
      });

      if (phone(look)) {
        testShots('08 on a phone: the Void confirm of a ten-line journal '
            'lists every line and its button is on the screen', (t) async {
          journalOfTen();
          await open(t, look, const VouchersScreen());
          await press(t, key('voucher-info-jv10-1'));
          await press(t, key('voucher-detail-void'));
          expect(
            find.textContaining('This voids the whole entry: all 10 lines.'),
            findsOneWidget,
          );
          final button = find.widgetWithText(FilledButton, 'Void all 10 lines');
          expect(button.hitTestable(), findsOneWidget);
          expect(
            t.getBottomLeft(button).dy,
            lessThanOrEqualTo(look.size.height),
          );
          await shoot(t, '08-phone-confirm-${look.tag}');
        });
      }
    });
  }
}
