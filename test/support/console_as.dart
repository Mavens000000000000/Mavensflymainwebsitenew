/// The whole console as one made-up login sees it: the real menu, the real
/// screens and the login's own rights, on made-up records. For the tests
/// that ask who sees what (who_sees_finance_test, journal_one_door_test).
///
/// Nothing is read from or written to a database. What a screen asks the
/// server goes to the [FakeServer] the test runs in; sign the made-up
/// member in once with `installSignedIn` (signed_in.dart).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/currency/app_currency.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/fx.dart';
import 'package:mavensfly/data/models/permissions.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/data/repositories.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart'
    show deskMetricsProvider;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart';
import 'package:mavensfly/features/admin/widgets/admin_topbar.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

import 'console_look.dart';

// ── The logins ────────────────────────────────────────────────────────

/// A login as the user editor saves it for a new member of [dept].
StaffMember member(
  String name,
  Department dept, {
  String role = 'staff',
  List<String> also = const [],
}) => StaffMember(
  email: '${name.split(' ').first.toLowerCase()}@example.test',
  name: name,
  department: dept,
  role: role,
  permsConfigured: true,
  perms: withPermPrerequisites({
    for (final p in [...recommendedPerms(dept, role), ...also]) p: true,
  }),
);

final salesLogin = member('Sara Khan', Department.sales);
final salesHead = member('Hamza Sales', Department.sales, role: 'deptAdmin');
final operationsLogin = member('Omar Desk', Department.operations);
final visaLogin = member('Vera Visas', Department.visas);

/// The Manager: the Admin role, in a selling department.
final managerLogin = member(
  'Mona Manager',
  Department.sales,
  role: 'systemAdmin',
);

/// Sales, with the CEO's tick "Also: work as Accounts".
final tickedLogin = member(
  'Tariq Both',
  Department.sales,
  also: const ['accounts.desk'],
);

final accountsLogin = member('Amna Books', Department.accounts);
const ceoLogin = StaffMember(
  email: 'ceo@example.test',
  name: 'Company Owner',
  department: Department.superAdmin,
);

/// The finance record the Finance users screen saves for [who].
FinanceUser financeRecord(
  StaffMember who,
  List<String> perms, {
  String role = 'custom',
}) => FinanceUser(
  email: who.email,
  role: role,
  perms: {for (final p in perms) p: true},
);

// ── The records ───────────────────────────────────────────────────────

const alNoor = Party(
  id: 'AG7',
  name: 'Al Noor Travels',
  type: 'agent',
  code: 'AG-0007',
  phone: '0300-1112223',
);

/// Rs 250,000 to Al Noor Travels, Rs 100,000 of it paid.
final openInvoice = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-20261222-0001',
  partyType: 'b2b',
  agentId: 'AG7',
  customerName: 'Al Noor Travels',
  agencyName: 'Al Noor Travels',
  phone: '0300-1112223',
  dept: 'sales',
  serviceCategory: 'Umrah Package',
  items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 250000)],
  paidPkr: 100000,
  status: 'partial',
  paymentMethod: 'Bank Transfer',
  createdBy: 'sara@example.test',
  createdAt: DateTime.utc(2026, 12, 22, 5),
);

/// The receipt Accounts posted for that Rs 100,000.
final itsReceipt = InvoiceDoc(
  id: 'MF-RCP-20261222-0001-P100000',
  number: 'MF-RCP-20261222-0001-P100000',
  kind: 'receipt',
  partyType: 'b2b',
  agentId: 'AG7',
  customerName: 'Al Noor Travels',
  phone: '0300-1112223',
  dept: 'sales',
  items: const [
    InvoiceItem(title: 'Payment against MF-INV-20261222-0001', unitPkr: 100000),
  ],
  paidPkr: 100000,
  status: 'paid',
  paymentMethod: 'Bank Transfer',
  relatedNumber: 'MF-INV-20261222-0001',
  createdBy: 'sara@example.test',
  paidAt: DateTime.utc(2026, 12, 22, 7),
  createdAt: DateTime.utc(2026, 12, 22, 7),
);

const chart = <FinAccount>[
  FinAccount(
    id: 'cash',
    name: 'Cash in Hand',
    type: AccountType.asset,
    isCash: true,
  ),
  FinAccount(
    id: 'bank',
    name: 'Bank Account',
    type: AccountType.asset,
    isCash: true,
  ),
  FinAccount(id: 'ar', name: 'Accounts Receivable', type: AccountType.asset),
  FinAccount(
    id: 'sales_umrah',
    name: 'Sales - Umrah',
    type: AccountType.income,
  ),
];

