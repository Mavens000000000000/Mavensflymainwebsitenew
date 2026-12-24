/// A desk of Accounts for the tests of the Posting Center: a whole chart of
/// accounts, travel agents, customers and vendors, three unpaid invoices of
/// one agent, a vendor's bill and a booking that waits, behind the console's
/// own windows and the real AdminRepo on the in-memory Firestore. Made-up
/// names only. Not a test.
///
///     setUpAll(installDesk);
///     setUp(seedDesk);
///
///     await deskPage(t, const PostingCenterScreen(), laptop);
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart'
    show packagesProvider, paymentSettingsProvider;
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart'
    show booksFetchProvider;

import 'console_look.dart';
import 'mem_firestore.dart';
import 'signed_in.dart';

export 'signed_in.dart' show FakeServer;

late MemStore desk;

Future<void> installDesk() async {
  desk = await installMemFirestore();
  await installSignedIn();
}

/// The Accounts & Finance Manager: posts, approves and corrects.
const deskManager = StaffMember(
  email: 'accounts@example.test',
  name: 'Nida Akram',
  department: Department.accounts,
  role: 'deptAdmin',
);
const deskManagerPerms = FinanceUser(
  email: 'accounts@example.test',
  admin: true,
  role: 'financeManager',
);

/// The owner: the one login that sees what a line earns, and that deletes.
const deskCeo = StaffMember(
  email: 'accounts@example.test',
  name: 'Owner Test',
  department: Department.superAdmin,
);
const deskCeoPerms = FinanceUser(email: 'accounts@example.test', admin: true);

/// A clerk of Accounts: posts, but what she posts waits for approval, and an
/// entry is not hers to change.
const deskClerk = StaffMember(
  email: 'accounts@example.test',
  name: 'Hina Raza',
  department: Department.accounts,
);
const deskClerkPerms = FinanceUser(
  email: 'accounts@example.test',
  role: 'accountant',
  perms: {
    'view': true,
    'post': true,
    'journal': true,
    'invoice': true,
    'reports': true,
    'export': true,
    'parties': true,
    'edit': true,
  },
);

/// The same clerk without the right to print, and without the journal.
const deskPostingPerms = FinanceUser(
  email: 'accounts@example.test',
  role: 'posting',
  perms: {'view': true, 'post': true, 'invoice': true},
);

/// Beside the chart every console starts with.
const _more = <String, FinAccount>{
  'cb_meezan': FinAccount(
    name: 'Meezan Bank · 4471',
    type: AccountType.asset,
    group: 'Cash & Bank',
    isCash: true,
    order: 3,
  ),
  'cb_old': FinAccount(
    name: 'Old Till Saddar',
    type: AccountType.asset,
    group: 'Cash & Bank',
    isCash: true,
    order: 4,
    enabled: false,
  ),
  'loss_cancelled': FinAccount(
    name: 'Loss on Cancelled Tickets',
    type: AccountType.expense,
    group: 'Losses',
    order: 20,
  ),
  'office_equipment': FinAccount(
    name: 'Office Equipment',
    type: AccountType.asset,
    group: 'Fixed Assets',
    order: 9,
  ),
  'staff_loans': FinAccount(
    name: 'Loans from Directors',
    type: AccountType.liability,
    group: 'Loans',
    order: 9,
  ),
  'misc_expense': FinAccount(
    name: 'Miscellaneous Expense',
    type: AccountType.expense,
    group: 'Operating Expenses',
    order: 12,
  ),
  'bank_charges': FinAccount(
    name: 'Bank Charges',
    type: AccountType.expense,
    group: 'Operating Expenses',
    order: 13,
  ),
  'ar_corporate': FinAccount(
    name: 'Receivable - Corporate',
    type: AccountType.asset,
    group: 'Receivables',
    parentId: kAccountsReceivableId,
    order: 7,
  ),
  'journal_clearing': FinAccount(
    name: 'Journal Clearing',
    type: AccountType.equity,
    group: 'System',
  ),
};

/// The chart of this desk: the one a new console starts with, and more.
Map<String, FinAccount> deskChart() => {...kDefaultAccounts, ..._more};