final _sale = FinTxn(
  id: 'sale1',
  voucher: VoucherType.sale,
  date: DateTime(2026, 12, 22),
  debitAccountId: 'ar',
  creditAccountId: 'sales_umrah',
  amountPkr: 250000,
  partyId: 'AG7',
  invoiceId: 'inv1',
  refNo: 'MF-INV-20261222-0001',
  description: 'AUTO · Invoice MF-INV-20261222-0001 — Al Noor Travels',
);

final _money = FinTxn(
  id: 'rcp1',
  voucher: VoucherType.receipt,
  date: DateTime(2026, 12, 22),
  debitAccountId: 'bank',
  creditAccountId: 'ar',
  amountPkr: 100000,
  partyId: 'AG7',
  invoiceId: 'inv1',
  refNo: 'MF-RCP-20261222-0001-P100000',
  description:
      'AUTO · Payment MF-INV-20261222-0001 — Al Noor Travels via '
      'Bank Transfer',
);

/// Rs 40,000 more that Al Noor Travels paid on its account, on no invoice.
final moneyOnAccount = FinTxn(
  id: 'rcp2',
  voucher: VoucherType.receipt,
  date: DateTime(2026, 12, 23),
  debitAccountId: 'bank',
  creditAccountId: 'ar',
  amountPkr: 40000,
  partyId: 'AG7',
  refNo: 'MF-RCP-20261223-0002-P40000',
  description: 'Payment on account — Al Noor Travels via Bank Transfer',
);

const _noDesk = DeskMetrics(
  byStatus: {},
  total: 0,
  quotesReceived: 0,
  awaitingVendors: 0,
  available: 0,
  notAvailable: 0,
  responseRate: null,
  medianResponse: null,
  lowestQuotePkr: 0,
  highestQuotePkr: 0,
);

class _NoEmails implements DocumentEmailApi {
  const _NoEmails();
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

/// The Posting Center's server for a login that opens a sheet. It keeps
/// what it was asked; [canPost] is its own word on who may post, and for a
/// Manager that word is yes. He also may set the dates of a posted visa.
class SheetServer implements ServicePostingApi {
  SheetServer({this.rows = const [], this.canPost = true});
  List<PostingRow> rows;
  final bool canPost;

  /// `allocate r1 to AG7`, `post r1`, `save r1`: in the order asked.
  final asked = <String>[];

  @override
  Future<PostingBoard> board(String service) async => PostingBoard(
    service: service,
    fields: const [PostingField('name', 'Traveller name', 'text', true)],
    template: const [
      ['Traveller name'],
    ],
    rows: rows,
    agents: const [PostingAgent('AG7', 'Al Noor Travels')],
    vendors: const [PostingAgent('VN3', 'Hijaz Visas')],
    batches: const [],
    services: const ['visa', 'hotel'],
    canImport: true,
    canPost: canPost,
    canSetDates: true,
  );

  @override
  Future<PostingSummary> summary() async => PostingSummary(
    all: PostingCount(
      total: rows.length,
      posted: rows.where((r) => r.posted).length,
    ),
    services: const {},
    labels: const {},
  );

  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
    String service,
  ) async => (stuck: const <StuckRow>[], manual: const <StuckRow>[]);

  @override
  Future<List<String>> update(
    String id,
    Map<String, String> fields, {
    Object? travelSeen,
    Object? pricedAt,
    String? description,
  }) async {
    asked.add('save $id');
    return const [];
  }