/// The agent whose three invoices the tests receive money on.
const alNoor = Party(
  id: 'AG1',
  name: 'Al Noor Travels',
  type: 'agent',
  code: 'AG-0001',
  phone: '0300-0000101',
);
const makkahRooms = Party(
  id: 'VN1',
  name: 'Makkah Rooms Co.',
  type: 'vendor',
  code: 'VN-0001',
  phone: '0300-0000301',
  services: ['hotels'],
);
const zara = Party(
  id: 'CU1',
  name: 'Zara Test',
  type: 'customer',
  code: 'CU-0001',
  phone: '0300-0000201',
);
const switchedOffAgent = Party(
  id: 'AG99',
  name: 'Closed Wings Travel',
  type: 'agent',
  code: 'AG-0099',
  phone: '0300-0000199',
  enabled: false,
);

/// Fourteen more agents, so that the first twelve accounts by name are all
/// agents, as they are in the live console.
const _agentNames = [
  'Air Dove Travels',
  'Akash Tours',
  'Badar Air Services',
  'Bright Path Travel',
  'City Wings Travel',
  'Crescent Trips',
  'Dawn Travel Point',
  'Eastern Sky Tours',
  'Falcon Trips',
  'Green Dome Travel',
  'Hill View Tours',
  'Indus Holiday Desk',
  'Jade Travel House',
  'Karvan Test Tours',
];

List<Party> deskParties() => [
  alNoor,
  for (final (i, name) in _agentNames.indexed)
    Party(
      id: 'AG${i + 2}',
      name: name,
      type: 'agent',
      code: 'AG-${'${i + 2}'.padLeft(4, '0')}',
      phone: '0300-00001${'${i + 2}'.padLeft(2, '0')}',
    ),
  switchedOffAgent,
  zara,
  const Party(
    id: 'CU2',
    name: 'Yusuf Test',
    type: 'customer',
    code: 'CU-0002',
    phone: '0300-0000202',
  ),
  const Party(
    id: 'CU3',
    name: 'Orchid Textiles',
    type: 'customer',
    code: 'CU-0003',
    phone: '0300-0000203',
    accountId: 'ar_corporate',
  ),
  makkahRooms,
  const Party(
    id: 'VN2',
    name: 'Sky Consolidators',
    type: 'vendor',
    code: 'VN-0002',
    phone: '0300-0000302',
    services: ['ticketing'],
  ),
];

/// The invoices of Al Noor Travels, oldest first: Rs 200,000 together, in the
/// owner's own figures of 23 December.
const kAlNoorInvoices = [
  ('MF-INV-20261201-0003', 15252),
  ('MF-INV-20261203-0007', 110880),
  ('MF-INV-20261210-0002', 73868),
];

/// [pkr] as the card writes it.
String rsText(num pkr) => 'Rs ${NumberFormat('#,##0').format(pkr)}';

/// What the vendor Makkah Rooms Co. has billed: Rs 180,500.
const kRoomsBill = 'MF-INV-20261201-0003-CST1';

/// The booking that waits for its invoice: Rs 95,000.
const kWaiting = 'MF-BKG-261221-0004';

AdminRepo _repo() => AdminRepo(deskManager);

/// Puts the desk's books in place: bank 1,000,000 and cash 60,000 to begin
/// with, three unpaid invoices, one vendor bill, one booking that waits.
Future<void> seedDesk() async {
  desk.clear();
  for (final e in deskChart().entries) {
    desk.docs['finAccounts/${e.key}'] = {
      ...e.value.toMap(),
      if (e.key == kBankId) 'openingPkr': 1000000,
      if (e.key == kCashId) 'openingPkr': 60000,
      // What the money came from, so that the books balance from the start.
      if (e.key == 'owner_capital') 'openingPkr': 1060000,
    };
  }
  for (final p in deskParties()) {
    desk.docs['parties/${p.id}'] = {...p.toMap()};
  }
  for (final (i, (number, pkr)) in kAlNoorInvoices.indexed) {
    await _repo().saveInvoice(
      InvoiceDoc(
        number: number,
        partyType: 'b2b',
        agentId: alNoor.id,
        customerName: alNoor.name,
        agencyName: alNoor.name,
        phone: alNoor.phone,
        dept: 'umrah',
        items: [InvoiceItem(title: 'Umrah package', unitPkr: pkr)],
        paymentMethod: 'Bank Transfer',
        createdAt: DateTime.utc(2026, 12, 1 + i * 3, 5),
      ),
    );
  }
  desk.docs['finTxns/bill1'] = FinTxn(
    voucher: VoucherType.bill,
    date: DateTime(2026, 12, 2),
    debitAccountId: 'cos_hotels',
    creditAccountId: kVendorsSubHeadId,
    amountPkr: 180500,
    partyId: makkahRooms.id,
    dept: 'hotels',
    description: 'Hotel Makkah 5 nights',
    refNo: kRoomsBill,
    createdBy: 'accounts@example.test',
    createdAt: DateTime(2026, 12, 2, 11),
  ).toMap();
  desk.docs['confirmedBookings/$kWaiting'] = ConfirmedBooking(
    number: kWaiting,
    stage: BookingStage.confirmed,
    customerName: zara.name,
    phone: zara.phone,
    dept: 'visas',
    partyType: 'b2c',
    createdBy: 'sales@example.test',
    components: const [
      BookingComponent(
        id: 'c1',
        kind: 'visa',
        status: ComponentStatus.confirmed,
        sellPkr: 95000,
      ),
    ],
    createdAt: DateTime(2026, 12, 21, 10),
    updatedAt: DateTime(2026, 12, 21, 10),
  ).toMap();
  desk.writes.clear();
  _entries = desk.col('finTxns').length;
}

/// How many entries the ledger had when the last window was opened.
int _entries = 0;

/// Waits for the next second once something was posted: the number of an entry
/// is made from the second, and no clerk posts two in one, as a test does.
Future<void> nextSecond(WidgetTester t) async {
  final now = desk.col('finTxns').length;
  if (now != _entries) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1010)),
    );
  }
  _entries = now;
}

String _id(String path) => path.split('/').last;

List<FinAccount> deskAccounts() =>
    [
      for (final e in desk.col('finAccounts'))
        FinAccount.fromMap(_id(e.key), e.value),
    ]..sort(
      (a, b) => a.type.index != b.type.index
          ? a.type.index.compareTo(b.type.index)
          : a.order.compareTo(b.order),
    );

List<Party> deskPeople() =>
    [for (final e in desk.col('parties')) Party.fromMap(_id(e.key), e.value)]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

/// Every row of the ledger.
List<FinTxn> deskRows() =>
    [for (final e in desk.col('finTxns')) FinTxn.fromMap(_id(e.key), e.value)]
      ..sort((a, b) => b.date.compareTo(a.date));

/// The papers: invoices and receipts, the newest first.
List<InvoiceDoc> deskPapers() =>
    [
      for (final e in desk.col('invoices'))
        InvoiceDoc.fromMap(_id(e.key), e.value),
    ]..sort(
      (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
        a.createdAt ?? DateTime(2000),
      ),
    );

/// What an account stands at, as its card and its ledger show it.
num standsAt(String accountId) => accountDisplayBalance(
  deskAccounts().firstWhere((a) => a.id == accountId),
  deskRows(),
);

/// What a person's statement stands at.
num statementOf(Party p) => partyBalance(p, deskRows());

/// The two sides of the trial balance.
({num debit, num credit}) trialSides() {
  final rows = trialBalance(deskAccounts(), deskRows());
  return (
    debit: rows.fold<num>(0, (s, r) => s + r.debit),
    credit: rows.fold<num>(0, (s, r) => s + r.credit),
  );
}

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