  @override
  Future<({int done, int skipped})> allocate(
    List<String> ids,
    String agentId, {
    bool reject = false,
  }) async {
    asked.add(
      '${reject ? 'set aside' : 'allocate'} ${ids.join(',')}'
      '${reject ? '' : ' to $agentId'}',
    );
    return (done: ids.length, skipped: 0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    asked.add('$invocation'.split('"')[1]);
    return super.noSuchMethod(invocation);
  }
}

// ── The console ───────────────────────────────────────────────────────

const laptopScreen = Size(1366, 900);
const phoneScreen = Size(390, 844);

/// Opens the console as [me] behind [door], and lets it settle.
Future<void> pumpConsoleAs(
  WidgetTester t,
  StaffMember me, {
  Workspace door = Workspace.sales,
  Size size = laptopScreen,
  FinanceUser? finance,
  List<InvoiceDoc>? invoices,
  List<FinTxn> alsoInLedger = const [],
  List<AppNotification> bell = const [],
  ServicePostingApi? sheets,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  portalWorkspace.value = door;
  navFoldedGroups.value = const {};
  addTearDown(() => portalWorkspace.value = null);
  await t.pumpWidget(
    RepaintBoundary(
      // What `shoot` of shots.dart takes its picture of.
      key: const ValueKey('shot-frame'),
      child: ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(me)),
          staffListProvider.overrideWith((ref) => Stream.value([me])),
          financeUsersProvider.overrideWith((ref) => Stream.value([?finance])),
          invoicesProvider.overrideWith(
            (ref) => Stream.value(invoices ?? [openInvoice, itsReceipt]),
          ),
          finTxnsProvider.overrideWith(
            (ref) => Stream.value([_sale, _money, ...alsoInLedger]),
          ),
          finAccountsProvider.overrideWith((ref) => Stream.value(chart)),
          partiesProvider.overrideWith((ref) => Stream.value(const [alNoor])),
          docSettingsProvider.overrideWith((ref) => Stream.value(null)),
          paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
          documentEmailApiProvider.overrideWithValue(const _NoEmails()),
          docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
          leadsProvider.overrideWith((ref) => const AsyncValue.data(<Lead>[])),
          confirmedBookingsProvider.overrideWith(
            (ref) => Stream.value(const <ConfirmedBooking>[]),
          ),
          activityProvider.overrideWith(
            (ref) => Stream.value(const <ActivityEntry>[]),
          ),
          notificationsProvider.overrideWith((ref, me) => Stream.value(bell)),
          deskMetricsProvider.overrideWith((ref) => _noDesk),
          rateTableProvider.overrideWith(
            (ref) => Stream.value(RateTable.empty),
          ),
          legacyDeskRatesProvider.overrideWith(
            (ref) => Stream.value(FxRates.empty),
          ),
          currencyRatesProvider.overrideWith(
            (ref) => Stream.value(const <String, double>{}),
          ),
          servicePostingApiProvider.overrideWithValue(sheets ?? SheetServer()),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: rootMessengerKey,
          navigatorKey: rootNavigatorKey,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          builder: consoleLookBuilder,
          home: const AdminDashboard(),
        ),
      ),
    ),
  );
  await settle(t);
}

/// A second and a bit: long enough for the answers and the animations, and
/// it ends where a spinner that never stops would not.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Takes the console down and lets what it still had waiting run out:
/// GitHub's Flutter fails a test that ends with a timer pending.
Future<void> leaveConsole(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 1));
}

/// The menu as it is drawn: on a phone the drawer is opened to read it.
Future<AdminSidebar> menuOf(WidgetTester t) async {
  if (find.byType(AdminSidebar).evaluate().isEmpty) {
    await t.tap(find.byTooltip('Open navigation'));
    await settle(t);
  }
  return t.widget<AdminSidebar>(find.byType(AdminSidebar));
}

/// The names of the menu's entries, in order.
Future<List<String>> menuNames(WidgetTester t) async => [
  for (final i in (await menuOf(t)).items) i.label,
];

/// Presses [label] in the menu, by the entry itself: a row further down or
/// in a folded group needs no scrolling.
Future<void> openSection(WidgetTester t, String label) async {
  final menu = await menuOf(t);
  final at = [for (final i in menu.items) i.label].indexOf(label);
  expect(at, isNot(-1), reason: '$label is not in this menu');
  menu.onSelect(at);
  await settle(t);
}

/// The title the top bar shows for the open page.
String pageTitle(WidgetTester t) =>
    t.widget<AdminTopBar>(find.byType(AdminTopBar)).title;

/// Every button above a page's list, by the words on it, in order; a
/// greyed one ends in `(greyed)`. [title] is the page's own heading.
List<String> toolbarOf(WidgetTester t, String title) {
  final bar = find.byWidgetPredicate(
    (w) => w is SectionToolbar && w.title == title,
  );
  expect(bar, findsOneWidget, reason: 'the page $title is open');
  return [
    for (final e
        in find
            .descendant(
              of: bar,
              matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
            )
            .evaluate())
      '${_wordsIn(e)}${(e.widget as ButtonStyleButton).enabled ? '' : ' (greyed)'}',
  ];
}

String _wordsIn(Element of) {
  final out = <String>[];
  void visit(Element e) {
    final w = e.widget;
    if (w is Text) out.add(w.data ?? w.textSpan?.toPlainText() ?? '');
    e.visitChildren(visit);
  }

  visit(of);
  return out.join(' ');
}

Finder k(String key) => find.byKey(ValueKey(key));