/// [child] on the desk's books, in the console's own look: its lists follow
/// the database, and what it posts goes through the real repository.
Widget deskApp(
  Widget child, {
  StaffMember me = deskManager,
  FinanceUser perms = deskManagerPerms,
  List overrides = const [],
}) => ProviderScope(
  overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(me)),
    finPermsProvider.overrideWithValue(perms),
    invoicesProvider.overrideWith((ref) => desk.live(deskPapers)),
    finTxnsProvider.overrideWith((ref) => desk.live(deskRows)),
    finAccountsProvider.overrideWith((ref) => desk.live(deskAccounts)),
    partiesProvider.overrideWith((ref) => desk.live(deskPeople)),
    confirmedBookingsProvider.overrideWith(
      (ref) => desk.live(
        () => [
          for (final e in desk.col('confirmedBookings'))
            ConfirmedBooking.fromMap(_id(e.key), e.value),
        ],
      ),
    ),
    packagesProvider.overrideWith((ref) => Stream.value(const [])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    documentEmailApiProvider.overrideWithValue(_NoEmails()),
    docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    booksFetchProvider.overrideWithValue(() async => const Books()),
    fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
    ...overrides,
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

// ── What a person does at this desk ────────────────────────────────────

/// Lets the database and the screens answer each other.
Future<void> settle(WidgetTester t, [int turns = 14]) async {
  for (var i = 0; i < turns; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await t.pump(const Duration(milliseconds: 60));
  }
}

Finder key(String k) => find.byKey(ValueKey(k));

Future<void> press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await settle(t);
}

/// Every word in [of], in order.
String wordsIn(WidgetTester t, Finder of) => [
  for (final e
      in find.descendant(of: of, matching: find.byType(Text)).evaluate())
    (e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText() ?? '',
].join(' | ');

/// [page] of the desk, on a screen of [size].
Future<void> openDesk(
  WidgetTester t,
  Widget page, {
  Size size = const Size(1366, 900),
  StaffMember me = deskManager,
  FinanceUser perms = deskManagerPerms,
  List overrides = const [],
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(deskApp(page, me: me, perms: perms, overrides: overrides));
  await settle(t);
}

/// The door of the Posting Center called [name].
Future<void> openDoor(WidgetTester t, String name) async {
  await nextSecond(t);
  final door = key('posting-action-$name');
  if (door.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      door,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await press(t, door);
}

/// Chooses an account of the chart in the window's own search.
Future<void> chooseAccount(WidgetTester t, String field, String id) async {
  await press(t, key(field));
  await t.enterText(key('account-search'), deskChart()[id]!.name);
  await settle(t, 4);
  await t.tap(key('account-option-$id'));
  await settle(t);
}

/// Chooses a person in the window's own search.
Future<void> choosePerson(WidgetTester t, String field, Party p) async {
  await press(t, key(field));
  await t.enterText(key('picker-search'), p.name);
  await settle(t, 4);
  await t.tap(key('picker-option-${p.id}'));
  await settle(t);
}

/// Saves a voucher window and answers its question.
Future<void> saveVoucher(WidgetTester t) async {
  await press(t, key('voucher-save'));
  await t.tap(find.text('Post voucher'));
  await settle(t);
}

Future<void> postExpense(WidgetTester t, {num pkr = 18450}) async {
  await openDoor(t, 'Office expense');
  await chooseAccount(t, 'voucher-expense-account', 'utilities');
  await t.enterText(key('voucher-amount-pkr'), '$pkr');
  await t.enterText(key('voucher-reference'), 'LESCO-11');
  await saveVoucher(t);
}

Future<void> postBill(WidgetTester t, {num pkr = 40000}) async {
  await openDoor(t, 'Vendor bill without a sale');
  await choosePerson(t, 'voucher-party-browse', makkahRooms);
  await t.enterText(key('voucher-amount-pkr'), '$pkr');
  await t.enterText(key('voucher-reference'), 'HTL-77');
  await saveVoucher(t);
}

Future<void> postTransfer(WidgetTester t, {num pkr = 50000}) async {
  await openDoor(t, 'Bank or cash transfer');
  await chooseAccount(t, 'voucher-from-account', kBankId);
  await chooseAccount(t, 'voucher-to-account', kCashId);
  await t.enterText(key('voucher-amount-pkr'), '$pkr');
  await saveVoucher(t);
}

/// Receive payment from Al Noor Travels over its three invoices; what is
/// more than they owe stays on the account.
Future<void> receiveFromAlNoor(WidgetTester t, {num pkr = 200000}) async {
  await openDoor(t, 'Receive payment');
  await press(t, key('combined-account-a:${alNoor.id}'));
  await t.enterText(key('combined-amount'), '$pkr');
  await settle(t, 4);
  await t.enterText(key('combined-reference'), '554821');
  await press(t, key('combined-post'));
  await press(t, key('combined-confirm'));
}

Future<void> payMakkahRooms(WidgetTester t) async {
  await openDoor(t, 'Pay a vendor');
  await press(t, key('vpay-vendor-${makkahRooms.id}'));
  await press(t, key('vpay-tick-bill1'));
  await t.enterText(key('vpay-reference'), 'TT-9001');
  await press(t, key('vpay-post'));
  await press(t, key('vpay-confirm'));
}

/// Pay a vendor › New invoice: what Makkah Rooms Co. billed, Rs 80,000, and
/// the sale it belongs to, Rs 95,000 to Al Noor Travels.
Future<void> billFromMakkahRooms(WidgetTester t) async {
  await openDoor(t, 'Pay a vendor');
  await press(t, key('vpay-vendor-${makkahRooms.id}'));
  await press(t, key('vpay-new-invoice'));
  await press(t, key('entry-service-umrah'));
  final customer = find.byWidgetPredicate(
    (w) => switch (w.key) {
      ValueKey<String>(:final value) => value.startsWith('entry-customer-'),
      _ => false,
    },
  );
  await press(
    t,
    find.descendant(of: customer, matching: find.byType(InkWell)).first,
  );
  await t.enterText(key('picker-search'), alNoor.name);
  await settle(t, 4);
  await t.tap(key('picker-option-${alNoor.name}'));
  await settle(t);
  await t.enterText(key('entry-name'), 'Aslam Test');
  await t.enterText(key('entry-package'), 'Economy 14 nights');
  await t.enterText(key('entry-amount'), '95000');
  await t.enterText(key('entry-cost'), '80000');
  await settle(t, 4);
  await press(t, key('entry-save'));
  await settle(t, 20);
}

Future<void> postNote(
  WidgetTester t, {
  required bool credit,
  num pkr = 5000,
}) async {
  await openDoor(t, credit ? 'Credit note' : 'Debit note');
  await choosePerson(t, 'note-party', alNoor);
  await t.enterText(key('note-amount'), '$pkr');
  await t.enterText(key('note-reason'), 'Agreed on the phone');
  await press(t, key('note-post'));
}

Finder get journalNarration => find
    .descendant(
      of: key('journal-entry-header'),
      matching: find.byType(TextField),
    )
    .first;

/// Types [name] in the account box of a line of the journal and takes it.
Future<void> journalAccount(
  WidgetTester t,
  int line,
  String name,
  String option,
) async {
  final field = key('journal-account-field-$line');
  await t.ensureVisible(field);
  await settle(t, 4);
  await t.enterText(field, name);
  await settle(t, 4);
  await t.tap(key('journal-option-$option'));
  await settle(t, 4);
}

Future<void> journalAmount(WidgetTester t, int line, num pkr) async {
  final amount = find.descendant(
    of: key('journal-amount-$line'),
    matching: find.byType(EditableText),
    matchRoot: true,
  );
  await t.ensureVisible(amount);
  await t.enterText(amount, '$pkr');
  await settle(t, 4);
}

/// Posts the journal on the screen and answers its question.
Future<void> postTheJournal(WidgetTester t) async {
  await t.tap(find.text('Post journal').last);
  await settle(t);
  await t.tap(find.text('Post journal').last);
  await settle(t);
}

/// A loss written off against Al Noor Travels.
Future<void> postJournal(WidgetTester t, {num pkr = 3500}) async {
  await openDoor(t, 'Journal voucher');
  await t.enterText(journalNarration, 'Ticket cancelled, not refundable');
  await journalAccount(t, 0, 'Loss on Cancelled', 'loss_cancelled');
  await journalAmount(t, 0, pkr);
  await journalAccount(t, 1, alNoor.name, alNoor.id);
  await journalAmount(t, 1, pkr);
  await postTheJournal(t);
}

/// Opens the invoice of the booking that waits.
Future<void> openWaitingBooking(WidgetTester t) async {
  final post = key('waiting-post-$kWaiting');
  if (post.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      post,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await press(t, post);
}

/// Save invoice, and yes.
Future<void> saveInvoice(WidgetTester t) async {
  await t.tap(find.text('Save invoice').last);
  await settle(t);
  await t.tap(find.text('Save invoice').last);
  await settle(t, 30);
}

Future<void> postWaitingBooking(WidgetTester t) async {
  await openWaitingBooking(t);
  await saveInvoice(t);
}
